extends RefCounted
## 試合進行・ランク・相手選択・セーブ・リプレイ（T-BATTLE-1, T-MATCH, T-RANK, T-LINEUP, T-SAVE, T-REPLAY）。

var t: Object
var data: GameData


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	return ["match_validate", "match_normal", "match_challenge", "rank_points", "lineup_picker", "save_roundtrip", "history_favorite_delete", "replay_model", "match_training", "match_reroll_limit"]


func _deck() -> Array[StringName]:
	return [&"guardian", &"healer", &"wizard", &"assassin", &"archer"]


func _mc(mode: StringName = &"normal", seed: int = 5) -> MatchController:
	return MatchController.new(data, mode, data.lineup(&"gold_01"), _deck(), seed)


func test_match_validate() -> void:
	var mc := _mc()
	t.check(mc.budget() == 10, "T-BATTLE-1 R1 budget 10")
	t.check(mc.validate_placements([Placement.make(&"guardian", 0, 0), Placement.make(&"wizard", 3, 0)]).is_empty(), "T-BATTLE-1 cost 10 ok")
	t.check(not mc.validate_placements([Placement.make(&"guardian", 0, 0), Placement.make(&"wizard", 3, 0), Placement.make(&"healer", 4, 0)]).is_empty(), "T-BATTLE-1 cost over rejected")
	t.check(not mc.validate_placements([Placement.make(&"guardian", 0, 0), Placement.make(&"healer", 1, 1)]).is_empty(), "T-BATTLE-1 unit inside the knight's 2x2 footprint rejected")
	t.check(not mc.validate_placements([Placement.make(&"guardian", 17, 12)]).is_empty(), "T-BATTLE-1 footprint sticking out of the grid rejected")
	t.check(not mc.validate_placements([Placement.make(&"guardian", 3, 4)]).is_empty(), "T-BATTLE-1 footprint touching a tower rejected")
	t.check(not mc.validate_placements([Placement.make(&"slime", 0, 0)]).is_empty(), "T-BATTLE-1 unit outside deck rejected")
	t.check(not mc.validate_placements([Placement.make(&"healer", 18, 0)]).is_empty(), "T-BATTLE-1 cell out of grid rejected")
	t.check(not mc.validate_placements([Placement.make(&"healer", 9, 0)]).is_empty(), "T-BATTLE-1 cell on a tower rejected")
	t.check(mc.validate_placements([Placement.make(&"healer", 0, 0), Placement.make(&"healer", 2, 0), Placement.make(&"healer", 4, 7)]).is_empty(), "T-BATTLE-1 3 healers cost 9 <= 10 ok")
	t.check(mc.validate_placements([Placement.make(&"healer", 0, 0), Placement.make(&"healer", 5, 7)]).is_empty(), "T-BATTLE-1 same unit twice ok")
	t.check(not mc.validate_placements([Placement.make(&"healer", 5, 7), Placement.make(&"healer", 5, 7)]).is_empty(), "T-BATTLE-1 two placements in one cell rejected")


func test_match_normal() -> void:
	# 3 勝で早期終了する／5R で勝利数比較
	var mc := _mc(&"normal", 11)
	var guard := 0
	while not mc.is_over() and guard < 6:
		var r := mc.current_round()
		mc.play_round(data.lineup(&"master_01").rounds[r - 1].filter(func(p: Placement) -> bool: return _deck().has(p.unit_id)))
		guard += 1
	t.check(mc.is_over(), "T-MATCH-1 match ends")
	t.check(mc.wins[0] >= 3 or mc.wins[1] >= 3 or mc.rounds.size() == 5, "T-MATCH-1 ends at 3 wins or 5 rounds")
	if mc.wins[0] >= 3 or mc.wins[1] >= 3:
		t.check(mc.rounds.size() <= 5 and mc.rounds.size() >= 3, "T-MATCH-1 early finish")
	var rec := mc.record(150)
	t.check(rec["rounds"].size() == mc.rounds.size() and int(rec["rounds"][0]["index"]) == 1, "T-MATCH-1 record rounds 1-based")
	# 引分：勝利数同数
	var mc2 := _mc()
	mc2.wins = [2, 2]
	t.check(mc2.final_result() == -1, "T-MATCH-1 equal wins = draw")


func test_match_challenge() -> void:
	var mc := _mc(&"challenge", 13)
	mc.wins = [3, 0]
	mc.rounds = [{}, {}, {}]
	t.check(not mc.is_over(), "T-MATCH-2 challenge continues after 3 wins")
	mc.rounds = [{}, {}, {}, {}, {}]
	t.check(mc.is_over(), "T-MATCH-2 challenge ends at 5 rounds")


