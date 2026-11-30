extends SceneTree
## 3D ユニットの確認用の連番画像を書き出す（戦闘と同じ俯角のカメラ・主光源）。描画が要るので -Window で実行する。
##   powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 300 -Script res://tools/unit_preview.gd -UserArgs "--unit guardian"
## 出力：.cache/rig_preview/<id>/<clip>_<NNN>.png（clip = turntable / <motion>_front / <motion>_back）。
## GIF とコマ並べは python -I tools/art/rig_preview.py <id> で作る。
## 引数：--unit <id>（複数可） --motions a,b（省略で全部） --size 360 --fps 15 --still（静止の 2 方向だけ）

var SIZE := 360
const PITCH := -BattleCamera.PITCH

var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _model: UnitModel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var units: Array[String] = []
	var only: PackedStringArray = []
	var fps := 15.0
	var still := false
	var i := 0
	while i < args.size():
		match args[i]:
			"--unit":
				i += 1
				units.append(args[i])
			"--motions":
				i += 1
				only = args[i].split(",")
			"--fps":
				i += 1
				fps = float(args[i])
			"--still":
				still = true
			"--size":
				i += 1
				SIZE = int(args[i])
		i += 1
	_stage()
	for u in units:
		var rig := UnitRig.of(StringName(u))
		if rig == null:
			push_error("no rig: " + u)
			continue
		var dir := "res://.cache/rig_preview/%s" % u
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		_model.setup(rig)
		_model.set_team(TsColors.ALLY)
		_frame_camera(rig)
		# 静止 2 方向
		for f: Array in [["front", 0.0], ["back", PI]]:
			_model.place(f[1], _cam.global_transform.basis.z, Vector3.ONE)
			_model.pose(&"idle", 0.0)
			await _save("%s/still_%s.png" % [dir, f[0]])
		if still:
			continue
		# ターンテーブル（待機しながら 1 周）
		var n := 48
		for k in n:
			_model.place(TAU * k / n, _cam.global_transform.basis.z, Vector3.ONE)
			_model.pose(&"idle", k / fps)
			await _save("%s/turntable_%03d.png" % [dir, k])
		# モーション：敵（手前向き・画面右へ）と味方（奥向き）
		for mname: String in rig.motions:
			if not only.is_empty() and not only.has(mname):
				continue
			var m: Dictionary = rig.motions[mname]
			var L: float = m["len"]
			var cnt := maxi(2, roundi(L * fps) * (2 if m["loop"] else 1) + (0 if m["loop"] else 4))
			for view: Array in [["front", Vector3(0.5, 0, 1)], ["back", Vector3(-0.5, 0, -1)]]:
				_model.place(_model.yaw_for(view[1]), _cam.global_transform.basis.z, Vector3.ONE)
				for k in cnt:
					_model.pose(StringName(mname), k / fps)
					await _save("%s/%s_%s_%03d.png" % [dir, mname, view[0], k])
		print("preview: ", u)
	quit(0)


func _stage() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#2b3a3a")
	BattleArena.apply_ambient(e)
	env.environment = e
	_vp.add_child(env)
	var light := DirectionalLight3D.new()
	light.light_color = BattleArena.KEY_COLOR
	light.light_energy = BattleArena.KEY_ENERGY
	light.rotation_degrees = Vector3(-58.0, -32.0, 0.0)
	light.shadow_enabled = true
	_vp.add_child(light)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#4f6b4a")
	ground.material_override = gm
	_vp.add_child(ground)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_model = UnitModel.new()
	_pivot.add_child(_model)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_vp.add_child(_cam)


func _frame_camera(rig: UnitRig) -> void:
	var h := rig.height_m * UnitModel.MODEL_SCALE * UnitModel.y_comp(deg_to_rad(-PITCH))
	var target := Vector3(0, h * 0.45, 0)
	var dist := h * 2.9
	var r := deg_to_rad(PITCH)
	_cam.position = target + Vector3(0, -sin(r), cos(r)) * dist
	_cam.look_at(target)


func _save(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.save_png(path)
