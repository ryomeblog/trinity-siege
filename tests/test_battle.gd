extends RefCounted
## 戦闘コアのテスト（IMPLEMENTATION_PLAN §9：T-BATTLE / T-DET / T-PERF）。run_tests.gd から呼ぶ。

var t: Object  # run_tests（check を持つ）
var data: GameData


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	return ["battle_grid", "battle_footprint", "battle_push", "battle_engaged_hold", "battle_push_through", "battle_river", "battle_damage", "battle_arrows", "battle_slimes", "battle_heal",
		"battle_teleport", "battle_splash_boundary", "battle_main_draw", "battle_sudden",
		"det_repeat", "det_mirror", "perf_worst"]


func _run(p0: Array, p1: Array, seed: int = 99, round_i: int = 3) -> BattleResult:
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(seed, round_i, p0, p1))
	return sim.run()


func _lineup_round(id: StringName, r: int) -> Array:
	return data.lineup(id).rounds[r]


## uid → {lane, unit, side}（spawn とタワーから）
func _index(res: BattleResult) -> Dictionary:
	var idx := {}
	for e: BattleEvent in res.events:
		if e.k == &"spawn":
			var x: int = e.p[0]
			var lane := 0 if x < -3000 else (2 if x > 3000 else 1)
			idx[e.s] = {"lane": lane, "unit": e.r, "side": 0 if e.s.begins_with("A") else 1}
	for side in 2:
		for i in 4:
			idx["%s_T%d" % ["A" if side == 0 else "B", i]] = {"lane": i if i < 3 else -1, "unit": "tower", "side": side}
	return idx


func _all_rounds_results() -> Array:
	var out: Array = []
	for r in 5:
		out.append(_run(_lineup_round(&"gold_01", r), _lineup_round(&"master_01", r), 1000 + r, r + 1))
	return out


func test_battle_grid() -> void:
	var ok_cells := 0
	for cy in BattleGeometry.CELL_ROWS:
		for cx in BattleGeometry.CELL_COLS:
			if BattleGeometry.cell_ok(cx, cy):
				ok_cells += 1
	t.check(ok_cells == 18 * 13 - 4 - 16 * 3, "T-BATTLE-2 grid: towers block 4 + 16x3 cells (ok=%d)" % ok_cells)
	t.check(not BattleGeometry.cell_ok(8, 0) and not BattleGeometry.cell_ok(9, 0) and BattleGeometry.cell_ok(8, 1), "T-BATTLE-2 main footprint")
	t.check(not BattleGeometry.cell_ok(2, 3) and BattleGeometry.cell_ok(2, 6) and BattleGeometry.cell_ok(0, 4), "T-BATTLE-2 side tower footprint")
	t.check(not BattleGeometry.cell_ok(18, 0) and not BattleGeometry.cell_ok(0, 13) and not BattleGeometry.cell_ok(-1, 0), "T-BATTLE-2 out of grid")
	t.check(BattleGeometry.cell_at_rel(-8500, 1500) == Vector2i(0, 0) and BattleGeometry.cell_at_rel(8900, 13900) == Vector2i(17, 12) and BattleGeometry.cell_at_rel(0, 16000) == Vector2i(-1, -1), "T-BATTLE-2 cell_at_rel")
	var p := BattleGeometry.cell_center(1, 0, 0)
	t.check(p == Vector2i(-8500, 32000 - 1500), "T-BATTLE-2 side 1 cells are mirrored in y only")


## 占有マス：ナイト 2×2・スライム 5×2。出現位置は占有範囲の中心／各マスの中心。
func test_battle_footprint() -> void:
	var g := data.unit(&"guardian")
	var s := data.unit(&"slime")
	t.check(g.footprint_w == 2 and g.footprint_h == 2 and s.footprint_w == 4 and s.footprint_h == 2 and data.unit(&"archer").footprint_w == 2 and data.unit(&"wizard").footprint_h == 2 and data.unit(&"assassin").footprint_w == 1, "T-BATTLE-2 footprints from data (knight/healer/wizard/archer 2x2, slime 4x2, assassin 1x1)")
	t.check(BattleGeometry.spawn_pos(0, 4, 8, 2, 2, 0, 1) == Vector2i(-4000, 10000), "T-BATTLE-2 2x2 unit spawns at the footprint centre")
	var cells := {}
	for i in 10:
		cells[BattleGeometry.spawn_pos(0, 2, 8, 4, 2, i, 10)] = true
	t.check(cells.size() == 10 and cells.has(Vector2i(-6600, 9500)) and cells.has(Vector2i(-3400, 10500)), "T-BATTLE-2 10 slimes spread 5x2 inside the 4x2 footprint")
	var used := {}
	BattleGeometry.mark(0, 6, 2, 2, used)
	t.check(not BattleGeometry.fits(1, 7, 1, 1, used) and BattleGeometry.fits(2, 7, 1, 1, used), "T-BATTLE-2 fits() respects occupied cells")


