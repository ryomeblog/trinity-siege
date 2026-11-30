class_name BattleArena
extends Node3D
## 戦場（IMPLEMENTATION_PLAN §5.1、DESIGN_REVIEW_CR §3「戦場」）。1 タイル = 1m、自陣メイン z=+16、敵メイン z=−16。
## 見た目はすべて codex で生成した画像（assets/arena/field/・props/）。このスクリプトは配置だけを決める：
##   一段低い外周の地面 → 外壁（城壁の上面と側面）→ 戦場の床（暗い土と下草）→ 塔から橋へ伸びる 3 本の切石の道
##   → 川（暗い青緑、シェーダーで流す）と両岸の護岸 → 一条・二条・三条の刻印の橋 → 外周の旗・灯籠・欄干（少なめ）。
## 橋の位置（x = −6 / 0 / +6）と川（y 14〜18 ＝ z −2〜+2）はゲームの判定と同じ。
## 遠景（backdrop）は画面ごとに 2D で背面に置く（BattleViewport.make_backdrop）。

const GROUND_SHADER := preload("res://view/battle/shaders/arena_ground.gdshader")
const WATER_SHADER := preload("res://view/battle/shaders/water.gdshader")
const TILE_SHADER := preload("res://view/battle/shaders/arena_tile.gdshader")
const OUTER_SHADER := preload("res://view/battle/shaders/outer_ground.gdshader")
const PROP_SHADER := preload("res://view/battle/shaders/tower_sprite.gdshader")
const DIR := "res://assets/arena/field/"
const PROPS := "res://assets/arena/props/"

const FIELD := Vector2(20.0, 36.0)       # 床の大きさ（x ±10、z ±18）
const WALL_T := 1.0                       # 外壁の厚さ
const WALL_TOP := 0.35                    # 外壁の上面の高さ
const LOW := -1.4                         # 外周の地面の高さ
const PATH_W := 2.6
## 明るさ（BATTLE_REVIEW_CR_2：グレースケールで 外周 20–32、川 36–48、地面 55–68、道 85–105、橋 110–125）。
## 実測して合わせた値（.cache/shots の静止画をグレースケールで確認）。
const LUM := {"ground": 5.4, "path": 1.25, "bridge": 1.45, "bank": 1.0, "wall_top": 0.9, "wall_side": 0.5, "river": 1.9}
const LINK_W := 1.5
const BANK_W := 0.75
## 長さ（z 方向）× 画像の幅。橋の床は画像の縦 38%。
const BRIDGE_SIZE := Vector2(5.6, 7.6)   # 床の幅 ≒ 2.9m（道幅 2.6 の 1.12 倍）

var ground_mat: ShaderMaterial
var water_mat: ShaderMaterial
var _sudden: float = 0.0
var _motes: CPUParticles3D
## 主光源（3D のユニットに陰影と影を付ける）。品質で影の解像度・柔らかさを変える（configure）。
var key_light: DirectionalLight3D

## 光の色（DESIGN_REVIEW_CR §3：夜紺の世界に、象牙白の主光と青灰の環境光）
const KEY_COLOR := Color("#FFF1DC")
const KEY_ENERGY := 0.95
const AMBIENT_COLOR := Color("#7E8DAA")
const AMBIENT_ENERGY := 0.55


static func tex(n: String) -> Texture2D:
	var p := DIR + n + ".png"
	return load(p) if ResourceLoader.exists(p) else null


