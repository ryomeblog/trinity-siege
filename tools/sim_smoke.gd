extends SceneTree
## 開発用：同梱編成どうしを 5R 対戦させて結果と時間を表示する。
##   godot --headless --path . -s res://tools/sim_smoke.gd


func _initialize() -> void:
	var data := GameData.load_default()
	print("validate: ", data.validate())
	print("rulesVersion: ", data.rules_version())
	var a := data.lineup(&"gold_01")
	var b := data.lineup(&"master_01")
	for r in 5:
		var inp := BattleInput.make(Fx.hash_seed(12345, r + 1), r + 1, a.rounds[r], b.rounds[r])
		var sim := BattleSimulator.new(data)
		sim.setup(inp)
		var t0 := Time.get_ticks_usec()
		var res := sim.run()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		print("R%d winner=%d reason=%s destroyed=%s ticks=%d events=%d hp=%s %.1fms" % [r + 1, res.winner, res.reason, res.destroyed, res.ticks, res.events.size(), res.tower_hp, ms])
	quit(0)