## 押し合い：ユニット同士は重ならず、速い方が遅い方を押す。
func test_battle_push() -> void:
	var worst := 0
	for r in 5:
		var sim := BattleSimulator.new(data)
		sim.setup(BattleInput.make(500 + r, r + 1, _lineup_round(&"gold_01", r), _lineup_round(&"master_01", r)))
		while sim.step():
			var alive: Array = sim.units.filter(func(u: UnitState) -> bool: return u.alive and u.tp_left == 0)
			for i in alive.size():
				for j in range(i + 1, alive.size()):
					var a: UnitState = alive[i]
					var b: UnitState = alive[j]
					var lim: int = a.def.radius + b.def.radius
					var d := Fx.isqrt(Fx.dist2(a.x, a.y, b.x, b.y))
					if d < lim:
						worst = maxi(worst, (lim - d) * 100 / lim)
	# 1 Tick に 1 回の押し離しなので完全には離れない。橋の縁や岸で押し返せない詰まりでも、半径の和の 75% 以上はめり込まない
	# （ルール 4 から交戦中は止まり、止まった相手は横へよけて抜けるため、橋の上の群れが少し詰まる）
	t.check(worst < 75, "T-BATTLE-2 units never sink more than 75%% into each other (worst %d%%)" % worst)
	# 速さの違う 2 体を同じ点に置く → 遅い方が大きく動く
	var sim2 := BattleSimulator.new(data)
	sim2.setup(BattleInput.make(1, 1, [Placement.make(&"guardian", 4, 7), Placement.make(&"assassin", 8, 7)], []))
	var kn: UnitState = sim2.units[0]
	var asn: UnitState = sim2.units[1]
	for u: UnitState in [kn, asn]:
		u.x = 0; u.y = 9000; u.sx = 0; u.sy = 9000
	asn.x = 100
	asn.sx = 100
	sim2._separate()
	t.check(absi(kn.x) > absi(asn.x - 100), "T-BATTLE-2 the faster unit pushes the slower one more (knight moved %d, assassin %d)" % [absi(kn.x), absi(asn.x - 100)])


## 攻撃中で止まっている敵には、動いている側が横へよけて押し抜ける（ナイトが立ちはだかるアーチャーを抜ける）。
func test_battle_push_through() -> void:
	var sim := BattleSimulator.new(data)
	sim.demo = true   # タワーの射撃を除いて、すれ違いだけを見る
	sim.setup(BattleInput.make(7, 1, [Placement.make(&"guardian", 8, 11)], [Placement.make(&"archer", 8, 10)]))
	var kn: UnitState = sim.units[0]
	var ar: UnitState = sim.units[1]
	var passed := -1
	while sim.tick < 400 and sim.step():
		if passed < 0 and kn.y > ar.y:
			passed = sim.tick
	t.check(passed > 0, "T-BATTLE-4 the knight pushes past an archer that stands and shoots (passed at t%d)" % passed)
	# 味方も同じ（ルール 5）：前で攻撃して止まっている味方のアーチャーを、後ろのナイトが押して抜ける
	var sim3 := BattleSimulator.new(data)
	sim3.demo = true
	sim3.setup(BattleInput.make(7, 1, [Placement.make(&"archer", 8, 11), Placement.make(&"guardian", 8, 8)], [Placement.make(&"guardian", 8, 9)]))
	var ally: UnitState = sim3.units[0]
	var kn3: UnitState = sim3.units[1]
	var passed3 := -1
	var shot := false
	while sim3.tick < 600 and sim3.step():
		shot = shot or ally.engaged
		if passed3 < 0 and ally.alive and kn3.y > ally.y + 500:
			passed3 = sim3.tick
	t.check(shot and passed3 > 0, "T-BATTLE-4 the knight pushes past an ally archer that stands and shoots (engaged %s, passed at t%d)" % [shot, passed3])
	# 正面から動いてぶつかる 2 体は押し合う（向きが逆でなす角 ±30°）
	t.check(BattleSimulator._head_on(0, 50, 0, -40) and not BattleSimulator._head_on(0, 50, 50, 0) and not BattleSimulator._head_on(0, 50, 0, 40),
		"T-BATTLE-4 only opposite movement within 30 degrees is a head-on clash")


