class_name TowerView
extends Node3D
## タワー 1 基（IMPLEMENTATION_PLAN §5.2）：codex の塔の絵（無傷 / 損傷 / 瓦礫）＋浮遊する結晶コア＋足元の台座＋HP バー。
## 敵タワーは tower_sprite.gdshader の enemy で結晶だけを紅にする（大理石と金はそのまま）。
## 演出（表示のみ）：コアの浮遊と脈動、攻撃前のチャージ発光、被弾の白、損傷時の火の粉と煙、
## 崩壊（亀裂の光→揺れ→コア砕け→沈み込み→瓦礫が残る）。シーク時は演出なしで状態だけ合わせる。

const SHADER := preload("res://view/battle/shaders/tower_sprite.gdshader")
const BAR_SHADER := preload("res://view/battle/shaders/hp_bar.gdshader")
const DIR := "res://assets/towers/lumia/"
const OLD_DIR := "res://assets/towers/"

## 見かけの高さ（m、Y 補正前）＝無傷の絵の高さ。
const HEIGHT := {&"side": 5.0, &"center": 3.0, &"main": 3.6}
## Y 軸ビルボードは見下ろし角で縦に縮んで見えるので、その分だけ縦に伸ばす（画面上の縦横比を一定に保つ）。
var Y_COMP: float = 0.85 / cos(deg_to_rad(BattleCamera.PITCH))
const BAR_W := {&"side": 2.9, &"center": 2.9, &"main": 4.3}
const BAR_H := 0.3     # 画面高 800px で約 4.5px
## 可動部品：[画像, 取り付け高さ（絵の高さに対する比）, 大きさ m, 浮遊の振れ幅 m]
## サイド＝片持ちの照準器（標的へ向き直り、撃つと反動）、中央＝三連アームの回転機構（1 発ごとに 120° 送る）、
## メイン＝浮遊する三角炉心（段階的に光を溜めて放つ）。DESIGN_REVIEW_CR §3「タワー3種と破壊」。
const CORE := {&"side": ["side_sight", 0.93, 1.9, 0.0], &"center": ["center_rotor", 0.78, 2.3, 0.0], &"main": ["core_main", 1.02, 2.6, 0.14]}
const BASE_D := {&"side": 3.4, &"center": 3.6, &"main": 5.2}
## 崩壊（BATTLE_REVIEW_CR_3 #6）：80ms の閃光 → 300ms で上部が落ちる → 瓦礫（ラウンド終了まで残る）。
const FLASH_TIME := 0.08
const FALL_TIME := 0.3
const COLLAPSE_TIME := FLASH_TIME + FALL_TIME + 0.02
## 上部が落ち切る時刻（破壊数はこの瞬間に更新する）
const TOP_FALL := FLASH_TIME + FALL_TIME

static var _materials: Dictionary = {}
static var _noise: Texture2D

var uid: String = ""
var side: int = 0
var index: int = 0
var kind: StringName = &"side"
var hp: int = 1
var max_hp: int = 1
var alive: bool = true
var sprite: Sprite3D
var core: Sprite3D
var halo: MeshInstance3D
var base: MeshInstance3D
var bar: MeshInstance3D
var embers: CPUParticles3D
var smoke: CPUParticles3D
var particle_scale: float = 1.0
var _state: StringName = &""
var _flash: float = 0.0
var _clock: float = 0.0
var _charge: float = 0.0
var _collapse: float = -1.0
var _px: float = 0.01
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
	_clock = float(index) * 0.7 + float(side) * 1.3
	if sprite == null:
		_build()
	alive = true
	_collapse = -1.0
	_state = &""
	_apply_state()