func _ready() -> void:
	# 外周（一段低い暗い地面。奥は遠景に溶ける）
	var outer := _plane("Outer", Vector2(90, 110), Vector3(0, LOW, -12), _outer_mat())
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 床
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = GROUND_SHADER
	ground_mat.set_shader_parameter("meadow", tex("ground_soil"))
	ground_mat.set_shader_parameter("noise", VfxLibrary.tex("noise_tile"))
	ground_mat.set_shader_parameter("meadow_m", 6.0)
	ground_mat.set_shader_parameter("brightness", LUM["ground"])
	ground_mat.set_shader_parameter("ally", VfxLibrary.C_ALLY)
	ground_mat.set_shader_parameter("enemy", VfxLibrary.C_ENEMY)
	_plane("Ground", FIELD, Vector3.ZERO, ground_mat)
	_walls()
	_paths()
	# 川と護岸
	water_mat = ShaderMaterial.new()
	water_mat.shader = WATER_SHADER
	water_mat.set_shader_parameter("water", tex("water_deep"))
	water_mat.set_shader_parameter("noise", VfxLibrary.tex("noise_tile"))
	water_mat.set_shader_parameter("brightness", LUM["river"])
	_plane("River", Vector2(FIELD.x, 4.0), Vector3(0, 0.02, 0), water_mat)
	for s in [1.0, -1.0]:
		var bank := _plane("Bank", Vector2(FIELD.x, BANK_W), Vector3(0, 0.03, s * (2.0 + BANK_W * 0.5 - 0.15)),
			_tile_mat(tex("riverbank"), Vector2(FIELD.x / (BANK_W * 3.0), 1.0), false, 0.6, LUM["bank"]))
		# 画像の上半分（護岸の縁石）を陸側、下半分（段）を水側に向ける
		bank.rotation.y = 0.0 if s > 0.0 else PI
	# 橋（左から一条・二条・三条）
	for i in 3:
		var bt := tex("bridge_%d" % (i + 1))
		# 不透明パスの切り抜きで描く（半透明だとユニットより後に描かれて足元を隠すため）
		var bm := _tile_mat(bt, Vector2.ONE, true, 0.7, LUM["bridge"])
		var bx: float = BattleGeometry.BRIDGE_X[i] / 1000.0
		var b := _plane("Bridge%d" % i, Vector2(BRIDGE_SIZE.x, BRIDGE_SIZE.y), Vector3(bx, 0.05, 0), bm)
		b.rotation.y = PI / 2.0
		# 橋の両脇の水面に落ちる影（bridge_shadow：画像の上端が濃い帯。濃い側を橋に向ける）と、両端の敷居（bridge_sill）
		for sx in [-1.0, 1.0]:
			var sh := _plane("BridgeShadow", Vector2(4.4, 1.1), Vector3(bx + sx * 1.95, 0.035, 0.0), _shadow_mat())
			sh.rotation.y = -sx * PI / 2.0
		for sz in [-1.0, 1.0]:
			_plane("Sill", Vector2(3.4, 0.3), Vector3(bx, 0.06, sz * 2.62),
				_tile_mat(tex("bridge_sill"), Vector2.ONE, true, 0.8, LUM["bridge"] * 0.9))
	_props()
	_ambient()
	_light()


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


