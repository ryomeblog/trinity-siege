extends SceneTree
## 資材リスト（docs/csv/resources.csv）の配置パスに実ファイルがあるかを数える。
##   godot --headless --path . -s res://tools/check_resources.gd [-- --missing]
## --missing を付けると、無いファイルを一覧表示する。報告のみで CSV は書き換えない。


func _initialize() -> void:
	var show_missing: bool = OS.get_cmdline_user_args().has("--missing")
	var rows: Array[Dictionary] = DataBuilder.read_csv("res://docs/csv/resources.csv")
	var stats: Dictionary = {}
	var missing: Array[String] = []
	var total_ok: int = 0
	for r in rows:
		var cat: String = r["category"]
		if not stats.has(cat):
			stats[cat] = [0, 0]
		stats[cat][1] += 1
		if FileAccess.file_exists("res://" + str(r["recommended_path"])):
			stats[cat][0] += 1
			total_ok += 1
		else:
			missing.append("%s  %s  %s  [%s]" % [r["priority"], r["resource_id"], r["recommended_path"], r["status"]])
	print("区分          そろった / 必要")
	for cat: String in stats:
		print("  %-12s %4d / %d" % [cat, stats[cat][0], stats[cat][1]])
	print("  %-12s %4d / %d" % ["合計", total_ok, rows.size()])
	if show_missing:
		print("\n未配置：")
		missing.sort()
		for m in missing:
			print("  " + m)
	quit(0)
