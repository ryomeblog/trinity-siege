class_name UnitModel
extends Node3D
## 3D ユニット 1 体の見た目：Skeleton3D ＋ スキンメッシュ 1 枚（パーツをまとめたもの・描画 1 回）。
## 共有データ（メッシュ・スキン・マテリアル・モーション）は UnitRig。陣営色・白飛び・分解はインスタンスごとのシェーダー値。
## 原点は足元。+z が絵の正面（手前）、回すときは yaw()（絵の 3/4 の向きを補正する）。

## 斜投影のずらし：カメラの俯角の tan にこの率を掛けた分だけ、奥行き（カメラへ向かう水平成分）に比例して持ち上げる
const SHEAR_K := 0.75
## 縦の伸ばし：俯角で縦が詰まって見える分（1/cos）をこの指数で補う（1 で完全に打ち消す＝板に近くなる）
const YCOMP_EXP := 0.7
## 読みやすさのための拡大（実寸より少し大きく）
const MODEL_SCALE := 1.35

var rig: UnitRig
var skel: Skeleton3D
var mesh_inst: MeshInstance3D
var _character: Node3D
var _player: AnimationPlayer
var _clips: Dictionary = {}
var _surfaces: Dictionary = {}
static var _materials: Dictionary = {}
static var _scenes: Dictionary = {}
static var _clip_data: Dictionary = {}


func setup(r: UnitRig) -> void:
	if rig == r and skel != null:
		return
	if skel != null:
		skel.queue_free()
	if _character != null:
		_character.queue_free()
		_character = null
	_player = null
	_clips = {}
	_surfaces.clear()
	rig = r
	skel = r.make_skeleton()
	add_child(skel)
	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = r.mesh
	mesh_inst.skin = r.skin
	mesh_inst.material_override = r.material
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skel.add_child(mesh_inst)
	mesh_inst.skeleton = NodePath("..")
	_load_character()
	pose(&"idle", 0.0)


func _load_character() -> void:
	var stem := "res://assets/characters/%s/model3d/%s" % [rig.unit_id, rig.unit_id]
	if not _scenes.has(rig.unit_id):
		if not ResourceLoader.exists(stem + ".glb", "PackedScene"):
			return
		var clips: Variant = JSON.parse_string(FileAccess.get_file_as_string(stem + "_anim.json"))
		if not clips is Dictionary:
			return
		_scenes[rig.unit_id] = load(stem + ".glb") as PackedScene
		_clip_data[rig.unit_id] = clips
	var scene: PackedScene = _scenes[rig.unit_id]
	if scene == null:
		return
	var character := scene.instantiate() as Node3D
	var player := character.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(&"idle"):
		character.free()
		return
	_character = character
	_player = player
	_clips = _clip_data[rig.unit_id]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# スライムは 1 マスに 1 体なので、幅が約 1.2 m（表示倍率込み）に収まる固定倍率にする（旧リグの高さは使わない）
	if rig.unit_id == "slime":
		_character.scale = Vector3.ONE * 0.72
	else:
		_character.scale = Vector3.ONE * (rig.height_m / 1.8)
	_character.rotation.y = rig.face_yaw
	add_child(_character)
	for child in _character.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var pairs: Array = []
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as StandardMaterial3D
			if original == null or original.albedo_texture == null:
				pairs.append([])
				continue
			var key := "%s/%s" % [rig.unit_id, original.resource_name]
			if not _materials.has(key):
				var pair: Array[ShaderMaterial] = []
				for template: ShaderMaterial in [rig.material, rig.material_fade]:
					var material := template.duplicate() as ShaderMaterial
					material.set_shader_parameter("atlas", original.albedo_texture)
					material.set_shader_parameter("team_hue", -1.0)
					# スライムは体全体を陣営色にする（味方シアン／敵ローズで見分ける）
					material.set_shader_parameter("faction_surface", original.resource_name.ends_with("_Faction") or rig.unit_id == "slime")
					pair.append(material)
				_materials[key] = pair
			pairs.append(_materials[key])
		_surfaces[mesh] = pairs
	mesh_inst.visible = false
	set_fade(1.0)


