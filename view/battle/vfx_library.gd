class_name VfxLibrary
extends Node3D
## VFX（IMPLEMENTATION_PLAN §5.6）。テクスチャは assets/vfx/ の白基調、色はシェーダーで乗せる。
## spawn(id, pos, params) で生成し、終わったら自動で消える。粒子数は Settings.particle_scale() 倍。
## 表示のみ（判定に影響しない）。

const VFX_SHADER := preload("res://view/battle/shaders/vfx.gdshader")
const DARK_SHADER := preload("res://view/battle/shaders/vfx_dark.gdshader")

## §5.6 の VFX 一覧。
const VFX_IDS: Array[StringName] = [&"spawn_circle", &"slash_phys", &"heal_pillar", &"wizard_cast", &"wizard_impact",
	&"assassin_tp", &"assassin_special", &"arrow", &"slime_pop", &"unit_die", &"tower_shot", &"tower_hit",
	&"tower_collapse", &"main_collapse", &"sudden_death"]

## イベント種別 → VFX と SE（§5.6 の表を定数化。T-VIEW-1 で照合）。
## move はモーション（walk）のみ、end は勝利側の victory モーションのみで、VFX・SE は持たない（"motion" に記す）。
const EVENT_MAP := {
	&"spawn": {"vfx": [&"spawn_circle"], "se": [&"ui_place"]},
	&"move": {"vfx": [], "se": [], "motion": &"walk"},
	&"atk": {"vfx": [&"slash_phys", &"wizard_cast", &"arrow", &"tower_shot"],
		"se": [&"sw_knight_attack", &"sw_slime_attack", &"sw_wizard_cast", &"sw_arrow_shot", &"tw_shot_phys", &"tw_shot_magic"]},
	&"hit": {"vfx": [&"slash_phys", &"wizard_impact", &"tower_hit", &"assassin_special"],
		"se": [&"sw_wizard_impact", &"sw_arrow_hit", &"hit_tower", &"sw_assassin_special", &"cutin_whoosh"]},
	&"heal": {"vfx": [&"heal_pillar"], "se": [&"sw_heal"]},
	&"tp_out": {"vfx": [&"assassin_tp"], "se": [&"sw_assassin_tp_out"]},
	&"tp_in": {"vfx": [&"assassin_tp"], "se": [&"sw_assassin_tp_in"]},
	&"die": {"vfx": [&"slime_pop", &"unit_die"], "se": [&"sw_slime_pop", &"sw_unit_die"]},
	&"tower_down": {"vfx": [&"tower_collapse", &"main_collapse"], "se": [&"tw_collapse", &"main_collapse"]},
	&"sudden": {"vfx": [&"sudden_death"], "se": [&"sudden_death"]},
	&"end": {"vfx": [], "se": [], "motion": &"victory"},
}

## ユニットごとの近接攻撃 SE（slash_phys の SE）。
const MELEE_SE := {&"guardian": &"sw_knight_attack", &"assassin": &"sw_knight_attack", &"slime": &"sw_slime_attack"}

const C_WHITE_GOLD := Color(1.0, 0.95, 0.8)
const C_GOLD := Color("#E8C77A")
const C_GOLD_WHITE := Color(1.0, 0.93, 0.7)
const C_MAGIC := Color("#9B7BFF")
const C_HEAL := Color("#6FE3A8")
const C_CRIMSON := Color("#FF3D5E")
const C_SLIME := Color(0.45, 0.8, 1.0)
const C_ALLY := Color("#5FD3FF")

## 同時に出す VFX の上限（超えたら軽いものから省く）と粒子の上限（品質別、§5.6）。
const MAX_ACTIVE := 160
const PARTICLE_CAP := {"high": 10000, "standard": 4000, "low": 1500}

var particle_scale: float = 1.0
var particle_cap: int = 10000
var speed_scale: float = 1.0

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _quad: QuadMesh

var _active: int = 0
var _particles: int = 0
var _rng := RandomNumberGenerator.new()   # 表示専用（判定に使わない）


static func tex(n: String) -> Texture2D:
	if not _tex_cache.has(n):
		var p := "res://assets/vfx/%s.png" % n
		_tex_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[n]


static func has_vfx(id: StringName) -> bool:
	return VFX_IDS.has(id)


