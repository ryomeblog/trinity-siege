extends RefCounted
## 戦闘描画・初回ガイドのテスト（IMPLEMENTATION_PLAN §9：T-VIEW-1、T-GUIDE-1、再生器のスモーク）。run_tests.gd から呼ぶ。

const KINDS: Array[StringName] = [&"spawn", &"move", &"atk", &"hit", &"heal", &"tp_out", &"tp_in", &"die", &"tower_down", &"sudden", &"end"]

var t: Object
var data: GameData


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	return ["view_event_map", "view_smoke", "guide_logic", "view_replay_record", "view_live_stats"]


## T-VIEW-1：全イベント種別に VFX と SE の対応がある（§5.6 の表を定数化して照合）。
func test_view_event_map() -> void:
	for k in KINDS:
		t.check(VfxLibrary.EVENT_MAP.has(k), "T-VIEW-1 event kind mapped: %s" % k)
		if not VfxLibrary.EVENT_MAP.has(k):
			continue
		var m: Dictionary = VfxLibrary.EVENT_MAP[k]
		if m.has("motion"):
			t.check(m["vfx"].is_empty() and m["se"].is_empty(), "T-VIEW-1 %s is motion-only" % k)
		else:
			t.check(not (m["vfx"] as Array).is_empty(), "T-VIEW-1 %s has VFX" % k)
			t.check(not (m["se"] as Array).is_empty(), "T-VIEW-1 %s has SE" % k)
		for v in m["vfx"]:
			t.check(VfxLibrary.has_vfx(v), "T-VIEW-1 vfx exists: %s" % v)
		for s in m["se"]:
			t.check(ResourceLoader.exists("res://assets/audio/se/%s.wav" % s), "T-VIEW-1 se file exists: %s" % s)
	for id in VfxLibrary.VFX_IDS:
		var used := false
		for k in VfxLibrary.EVENT_MAP:
			if (VfxLibrary.EVENT_MAP[k]["vfx"] as Array).has(id):
				used = true
		t.check(used, "T-VIEW-1 vfx %s is used by some event" % id)
	# 実際の戦闘で出る種別がすべて表にある
	var res := _battle(2)
	for e: BattleEvent in res.events:
		if not VfxLibrary.EVENT_MAP.has(e.k):
			t.check(false, "T-VIEW-1 unmapped event kind in battle: %s" % e.k)
			return


func _battle(r: int) -> BattleResult:
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(Fx.hash_seed(77, r + 1), r + 1, data.lineup(&"gold_01").rounds[r], data.lineup(&"master_01").rounds[r]))
	return sim.run()


