class_name UnitView
extends Node3D
## ユニット 1 体の表示（IMPLEMENTATION_PLAN §5.2）：Sprite3D（シートのセル切り出し）＋縁取りシェーダー＋HP バー。
## 位置は spawn / move / tp_* の軌跡（track）を時刻で補間する。シーク（リプレイ）にも同じ軌跡を使う。

const OUTLINE_SHADER := preload("res://view/battle/shaders/outline.gdshader")
const BAR_SHADER := preload("res://view/battle/shaders/hp_bar.gdshader")

## 表示の寸法（m）。セル高・Y 方向の補正（俯角 50° の Y 軸ビルボードを wireframes と同じ見かけにする）。
const CELL_H := 4.4
const Y_COMP := 1.45
const BAR_W_RATIO := 0.55
const BAR_H := 0.16

static var _materials: Dictionary = {}
static var _bar_materials: Dictionary = {}
static var _bar_mesh: QuadMesh

var uid: String = ""
var unit_id: StringName = &""
var side: int = 0
var def: UnitDef
var hp: int = 1
var max_hp: int = 1
var alive: bool = true
var front: bool = false          # true = 手前向きシート（_front）
var sprite: Sprite3D
var bar: MeshInstance3D

var _sheet: SpriteSheet
var _motion: StringName = &"idle"
var _motion_t: float = 0.0
var _oneshot: bool = false
var _base: StringName = &"idle"
var _frame: int = -1
var _flash: float = 0.0
var _fade: float = -1.0          # 死亡後のフェード残り（秒）
var _hidden_tp: bool = false

# 軌跡（tick, x, y, jump）
var _tt: PackedInt32Array = []
var _xx: PackedInt32Array = []
var _yy: PackedInt32Array = []
var _jump: PackedByteArray = []
var _tp: Array = []              # [[t_out, t_in], ...]
var _ti: int = 0


func setup(uid_: String, d: UnitDef, side_: int, front_: bool) -> void:
	uid = uid_
	def = d
	unit_id = d.id
	side = side_
	max_hp = d.hp
	hp = d.hp
	front = front_
	if sprite == null:
		sprite = Sprite3D.new()
		sprite.centered = true
		sprite.region_enabled = true
		sprite.shaded = false
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sprite)
		bar = MeshInstance3D.new()
		if _bar_mesh == null:
			_bar_mesh = QuadMesh.new()
			_bar_mesh.size = Vector2(1, 1)
		bar.mesh = _bar_mesh
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
	_apply_sheet()
	bar.material_override = _bar_material(side)
	bar.scale = Vector3(CELL_H * BAR_W_RATIO, BAR_H, 1)
	bar.position = Vector3(0, _bar_height(), 0)
	alive = true
	_fade = -1.0
	_flash = 0.0
	_hidden_tp = false
	visible = true
	_set_alpha(1.0)
	sprite.set_instance_shader_parameter("flash", 0.0)
	_update_bar()
	play_base(&"idle")


func _bar_height() -> float:
	return CELL_H * Y_COMP * (0.55 if unit_id == &"slime" else 0.82)


func _apply_sheet() -> void:
	_sheet = SpriteSheet.of(unit_id, &"front" if front else &"back")
	sprite.texture = _sheet.texture
	sprite.pixel_size = CELL_H / float(_sheet.cell.y)
	sprite.offset = Vector2(0, _sheet.cell.y / 2.0)
	sprite.scale = Vector3(1, Y_COMP, 1)
	sprite.material_override = _material(_sheet.texture, side)
	_frame = -1
	_update_frame()


## 視点の切替（S12 の相手側視点）で向きを入れ替える。
func set_front(f: bool) -> void:
	if f == front:
		return
	front = f
	_apply_sheet()


static func _material(tex: Texture2D, s: int) -> ShaderMaterial:
	var key := "%d_%d" % [tex.get_instance_id() if tex else 0, s]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = OUTLINE_SHADER
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("outline_color", TsColors.ALLY if s == 0 else TsColors.ENEMY)
		_materials[key] = m
	return _materials[key]


static func _bar_material(s: int) -> ShaderMaterial:
	if not _bar_materials.has(s):
		var m := ShaderMaterial.new()
		m.shader = BAR_SHADER
		m.set_shader_parameter("fill_color", TsColors.ALLY if s == 0 else TsColors.ENEMY_HP)
		m.render_priority = 2
		_bar_materials[s] = m
	return _bar_materials[s]


# ---------------------------------------------------------------- track

func clear_track() -> void:
	_tt.clear()
	_xx.clear()
	_yy.clear()
	_jump.clear()
	_tp.clear()
	_ti = 0


func add_point(t: int, x: int, y: int, jump: bool = false) -> void:
	_tt.append(t)
	_xx.append(x)
	_yy.append(y)
	_jump.append(1 if jump else 0)


