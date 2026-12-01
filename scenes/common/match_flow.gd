class_name MatchFlow
extends RefCounted
## 1 試合の流れ（S05→S06→S07→S08→…→S09）を画面間で共有する。_n("App").match_state["flow"] に置く。
##   通常：  MatchFlow.start_normal() → S05 → S06 配置 → S07 compute_round()＋再生 → commit() → S08 → … → S09 finish()
##   チャレンジ：S11 が ChallengeSession を用意して MatchFlow.start_challenge(session) → 以降同じ。
## 画面はこのクラスだけを呼べば、ランク・称号・履歴・チャレンジ報告がそろう。

signal round_committed(result: BattleResult)


## autoload を実行時に引く（ツールスクリプトから使っても型解決で失敗しないように）。
static func _n(name: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node(name)

var data: GameData
var controller: MatchController
var mode: StringName = &"normal"
var session: Object = null          # ChallengeSession（チャレンジのみ）。report_round(round, placements, summary) -> Dictionary, submit() -> Dictionary
var last_result: BattleResult = null
var last_input: BattleInput = null
var last_placements: Array = []
var finished_record: Dictionary = {}
var rp_before: int = 0
var rp_after: int = 0
var is_first_guide: bool = false     # 初回ガイドを出す試合か
## トレーニング（S13）：自分と敵の両方の配置をプレイヤーが決めて戦闘を見る。ランク・称号・履歴には残さない。
var train_placements: Array = [[], []]
var enemy_controller: MatchController = null   # 敵の配置用（デッキ・リーダーが敵側）
var train_setup: Dictionary = {}     # S13 の選択（leaders・decks・placements）。match_state["training"] と同じもの


## 通常対戦の準備。相手は LineupPicker で選ぶ（「別の相手を探す」は reroll()）。
static func start_normal() -> MatchFlow:
	var f := MatchFlow.new()
	f.data = _n("GameDataProvider").data
	f.mode = &"normal"
	f.rp_before = _n("SaveData").rp()
	var mm: Dictionary = _n("SaveData").d["matchmaking"]
	var kept: LineupDef = f.data.lineup(StringName(str(mm.get("opponent", ""))))
	var l: LineupDef = kept if kept != null else f._pick_lineup()
	mm["opponent"] = String(l.id) if l else ""
	if int(mm.get("rerollsLeft", -1)) < 0:
		mm["rerollsLeft"] = rerolls_per_battle()
	_n("SaveData").save()
	f._new_controller(l)
	f.is_first_guide = not bool(_n("SaveData").d["flags"].get("guideDone", false))
	_n("App").match_state = {"flow": f}
	return f


## チャレンジの準備。session は S11 が作った ChallengeSession（attempt 開始済み、R1 のチャンピオン配置を持つ）。
static func start_challenge(sess: Object, champion: LineupDef, match_seed: int, first_round: int = 1, first_placements: Array = []) -> MatchFlow:
	var f := MatchFlow.new()
	f.data = _n("GameDataProvider").data
	f.mode = &"challenge"
	f.session = sess
	f.rp_before = _n("SaveData").rp()
	f.controller = MatchController.new(f.data, &"challenge", champion, _n("SaveData").deck(), match_seed, StringName(_n("SaveData").d["leaderId"]))
	if not first_placements.is_empty():
		f.controller.set_opponent_round(first_round, first_placements)
	_n("App").match_state = {"flow": f}
	return f


## トレーニングの準備。setup = {leaders:[自分, 敵], decks:[[5], [5]]}。コスト制限なし（MatchController.budget）。
static func start_training(setup: Dictionary) -> MatchFlow:
	var f := MatchFlow.new()
	f.data = _n("GameDataProvider").data
	f.mode = &"training"
	f.train_setup = setup
	var leaders: Array = setup["leaders"]
	var decks: Array = setup["decks"]
	var r := 1
	var mine: Array[StringName] = []
	for u in decks[0]:
		mine.append(StringName(str(u)))
	var theirs: Array[StringName] = []
	for u in decks[1]:
		theirs.append(StringName(str(u)))
	var seed := int(Time.get_ticks_usec() & 0xFFFFFFFF)
	if seed == 0:
		seed = 1
	f.controller = MatchController.new(f.data, &"training", _training_lineup(StringName(str(leaders[1])), theirs), mine, seed, StringName(str(leaders[0])))
	f.controller.round_override = r
	f.enemy_controller = MatchController.new(f.data, &"training", _training_lineup(StringName(str(leaders[0])), mine), theirs, seed, StringName(str(leaders[1])))
	f.enemy_controller.round_override = r
	_n("App").match_state = {"flow": f, "training": setup}
	return f


## トレーニングの選択（S13・S02・S03 で共有）：{leaders:[自分, 敵], decks:[[5], [5]], placements:[[], []]}。
## なければ自分のリーダー・デッキを両側に入れて作る。match_state にあるので、試合の外へ出ると消える。
static func training_state() -> Dictionary:
	var ms: Dictionary = _n("App").match_state
	if not ms.has("training"):
		var lid := str(_n("SaveData").d.get("leaderId", "lumia"))
		var deck: Array = (_n("SaveData").d.get("deck", []) as Array).duplicate()
		ms["training"] = {"leaders": [lid, lid], "decks": [deck.duplicate(), deck.duplicate()], "placements": [[], []]}
	return ms["training"]


static func _training_lineup(leader: StringName, deck: Array[StringName]) -> LineupDef:
	var l := LineupDef.new()
	l.id = &"training"
	l.name = _n("GameDataProvider").t("s13.enemy_name")
	l.band = &"beginner"
	l.leader_id = leader
	l.deck = deck
	l.rounds = []
	return l


func _pick_lineup() -> LineupDef:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return LineupPicker.pick(data, _n("SaveData").rp(), _n("SaveData").d["recentOpponents"], rng)


func _new_controller(l: LineupDef) -> void:
	var seed := int(Time.get_ticks_usec() & 0xFFFFFFFF)
	if seed == 0:
		seed = 1
	controller = MatchController.new(data, &"normal", l, _n("SaveData").deck(), seed, StringName(_n("SaveData").d["leaderId"]))


## 「別の敵を探す」の 1 バトルあたりの回数（data/matchmaking.json）。
static func rerolls_per_battle() -> int:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/matchmaking.json"))
	return int((v as Dictionary).get("rerollsPerBattle", 3)) if v is Dictionary else 3


## 「別の敵を探す」の残り回数（ランク戦）。
static func rerolls_left() -> int:
	var n := int(_n("SaveData").d["matchmaking"].get("rerollsLeft", -1))
	return rerolls_per_battle() if n < 0 else n


## バトルを始めたら（S05 の BATTLE START）、相手の保持と「別の敵を探す」の回数を戻す。
static func battle_started() -> void:
	_n("SaveData").d["matchmaking"] = {"opponent": "", "rerollsLeft": rerolls_per_battle()}
	_n("SaveData").save()


## S05「別の相手を探す」（通常のみ。1 バトルまでに rerolls_per_battle 回）。回数が無ければ何もしない。
func reroll() -> void:
	if mode != &"normal" or rerolls_left() <= 0:
		return
	var cur := controller.lineup.id
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var recent: Array = _n("SaveData").d["recentOpponents"].duplicate()
	recent.push_front(String(cur))
	var l := LineupPicker.pick(data, _n("SaveData").rp(), recent, rng)
	_new_controller(l if l else controller.lineup)
	var mm: Dictionary = _n("SaveData").d["matchmaking"]
	mm["opponent"] = String(controller.lineup.id)
	mm["rerollsLeft"] = rerolls_left() - 1
	_n("SaveData").save()


func opponent() -> LineupDef:
	return controller.lineup


## S07：配置から 1 ラウンドを計算する。重いので別スレッドで呼んでよい（GameData は読み取りのみ）。
func compute_round(placements: Array) -> BattleResult:
	last_placements = placements
	last_input = controller.build_input(placements)
	var sim := BattleSimulator.new(data)
	sim.setup(last_input)
	return sim.run()


## S07 の再生が終わったら呼ぶ。結果を記録し、称号判定・チャレンジ報告を行う。
## チャレンジでは報告の応答（次ラウンドのチャンピオン配置など）を返す。失敗時は {"error": ...}。
func commit(placements: Array, res: BattleResult) -> Dictionary:
	last_result = res
	controller.commit_round(placements, res)
	if mode == &"training":
		# トレーニングは記録・称号・ランクに残さない
		round_committed.emit(res)
		return {}
	_n("Achievements").on_round_end({"mode": String(mode), "result": "win" if res.winner == 0 else ("lose" if res.winner == 1 else "draw"), "reason": String(res.reason)})
	if res.winner == 0 and res.reason == &"sudden":
		_n("SaveData").d["stats"]["suddenWins"] = int(_n("SaveData").d["stats"].get("suddenWins", 0)) + 1
	round_committed.emit(res)
	var out := {}
	if mode == &"challenge" and session != null:
		out = await session.report_round(controller.rounds.size(), placements, res.summary())
		if out.has("championPlacements"):
			controller.set_opponent_round(controller.rounds.size() + 1, out["championPlacements"])
	return out


func is_over() -> bool:
	return controller.is_over()


## S09：試合の確定（RP・称号・履歴・チャレンジ送信）。2 回呼んでも 1 回分しか反映しない。
func finish() -> Dictionary:
	if not finished_record.is_empty():
		return finished_record
	var fr := controller.final_result()
	var result_s := "win" if fr == 0 else ("lose" if fr == 1 else "draw")
	var delta := 0
	if mode == &"normal":
		delta = RankPoints.delta(data.rules, data.band_of(rp_before), fr)
		rp_after = RankPoints.apply(rp_before, delta)
		_n("SaveData").d["rank"]["rp"] = rp_after
		if not bool(_n("SaveData").d["flags"].get("guideDone", false)):
			_n("SaveData").d["flags"]["guideDone"] = true
	else:
		rp_after = rp_before
	var rec := controller.record(delta)
	var submitted := false
	if mode == &"challenge" and session != null and fr == 0 and controller.wins[0] > controller.wins[1]:
		var sres: Dictionary = await session.submit()
		submitted = not sres.has("error")
		rec["challengeSubmit"] = sres
	_n("SaveData").add_history(rec)
	if fr == 0 and controller.wins == [3, 0]:
		_n("SaveData").d["stats"]["sweeps"] = int(_n("SaveData").d["stats"].get("sweeps", 0)) + 1
	_n("Achievements").on_match_end({"mode": String(mode), "result": result_s, "score": [controller.wins[0], controller.wins[1]],
		"deck": controller.deck.map(func(s: StringName) -> String: return String(s)), "submitted": submitted})
	if mode == &"normal":
		_n("Achievements").on_rank_changed(rp_after)
	_n("SaveData").save()
	finished_record = rec
	return rec


## 降参（通常対戦のみ）：残りラウンドを負けとして扱い、試合を終える。
func surrender() -> void:
	if mode != &"normal":
		return
	controller.wins[1] = maxi(controller.wins[1], 3)
	controller.wins[0] = mini(controller.wins[0], 2)
