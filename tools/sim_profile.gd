extends SceneTree
## 開発用：シミュレーターの区間ごとの時間を測る。


func _initialize() -> void:
	var data := GameData.load_default()
	var a := data.lineup(&"gold_01")
	var b := data.lineup(&"master_01")
	for rep in 2:
		var inp := BattleInput.make(Fx.hash_seed(12345, 1), 1, a.rounds[0], b.rounds[0])
		var sim := BattleSimulator.new(data)
		var t0 := Time.get_ticks_usec()
		sim.setup(inp)
		var t1 := Time.get_ticks_usec()
		var n := 0
		while not sim.finished and n < 100000:
			sim.step()
			n += 1
		var t2 := Time.get_ticks_usec()
		var h := EventLog.hash(sim.events)
		var t3 := Time.get_ticks_usec()
		print("rep%d setup=%.1fms steps(%d)=%.1fms hash=%.1fms" % [rep, (t1 - t0) / 1000.0, n, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
	# worst case: 10 slime groups per side
	var sl: Array = []
	for i in 10:
		sl.append(Placement.make(&"slime", i % 3, (i / 3) % 3))
	var w := BattleSimulator.new(data)
	w.setup(BattleInput.make(7, 5, sl, sl))
	var tw := Time.get_ticks_usec()
	var res := w.run()
	print("slime100x2 ticks=%d winner=%d reason=%s %.1fms events=%d" % [res.ticks, res.winner, res.reason, (Time.get_ticks_usec() - tw) / 1000.0, res.events.size()])
	print("cores=", OS.get_processor_count())
	# empty battle
	var e := BattleSimulator.new(data)
	e.setup(BattleInput.make(1, 1, [], []))
	var t4 := Time.get_ticks_usec()
	for i in 500:
		e.step()
	print("empty 500 steps=%.1fms" % ((Time.get_ticks_usec() - t4) / 1000.0))
	quit(0)