func add_tp_window(t_out: int, t_in: int) -> void:
	_tp.append([t_out, t_in])


## 論理座標（float）での位置。
func pos_at(t: float) -> Vector2:
	var n := _tt.size()
	if n == 0:
		return Vector2.ZERO
	if _ti >= n or float(_tt[_ti]) > t:
		_ti = 0
	while _ti + 1 < n and float(_tt[_ti + 1]) <= t:
		_ti += 1
	if _ti + 1 >= n:
		return Vector2(_xx[_ti], _yy[_ti])
	if _jump[_ti + 1] == 1:
		return Vector2(_xx[_ti], _yy[_ti])
	var t0 := float(_tt[_ti])
	var t1 := float(_tt[_ti + 1])
	var f := clampf((t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0)
	return Vector2(lerpf(_xx[_ti], _xx[_ti + 1], f), lerpf(_yy[_ti], _yy[_ti + 1], f))


## t の時点で移動中か（次の区間で位置が変わる）。
func moving_at(t: float) -> bool:
	var n := _tt.size()
	if n < 2:
		return false
	pos_at(t)
	if _ti + 1 >= n:
		return false
	if float(_tt[_ti + 1]) - t > 12.0:
		return false
	return _xx[_ti + 1] != _xx[_ti] or _yy[_ti + 1] != _yy[_ti]


func in_teleport(t: float) -> bool:
	for w: Array in _tp:
		if t >= float(w[0]) + 2.0 and t < float(w[1]):
			return true
	return false


# ---------------------------------------------------------------- state

func set_hp(v: int) -> void:
	hp = clampi(v, 0, max_hp)
	_update_bar()


func _update_bar() -> void:
	var r := float(hp) / float(maxi(1, max_hp))
	bar.set_instance_shader_parameter("ratio", r)
	bar.visible = alive and hp < max_hp and hp > 0 and not _hidden_tp


func flash() -> void:
	_flash = 1.0


## ループするモーション（idle / walk / victory）。
func play_base(m: StringName) -> void:
	var name := _resolve(m)
	_base = name
	if not _oneshot and _motion != name:
		_motion = name
		_motion_t = 0.0
		_frame = -1


## 1 回だけのモーション（attack / cast / tp_out など）。終わったら基本モーションに戻る。
func play_once(m: StringName) -> void:
	var name := _resolve(m)
	if not _sheet.has(name):
		return
	_motion = name
	_motion_t = 0.0
	_oneshot = true
	_frame = -1


func _resolve(m: StringName) -> StringName:
	match m:
		&"walk":
			if _sheet.has(&"walk"):
				return &"walk"
			if _sheet.has(&"run"):
				return &"run"
			if _sheet.has(&"move"):
				return &"move"
			return &"idle"
		&"victory":
			return &"victory" if _sheet.has(&"victory") else &"idle"
		_:
			return m if _sheet.has(m) else &"idle"


## 攻撃のモーション名（IMPLEMENTATION_PLAN §5.2 の表）。
static func attack_motion(unit: StringName, special: bool) -> StringName:
	if special:
		return &"special"
	match unit:
		&"wizard":
			return &"cast"
		&"healer":
			return &"heal"
		&"archer":
			return &"triple_shot"
	return &"attack"


func die() -> void:
	alive = false
	_update_bar()
	play_once(&"death")
	_fade = _sheet.duration(&"death") + 0.3


func set_dead_silent() -> void:
	alive = false
	_fade = -1.0
	visible = false
	_update_bar()


func set_tp_hidden(h: bool) -> void:
	_hidden_tp = h
	sprite.visible = not h
	_update_bar()


func _set_alpha(a: float) -> void:
	sprite.set_instance_shader_parameter("alpha", a)


## dt はアニメ時間（秒、再生速度込み）。
func tick(dt: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt / 0.08)
		sprite.set_instance_shader_parameter("flash", _flash)
	_motion_t += dt
	if _oneshot and _motion_t >= _sheet.duration(_motion):
		if alive:
			_oneshot = false
			_motion = _base
			_motion_t = 0.0
		else:
			_motion_t = _sheet.duration(_motion) - 0.001
	if not alive and _fade >= 0.0:
		_fade -= dt
		var a := clampf(_fade / 0.3, 0.0, 1.0)
		_set_alpha(a)
		if _fade <= 0.0:
			visible = false
			_fade = -1.0
	_update_frame()


func _update_frame() -> void:
	if _sheet == null or _sheet.texture == null:
		return
	var n := _sheet.frames(_motion)
	var f := int(_motion_t * _sheet.fps)
	if _sheet.loops(_motion) or not _oneshot:
		f = f % maxi(1, n)
	else:
		f = mini(f, n - 1)
	if f != _frame:
		_frame = f
		sprite.region_rect = _sheet.region(_motion, f)
