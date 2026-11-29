class_name TowerView
extends Node3D
## タワー 1 基（IMPLEMENTATION_PLAN §5.2）：intact / damaged / ruin（HP>50% / ≤50% / 破壊）＋常時の HP バー。
## 敵タワーは enemy_tint.gdshader、自陣は hit_flash.gdshader。

const TINT_SHADER := preload("res://view/battle/shaders/enemy_tint.gdshader")
const FLASH_SHADER := preload("res://view/battle/shaders/hit_flash.gdshader")
const BAR_SHADER := preload("res://view/battle/shaders/hp_bar.gdshader")

## 見かけの高さ（m、Y 補正前）。§5.2 の 3.4 / 3.6 / 5.6 を wireframes の大きさに合わせて拡大した値。
const HEIGHT := {&"side": 4.6, &"center": 4.9, &"main": 7.2}
const Y_COMP := 1.3
const BAR_W := {&"side": 2.9, &"center": 2.9, &"main": 4.3}
const BAR_H := 0.22

static var _materials: Dictionary = {}

var uid: String = ""
var side: int = 0
var index: int = 0
var kind: StringName = &"side"
var hp: int = 1
var max_hp: int = 1
var alive: bool = true
var sprite: Sprite3D
var bar: MeshInstance3D
var _state: StringName = &""
var _flash: float = 0.0
var bar_enabled: bool = true:
	set(v):
		bar_enabled = v
		if bar:
			bar.visible = alive and v


func setup(side_: int, index_: int, max_hp_: int) -> void:
	side = side_
	index = index_
	uid = "%s_T%d" % ["A" if side == 0 else "B", index]
	kind = &"main" if index == 3 else (&"center" if index == 1 else &"side")
	max_hp = max_hp_
	hp = max_hp_
	if sprite == null:
		sprite = Sprite3D.new()
		sprite.centered = true
		sprite.shaded = false
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sprite)
		bar = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		bar.mesh = q
		var m := ShaderMaterial.new()
		m.shader = BAR_SHADER
		m.set_shader_parameter("fill_color", TsColors.ALLY if side == 0 else TsColors.ENEMY_HP)
		m.render_priority = 2
		bar.material_override = m
		add_child(bar)
	alive = true
	_state = &""
	_apply_state()


func set_hp(v: int) -> void:
	hp = clampi(v, 0, max_hp)
	if hp <= 0:
		alive = false
	_apply_state()


func destroy() -> void:
	hp = 0
	alive = false
	_apply_state()


func revive_full() -> void:
	hp = max_hp
	alive = true
	_apply_state()


func flash() -> void:
	_flash = 1.0


func top_position() -> Vector3:
	return position + Vector3(0, HEIGHT[kind] * Y_COMP * 0.85, 0)


func _apply_state() -> void:
	var st: StringName = &"ruin" if not alive else (&"damaged" if hp * 2 <= max_hp else &"intact")
	if st != _state:
		_state = st
		var tex: Texture2D = load("res://assets/towers/%s_%s.png" % [kind, st])
		sprite.texture = tex
		var h: float = HEIGHT[kind]
		if tex:
			# 無傷・損傷の画像は高さ 640px。廃墟（横長）も同じ倍率で置き、低く見せる。
			sprite.pixel_size = h / 640.0
			sprite.offset = Vector2(0, tex.get_height() / 2.0 - (12.0 if st == &"ruin" else 0.0))
		sprite.scale = Vector3(1, Y_COMP, 1)
		sprite.material_override = _material(tex, side)
	bar.visible = alive and bar_enabled
	bar.scale = Vector3(BAR_W[kind], BAR_H, 1)
	bar.position = Vector3(0, HEIGHT[kind] * Y_COMP + 0.35, 0)
	bar.set_instance_shader_parameter("ratio", float(hp) / float(maxi(1, max_hp)))


static func _material(tex: Texture2D, s: int) -> ShaderMaterial:
	var key := "%d_%d" % [tex.get_instance_id() if tex else 0, s]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = FLASH_SHADER if s == 0 else TINT_SHADER
		m.set_shader_parameter("tex", tex)
		_materials[key] = m
	return _materials[key]


func tick(dt: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt / 0.08)
		sprite.set_instance_shader_parameter("flash", _flash * 0.7)
