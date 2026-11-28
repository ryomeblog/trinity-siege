extends SceneTree
## docs/csv → data/*.json を生成する。
##   godot --headless --path . -s res://tools/build_data.gd


func _initialize() -> void:
	var errors: PackedStringArray = DataBuilder.validate()
	for e in errors:
		printerr("  ✗ " + e)
	if not errors.is_empty():
		printerr("CSV に %d 件の問題があるため生成を中止しました" % errors.size())
		quit(1)
		return
	DataBuilder.write_all()
	print("data/units.json, towers.json, leaders.json を生成しました")
	quit(0)