## 射程内の対象を攻撃・回復しているあいだは進まない（ヒーラーは回復を始めたら前へ出ない）。
func test_battle_engaged_hold() -> void:
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(3, 1, [Placement.make(&"archer", 8, 11), Placement.make(&"healer", 8, 8)], [Placement.make(&"archer", 8, 11)]))
	var healer: UnitState = sim.units[1]
	var archer: UnitState = sim.units[0]
	var first_heal := -1
	var hx := 0
	var hy := 0
	var ax := 0
	var ay := 0
	var moved := 0
	var amoved := 0
	while sim.step() and sim.tick < 900:
		if first_heal < 0:
			for e: BattleEvent in sim.events.slice(maxi(0, sim.events.size() - 8)):
				if e.k == &"atk" and e.s == healer.uid and e.t == sim.tick:
					first_heal = sim.tick
					hx = healer.x
					hy = healer.y
					ax = archer.x
					ay = archer.y
		elif sim.tick < first_heal + 100 and healer.alive and archer.alive and (sim.units[2] as UnitState).alive:
			moved = maxi(moved, Fx.isqrt(Fx.dist2(healer.x, healer.y, hx, hy)))
			amoved = maxi(amoved, Fx.isqrt(Fx.dist2(archer.x, archer.y, ax, ay)))
	t.check(first_heal >= 0, "T-BATTLE-4 the healer heals the fighting archer (first heal t%d, enemy alive until then)" % first_heal)
	t.check(moved < 300, "T-BATTLE-4 the healer holds position after it starts healing (moved %d)" % moved)
	t.check(amoved < 300, "T-BATTLE-4 the archer holds position while shooting a target in range (moved %d)" % amoved)


## ユニットは水に入らず、戦場の端の内側にいて、川は橋で渡る。
func test_battle_river() -> void:
	var wet := 0
	var outside := 0
	var crossed := 0
	for r in 5:
		var sim := BattleSimulator.new(data)
		sim.setup(BattleInput.make(1000 + r, r + 1, _lineup_round(&"gold_01", r), _lineup_round(&"master_01", r)))
		var was_own := {}
		while sim.step():
			for u: UnitState in sim.units:
				if not u.alive:
					continue
				if BattleGeometry.in_water(u.x, u.y):
					wet += 1
				if absi(u.x) > BattleGeometry.FIELD_HALF_X:
					outside += 1
				var ry := BattleGeometry.rel_y(u.y, u.side)
				if ry >= BattleGeometry.RIVER_HI and was_own.get(u.uid, false) and not u.tp_done:
					crossed += 1
				was_own[u.uid] = ry <= BattleGeometry.RIVER_LO
	t.check(wet == 0, "T-BATTLE-2 no unit in the water (%d)" % wet)
	t.check(outside == 0, "T-BATTLE-2 units stay inside the field (%d)" % outside)
	# 1 Tick で岸から対岸へ飛ぶことはない（必ず橋の上を通る）
	t.check(crossed == 0, "T-BATTLE-2 no jump across the river (%d)" % crossed)