func configure(quality: String, scale: float) -> void:
	particle_scale = scale
	particle_cap = int(PARTICLE_CAP.get(quality, 10000))


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_active = 0
	_particles = 0


## pos：world 座標（足元）。params：from / to（Vector3）、magic（bool）、side（int）、big（bool）。
func spawn(id: StringName, pos: Vector3, params: Dictionary = {}) -> void:
	var light: bool = id in [&"slash_phys", &"arrow", &"tower_shot", &"tower_hit", &"unit_die"]
	if light and _active > MAX_ACTIVE:
		return
	match id:
		&"spawn_circle":
			var c := _flat("magic_circle_ground", pos + Vector3(0, 0.05, 0), 2.6, C_GOLD)
			_anim(c, 0.9, 0.6, 1.0, 0.9, 1.5)
			var p := _bill("light_pillar", pos + Vector3(0, 2.0, 0), Vector2(1.3, 5.0), C_GOLD_WHITE)
			_anim(p, 0.55, 1.0, 1.0, 0.9)
			_burst("soft_particle", pos + Vector3(0, 0.4, 0), 10, C_GOLD, 2.0, Vector3(0, 2.0, 0), 0.7, 0.25)
		&"slash_phys":
			var s := _bill("slash_arc", pos + Vector3(0, 1.2, 0), Vector2(1.8, 1.8), C_WHITE_GOLD, _rng.randf() * TAU)
			_anim(s, 0.22, 0.7, 1.15, 1.0)
			_burst("spark", pos + Vector3(0, 1.1, 0), 6, C_WHITE_GOLD, 4.0, Vector3(0, -6, 0), 0.3, 0.18)
		&"heal_pillar":
			var hp := _bill("light_pillar", pos + Vector3(0, 2.2, 0), Vector2(1.4, 5.4), C_HEAL)
			_anim(hp, 0.6, 0.8, 1.0, 0.9)
			_burst("soft_particle", pos + Vector3(0, 0.3, 0), 12, C_HEAL, 1.2, Vector3(0, 3.0, 0), 0.8, 0.2)
		&"wizard_cast":
			var wc := _flat("magic_circle_ground", pos + Vector3(0, 0.06, 0), 2.0, C_MAGIC)
			_anim(wc, 0.5, 0.5, 1.0, 1.0, 2.0)
		&"wizard_impact":
			var wi := _flat("magic_circle_ground", pos + Vector3(0, 0.07, 0), 3.6, C_MAGIC)
			_anim(wi, 0.55, 0.8, 1.0, 0.9, 1.0)
			var ring := _flat("shockwave_ring", pos + Vector3(0, 0.1, 0), 3.6, C_MAGIC.lightened(0.3))
			_anim(ring, 0.45, 0.2, 1.1, 1.0)
			var fl := _bill("flare", pos + Vector3(0, 1.0, 0), Vector2(2.6, 2.6), C_MAGIC.lightened(0.4))
			_anim(fl, 0.3, 0.6, 1.2, 1.0)
			_burst("soft_particle", pos + Vector3(0, 0.6, 0), 14, C_MAGIC, 3.5, Vector3(0, 1.0, 0), 0.5, 0.22)
		&"assassin_tp":
			var m := _bill("mist", pos + Vector3(0, 1.2, 0), Vector2(2.6, 2.6), Color(0.12, 0.02, 0.06, 0.85), _rng.randf() * TAU, true)
			_anim(m, 0.5, 0.7, 1.2, 0.85)
			_burst("spark", pos + Vector3(0, 1.0, 0), 10, C_CRIMSON, 3.0, Vector3(0, 0.5, 0), 0.45, 0.16)
		&"assassin_special":
			var big := _bill("slash_arc", pos + Vector3(0, 1.4, 0), Vector2(4.2, 4.2), C_GOLD_WHITE, -0.5)
			_anim(big, 0.4, 0.6, 1.2, 1.0)
			var red := _bill("slash_arc", pos + Vector3(0, 1.4, 0), Vector2(3.6, 3.6), C_CRIMSON, 0.9)
			_anim(red, 0.35, 0.6, 1.1, 0.9)
			var f2 := _bill("flare", pos + Vector3(0, 1.3, 0), Vector2(3.2, 3.2), C_GOLD_WHITE)
			_anim(f2, 0.35, 0.5, 1.3, 1.0)
			var rays := _bill("light_rays", pos + Vector3(0, 1.3, 0), Vector2(5.0, 5.0), Color(1.0, 0.85, 0.6))
			_anim(rays, 0.6, 0.6, 1.1, 0.8, 0.8)
			_burst("spark", pos + Vector3(0, 1.3, 0), 18, C_GOLD_WHITE, 6.0, Vector3(0, -4, 0), 0.5, 0.2)
		&"arrow":
			_projectile("arrow_trail", params.get("from", pos), params.get("to", pos), Vector2(1.8, 0.25), Color(0.85, 0.97, 1.0), 0.15)
		&"slime_pop":
			var sp := _bill("slime_splash", pos + Vector3(0, 0.5, 0), Vector2(1.4, 1.4), C_SLIME, _rng.randf() * TAU)
			_anim(sp, 0.4, 0.5, 1.2, 0.9)
			_burst("soft_particle", pos + Vector3(0, 0.4, 0), 6, C_SLIME, 2.5, Vector3(0, -5, 0), 0.4, 0.15)
		&"unit_die":
			var sm := _bill("smoke", pos + Vector3(0, 1.0, 0), Vector2(2.2, 2.2), Color(0.85, 0.85, 0.9, 0.55), _rng.randf() * TAU, true)
			_anim(sm, 0.7, 0.6, 1.3, 0.6)
			_burst("soft_particle", pos + Vector3(0, 0.8, 0), 8, Color.WHITE, 1.5, Vector3(0, 2.0, 0), 0.6, 0.16)
		&"tower_shot":
			var magic: bool = bool(params.get("magic", false))
			_projectile("soft_particle" if magic else "spark", params.get("from", pos), params.get("to", pos), Vector2(0.9, 0.9),
				C_MAGIC if magic else Color.WHITE, 0.2)
		&"tower_hit":
			var sk := _bill("spark", pos + Vector3(0, 1.6, 0), Vector2(1.6, 1.6), Color.WHITE, _rng.randf() * TAU)
			_anim(sk, 0.2, 0.6, 1.1, 1.0)
			_burst("shard", pos + Vector3(0, 1.6, 0), 5, Color(1, 0.97, 0.9), 3.0, Vector3(0, -8, 0), 0.45, 0.16)
		&"tower_collapse":
			var f3 := _bill("flare", pos + Vector3(0, 2.0, 0), Vector2(5.0, 5.0), C_GOLD_WHITE)
			_anim(f3, 0.4, 0.5, 1.3, 1.0)
			var sm2 := _bill("smoke", pos + Vector3(0, 1.5, 0), Vector2(5.5, 5.5), Color(0.8, 0.78, 0.75, 0.7), 0.0, true)
			_anim(sm2, 1.2, 0.6, 1.4, 0.7)
			_burst("shard", pos + Vector3(0, 2.5, 0), 30, C_GOLD_WHITE, 6.0, Vector3(0, -12, 0), 0.9, 0.3)
			_burst("smoke", pos + Vector3(0, 1.0, 0), 10, Color(0.75, 0.72, 0.7, 0.6), 2.0, Vector3(0, 1.0, 0), 1.0, 0.9, true)
		&"main_collapse":
			var f4 := _bill("flare", pos + Vector3(0, 3.0, 0), Vector2(14.0, 14.0), C_GOLD_WHITE)
			_anim(f4, 0.5, 0.4, 1.4, 1.0)
			var r2 := _bill("light_rays", pos + Vector3(0, 3.0, 0), Vector2(16.0, 16.0), Color(1.0, 0.9, 0.65))
			_anim(r2, 1.4, 0.5, 1.2, 0.9, 0.6)
			_burst("shard", pos + Vector3(0, 3.0, 0), 60, C_GOLD_WHITE, 9.0, Vector3(0, -12, 0), 1.2, 0.45)
			_burst("smoke", pos + Vector3(0, 1.5, 0), 16, Color(0.8, 0.76, 0.7, 0.6), 3.0, Vector3(0, 1.0, 0), 1.4, 1.4, true)
		&"sudden_death":
			pass   # 画面周辺の縁取りと文字は BattleOverlay が出す（2D）
		_:
			push_warning("unknown vfx: %s" % id)