func _build() -> void:
	if _noise == null:
		_noise = VfxLibrary.tex("noise_tile")
	base = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	base.mesh = q
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	bm.alpha_scissor_threshold = 0.5
	bm.albedo_texture = BattleArena.tex("tower_base")
	base.material_override = bm
	base.rotation = Vector3(-PI / 2.0, 0, 0)
	base.position = Vector3(0, 0.04, 0)
	var d: float = BASE_D[kind]
	base.scale = Vector3(d, d, 1)
	base.visible = bm.albedo_texture != null
	add_child(base)
	sprite = _new_sprite()
	add_child(sprite)
	halo = MeshInstance3D.new()
	halo.mesh = q
	halo.material_override = VfxLibrary._material("glow_dot", true, false)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	core = _new_sprite()
	core.render_priority = 1
	add_child(core)
	bar = MeshInstance3D.new()
	bar.mesh = q
	var m := ShaderMaterial.new()
	m.shader = BAR_SHADER
	m.set_shader_parameter("fill_color", TsColors.ALLY if side == 0 else TsColors.ENEMY_HP)
	m.render_priority = 2
	bar.material_override = m
	add_child(bar)
	embers = _emitter("glow_dot", Color(1.0, 0.7, 0.35), 0.22, Vector3(0, 1.6, 0))
	smoke = _emitter("smoke", Color(0.5, 0.48, 0.5, 0.35), 1.1, Vector3(0, 0.4, 0))


func _new_sprite() -> Sprite3D:
	var s := Sprite3D.new()
	s.centered = true
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


func _emitter(t: String, col: Color, size: float, grav: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	p.mesh = qm
	p.material_override = VfxLibrary._particle_material(t, t == "smoke", 1.0 if t == "smoke" else 2.0)
	p.amount = 8
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 1.2, 0.4)
	p.direction = Vector3(0, 1, 0)
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	p.gravity = grav
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.color = col
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.2, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## HP だけを変える（0 になっても崩壊は tower_down の collapse() / destroy() で行う。崩れる前の姿を残すため）。
func set_hp(v: int) -> void:
	hp = clampi(v, 0, max_hp)
	if _collapse < 0.0:
		_apply_state()


func destroy() -> void:
	hp = 0
	alive = false
	_collapse = -1.0
	_apply_state()


## 崩壊の演出つきで壊す（BattleView が tower_down で呼ぶ。VFX は BattleView 側）。
func collapse() -> void:
	hp = 0
	alive = false
	_collapse = 0.0
	bar.visible = false


func revive_full() -> void:
	hp = max_hp
	alive = true
	_collapse = -1.0
	_apply_state()


## 被弾の明滅。col を渡すとその色（サドンデスの定期ダメージは紅）。
func flash(col: Color = Color(1.3, 1.3, 1.3)) -> void:
	_flash = 1.0
	if sprite:
		sprite.set_instance_shader_parameter("flash_color", col)


## 攻撃前のチャージ（dur 秒で最大に）。
func charge(dur: float) -> void:
	_charge = maxf(_charge, 0.01)
	_charge_rate = 1.0 / maxf(dur, 0.03)


var _charge_rate: float = 10.0


func top_position() -> Vector3:
	return core.global_position if core and core.is_inside_tree() else position + Vector3(0, HEIGHT[kind] * Y_COMP, 0)


## 塔の最上部（可動部品を含む、world の高さ）。HP バーはこの少し上。
func _top_y() -> float:
	var cs: Array = CORE[kind]
	var h: float = HEIGHT[kind] * Y_COMP
	var core_h: float = float(cs[2]) * Y_COMP * 0.5 if core and core.texture else 0.0
	return maxf(h, h * float(cs[1]) + core_h + float(cs[3]))


func _tex(st: StringName) -> Texture2D:
	var p := DIR + "%s_%s.png" % [kind, st]
	if ResourceLoader.exists(p):
		return load(p)
	return load(OLD_DIR + "%s_%s.png" % [kind, st])