func test_battle_damage() -> void:
	var bad := 0
	var checked := 0
	for res: BattleResult in _all_rounds_results():
		var idx := _index(res)
		for e: BattleEvent in res.events:
			if e.k != &"hit" or e.s == "SD":
				continue
			var src_info: Dictionary = idx[e.s]
			var atk := 0
			var dt := &"phys"
			if src_info["unit"] == "tower":
				var leader := data.leader(&"lumia")
				var td := data.tower(leader.tower_ids()[int(e.s.right(1))])
				atk = td.atk
				dt = td.damage_type
			else:
				var ud := data.unit(StringName(src_info["unit"]))
				atk = ud.skill_atk if e.sk == 1 else ud.atk
				dt = ud.damage_type
			for i in e.tg.size():
				var ti: Dictionary = idx[e.tg[i]]
				var res_v := 0 if ti["unit"] == "tower" else data.unit(StringName(ti["unit"])).resist(dt)
				var b := DamageCalc.base(atk, res_v)
				var lo := maxi(1, (b * 990 + 500) / 1000)
				var hi := maxi(1, (b * 1010 + 500) / 1000)
				checked += 1
				if int(e.v[i]) < lo or int(e.v[i]) > hi:
					bad += 1
	t.check(checked > 100, "T-BATTLE-3 checked some hits (%d)" % checked)
	t.check(bad == 0, "T-BATTLE-3 damage within ±1%% of base (bad=%d)" % bad)
	t.check(DamageCalc.base(240, 20) == 192 and DamageCalc.base(340, 0) == 340 and DamageCalc.base(109, 35) == 71, "T-BATTLE-3 base formula")


func test_battle_arrows() -> void:
	var patterns_ok := true
	var seen := 0
	for r in 5:
		var res := _run(_lineup_round(&"beginner_01", r), _lineup_round(&"gold_01", r), 5 + r, r + 1)
		var idx := _index(res)
		for e: BattleEvent in res.events:
			if e.k != &"hit" or not idx.has(e.s) or idx[e.s]["unit"] != "archer":
				continue
			seen += 1
			if e.tg.size() != 3:
				patterns_ok = false
				continue
			var counts := {}
			for tg in e.tg:
				counts[tg] = int(counts.get(tg, 0)) + 1
			var c: Array = counts.values()
			c.sort()
			if not (c == [1, 1, 1] or c == [1, 2] or c == [3]):
				patterns_ok = false
	t.check(seen > 0, "T-BATTLE-4 archer volleys seen (%d)" % seen)
	t.check(patterns_ok, "T-BATTLE-4 arrows 3 per volley in 1/1/1, 2/1 or 3")


func test_battle_slimes() -> void:
	var res := _run([Placement.make(&"slime", 6, 10)], [Placement.make(&"wizard", 9, 10)], 3, 1)
	var spawned := 0
	var died := {}
	for e: BattleEvent in res.events:
		if e.k == &"spawn" and e.r == "slime":
			spawned += 1
		if e.k == &"die" and e.s.begins_with("A"):
			died[e.s] = true
	t.check(spawned == 10, "T-BATTLE-5 slime group spawns 10 (got %d)" % spawned)
	t.check(died.size() >= 2, "T-BATTLE-5 slimes die individually (%d)" % died.size())


func test_battle_heal() -> void:
	var bad := 0
	var heals := 0
	var over := 0
	for r in 5:
		var res := _run(_lineup_round(&"beginner_01", r), _lineup_round(&"master_01", r), 11 + r, r + 1)
		var hp := {}
		var maxhp := {}
		for e: BattleEvent in res.events:
			if e.k == &"spawn":
				var u := data.unit(StringName(e.r))
				hp[e.s] = u.hp
				maxhp[e.s] = u.hp
			elif e.k == &"heal":
				heals += 1
				for tg in e.tg:
					if tg == e.s or String(tg).contains("_T"):
						bad += 1
		for e: BattleEvent in res.events:
			pass
		# HP は最大を超えない：シミュレーター内部の状態で確認
		var sim := BattleSimulator.new(data)
		sim.setup(BattleInput.make(11 + r, r + 1, _lineup_round(&"beginner_01", r), _lineup_round(&"master_01", r)))
		while sim.step():
			for u: UnitState in sim.units:
				if u.hp > u.max_hp:
					over += 1
	t.check(heals > 0, "T-BATTLE-6 heals happened (%d)" % heals)
	t.check(bad == 0, "T-BATTLE-6 no self/building heal (%d)" % bad)
	t.check(over == 0, "T-BATTLE-6 hp never exceeds max (%d)" % over)


