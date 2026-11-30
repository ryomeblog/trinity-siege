extends SceneTree
## 同じ編成・シードで戦闘テンポの候補を単独比較する（設定値はこのプロセス内だけ変更）。
## godot --headless --path . -s res://tools/tempo_probe.gd


const SAMPLE_COUNT := 30


func _initialize() -> void:
	for variant in ["baseline", "frontline", "range", "heal"]:
		_run_variant(variant)
	quit(0)


func _run_variant(variant: String) -> void:
	var data := GameData.load_default()
	match variant:
		"frontline":
			for id in [&"guardian", &"slime"]:
				var def := data.unit(id)
				def.speed = roundi(def.speed * 1.15)
		"range":
			for id in [&"wizard", &"archer"]:
				var def := data.unit(id)
				def.range = roundi(def.range * 0.90)
		"heal":
			var def := data.unit(&"healer")
			def.interval_ticks = roundi(def.interval_ticks * 1.15)
	print(variant)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ids: Array[StringName] = [&"guardian", &"healer", &"wizard", &"assassin", &"archer", &"slime"]
	var acc := {"contact": [], "kill": [], "tower_hit": [], "tower_down": []}
	for m in SAMPLE_COUNT:
		var r: int = 1 + m % 5
		var p0 := _place(data, rng, ids, data.round_cost(r))
		var p1 := _place(data, rng, ids, data.round_cost(r))
		var sim := BattleSimulator.new(data)
		sim.setup(BattleInput.make(m, r, p0, p1))
		var res := sim.run()
		var got := {}
		for e: BattleEvent in res.events:
			if e.k == &"hit" and not got.has("contact") and not e.s.contains("_T") and e.s != "SD":
				var unit_tgt := false
				for tg in e.tg:
					if not String(tg).contains("_T"):
						unit_tgt = true
				if unit_tgt:
					got["contact"] = e.t
			if e.k == &"die" and not got.has("kill"):
				got["kill"] = e.t
			if e.k == &"hit" and not got.has("tower_hit") and not e.s.contains("_T") and e.s != "SD":
				for tg in e.tg:
					if String(tg).contains("_T"):
						got["tower_hit"] = e.t
			if e.k == &"tower_down" and not got.has("tower_down"):
				got["tower_down"] = e.t
		for k in acc:
			if got.has(k):
				acc[k].append(int(got[k]))
	for k in acc:
		var a: Array = acc[k]
		a.sort()
		if a.is_empty():
			print(k, ": none")
			continue
		print("%-10s n=%3d  median %.1fs  p25 %.1fs  p75 %.1fs" % [k, a.size(), a[a.size() / 2] / 20.0, a[a.size() / 4] / 20.0, a[a.size() * 3 / 4] / 20.0])


func _place(data: GameData, rng: RandomNumberGenerator, ids: Array[StringName], budget: int) -> Array:
	var deck: Array = ids.duplicate()
	deck.remove_at(rng.randi_range(0, deck.size() - 1))
	var out: Array = []
	var used := {}
	var left := budget
	while true:
		var fits: Array = deck.filter(func(u: StringName) -> bool: return data.unit(u).cost <= left)
		if fits.is_empty():
			break
		var u: StringName = fits[rng.randi_range(0, fits.size() - 1)]
		var def := data.unit(u)
		var c := Vector2i(-1, -1)
		for attempt in 400:
			var cx := rng.randi_range(0, BattleGeometry.CELL_COLS - def.footprint_w)
			var cy := maxi(rng.randi_range(0, BattleGeometry.CELL_ROWS - def.footprint_h), rng.randi_range(0, BattleGeometry.CELL_ROWS - def.footprint_h))
			if BattleGeometry.fits(cx, cy, def.footprint_w, def.footprint_h, used):
				c = Vector2i(cx, cy)
				break
		if c.x < 0:
			break
		BattleGeometry.mark(c.x, c.y, def.footprint_w, def.footprint_h, used)
		out.append(Placement.make(u, c.x, c.y))
		left -= def.cost
	return out
