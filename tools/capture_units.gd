extends SceneTree
## 3D ユニットの確認用：指定したユニットだけを両陣営に置いた通常対戦の S07 を開き、スクリーンショット（連番も可）を撮る。
##   powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 150 -Script res://tools/capture_units.gd -UserArgs "--units guardian,wizard --out .cache/shots/units.png --wait 300"
## 連番：--frames N --every K（out の .png を _000.png … に置き換える）。--size 960x540 で縮小表示の確認。--speed 1/2/4 で再生速度。

var _frames: int = 0
var _wait: int = 300
var _out: String = "res://.cache/shots/units.png"
var _frames_n: int = 1
var _every: int = 1
var _saved: int = 0
var _speed: int = 0      # --speed 1/2/4（S07 の速度を開戦後に切り替える。設定ファイルは変えない）


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var units: PackedStringArray = ["guardian", "wizard"]
	var size := Vector2i.ZERO
	for i in args.size():
		match args[i]:
			"--units": units = args[i + 1].split(",")
			"--out": _out = "res://" + args[i + 1].trim_prefix("res://")
			"--wait": _wait = int(args[i + 1])
			"--frames": _frames_n = int(args[i + 1])
			"--every": _every = maxi(1, int(args[i + 1]))
			"--size":
				var d: PackedStringArray = args[i + 1].split("x")
				size = Vector2i(int(d[0]), int(d[1]))
			"--speed": _speed = int(args[i + 1])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out.get_base_dir()))
	await process_frame
	if size != Vector2i.ZERO:
		root.mode = Window.MODE_WINDOWED
		root.size = size
	var save: Node = root.get_node("SaveData")
	save.path = "user://capture_screen.json"
	var app: Node = root.get_node("App")
	var flow: MatchFlow = MatchFlow.start_normal()
	# 3 レーン × 前・後列にユニットを並べる（両陣営同じ）
	var p: Array = []
	var cols := [3, 9, 14]
	for li in cols.size():
		for k in units.size():
			p.append(Placement.make(StringName(units[(k + li) % units.size()]), cols[li], 11 - 3 * k))
	flow.controller.lineup.rounds[0] = p.duplicate()
	var res: BattleResult = flow.compute_round(p)
	app.match_state["pending_placements"] = p
	app.params = {}
	app.current = &"s07"
	change_scene_to_file(app.SCREENS[&"s07"])
	process_frame.connect(_tick)


func _tick() -> void:
	_frames += 1
	if _speed > 0 and current_scene != null and current_scene.has_method("_set_speed"):
		current_scene.call("_set_speed", _speed)
		_speed = 0
	if _frames_n > 1:
		if _frames >= _wait and (_frames - _wait) % _every == 0:
			var img2: Image = root.get_texture().get_image()
			img2.save_png(_out.get_basename() + "_%03d.png" % _saved)
			_saved += 1
			if _saved >= _frames_n:
				print("saved %d frames %s" % [_saved, ProjectSettings.globalize_path(_out.get_basename())])
				quit(0)
		return
	if _frames == _wait:
		var img: Image = root.get_texture().get_image()
		var err: Error = img.save_png(_out)
		print("saved ", ProjectSettings.globalize_path(_out), " ", img.get_size())
		quit(0 if err == OK else 1)
