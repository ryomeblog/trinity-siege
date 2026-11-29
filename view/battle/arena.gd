class_name BattleArena
extends Node3D
## 地面・レーン・川・橋（IMPLEMENTATION_PLAN §5.1）。1 タイル = 1m、自陣メイン z=+16、敵メイン z=−16。
## 遠景（backdrop）は画面ごとに 2D で背面に置く（wireframes と同じ見え方にするため。BattleViewport.backdrop()）。

const GROUND_SHADER := preload("res://view/battle/shaders/ground.gdshader")
const LANE_SHADER := preload("res://view/battle/shaders/lane.gdshader")
const WATER_SHADER := preload("res://view/battle/shaders/water.gdshader")

const GROUND_SIZE := Vector2(20, 36)
const LANE_W := 4.0
const RIVER_DEPTH := 4.0
const BRIDGE_SIZE := Vector2(3.0, 4.6)


func _ready() -> void:
	_plane("Ground", GROUND_SIZE, Vector3(0, 0, 0), _ground_mat())
	for i in 3:
		_plane("Lane%d" % i, Vector2(LANE_W, GROUND_SIZE.y), Vector3(BattleGeometry.LANE_X[i] / 1000.0, 0.01, 0), _lane_mat())
	_plane("River", Vector2(GROUND_SIZE.x, RIVER_DEPTH), Vector3(0, 0.02, 0), _water_mat())
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = load("res://assets/arena/bridge.png")
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		_plane("Bridge%d" % i, BRIDGE_SIZE, Vector3(BattleGeometry.LANE_X[i] / 1000.0, 0.03, 0), bm)


func _plane(n: String, size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ground_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	m.set_shader_parameter("tex", load("res://assets/arena/ground_grass.png"))
	m.set_shader_parameter("repeat", GROUND_SIZE / 4.0)
	m.set_shader_parameter("size_m", GROUND_SIZE)
	return m


func _lane_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LANE_SHADER
	m.set_shader_parameter("tex", load("res://assets/arena/lane_stone.png"))
	m.set_shader_parameter("repeat", Vector2(LANE_W / 4.0, GROUND_SIZE.y / 4.0))
	return m


func _water_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	m.set_shader_parameter("noise", load("res://assets/arena/water_noise.png"))
	m.set_shader_parameter("repeat", Vector2(GROUND_SIZE.x / 4.0, 1.0))
	return m
