class_name MatchController
extends RefCounted
## 試合の進行（通常：3 勝先取・最大 5R／チャレンジ：5R 固定）。DESIGN §1・§2。

signal round_finished(result: BattleResult)

var data: GameData
var mode: StringName            # &"normal" / &"challenge"
var lineup: LineupDef           # 相手（チャレンジではラウンドごとに set_opponent_round で埋める）
var deck: Array[StringName] = []
var leader_id: StringName = &"lumia"
var seed: int
var rounds: Array = []          # Array[Dictionary]（history の rounds 要素）
var results: Array = []         # Array[BattleResult]
var placements_log: Array = []  # 自分の配置（Array[Array[Placement]]）
var wins: Array[int] = [0, 0]
var opponent_name: String = ""
var round_override: int = 0     # トレーニング：何ラウンド目（コスト）として遊ぶか。0 なら通常


func _init(d: GameData, mode_: StringName, lineup_: LineupDef, deck_: Array[StringName], seed_: int, leader_: StringName = &"lumia") -> void:
	data = d
	mode = mode_
	lineup = lineup_
	deck = deck_
	seed = seed_
	leader_id = leader_
	opponent_name = lineup_.name if lineup_ else ""


func current_round() -> int:
	return round_override if round_override > 0 else rounds.size() + 1


func budget() -> int:
	if mode == &"training":
		return 999   # トレーニングはコスト制限なし
	return data.round_cost(current_round())


## 配置の検証（デッキ外・コスト超過・値域）。空なら OK。
func validate_placements(p: Array) -> PackedStringArray:
	var errs: PackedStringArray = []
	var cost := 0
	for pl: Placement in p:
		if not deck.has(pl.unit_id):
			errs.append("deck:%s" % pl.unit_id)
		var u := data.unit(pl.unit_id)
		cost += u.cost if u else 999
	if cost > budget():
		errs.append("cost:%d>%d" % [cost, budget()])
	var le := BattleGeometry.layout_error(p, data)
	if le != "":
		errs.append(le)   # "cell"（置けないマス）/ "overlap"（占有範囲の重なり）
	return errs


## チャレンジ：サーバーから受け取った相手の配置を入れる。
func set_opponent_round(r: int, p: Array) -> void:
	while lineup.rounds.size() < r:
		lineup.rounds.append([])
	lineup.rounds[r - 1] = Placement.list_from(p)


func opponent_placements(r: int) -> Array:
	return lineup.rounds[r - 1] if r - 1 < lineup.rounds.size() else []


func build_input(p: Array) -> BattleInput:
	var r := current_round()
	return BattleInput.make(Fx.hash_seed(seed, r), r, p, opponent_placements(r), leader_id, lineup.leader_id)


## 計算済みの結果を記録する（S07 は別スレッドで計算してからこれを呼ぶ）。
func commit_round(p: Array, res: BattleResult) -> void:
	var r := current_round()
	results.append(res)
	placements_log.append(p)
	if res.winner == 0:
		wins[0] += 1
	elif res.winner == 1:
		wins[1] += 1
	rounds.append({
		"index": r,
		"placements": Placement.list_to(p),
		"opponentPlacements": Placement.list_to(opponent_placements(r)),
		"result": "win" if res.winner == 0 else ("lose" if res.winner == 1 else "draw"),
		"reason": String(res.reason),
		"destroyed": [res.destroyed[0], res.destroyed[1]],
		"towerHp": [res.tower_hp[0].duplicate(), res.tower_hp[1].duplicate()],
		"ticks": res.ticks,
		"eventsHash": res.events_hash,
	})
	round_finished.emit(res)


func play_round(p: Array) -> BattleResult:
	var sim := BattleSimulator.new(data)
	sim.setup(build_input(p))
	var res := sim.run()
	commit_round(p, res)
	return res


func is_over() -> bool:
	if mode == &"training":
		return false
	if rounds.size() >= 5:
		return true
	if mode == &"challenge":
		return false
	return wins[0] >= 3 or wins[1] >= 3


## 0 勝ち／1 負け／-1 引分（5R 終了時は勝利数比較）。
func final_result() -> int:
	if wins[0] > wins[1]:
		return 0
	if wins[1] > wins[0]:
		return 1
	return -1


## user://save.json の history 要素（IMPLEMENTATION_PLAN §6.2）。
func record(rp_delta: int = 0) -> Dictionary:
	var fr := final_result()
	return {
		"id": _uuid(),
		"mode": String(mode),
		"date": Time.get_datetime_string_from_system(false, true),
		"lineupId": String(lineup.id),
		"opponentName": opponent_name,
		"seed": seed,
		"rulesVersion": data.rules_version(),
		"leaderId": String(leader_id),
		"opponentLeaderId": String(lineup.leader_id),
		"deck": deck.map(func(s: StringName) -> String: return String(s)),
		"opponentDeck": lineup.deck.map(func(s: StringName) -> String: return String(s)),
		"rounds": rounds.duplicate(true),
		"result": "win" if fr == 0 else ("lose" if fr == 1 else "draw"),
		"wins": [wins[0], wins[1]],
		"rpDelta": rp_delta,
	}


static func _uuid() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0F) | 0x40
	b[8] = (b[8] & 0x3F) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


## 履歴の 1 ラウンドを再計算して入力を作る（リプレイ・自動検証用）。
static func input_from_record(rec: Dictionary, round_index: int) -> BattleInput:
	var rr: Dictionary = rec["rounds"][round_index - 1]
	return BattleInput.make(Fx.hash_seed(int(rec["seed"]), round_index), round_index, rr["placements"], rr["opponentPlacements"],
		StringName(rec.get("leaderId", "lumia")), StringName(rec.get("opponentLeaderId", "lumia")))