## BattleView を生成し、短い結果を最後まで再生できる（ヘッドレス）。終了時の状態が ReplayModel と一致し、seek も一致する。
func test_view_smoke() -> void:
	var res := _battle(1)
	var inp := BattleInput.make(1, 2, [], [])
	var view := BattleView.new()
	view.data = data
	view.play_sound = false
	(t as SceneTree).root.add_child(view)
	view._ensure_built()
	t.check(view.camera != null and view.arena != null, "view built")
	var fin := [false]
	view.finished.connect(func() -> void: fin[0] = true)
	view.play(res, inp, 4)
	var guard := 0
	while not fin[0] and guard < 20000:
		view.advance(0.05)
		guard += 1
	t.check(fin[0], "view finished (steps %d, ticks %d)" % [guard, res.ticks])
	var model := ReplayModel.new(res.events, data)
	var st := model.state_at(res.ticks)
	var bad := 0
	for uid in st:
		var alive: bool = st[uid]["alive"]
		if view._units.has(uid):
			if (view._units[uid] as UnitView).alive != alive:
				bad += 1
		elif view._towers.has(uid):
			if (view._towers[uid] as TowerView).alive != alive:
				bad += 1
	t.check(bad == 0, "view end state matches ReplayModel (mismatch %d)" % bad)
	var dd := view.destroyed()
	t.check(dd[0] == res.destroyed[0] and dd[1] == res.destroyed[1], "view destroyed counts %s == %s" % [dd, res.destroyed])
	var half := res.ticks / 2
	view.seek(half)
	var st2 := model.state_at(half)
	var bad2 := 0
	for uid in st2:
		if view._units.has(uid):
			var u: UnitView = view._units[uid]
			if u.hp != int(st2[uid]["hp"]) and bool(st2[uid]["alive"]):
				bad2 += 1
		elif view._towers.has(uid):
			if (view._towers[uid] as TowerView).hp != int(st2[uid]["hp"]):
				bad2 += 1
	t.check(bad2 == 0, "seek(%d) hp matches ReplayModel (mismatch %d)" % [half, bad2])
	t.check(view.current_tick() == half, "seek sets tick")
	# 最後の攻撃役が塔に倒され、サドンデスに切り替わるケース。
	var lone := BattleInput.make(17, 1, [Placement.make(&"archer", 1, 10)], [])
	var sim := BattleSimulator.new(data)
	sim.setup(lone)
	var last := sim.run()
	view.play(last, lone)
	var sudden_tick := sim.sudden_start
	t.check(sudden_tick > 0, "last attacker falls before sudden death")
	if sudden_tick > 0:
		view.seek(sudden_tick - 1)
		var archer: UnitView = view._units["A1"]
		t.check(archer.visible and archer.alive, "last attacker visible before tower hit")
		view.advance(0.051)
		t.check(view.is_sudden() and not archer.visible and not archer.alive, "last attacker gone at sudden death")
		view.seek(sudden_tick + BattleSimulator.SD_INTERVAL)
		t.check(not archer.visible, "last attacker hidden during tower HP drain in replay")
	# 配置マスの当たり判定：マスの中心を投影した点はそのマスを返す（ツリー内のときだけ。カメラの投影が要る）
	if not view.is_inside_tree():
		view.free()
		return
	for c: Vector2i in [Vector2i(0, 0), Vector2i(17, 0), Vector2i(0, 12), Vector2i(17, 12), Vector2i(9, 6), Vector2i(4, 9)]:
		var sp := PlacementGrid.cell_screen(view.camera, c.x, c.y)
		t.check(PlacementGrid.cell_at_screen(view.camera, sp) == c, "PlacementGrid cell_at_screen(%s)" % c)
	view.free()


## T-GUIDE-1：guideDone=false の初回通常対戦（1 ラウンド目）でのみガイドが出て、スキップで true になる。
func test_guide_logic() -> void:
	var save := {"flags": {"guideDone": false}}
	var ms := {}
	t.check(GuideOverlay.should_show(&"s06", &"normal", true, 1, ms), "T-GUIDE-1 first normal match shows S06 guide")
	t.check(not GuideOverlay.should_show(&"s06", &"challenge", true, 1, ms), "T-GUIDE-1 not in challenge")
	t.check(not GuideOverlay.should_show(&"s06", &"normal", false, 1, ms), "T-GUIDE-1 not after guideDone")
	t.check(not GuideOverlay.should_show(&"s06", &"normal", true, 2, ms), "T-GUIDE-1 only round 1")
	GuideOverlay.mark(&"s06", false, save, ms)
	t.check(bool(save["flags"]["guideDone"]), "T-GUIDE-1 completion sets guideDone")
	t.check(not GuideOverlay.should_show(&"s06", &"normal", true, 1, ms), "T-GUIDE-1 S06 guide not repeated")
	t.check(GuideOverlay.should_show(&"s07", &"normal", true, 1, ms), "T-GUIDE-1 S07 guide still shown after S06 completed")
	var save2 := {"flags": {"guideDone": false}}
	var ms2 := {}
	GuideOverlay.mark(&"s06", true, save2, ms2)
	t.check(bool(save2["flags"]["guideDone"]), "T-GUIDE-1 skip sets guideDone")
	t.check(not GuideOverlay.should_show(&"s07", &"normal", true, 1, ms2), "T-GUIDE-1 skip ends all guides")