func _tile_mat(t: Texture2D, repeat: Vector2, cutout: bool, contrast: float = 1.0, brightness: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TILE_SHADER
	m.set_shader_parameter("tex", t)
	m.set_shader_parameter("uv_scale", repeat)
	m.set_shader_parameter("cutout", cutout)
	m.set_shader_parameter("contrast", contrast)
	m.set_shader_parameter("brightness", brightness)
	return m


func _shadow_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex("bridge_shadow")
	m.albedo_color = Color(0.0, 0.01, 0.03, 0.85)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = -5
	return m


func _outer_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = OUTER_SHADER
	m.set_shader_parameter("tex", tex("outer_ground"))
	m.render_priority = -10
	return m


## 外壁：床の四辺を囲む城壁（上面＋外側の面）。上面は border_stone を辺に沿って繰り返す。
func _walls() -> void:
	var t := tex("border_stone")
	var h := WALL_TOP - LOW
	var hx := FIELD.x * 0.5 + WALL_T * 0.5
	var hz := FIELD.y * 0.5 + WALL_T * 0.5
	var long := FIELD.y + WALL_T * 2.0
	var wide := FIELD.x + WALL_T * 2.0
	_wall(Vector3(-hx, 0, 0), Vector2(WALL_T, long), t, true, h)
	_wall(Vector3(hx, 0, 0), Vector2(WALL_T, long), t, true, h)
	_wall(Vector3(0, 0, -hz), Vector2(wide, WALL_T), t, false, h)
	_wall(Vector3(0, 0, hz), Vector2(wide, WALL_T), t, false, h)


func _wall(center: Vector3, size: Vector2, t: Texture2D, along_z: bool, h: float) -> void:
	var length := size.y if along_z else size.x
	var top_mat := _tile_mat(t, Vector2(length / (WALL_T * 3.0), 1.0), false, 0.7, LUM["wall_top"])
	var top := _plane("WallTop", Vector2(length, WALL_T), Vector3(center.x, WALL_TOP, center.z), top_mat)
	if along_z:
		top.rotation.y = PI / 2.0
	# 側面（城壁の石を暗くして縦に貼る）
	var side_mat := _tile_mat(t, Vector2(length / (h * 3.0), 1.0), false, 0.7, LUM["wall_side"])
	for s in [-1.0, 1.0]:
		var face := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(length, h)
		face.mesh = q
		face.material_override = side_mat
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var off: float = WALL_T * 0.5 * s
		if along_z:
			face.position = Vector3(center.x + off, (WALL_TOP + LOW) * 0.5, center.z)
			face.rotation.y = PI / 2.0
		else:
			face.position = Vector3(center.x, (WALL_TOP + LOW) * 0.5, center.z + off)
		add_child(face)


## 道：各陣営で、塔から橋へ 3 本（中央はメインから）＋メインと左右の塔を結ぶ細い連絡路。切石の帯（path_strip）を並べるだけ。
func _paths() -> void:
	var t := tex("path_strip")
	for s in [1.0, -1.0]:
		# 自陣基準の (x, y) → world (x, z = s * (16 − y))
		_strip(t, Vector2(-6, 3.4), Vector2(-6, 14.2), PATH_W, s)
		_strip(t, Vector2(6, 3.4), Vector2(6, 14.2), PATH_W, s)
		_strip(t, Vector2(0, 1.0), Vector2(0, 14.2), PATH_W, s)
		_strip(t, Vector2(-1.4, 1.2), Vector2(-5.0, 4.4), LINK_W, s)
		_strip(t, Vector2(1.4, 1.2), Vector2(5.0, 4.4), LINK_W, s)


func _strip(t: Texture2D, a: Vector2, b: Vector2, w: float, s: float) -> void:
	var pa := Vector3(a.x, 0.012, s * (16.0 - a.y))
	var pb := Vector3(b.x, 0.012, s * (16.0 - b.y))
	var length := pa.distance_to(pb)
	var m := _tile_mat(t, Vector2(1.0, length / (w * 3.0)), false, 0.5, LUM["path"])
	var mi := _plane("Path", Vector2(w, length), (pa + pb) * 0.5, m)
	mi.rotation.y = atan2(pb.x - pa.x, pb.z - pa.z)


## 外周の小物：旗（陣営色）・石灯籠・欠けた欄干。少なめに、壁の外側へ。
func _props() -> void:
	var x := FIELD.x * 0.5 + WALL_T + 1.3
	for s in [1.0, -1.0]:
		var col := VfxLibrary.C_ALLY if s > 0.0 else VfxLibrary.C_ENEMY
		for side in [-1.0, 1.0]:
			_prop("flag", Vector3(side * x, LOW, s * 13.5), 3.6, col, side < 0.0)
			_prop("flag", Vector3(side * x, LOW, s * 5.5), 3.6, col, side < 0.0)
			_prop("stone_lantern", Vector3(side * (x - 0.2), LOW, s * 9.5), 1.6, Color.WHITE, false)
		_prop("stone_lantern", Vector3(-3.4, LOW, s * (FIELD.y * 0.5 + WALL_T + 1.0)), 1.6, Color.WHITE, false)
		_prop("stone_lantern", Vector3(3.4, LOW, s * (FIELD.y * 0.5 + WALL_T + 1.0)), 1.6, Color.WHITE, false)
	for side in [-1.0, 1.0]:
		_prop("balustrade", Vector3(side * (x + 0.2), LOW, 2.6), 1.4, Color.WHITE, side > 0.0)
		_prop("balustrade", Vector3(side * (x + 0.2), LOW, -2.6), 1.4, Color.WHITE, side < 0.0)


func _prop(n: String, pos: Vector3, height: float, cloth: Color, mirror: bool) -> void:
	var p := PROPS + n + ".png"
	if not ResourceLoader.exists(p):
		return
	var t: Texture2D = load(p)
	var sp := Sprite3D.new()
	sp.texture = t
	sp.centered = true
	sp.pixel_size = height / float(t.get_height())
	sp.offset = Vector2(0, t.get_height() / 2.0 - 4.0)
	sp.shaded = false
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = PROP_SHADER
	m.set_shader_parameter("tex", t)
	m.set_shader_parameter("noise", VfxLibrary.tex("noise_tile"))
	if cloth != Color.WHITE:
		m.set_shader_parameter("cloth_tint", 1.0)
		m.set_shader_parameter("cloth_color", cloth)
	sp.material_override = m
	sp.position = pos
	sp.scale = Vector3(1, 0.85 / cos(deg_to_rad(BattleCamera.PITCH)), 1)
	add_child(sp)
	sp.set_instance_shader_parameter("flip", -1.0 if mirror else 1.0)


## 主光源：左上手前から差す象牙白の光。影は品質で切り替える。
func _light() -> void:
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = KEY_COLOR
	key_light.light_energy = KEY_ENERGY
	key_light.rotation_degrees = Vector3(-58.0, -32.0, 0.0)
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 70.0
	key_light.shadow_bias = 0.03
	key_light.shadow_normal_bias = 1.0
	key_light.shadow_blur = 1.5
	key_light.shadow_opacity = 0.75
	key_light.light_angular_distance = 0.0
	add_child(key_light)


## 環境光（BattleView の Environment に設定する値）。
static func apply_ambient(e: Environment) -> void:
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = AMBIENT_COLOR
	e.ambient_light_energy = AMBIENT_ENERGY


## 戦場に漂うかすかな光の粒（品質で量が変わる）。
func _ambient() -> void:
	_motes = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_motes.mesh = q
	_motes.material_override = VfxLibrary._particle_material("glow_dot", false, 1.3)
	_motes.amount = 18
	_motes.lifetime = 7.0
	_motes.preprocess = 7.0
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(11, 0.5, 18)
	_motes.position = Vector3(0, 0.6, 0)
	_motes.direction = Vector3(0, 1, 0)
	_motes.spread = 30.0
	_motes.initial_velocity_min = 0.15
	_motes.initial_velocity_max = 0.45
	_motes.gravity = Vector3(0.05, 0.02, 0)
	_motes.scale_amount_min = 0.08
	_motes.scale_amount_max = 0.18
	_motes.color = Color(0.75, 0.9, 1.0, 0.6)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.5, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	_motes.color_ramp = ramp
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)