# ---------------------------------------------------------------- builders

static func _material(t: String, billboard: bool, dark: bool) -> ShaderMaterial:
	var key := "%s_%d_%d" % [t, int(billboard), int(dark)]
	if not _mat_cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = DARK_SHADER if dark else VFX_SHADER
		m.set_shader_parameter("tex", tex(t))
		m.set_shader_parameter("billboard", billboard)
		m.render_priority = 1
		_mat_cache[key] = m
	return _mat_cache[key]


func _mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(1, 1)
	return _quad


func _new_quad(t: String, pos: Vector3, size: Vector2, col: Color, billboard: bool, dark: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh()
	mi.material_override = _material(t, billboard, dark)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3(size.x, size.y, 1)
	add_child(mi)
	mi.set_instance_shader_parameter("tint", col)
	_active += 1
	mi.tree_exiting.connect(func() -> void: _active -= 1)
	return mi


func _bill(t: String, pos: Vector3, size: Vector2, col: Color, spin: float = 0.0, dark: bool = false) -> MeshInstance3D:
	var mi := _new_quad(t, pos, size, col, true, dark)
	mi.set_instance_shader_parameter("spin", spin)
	return mi


## 地面に平置き（size は直径 m）。
func _flat(t: String, pos: Vector3, size: float, col: Color) -> MeshInstance3D:
	var mi := _new_quad(t, pos, Vector2(size, size), col, false, false)
	mi.rotation = Vector3(-PI / 2.0, 0, 0)
	return mi


## 拡大しながら消える。spin_speed（rad/s）を与えると回る（平置きは Y 軸回り、ビルボードは画面内）。
func _anim(mi: MeshInstance3D, dur: float, s0: float, s1: float, a0: float, spin_speed: float = 0.0) -> void:
	var base := mi.scale
	var col: Color = mi.get_instance_shader_parameter("tint")
	var flat := mi.rotation.x != 0.0
	var spin0: float = 0.0 if flat else float(mi.get_instance_shader_parameter("spin"))
	var tw := mi.create_tween()
	tw.set_speed_scale(speed_scale)
	tw.tween_method(func(k: float) -> void:
		var s := lerpf(s0, s1, 1.0 - (1.0 - k) * (1.0 - k))
		mi.scale = Vector3(base.x * s, base.y * s, 1)
		var a := a0 * (1.0 - k * k)
		mi.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, col.a * a))
		if spin_speed != 0.0:
			if flat:
				mi.rotation = Vector3(-PI / 2.0, spin_speed * k * dur, 0)
			else:
				mi.set_instance_shader_parameter("spin", spin0 + spin_speed * k * dur), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)