func test_rank_points() -> void:
	var rules := data.rules
	t.check(RankPoints.delta(rules, &"silver", 0) == 150 and RankPoints.delta(rules, &"silver", -1) == 20 and RankPoints.delta(rules, &"silver", 1) == -80, "T-RANK-1 +150/+20/-80")
	t.check(RankPoints.delta(rules, &"beginner", 1) == 0, "T-RANK-1 beginner loses nothing")
	t.check(RankPoints.apply(50, -80) == 0, "T-RANK-1 floor 0")
	var b := [[999, &"beginner"], [1000, &"bronze"], [2000, &"bronze"], [2001, &"silver"], [3000, &"silver"], [3001, &"gold"], [4001, &"platinum"], [5000, &"platinum"], [5001, &"master"], [99999, &"master"]]
	var ok := true
	for pair in b:
		if data.band_of(pair[0]) != pair[1]:
			ok = false
	t.check(ok, "T-RANK-1 band boundaries")


func test_lineup_picker() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var l := LineupPicker.pick(data, 0, [], rng)
	t.check(l != null and l.band == &"beginner", "T-LINEUP-1 own band (beginner)")
	var l2 := LineupPicker.pick(data, 1500, [], rng)  # bronze 帯は空 → 1 つ下（beginner）
	t.check(l2 != null and l2.band == &"beginner", "T-LINEUP-1 empty band falls back to lower (got %s)" % (l2.band if l2 else &"null"))
	var l3 := LineupPicker.pick(data, 3500, [], rng)
	t.check(l3 != null and l3.band == &"gold", "T-LINEUP-1 gold band")
	var l4 := LineupPicker.pick(data, 0, ["beginner_01"], rng)  # 唯一の候補を除外 → 下はなし → 上（bronze 空）… → 全体から除外以外
	t.check(l4 != null and l4.id != &"beginner_01", "T-LINEUP-1 recent excluded (got %s)" % (l4.id if l4 else &"null"))


func test_save_roundtrip() -> void:
	var sd: Node = load("res://autoload/save_data.gd").new()
	sd.path = "user://test_save.json"
	if FileAccess.file_exists(sd.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sd.path))
	sd.load_or_default()
	t.check(str(sd.d["challenge"]["saveId"]).length() == 36, "T-SAVE-1 saveId uuid generated")
	sd.d["rank"]["rp"] = 1234
	for i in 55:
		sd.add_history({"id": str(i), "mode": "normal", "lineupId": "beginner_01"})
	var sd2: Node = load("res://autoload/save_data.gd").new()
	sd2.path = sd.path
	sd2.load_or_default()
	t.check(int(sd2.d["rank"]["rp"]) == 1234, "T-SAVE-1 roundtrip")
	t.check(sd2.d["history"].size() == 50 and str(sd2.d["history"][0]["id"]) == "54", "T-SAVE-1 history capped at 50, newest first")
	# 破損ファイル
	var f := FileAccess.open(sd.path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	var sd3: Node = load("res://autoload/save_data.gd").new()
	sd3.path = sd.path
	sd3.load_or_default()
	t.check(int(sd3.d["rank"]["rp"]) == 0 and FileAccess.file_exists(sd.path + ".bak"), "T-SAVE-1 corrupt -> defaults + .bak")
	for p in [sd.path, sd.path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	sd.free()
	sd2.free()
	sd3.free()


## S12 のお気に入り・削除と S10 のキャッシュ削除。お気に入りは上限で押し出されない。
func test_history_favorite_delete() -> void:
	var sd: Node = load("res://autoload/save_data.gd").new()
	sd.path = "user://test_save_fav.json"
	if FileAccess.file_exists(sd.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sd.path))
	sd.load_or_default()
	for i in 3:
		sd.add_history({"id": str(i), "mode": "normal"})
	sd.add_history({"id": "c", "mode": "challenge"})
	# 並び：c, 2, 1, 0。最古の "0" をお気に入りに
	sd.set_favorite(3, true)
	t.check(sd.is_favorite(sd.d["history"][3]), "T-HIST-1 favorite set")
	for i in 60:
		sd.add_history({"id": "n%d" % i, "mode": "normal"})
	var ids: Array = sd.d["history"].map(func(r: Dictionary) -> String: return str(r["id"]))
	t.check(ids.has("0") and sd.d["history"].size() == 51, "T-HIST-1 favorite survives the 50 cap (%d)" % sd.d["history"].size())
	sd.delete_history(0)
	t.check(str(sd.d["history"][0]["id"]) == "n58", "T-HIST-1 delete one")
	sd.set_favorite(0, true)
	sd.set_favorite(0, false)
	t.check(not sd.d["history"][0].has("favorite"), "T-HIST-1 unfavorite")
	var n: int = sd.cache_history_count()
	var done: int = sd.clear_history_cache()
	ids = sd.d["history"].map(func(r: Dictionary) -> String: return str(r["id"]))
	t.check(n == done and ids.has("0") and ids.all(func(x: String) -> bool: return x == "0"), "T-HIST-1 cache clear keeps favorites only (%s)" % [ids])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sd.path))
	sd.free()