## 品質（粒子倍率・影）を反映。quality：high / standard / low（統合 GPU 向けに影を軽くする）。
func configure(particle_scale: float, quality: String = "high") -> void:
	if key_light:
		match quality:
			"high":
				key_light.shadow_enabled = true
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			"standard":
				key_light.shadow_enabled = true
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
			_:
				key_light.shadow_enabled = true
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	if _motes:
		_motes.amount = maxi(3, int(18 * particle_scale))   # 交戦域で密度 50% 以下
		_motes.emitting = particle_scale > 0.1


## サドンデス：開始時だけ床と川を紅く脈打たせ（約 1s で戻す）、以後は漂う粒を火の粉の色にするだけ
## （BATTLE_REVIEW_CR_2：盤面全体を紅く染め続けない）。
func set_sudden(on: bool, instant: bool = false) -> void:
	_sudden_on = on
	_sudden_pulse = 0.0 if (on and not instant) else -1.0
	_sudden = 0.0
	_apply_sudden()
	if _motes:
		_motes.color = Color(1.0, 0.45, 0.4, 0.7) if on else Color(0.75, 0.9, 1.0, 0.5)


var _sudden_on: bool = false
var _sudden_pulse: float = -1.0


func _apply_sudden() -> void:
	ground_mat.set_shader_parameter("sudden", _sudden * 0.7)
	water_mat.set_shader_parameter("sudden", _sudden)


func _process(delta: float) -> void:
	if _sudden_pulse >= 0.0:
		_sudden_pulse += delta
		var k := _sudden_pulse
		_sudden = (k / 0.15) if k < 0.15 else maxf(0.0, 1.0 - (k - 0.15) / 0.85)
		if k >= 1.0:
			_sudden = 0.0
			_sudden_pulse = -1.0
		_apply_sudden()