## 向き・伸縮をまとめて当てる。cam_back = カメラの basis.z（カメラの方へ向かう単位ベクトル。俯角を含む）。
## 奥行きに比例して少し持ち上げる斜投影のずらしを入れ、膨らみで絵が上下にずれて見えないようにする
## （パーツ画は正面から見る前提で描かれているため）。縦は俯角の分だけ伸ばす。
func place(yaw: float, cam_back: Vector3, scl: Vector3) -> void:
	var a := Vector3(cam_back.x, 0.0, cam_back.z)
	var h := a.length()
	a = a / h if h > 0.01 else Vector3(0, 0, 1)
	var pitch := atan2(cam_back.y, maxf(h, 0.01))
	var shear := SHEAR_K if _character == null else 0.30
	var k := shear * tan(clampf(pitch, 0.0, 1.3))
	var sh := Basis(Vector3(1, k * a.x, 0), Vector3(0, 1, 0), Vector3(0, k * a.z, 1))
	var s := scl * (MODEL_SCALE * (rig.display_scale if rig != null else 1.0))
	s.y *= y_comp(pitch)
	transform = Transform3D(sh * Basis(Vector3.UP, yaw) * Basis.from_scale(s), position)


## 俯角 pitch（rad）での縦の伸ばし率。
static func y_comp(pitch: float) -> float:
	return pow(1.0 / maxf(cos(clampf(pitch, 0.0, 1.3)), 0.2), YCOMP_EXP)


## motion の t 秒目。layer（被弾など）を weight で上半身に重ねる。
func pose(motion: StringName, t: float, layer: StringName = &"", layer_t: float = 0.0, weight: float = 1.0) -> void:
	rig.apply(skel, motion, t, layer, layer_t, weight)
	if _player == null:
		return
	var clip := motion if _player.has_animation(motion) else &"idle"
	var time := t
	if layer != &"" and motion in [&"idle", &"walk", &"run", &"move"] and _player.has_animation(layer):
		clip = layer
		time = layer_t
	var info: Dictionary = _clips.get(String(clip), {})
	var duration := _player.get_animation(clip).length
	var previous: Dictionary = rig.motions.get(String(clip), {})
	var old_duration := float(previous.get("len", duration))
	var impact: Variant = info.get("impact")
	if impact is Array:
		impact = impact[0] if not impact.is_empty() else null
	var old_impact := float(previous.get("impact", 0.0))
	var new_impact := 0.0 if impact == null else float(impact) / float(info.get("fps", 60))
	if bool(info.get("loop", false)):
		time = fposmod(time / maxf(old_duration, 0.001), 1.0) * duration
	elif old_impact > 0.0 and new_impact > 0.0:
		time = remap(time, 0.0, old_impact, 0.0, new_impact) if time <= old_impact else remap(
			time, old_impact, maxf(old_impact + 0.001, old_duration), new_impact, duration)
	else:
		time = time / maxf(old_duration, 0.001) * duration
	if _player.assigned_animation != clip:
		_player.play(clip)
	_player.seek(clampf(time, 0.0, duration), true)


## world の向き dir（xz）へ体を向ける角度（rad）。絵の正面は +z から face_yaw だけ +x 側に回っている。
func yaw_for(dir: Vector3) -> float:
	return atan2(dir.x, dir.z) - rig.face_yaw


func set_team(c: Color) -> void:
	_set_parameter(&"team_color", c)


func set_flash(f: float) -> void:
	_set_parameter(&"flash", f)


func set_dissolve(d: float) -> void:
	_set_parameter(&"dissolve", d)


func set_tint(c: Color) -> void:
	_set_parameter(&"tint", c)


func _set_parameter(key: StringName, value: Variant) -> void:
	if _character == null:
		mesh_inst.set_instance_shader_parameter(key, value)
	else:
		for mesh: MeshInstance3D in _surfaces:
			mesh.set_instance_shader_parameter(key, value)


## 不透明度（1 = 不透明）。1 未満のときだけ半透明版のマテリアルに替える。
func set_fade(a: float) -> void:
	if _character != null:
		for mesh: MeshInstance3D in _surfaces:
			var pairs: Array = _surfaces[mesh]
			for surface in pairs.size():
				if not pairs[surface].is_empty():
					var selected: ShaderMaterial = pairs[surface][0 if a >= 0.999 else 1]
					if mesh.get_surface_override_material(surface) != selected:
						mesh.set_surface_override_material(surface, selected)
		_set_parameter(&"fade", a)
		return
	var want: Material = rig.material if a >= 0.999 else rig.material_fade
	if mesh_inst.material_override != want:
		mesh_inst.material_override = want
	mesh_inst.set_instance_shader_parameter("fade", a)