func test_replay_model() -> void:
	var mc := _mc(&"normal", 21)
	var p := Placement.list_from(data.lineup(&"beginner_01").rounds[0])
	var res := mc.play_round(p.filter(func(x: Placement) -> bool: return _deck().has(x.unit_id)))
	var rec := mc.record()
	var inp := MatchController.input_from_record(rec, 1)
	var sim := BattleSimulator.new(data)
	sim.setup(inp)
	var res2 := sim.run()
	t.check(res2.events_hash == res.events_hash, "T-REPLAY-1 recompute from record -> same hash")
	var rm := ReplayModel.new(res.events, data)
	var st := rm.state_at(res.ticks)
	var dead_towers := 0
	for uid in st:
		if String(uid).contains("_T") and not st[uid]["alive"]:
			dead_towers += 1
	t.check(dead_towers == res.destroyed[0] + res.destroyed[1], "T-REPLAY-1 state_at end has destroyed towers (%d)" % dead_towers)
	var st0 := rm.state_at(0)
	t.check(st0.size() > 8, "T-REPLAY-1 state_at 0 has units and towers")
	var hp_ok := true
	for i in 2:
		var tw: String = ["A", "B"][i]
		for k in 4:
			if int(st["%s_T%d" % [tw, k]]["hp"]) != int(res.tower_hp[i][k]):
				hp_ok = false
	t.check(hp_ok, "T-REPLAY-1 tower hp reconstructed from events")


## トレーニング：コスト制限なしで、自分と敵の配置をそのまま戦わせ、何度でも続けられる（終わらない）。
func test_match_training() -> void:
	var enemy := LineupDef.new()
	enemy.id = &"training"
	enemy.leader_id = &"lumia"
	enemy.deck = _deck()
	var mc := MatchController.new(data, &"training", enemy, _deck(), 7)
	mc.round_override = 1
	t.check(mc.budget() >= 999, "T-TRAIN-1 no cost limit (%d)" % mc.budget())
	var mine := [Placement.make(&"guardian", 8, 11)]
	var theirs := [Placement.make(&"archer", 8, 10)]
	mc.set_opponent_round(1, Placement.list_to(theirs))
	var inp := mc.build_input(mine)
	t.check(inp.placements[0].size() == 1 and inp.placements[1].size() == 1 and (inp.placements[1][0] as Placement).unit_id == &"archer",
		"T-TRAIN-1 both placements go into the battle input")
	for _i in 4:
		mc.play_round(mine)
	t.check(not mc.is_over() and mc.current_round() == 1, "T-TRAIN-1 training never ends")


## 「別の敵を探す」は 1 バトルまでに 3 回。VS を抜けて入り直しても相手と回数は変わらず、BATTLE START で戻る。
func test_match_reroll_limit() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var save: Node = root.get_node_or_null("SaveData")
	if save == null:
		t.check(false, "T-MM-1 SaveData autoload is available")
		return
	var keep_path: String = save.path
	var keep_d: Dictionary = save.d.duplicate(true)
	var keep_ms: Dictionary = root.get_node("App").match_state
	save.path = "user://test_reroll_save.json"
	save.d["matchmaking"] = {"opponent": "", "rerollsLeft": -1}
	var f := MatchFlow.start_normal()
	var first := f.controller.lineup.id
	var again := MatchFlow.start_normal()
	t.check(again.controller.lineup.id == first, "T-MM-1 leaving and re-entering VS keeps the same opponent (%s / %s)" % [first, again.controller.lineup.id])
	t.check(MatchFlow.rerolls_left() == 3, "T-MM-1 three rerolls before a battle (%d)" % MatchFlow.rerolls_left())
	for _i in 5:
		again.reroll()
	t.check(MatchFlow.rerolls_left() == 0, "T-MM-1 rerolls stop at zero (%d)" % MatchFlow.rerolls_left())
	var last := again.controller.lineup.id
	again.reroll()
	t.check(again.controller.lineup.id == last, "T-MM-1 no reroll after the limit")
	t.check(MatchFlow.start_normal().controller.lineup.id == last, "T-MM-1 the rerolled opponent is kept on re-entry")
	MatchFlow.battle_started()
	t.check(MatchFlow.rerolls_left() == 3, "T-MM-1 a battle refills the rerolls (%d)" % MatchFlow.rerolls_left())
	if FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	save.path = keep_path
	save.d = keep_d
	root.get_node("App").match_state = keep_ms