## S12：記録（history 形式・サーバーの replay 形式）から再計算した入力がハッシュ一致する。
func test_view_replay_record() -> void:
	var mc := MatchController.new(data, &"normal", data.lineup(&"gold_01"), [&"guardian", &"healer", &"wizard", &"assassin", &"archer"], 4242)
	var p: Array = [Placement.make(&"guardian", 0, 0), Placement.make(&"wizard", 1, 1)]
	var res := mc.play_round(p)
	var rec := mc.record()
	var inp := MatchController.input_from_record(rec, 1)
	var sim := BattleSimulator.new(data)
	sim.setup(inp)
	t.check(sim.run().events_hash == res.events_hash, "replay from history record matches hash")
	var rp := {"entryId": "e1", "rulesVersion": data.rules_version(), "matchSeed": 4242, "leaderId": "lumia", "championLeaderId": "lumia",
		"rounds": [{"index": 1, "placementsA": Placement.list_to(p), "placementsB": rec["rounds"][0]["opponentPlacements"],
			"result": res.summary()}]}
	var scr: GDScript = load("res://scenes/s12_history/s12_history.gd")
	var rec2: Dictionary = scr.record_from_replay(rp)
	var inp2 := MatchController.input_from_record(rec2, 1)
	var sim2 := BattleSimulator.new(data)
	sim2.setup(inp2)
	t.check(sim2.run().events_hash == str(rec2["rounds"][0]["eventsHash"]), "replay from server JSON matches hash")


## S07・S12 のライブ集計：イベント列を最後まで読むと BattleResult.stats と一致し、途中へ戻すと 0 から数え直す。
func test_view_live_stats() -> void:
	var deck: Array[StringName] = [&"guardian", &"healer", &"wizard", &"archer", &"slime"]
	for lid: StringName in [&"gold_01", &"master_01"]:
		var mc := MatchController.new(data, &"normal", data.lineup(lid), deck, 777)
		var p: Array = mc.opponent_placements(1).filter(func(x: Placement) -> bool: return deck.has(x.unit_id))
		if p.is_empty():
			p = [Placement.make(&"guardian", 2, 8), Placement.make(&"healer", 5, 6), Placement.make(&"slime", 10, 9)]
		var inp := mc.build_input(p)
		var sim := BattleSimulator.new(data)
		sim.setup(inp)
		var res := sim.run()
		var live := LiveStats.new()
		live.setup(inp, data)
		live.sync(res.events, res.ticks / 2)
		live.sync(res.events, res.ticks)
		var bad: Array[String] = []
		for uid in res.stats:
			var a: Dictionary = res.stats[uid]
			var b: Dictionary = live.stats.get(uid, {})
			for k in ["unit", "side", "group", "dmg", "taken", "heal", "kills", "death"]:
				if str(a.get(k)) != str(b.get(k)):
					bad.append("%s.%s %s!=%s" % [uid, k, a.get(k), b.get(k)])
		t.check(bad.is_empty() and live.stats.size() == res.stats.size(), "live stats at the end == BattleResult.stats (%s) %s" % [lid, ", ".join(bad.slice(0, 6))])
		# 戻して読み直しても同じ
		live.sync(res.events, 10)
		var early := live.rows(0)
		live.sync(res.events, res.ticks)
		var again := true
		for uid in res.stats:
			if int(res.stats[uid]["dmg"]) != int(live.stats[uid]["dmg"]) or int(res.stats[uid]["kills"]) != int(live.stats[uid]["kills"]):
				again = false
		t.check(again and not early.is_empty(), "live stats recompute after seeking back (%s)" % lid)
		# HP：死亡した個体は 0、生存は 1 以上かつ最大以下
		var hp_ok := true
		for uid in live.hp:
			var dead := int(live.stats[uid]["death"]) >= 0
			if dead != (int(live.hp[uid]) == 0) or int(live.hp[uid]) > int(live.max_hp[uid]):
				hp_ok = false
		t.check(hp_ok, "live HP consistent with deaths (%s)" % lid)
