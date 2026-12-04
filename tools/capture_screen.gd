extends SceneTree
## 画面のスクリーンショットを撮る（ウィンドウ表示が必要。headless では動かない）。
##   godot --path . --resolution 1920x1080 -s res://tools/capture_screen.gd -- --screen s01 --out .cache/shots/s01.png [--wait 90] [--params '{"k":1}']
## 連番：--frames N [--every K]（godot_run.ps1 -EngineArgs "--fixed-fps 30" と併用すると実時間に依らず 1 コマ = 1/30 秒）。
## --screen は App.SCREENS のキー。--setup normal_match を付けると通常対戦の MatchFlow を用意してから開く（S05〜S09 用）。
## --setup showcase：同梱編成どうしの 5 ラウンド目を S07 で見せる（README の動画用。--seed で試合シード）。

var _frames: int = 0
var _wait: int = 90
var _out: String = "res://.cache/shots/shot.png"
var _frames_n: int = 1
var _every: int = 1
var _saved: int = 0
var _seed: int = 7          # --seed：showcase の試合シード
var _name: String = ""      # --name：表示名を差し替えて撮る（README など人に見せる画像用。本番のセーブ（save.json）には書かない）


var _modal: String = ""   # --modal rank / tower:<side|center|main> / unit:<id>：途中でモーダルを開いてから撮る

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var screen: String = "s01"
	var params: Dictionary = {}
	var setup: String = ""
	var requested_size: Vector2i = Vector2i.ZERO
	for i in args.size():
		match args[i]:
			"--screen": screen = args[i + 1]
			"--out": _out = "res://" + args[i + 1].trim_prefix("res://")
			"--wait": _wait = int(args[i + 1])
			"--params": params = JSON.parse_string(args[i + 1])
			"--setup": setup = args[i + 1]
			"--modal": _modal = args[i + 1]
			"--frames": _frames_n = int(args[i + 1])
			"--every": _every = maxi(1, int(args[i + 1]))
			"--seed": _seed = int(args[i + 1])
			"--name": _name = args[i + 1]
			"--size":
				var dimensions: PackedStringArray = args[i + 1].split("x")
				if dimensions.size() != 2 or int(dimensions[0]) <= 0 or int(dimensions[1]) <= 0:
					push_error("--size expects WIDTHxHEIGHT")
					quit(1)
					return
				requested_size = Vector2i(int(dimensions[0]), int(dimensions[1]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out.get_base_dir()))
	await process_frame
	if requested_size != Vector2i.ZERO:
		root.mode = Window.MODE_WINDOWED
		root.size = requested_size
		root.move_to_center()
	var save: Node = root.get_node("SaveData")
	save.path = "user://capture_screen.json"
	if _name != "":
		save.d["player"]["displayName"] = _name
	var app: Node = root.get_node("App")
	if setup == "normal_round2":
		# 1 ラウンド目を済ませた状態（S06 の LAST ROUND 確認用。相手は全ユニットを並べる）
		var flow2: MatchFlow = MatchFlow.start_normal()
		var opp: Array = []
		var ids := ["guardian", "healer", "wizard", "archer", "assassin", "slime"]
		for k in ids.size():
			opp.append({"unit": ids[k], "x": 1 + (k % 3) * 6, "y": 7 + (k / 3) * 3})
		flow2.controller.set_opponent_round(1, opp)
		var mine: Array = []
		var res2: BattleResult = flow2.compute_round(mine)
		await flow2.commit(mine, res2)
	if setup == "showcase":
		# README 用の見せ場：同梱編成どうしの 5 ラウンド目（自分＝master_01、相手＝gold_01）を通常対戦の画面で
		var gd: GameData = root.get_node("GameDataProvider").get("data")
		var mine_l := LineupDef.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/lineups/master_01.json")))
		var opp_l := LineupDef.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/lineups/gold_01.json")))
		var flow3: MatchFlow = MatchFlow.start_normal()
		flow3.controller = MatchController.new(gd, &"normal", opp_l, mine_l.deck, _seed, mine_l.leader_id)
		flow3.controller.round_override = 5
		app.match_state["pending_placements"] = mine_l.rounds[4]
	if setup == "normal_match":
		var flow: MatchFlow = MatchFlow.start_normal()
		if screen in ["s07", "s08", "s09"]:
			var p: Array = flow.controller.opponent_placements(1).filter(func(x: Placement) -> bool: return flow.controller.deck.has(x.unit_id))
			var res: BattleResult = flow.compute_round(p)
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
	if _modal != "" and _frames == maxi(1, _wait / 4):
		if _modal == "rank":
			load("res://ui/rank_ladder.gd").call("open_modal", current_scene as Control)
		elif _modal.begins_with("tower:"):
			var kind := _modal.substr(6)
			var gd: Object = root.get_node("GameDataProvider").get("data")
			var ld: Object = gd.call("leader", &"lumia")
			var td: Object = gd.call("tower", ld.get("%s_tower_id" % kind))
			load("res://ui/unit_detail.gd").call("open_tower_modal", current_scene as Control, td, kind, "タワー")
		elif _modal.begins_with("unit:"):
			load("res://ui/unit_detail.gd").call("open_modal", current_scene as Control, StringName(_modal.substr(5)), "ユニット", Color.WHITE)
	if _frames_n > 1:
		# 連番：--wait のコマから --every コマごとに --frames 枚（out の .png を _000.png … に置き換える）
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