## from → to へ dur 秒で飛ぶ（矢・タワーの弾）。画面上の向きに合わせて回す。
func _projectile(t: String, from: Vector3, to: Vector3, size: Vector2, col: Color, dur: float) -> void:
	var mi := _bill(t, from, size, col)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var a := cam.unproject_position(from)
		var b := cam.unproject_position(to)
		mi.set_instance_shader_parameter("spin", atan2(-(b.y - a.y), b.x - a.x))
	var tw := mi.create_tween()
	tw.set_speed_scale(speed_scale)
	tw.tween_property(mi, "position", to, dur)
	tw.tween_callback(mi.queue_free)


## 粒子（CPUParticles3D、一回だけ）。count は品質倍率を掛け、上限を超えるなら出さない。
func _burst(t: String, pos: Vector3, count: int, col: Color, vel: float, gravity: Vector3, life: float, size: float, dark: bool = false) -> void:
	var n := int(round(count * particle_scale))
	if n <= 0 or _particles + n > particle_cap:
		return
	var p := CPUParticles3D.new()
	p.mesh = _mesh()
	p.material_override = _particle_material(t, dark)
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = life
	p.speed_scale = speed_scale
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = vel * 0.5
	p.initial_velocity_max = vel
	p.gravity = gravity
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	p.color = col
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.position = pos
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	_particles += n
	_active += 1
	var tw := p.create_tween()
	tw.tween_interval(life / maxf(speed_scale, 0.01) + 0.1)
	tw.tween_callback(func() -> void:
		_particles -= n
		_active -= 1
		p.queue_free())


static func _particle_material(t: String, dark: bool) -> StandardMaterial3D:
	var key := "p_%s_%d" % [t, int(dark)]
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if dark else BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = tex(t)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		m.render_priority = 1
		_mat_cache[key] = m
	return _mat_cache[key]