func _apply_state() -> void:
	var st: StringName = &"ruin" if not alive else (&"damaged" if hp * 2 <= max_hp else &"intact")
	if not alive and _collapse >= 0.0:
		st = _state   # 崩壊の演出中は今の絵のまま
	if st != _state:
		_state = st
		var intact := _tex(&"intact")
		var tex := _tex(st)
		var h: float = HEIGHT[kind]
		_px = h / float(maxi(1, intact.get_height())) if intact else 0.01
		sprite.texture = tex
		sprite.pixel_size = _px
		sprite.offset = Vector2(0, tex.get_height() / 2.0 - 6.0) if tex else Vector2.ZERO
		sprite.scale = Vector3(1, Y_COMP, 1)
		sprite.position = Vector3.ZERO
		sprite.material_override = _material(tex, side, false)
		sprite.set_instance_shader_parameter("crack", 0.0)
		sprite.set_instance_shader_parameter("clip_y", -100.0)
		var ct: Texture2D = null
		var cp := DIR + "%s.png" % CORE[kind][0]
		if ResourceLoader.exists(cp):
			ct = load(cp)
		core.texture = ct
		core.visible = ct != null and st != &"ruin"
		halo.visible = core.visible
		if ct:
			var cs: Array = CORE[kind]
			core.pixel_size = float(cs[2]) / float(maxi(ct.get_width(), ct.get_height()))
			core.material_override = _material(ct, side, true)
		embers.emitting = st == &"damaged" and particle_scale > 0.1
		smoke.emitting = st != &"intact" and particle_scale > 0.1
		embers.amount = maxi(1, int(10 * particle_scale))
		smoke.amount = maxi(1, int((6 if st == &"ruin" else 8) * particle_scale))
	bar.visible = alive and bar_enabled
	bar.scale = Vector3(BAR_W[kind], BAR_H, 1)
	bar.position = Vector3(0, _top_y() + 0.35, 0)
	bar.set_instance_shader_parameter("ratio", float(hp) / float(maxi(1, max_hp)))


static func _material(tex: Texture2D, s: int, is_core: bool) -> ShaderMaterial:
	var key := "%d_%d" % [tex.get_instance_id() if tex else 0, s]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("noise", _noise)
		m.set_shader_parameter("enemy", s == 1)
		if is_core:
			m.render_priority = 1
		_materials[key] = m
	return _materials[key]


## 標的の方を向く（照準器は画面上の左右だけ反転する）。cam_sign：画面右が world +x なら 1。
func aim(target: Vector3, cam_sign: float) -> void:
	var dx := (target.x - position.x) * cam_sign
	if absf(dx) > 0.2:
		_aim = signf(dx)


## 発射の瞬間（照準器の反動・回転機構の送り・炉心の放出）。
func fire() -> void:
	_charge = 0.0
	_fire_t = 0.0
	if kind == &"center":
		_spin_from = _spin
		_spin_to = _spin + TAU / 3.0


var _aim: float = 1.0
var _face: float = 1.0
var _fire_t: float = 10.0
var _spin: float = 0.0
var _spin_from: float = 0.0
var _spin_to: float = 0.0


