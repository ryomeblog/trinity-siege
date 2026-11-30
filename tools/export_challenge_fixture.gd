extends SceneTree
## サーバーテスト用の正しい勝利記録を書き出す（SERVER_SPEC §14）。
##   powershell -File tools/godot_run.ps1 -Script res://tools/export_challenge_fixture.gd
## 固定シードで master_01（初週のチャンピオン）と 5R 戦い、勝つ配置を決定論的に探して
## server/test/fixtures/valid_win.json に書き出す。
##   rounds：[{placements, result}]（POST rounds/{n}/complete の本文そのもの）
##   replay：SERVER_SPEC §4.8 の入力 JSON（T-CHAL-1 で再計算して要約と照合する）

const OUT := "res://server/test/fixtures/valid_win.json"
const MATCH_SEED := 2026113001
const SEARCH_SEED := 4242
const CANDIDATES := 400
const LEADER := &"lumia"
const DECK: Array[StringName] = [&"guardian", &"healer", &"wizard", &"assassin", &"archer"]


func _initialize() -> void:
	var data := GameData.load_default()
	var champ := data.lineup(&"master_01")
	if champ == null:
		printerr("master_01 がありません")
		quit(1)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = SEARCH_SEED
	var rounds: Array = []
	var replay_rounds: Array = []
	var wins := 0
	var losses := 0
	for r in range(1, 6):
		var opp: Array = champ.rounds[r - 1]
		var best: Array = []
		var best_res: BattleResult = null
		var best_score: int = -(1 << 30)
		for i in CANDIDATES:
			var cand := _random_placements(data, rng, data.round_cost(r))
			var sim := BattleSimulator.new(data)
			sim.setup(BattleInput.make(Fx.hash_seed(MATCH_SEED, r), r, cand, opp, LEADER, champ.leader_id))
			var res := sim.run()
			var score := _score(res)
			if score > best_score:
				best_score = score
				best = cand
				best_res = res
			if best_res.winner == 0 and (best_res.reason == &"main" or i >= 60):
				break
		if best_res.winner == 0:
			wins += 1
		elif best_res.winner == 1:
			losses += 1
		var pa := Placement.list_to(best)
		var pb := Placement.list_to(opp)
		rounds.append({"placements": pa, "result": best_res.summary()})
		replay_rounds.append({"index": r, "placementsA": pa, "placementsB": pb, "result": best_res.summary()})
		print("R%d: winner=%d reason=%s destroyed=%s ticks=%d" % [r, best_res.winner, best_res.reason, best_res.destroyed, best_res.ticks])
	if wins < 3 or wins <= losses:
		printerr("勝利する配置が見つかりませんでした（%d 勝 %d 敗）" % [wins, losses])
		quit(1)
		return
	var deck_s: Array = DECK.map(func(s: StringName) -> String: return String(s))
	var out := {
		"_note": "tools/export_challenge_fixture.gd が生成（直接編集しない）。固定シードで master_01 と 5R 戦った正しい勝利記録（%d 勝 %d 敗）。rounds は POST rounds/{n}/complete の本文、replay は SERVER_SPEC §4.8 の形。" % [wins, losses],
		"leaderId": String(LEADER),
		"deck": deck_s,
		"matchSeed": MATCH_SEED,
		"rulesVersion": data.rules_version(),
		"championLineupId": "master_01",
		"rounds": rounds,
		"replay": {
			"entryId": "e_fixture",
			"weekId": "2026-11-30",
			"rulesVersion": data.rules_version(),
			"matchSeed": MATCH_SEED,
			"leaderId": String(LEADER),
			"deck": deck_s,
			"championLeaderId": String(champ.leader_id),
			"championDeck": champ.deck.map(func(s: StringName) -> String: return String(s)),
			"rounds": replay_rounds,
		},
	}
	var path := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("書き込めません: " + path)
		quit(1)
		return
	f.store_string(JSON.stringify(out, "  ") + "\n")
	f.close()
	print("wrote %s (%d wins, %d losses)" % [path, wins, losses])
	quit(0)


## 勝ち（メイン破壊が最上）＞ 破壊数差 ＞ 自陣の残 HP。
func _score(res: BattleResult) -> int:
	var s := 0
	if res.winner == 0:
		s += 1000000
		if res.reason == &"main":
			s += 500000
	elif res.winner == -1:
		s += 300000
	s += (res.destroyed[0] - res.destroyed[1]) * 50000
	for hp in res.tower_hp[0]:
		s += int(hp)
	return s


## コスト上限までランダムに配置する（シード付き RNG なので毎回同じ候補列）。
func _random_placements(data: GameData, rng: RandomNumberGenerator, budget: int) -> Array:
	var out: Array = []
	var used := {}
	var left := budget
	var guard := 0
	while guard < 40:
		guard += 1
		var affordable: Array = DECK.filter(func(u: StringName) -> bool: return data.unit(u).cost <= left)
		if affordable.is_empty():
			break
		var u: StringName = affordable[rng.randi_range(0, affordable.size() - 1)]
		var def := data.unit(u)
		var c := Vector2i(-1, -1)
		for attempt in 400:
			var cx := rng.randi_range(0, BattleGeometry.CELL_COLS - def.footprint_w)
			var cy := rng.randi_range(0, BattleGeometry.CELL_ROWS - def.footprint_h)
			if BattleGeometry.fits(cx, cy, def.footprint_w, def.footprint_h, used):
				c = Vector2i(cx, cy)
				break
		if c.x < 0:
			break
		BattleGeometry.mark(c.x, c.y, def.footprint_w, def.footprint_h, used)
		out.append(Placement.make(u, c.x, c.y))
		left -= def.cost
	return out