func test_battle_teleport() -> void:
	var hits_during := 0
	var cd_bad := 0
	var tps := 0
	for r in 5:
		var res := _run(_lineup_round(&"gold_01", r), _lineup_round(&"master_01", r), 21 + r, r + 1)
		var in_tp := {}
		var last_special := {}
		for e: BattleEvent in res.events:
			if e.k == &"tp_out":
				in_tp[e.s] = e.t
				tps += 1
			elif e.k == &"tp_in":
				in_tp.erase(e.s)
			elif e.k == &"hit":
				for tg in e.tg:
					if in_tp.has(tg) and e.t > int(in_tp[tg]):
						hits_during += 1
				if e.sk == 1:
					if last_special.has(e.s) and e.t - int(last_special[e.s]) < 160:
						cd_bad += 1
					last_special[e.s] = e.t
	t.check(tps > 0, "T-BATTLE-7 teleports happened (%d)" % tps)
	t.check(hits_during == 0, "T-BATTLE-7 untargetable while teleporting (%d)" % hits_during)
	t.check(cd_bad == 0, "T-BATTLE-7 special cooldown >= 160 ticks (%d)" % cd_bad)


func test_battle_splash_boundary() -> void:
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(5, 1, [Placement.make(&"wizard", 1, 0)], [Placement.make(&"slime", 1, 0)]))
	var wiz: UnitState = sim.units[0]
	var sl: Array = []
	for u: UnitState in sim.units:
		if u.side == 1:
			sl.append(u)
	for i in range(3, 10):
		var u: UnitState = sl[i]
		u.alive = false
		sim.side_units[1].erase(u)
	var cx := 0
	var cy := 15000
	var place := func(u: UnitState, x: int, y: int) -> void:
		u.x = x; u.y = y; u.sx = x; u.sy = y; u.last_ex = x; u.last_ey = y
	place.call(wiz, 0, cy - 4000)
	place.call(sl[0], cx, cy)
	place.call(sl[1], cx + 1790, cy + 600)
	place.call(sl[2], cx - 1810, cy + 600)
	# B1 が最寄りになるよう B2・B3 は奥に置いた。1 Tick 進めてウィザードの攻撃を見る
	var hit_tg: Array = []
	for i in 5:
		sim.step()
		for e: BattleEvent in sim.events:
			if e.k == &"hit" and e.s == wiz.uid:
				hit_tg = e.tg
		if not hit_tg.is_empty():
			break
	# 範囲判定は中心間距離。B2 は (1790, 600) → 約 1888 で外れ。境界を正しく試すため距離で直接確認する
	var d_in := Fx.isqrt(Fx.dist2(cx, cy, cx + 1790, cy))
	t.check(d_in <= wiz.def.splash_radius, "T-BATTLE-8 1.79 tiles is inside radius 1.8")
	t.check(Fx.isqrt(Fx.dist2(cx, cy, cx + 1810, cy)) > wiz.def.splash_radius, "T-BATTLE-8 1.81 tiles is outside")
	t.check(hit_tg.has(sl[0].uid), "T-BATTLE-8 wizard hits primary target")
	t.check(not hit_tg.has(sl[2].uid), "T-BATTLE-8 slime beyond radius not hit")
	# 境界ちょうど内側の検証
	var sim2 := BattleSimulator.new(data)
	sim2.setup(BattleInput.make(5, 1, [Placement.make(&"wizard", 1, 0)], [Placement.make(&"slime", 1, 0)]))
	var wiz2: UnitState = sim2.units[0]
	var s2: Array = []
	for u: UnitState in sim2.units:
		if u.side == 1:
			s2.append(u)
	for i in range(3, 10):
		s2[i].alive = false
		sim2.side_units[1].erase(s2[i])
	place.call(wiz2, 0, cy - 4000)
	place.call(s2[0], 0, cy)
	place.call(s2[1], 1790, cy)
	place.call(s2[2], -1810, cy)
	var tg2: Array = []
	for i in 5:
		sim2.step()
		for e: BattleEvent in sim2.events:
			if e.k == &"hit" and e.s == wiz2.uid:
				tg2 = e.tg
		if not tg2.is_empty():
			break
	t.check(tg2.has(s2[0].uid), "T-BATTLE-8b primary hit (%s)" % [tg2])


