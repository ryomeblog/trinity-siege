extends SceneTree
## 自動対戦（IMPLEMENTATION_PLAN §2.9、M1/M1b）。
##   godot --headless --path . -s res://tools/autobattle.gd -- --n 1000 --seed 1 --out .cache/autobattle
## 各試合：両陣営ともデッキ 5 種（6 種からランダム）、各ラウンドでコスト満額までランダム配置、5 ラウンド。
## 加えて同梱編成どうしの総当たり。WorkerThreadPool で並列に計算する。

var data: GameData
var n_matches := 1000
var seed0 := 1
var out_dir := "res://.cache/autobattle"
var _jobs: Array = []      # [match_index] -> {deck_a, deck_b, rounds:[[pa, pb]], seed}
var _results: Array = []   # [match_index] -> Array[Dictionary]（ラウンドごと）
var workers := 10
var shard := -1
var shards := 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		match args[i]:
			"--n": n_matches = int(args[i + 1])
			"--seed": seed0 = int(args[i + 1])
			"--out": out_dir = "res://" + args[i + 1].trim_prefix("res://")
			"--workers": workers = int(args[i + 1])
			"--shard": shard = int(args[i + 1])
			"--shards": shards = int(args[i + 1])
	data = GameData.load_default()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed0
	var ids: Array[StringName] = data.unit_order.duplicate()
	for m in n_matches:
		var da := _random_deck(rng, ids)
		var db := _random_deck(rng, ids)
		var rounds: Array = []
		for r in 5:
			rounds.append([_random_place(rng, da, data.round_cost(r + 1)), _random_place(rng, db, data.round_cost(r + 1))])
		_jobs.append({"deck_a": da, "deck_b": db, "rounds": rounds, "seed": rng.randi(), "kind": "random"})
	# 同梱編成の総当たり
	var lids: Array = data.lineups.keys()
	lids.sort()
	for a in lids:
		for b in lids:
			if a == b:
				continue
			var la: LineupDef = data.lineups[a]
			var lb: LineupDef = data.lineups[b]
			var rounds2: Array = []
			for r in 5:
				rounds2.append([la.rounds[r], lb.rounds[r]])
			_jobs.append({"deck_a": la.deck, "deck_b": lb.deck, "rounds": rounds2, "seed": rng.randi(), "kind": "%s_vs_%s" % [a, b]})
	_results.resize(_jobs.size())
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	if shard >= 0:
		# 子プロセス：担当分だけ計算して書き出す
		var part: Array = []
		for i in _jobs.size():
			if i % shards == shard:
				_run_job(i)
				part.append([i, _results[i]])
		var pf := FileAccess.open("%s/shard_%d.json" % [out_dir, shard], FileAccess.WRITE)
		pf.store_string(JSON.stringify(part))
		pf.close()
		quit(0)
		return
	# 親：子プロセスを並列に起動して待ち、結果をまとめる（GDScript のスレッドはロック競合で速くならないため）
	var exe := OS.get_executable_path()
	var pids: Array[int] = []
	for s in workers:
		var a := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/autobattle.gd", "--",
			"--n", str(n_matches), "--seed", str(seed0), "--out", out_dir.trim_prefix("res://"), "--shard", str(s), "--shards", str(workers)])
		pids.append(OS.create_process(exe, a))
	for pid in pids:
		while OS.is_process_running(pid):
			OS.delay_msec(200)
	for s in workers:
		var txt := FileAccess.get_file_as_string("%s/shard_%d.json" % [out_dir, s])
		var arr: Variant = JSON.parse_string(txt)
		if arr is Array:
			for it in arr:
				_results[int(it[0])] = it[1]
	var missing := 0
	for i in _results.size():
		if _results[i] == null:
			missing += 1
			_results[i] = []
	if missing > 0:
		push_error("autobattle: %d matches missing (worker failed)" % missing)
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	_write(secs)
	quit(0)


func _random_deck(rng: RandomNumberGenerator, ids: Array[StringName]) -> Array[StringName]:
	var pool := ids.duplicate()
	pool.remove_at(rng.randi_range(0, pool.size() - 1))
	return pool


func _random_place(rng: RandomNumberGenerator, deck: Array[StringName], budget: int) -> Array:
	var out: Array = []
	var used := {}
	var left := budget
	while true:
		var fits: Array = deck.filter(func(u: StringName) -> bool: return data.unit(u).cost <= left)
		if fits.is_empty():
			break
		var u: StringName = fits[rng.randi_range(0, fits.size() - 1)]
		var def := data.unit(u)
		var c := _random_anchor(rng, def.footprint_w, def.footprint_h, used)
		if c.x < 0:
			break   # 置ける場所がない（空間を使い切った）
		BattleGeometry.mark(c.x, c.y, def.footprint_w, def.footprint_h, used)
		out.append(Placement.make(u, c.x, c.y))
		left -= def.cost
	return out