func tick(dt: float) -> void:
	_clock += dt
	var h: float = HEIGHT[kind] * Y_COMP
	var cs: Array = CORE[kind]
	# 溜め
	if _charge > 0.0:
		_charge = minf(1.0, _charge + dt * _charge_rate)
	var ch := _charge
	if kind == &"main":
		# 段階的に点く（3 段）
		ch = floorf(ch * 3.0 + 0.001) / 3.0
	_fire_t += dt
	var kick := maxf(0.0, 1.0 - _fire_t / 0.18)
	var damaged := _state == &"damaged"
	var flicker := 1.0
	if damaged:
		flicker = 0.55 + 0.45 * absf(sin(_clock * 13.0 + sin(_clock * 3.1) * 4.0))
	var cpos := Vector3(0, h * float(cs[1]), 0.05)
	_face = move_toward(_face, _aim, dt * 10.0)
	# 発射の反動：照準器・炉心を 6° はね上げる（BATTLE_REVIEW_CR_3 #6。ビルボードなので spin で回す）
	var recoil := deg_to_rad(6.0) * kick * _aim
	match kind:
		&"side":
			core.set_instance_shader_parameter("flip", _face)
			core.set_instance_shader_parameter("spin", recoil)
			cpos.x -= _aim * 0.25 * kick * kick
			core.offset = Vector2(0, 0)
		&"center":
			if _spin != _spin_to:
				var k := clampf(_fire_t / 0.12, 0.0, 1.0)
				_spin = lerpf(_spin_from, _spin_to, 1.0 - (1.0 - k) * (1.0 - k))
				if k >= 1.0:
					_spin = fmod(_spin_to, TAU)
					_spin_to = _spin
			core.set_instance_shader_parameter("spin", _spin + recoil)
			cpos.y -= 0.08 * kick
		_:
			cpos.y += sin(_clock * 1.8) * float(cs[3]) + 0.25 * ch
			core.set_instance_shader_parameter("spin", recoil)
	core.position = cpos
	core.scale = Vector3(1.0, Y_COMP, 1.0) * (1.0 + ch * 0.12 + kick * 0.1)
	core.set_instance_shader_parameter("glow", (0.45 + 0.2 * sin(_clock * 2.6) + ch * 2.0 + kick * 2.5) * flicker)
	halo.position = cpos + Vector3(0, 0, 0.03)
	var hs: float = float(cs[2]) * (1.1 + ch * 1.2 + kick * 0.8 + 0.08 * sin(_clock * 2.6))
	halo.scale = Vector3(hs, hs, 1)
	var hc := VfxLibrary.side_color(side).lightened(0.25)
	halo.set_instance_shader_parameter("tint", Color(hc.r, hc.g, hc.b, (0.25 + ch * 0.6 + kick * 0.5) * flicker))
	halo.set_instance_shader_parameter("energy", 1.0 + ch * 1.6 + kick * 1.5)
	# 被弾の白
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt / 0.1)
	sprite.set_instance_shader_parameter("flash", _flash * 0.4)
	sprite.set_instance_shader_parameter("glow", 0.25 + ch * 0.8)
	# 崩壊
	if _collapse >= 0.0:
		_collapse += dt
		var c := _collapse
		if c < FLASH_TIME:
			var k1 := c / FLASH_TIME
			sprite.set_instance_shader_parameter("crack", k1 * 0.45)
			sprite.set_instance_shader_parameter("flash", 0.55 * (1.0 - k1 * 0.5))
			core.set_instance_shader_parameter("glow", 3.0 + k1 * 3.0)
			core.scale = Vector3(1.0, Y_COMP, 1.0) * (1.0 + k1 * 0.3)
			sprite.position = Vector3(sin(c * 90.0) * 0.08, 0, 0)
		elif c < TOP_FALL:
			var k2 := (c - FLASH_TIME) / FALL_TIME
			var e := k2 * k2
			# 炉心・照準器は先に落ち、本体の上部が地面へ沈む（地面より下は描かない）
			core.position.y -= h * 0.9 * e
			core.set_instance_shader_parameter("glow", 2.0 * (1.0 - k2))
			halo.visible = false
			if k2 > 0.7:
				core.visible = false
			sprite.set_instance_shader_parameter("crack", 0.45 * (1.0 - k2))
			sprite.set_instance_shader_parameter("flash", 0.0)
			sprite.set_instance_shader_parameter("clip_y", 0.0)
			sprite.position = Vector3(sin(c * 60.0) * 0.06 * (1.0 - k2), -h * 0.8 * e, 0)
			sprite.scale = Vector3(1.0 + k2 * 0.05, Y_COMP * (1.0 - k2 * 0.1), 1)
		elif c < COLLAPSE_TIME:
			pass
		else:
			_collapse = -1.0
			_state = &""
			_apply_state()
			# 瓦礫は少し沈んだところから現れる
			sprite.position = Vector3(0, -0.6, 0)
			var tw := sprite.create_tween()
			tw.tween_property(sprite, "position", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