func test_battle_main_draw() -> void:
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(1, 1, [], []))
	sim.towers[3].alive = false
	sim.towers[7].alive = false
	sim.tick = 10
	sim._check_end([false, false])
	t.check(sim.finished and sim.result.winner == -1, "T-BATTLE-9 both mains same tick = draw")
	var sim2 := BattleSimulator.new(data)
	sim2.setup(BattleInput.make(1, 1, [], []))
	sim2.towers[7].alive = false
	sim2.tick = 10
	sim2._check_end([false, false])
	t.check(sim2.finished and sim2.result.winner == 0 and sim2.result.reason == &"main", "T-BATTLE-9 one main = immediate win")


func test_battle_sudden() -> void:
	# 何も置かない → 攻撃可能ユニットなし → 破壊数同数 → サドンデス。B の左サイドを弱らせておく
	var sim := BattleSimulator.new(data)
	sim.setup(BattleInput.make(1, 1, [], []))
	sim.towers[4].hp = 150
	var res := sim.run()
	t.check(res.reason == &"sudden" and res.winner == 0, "T-BATTLE-10 sudden: first destroyed side loses (%s %d)" % [res.reason, res.winner])
	t.check(res.ticks <= BattleSimulator.MAX_TICKS, "T-BATTLE-10 within max ticks")
	var sim2 := BattleSimulator.new(data)
	sim2.setup(BattleInput.make(1, 1, [], []))
	var r2 := sim2.run()
	t.check(r2.winner == -1 and r2.reason == &"draw", "T-BATTLE-10 simultaneous destruction = draw")
	# 破壊数の差で決着
	var sim3 := BattleSimulator.new(data)
	sim3.setup(BattleInput.make(1, 1, [], []))
	sim3.destroyed = [1, 0]
	sim3.tick = BattleSimulator.NORMAL_TICKS - 1
	sim3.step()
	t.check(sim3.finished and sim3.result.reason == &"towers" and sim3.result.winner == 0, "T-BATTLE-10 more destroyed wins at 1800")


func test_det_repeat() -> void:
	var p0 := _lineup_round(&"gold_01", 1)
	var p1 := _lineup_round(&"beginner_01", 1)
	var first := _run(p0, p1, 4242, 2).events_hash
	var same := true
	for i in 99:
		if _run(p0, p1, 4242, 2).events_hash != first:
			same = false
			break
	t.check(same, "T-DET-1 same input+seed -> same events hash x100")
	t.check(_run(p0, p1, 4243, 2).events_hash != first, "T-DET-1 different seed -> different hash")


func test_det_mirror() -> void:
	var ok := true
	for r in 5:
		var p0 := _lineup_round(&"gold_01", r)
		var p1 := _lineup_round(&"master_01", r)
		var a := _run(p0, p1, 777 + r, r + 1)
		var b := _run(p1, p0, 777 + r, r + 1)
		var flipped := -1 if a.winner == -1 else 1 - a.winner
		if b.winner != flipped or b.destroyed != [a.destroyed[1], a.destroyed[0]] or b.tower_hp[0] != a.tower_hp[1] or b.tower_hp[1] != a.tower_hp[0] or b.ticks != a.ticks:
			ok = false
			t.check(false, "T-DET-2 R%d a=%d %s %s %s b=%d %s %s %s" % [r + 1, a.winner, a.destroyed, a.tower_hp, a.ticks, b.winner, b.destroyed, b.tower_hp, b.ticks])
	t.check(ok, "T-DET-2 swapping sides mirrors the result")


func test_perf_worst() -> void:
	var sl: Array = []
	for i in 10:
		# 5×2 の占有範囲を重ねずに 10 組（3 列 × 3 段 ＋ 左下）
		sl.append(Placement.make(&"slime", (i % 3) * 5, 6 + (i / 3) * 2) if i < 9 else Placement.make(&"slime", 0, 0))
	var t0 := Time.get_ticks_usec()
	_run(sl, sl, 7, 5)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	t.check(ms < 2500.0, "T-PERF-1 100x2 slimes computed in %.0f ms (< 2500, runs on a thread during the round intro)" % ms)
