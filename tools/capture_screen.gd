extends SceneTree
## 画面のスクリーンショットを撮る（ウィンドウ表示が必要。headless では動かない）。
##   godot --path . --resolution 1920x1080 -s res://tools/capture_screen.gd -- --screen s01 --out .cache/shots/s01.png [--wait 90] [--params '{"k":1}']
## --screen は App.SCREENS のキー。--setup normal_match を付けると通常対戦の MatchFlow を用意してから開く（S05〜S09 用）。

var _frames := 0
var _wait := 90
var _out := "res://.cache/shots/shot.png"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var screen := "s01"
	var params := {}
	var setup := ""
	for i in args.size():
		match args[i]:
			"--screen": screen = args[i + 1]
			"--out": _out = "res://" + args[i + 1].trim_prefix("res://")
			"--wait": _wait = int(args[i + 1])
			"--params": params = JSON.parse_string(args[i + 1])
			"--setup": setup = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out.get_base_dir()))
	await process_frame
	var app: Node = root.get_node("App")
	if setup == "normal_match":
		var flow: MatchFlow = MatchFlow.start_normal()
		if screen in ["s07", "s08", "s09"]:
			var p: Array = flow.controller.opponent_placements(1).filter(func(x: Placement) -> bool: return flow.controller.deck.has(x.unit_id))
			var res := flow.compute_round(p)
			if screen != "s07":
				await flow.commit(p, res)
			app.match_state["pending_placements"] = p
	var path: String = app.SCREENS[StringName(screen)]
	app.params = params
	app.current = StringName(screen)
	change_scene_to_file(path)
	process_frame.connect(_tick)


func _tick() -> void:
	_frames += 1
	if _frames == _wait:
		var img := root.get_texture().get_image()
		img.save_png(_out)
		print("saved ", ProjectSettings.globalize_path(_out), " ", img.get_size())
		quit(0)