## 占有範囲が収まる空いた場所。前寄り（川側）をやや多めに選ぶ（実際の配置の傾向に寄せる）。
func _random_anchor(rng: RandomNumberGenerator, w: int, h: int, used: Dictionary) -> Vector2i:
	for attempt in 400:
		var cx := rng.randi_range(0, BattleGeometry.CELL_COLS - w)
		var cy := maxi(rng.randi_range(0, BattleGeometry.CELL_ROWS - h), rng.randi_range(0, BattleGeometry.CELL_ROWS - h))
		if BattleGeometry.fits(cx, cy, w, h, used):
			return Vector2i(cx, cy)
	return Vector2i(-1, -1)


func _run_job(i: int) -> void:
	var job: Dictionary = _jobs[i]
	var rows: Array = []
	for r in 5:
		var pr: Array = job["rounds"][r]
		var sim := BattleSimulator.new(data)
		sim.setup(BattleInput.make(Fx.hash_seed(int(job["seed"]), r + 1), r + 1, pr[0], pr[1]))
		var res := sim.run()
		rows.append({"round": r + 1, "winner": res.winner, "reason": String(res.reason), "ticks": res.ticks,
			"destroyed": res.destroyed, "dmg": [res.totals(0)["dmg"], res.totals(1)["dmg"]]})
	_results[i] = rows


func _units_in(p: Array) -> Dictionary:
	var s := {}
	for pl: Placement in p:
		s[pl.unit_id] = int(s.get(pl.unit_id, 0)) + 1
	return s


func _plist(p: Array) -> String:
	return " ".join(p.map(func(pl: Placement) -> String: return "%s@%d,%d" % [pl.unit_id, pl.cx, pl.cy]))


func _write(secs: float) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir + "/rounds.csv", FileAccess.WRITE)
	f.store_line("id,kind,round,deck_a,deck_b,placements_a,placements_b,winner,reason,ticks")
	# ユニット集計：採用ラウンド・勝ち点（勝 1、引分 0.5）
	var used := {}
	var score := {}
	var solo_used := {}   # [round, unit] -> 単一ユニットのみの配置
	var solo_win := {}
	var rounds_total := 0
	var reasons := {}
	for i in _jobs.size():
		var job: Dictionary = _jobs[i]
		for row: Dictionary in _results[i]:
			var r: int = int(row["round"])
			var pr: Array = job["rounds"][r - 1]
			var w: int = int(row["winner"])
			rounds_total += 1
			reasons[row["reason"]] = int(reasons.get(row["reason"], 0)) + 1
			f.store_line("%d,%s,%d,%s,%s,%s,%s,%d,%s,%d" % [i, job["kind"], r, "/".join(job["deck_a"]), "/".join(job["deck_b"]),
				_plist(pr[0]), _plist(pr[1]), w, row["reason"], row["ticks"]])
			if job["kind"] != "random":
				continue
			for side in 2:
				var pts := 1.0 if w == side else (0.5 if w == -1 else 0.0)
				var us := _units_in(pr[side])
				for u in us:
					used[u] = int(used.get(u, 0)) + 1
					score[u] = float(score.get(u, 0.0)) + pts
				if us.size() == 1:
					var key := "R%d:%s" % [r, us.keys()[0]]
					solo_used[key] = int(solo_used.get(key, 0)) + 1
					solo_win[key] = float(solo_win.get(key, 0.0)) + pts
	f.close()
	var g := FileAccess.open(out_dir + "/units.csv", FileAccess.WRITE)
	g.store_line("unit,rounds_used,win_rate")
	var lines: Array[String] = []
	var outside: Array[String] = []
	for u in data.unit_order:
		var n: int = used.get(u, 0)
		var wr: float = float(score.get(u, 0.0)) / maxf(1.0, float(n))
		g.store_line("%s,%d,%.4f" % [u, n, wr])
		lines.append("  %-10s used=%6d  win=%.1f%%" % [u, n, wr * 100.0])
		if wr < 0.45 or wr > 0.55:
			outside.append(String(u))
	g.close()
	var solo_bad: Array[String] = []
	for k in solo_used:
		if int(solo_used[k]) >= 30 and float(solo_win[k]) / float(solo_used[k]) > 0.70:
			solo_bad.append("%s %.0f%% (%d)" % [k, float(solo_win[k]) / float(solo_used[k]) * 100.0, solo_used[k]])
	var s := FileAccess.open(out_dir + "/summary.txt", FileAccess.WRITE)
	var text := "matches=%d rounds=%d time=%.1fs rulesVersion=%s\nreasons=%s\n%s\noutside 45-55%%: %s\nsolo >70%%: %s\n" % [
		n_matches, rounds_total, secs, data.rules_version(), reasons, "\n".join(lines), outside, solo_bad]
	s.store_string(text)
	s.close()
	print(text)
