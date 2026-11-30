class_name UnitView
extends Node3D
## ユニット 1 体の表示（IMPLEMENTATION_PLAN §5.2）：Sprite3D（シートのセル切り出し）＋陣営色の縁取り＋足元の影＋HP バー。
## 位置は spawn / move / tp_* の軌跡（track）を時刻で補間する。シーク（リプレイ）にも同じ軌跡を使う。
## その上に「手続きのモーション層」を重ねる（表示のみ）：
##   降下（上から落ちて着地で潰れる）、歩きの跳ね・前のめり・向きの反転（カードが裏返るように）、
##   攻撃の溜め→踏み込み→戻り（atk の Tick に合わせる）、被弾の白飛び・ノックバック・潰れ、死亡の光の分解、待機の呼吸。
## シートの枚数・fps・セルの大きさは json（SpriteSheet）から読む。手続きの動きはシートの動きに重ねても破綻しない控えめな量にする。
## 3D 表示：assets/characters/<id>/rig.json に model があるユニットは、Sprite3D の代わりに UnitModel（膨らませたパーツの
## スキンメッシュ・トゥーン陰影）で描き、体ごと移動・攻撃の向きへ回す（ビルボードにしない）。モーションは UnitRig が持つ。

const SPRITE_SHADER := preload("res://view/battle/shaders/unit_sprite.gdshader")
const SHADOW_SHADER := preload("res://view/battle/shaders/blob_shadow.gdshader")
const BAR_SHADER := preload("res://view/battle/shaders/hp_bar.gdshader")

## 表示の寸法（m）。セル高・Y 方向の補正（俯角 50° の Y 軸ビルボードを wireframes と同じ見かけにする）。
const CELL_H := 4.4
const Y_COMP := 1.45
const BAR_W_RATIO := 0.55
const BAR_H := 0.16
const TPS := 20.0

## ユニットごとの動きの性格：[跳ねの高さ m, 歩幅の周期 Hz, 攻撃の型, 影の幅 m]
## 攻撃の型：heavy（重い踏み込み）/ quick（素早い突き）/ bounce（跳びかかり）/ shoot（引いて反動）/ cast（伸び上がって振り下ろす）
const STYLE := {
	&"guardian": [0.09, 2.9, &"heavy", 1.5],
	&"assassin": [0.12, 4.2, &"quick", 1.2],
	&"slime": [0.24, 2.6, &"bounce", 0.9],
	&"archer": [0.11, 3.4, &"shoot", 1.2],
	&"wizard": [0.10, 3.0, &"cast", 1.2],
	&"healer": [0.10, 3.0, &"cast", 1.2],
}
const DEFAULT_STYLE := [0.1, 3.2, &"quick", 1.2]
## シートの絵がもともと向いている画面上の左右（+1 = 右）。反転の基準。
const NATIVE_FACE := {&"front": 1.0, &"back": -1.0}
const DROP_H := 7.0
const DROP_TIME := 0.26
const ANTICIPATE := 3.0     # 溜め（Tick）
const STRIKE := 1.5         # 踏み込み（Tick）
const RECOVER := 6.0        # 戻り（Tick）
## 3D ユニットを真横に向けない（板に見えるため）：カメラの軸からこの角度までに収める（rad）
const MODEL_MAX_TURN := 0.7

static var _materials: Dictionary = {}
static var _bar_materials: Dictionary = {}
static var _bar_mesh: QuadMesh
static var _shadow_mat: ShaderMaterial
static var _shadow_mesh: QuadMesh
static var _noise: Texture2D

var uid: String = ""
var unit_id: StringName = &""
var side: int = 0
var def: UnitDef
var hp: int = 1
var max_hp: int = 1
var alive: bool = true
var front: bool = false          # true = 手前向きシート（_front）。視点の既定（陣営で決まる）
var sprite: Sprite3D
var bar: MeshInstance3D
var shadow: MeshInstance3D
var body: Node3D
## 味方同士の重なりを少しずらす表示用オフセット（m）
var jitter: Vector3 = Vector3.ZERO
## 着地したときに呼ぶ（BattleView が土煙を出す）
var on_land: Callable
## 画面の右が world の +x なら 1（S12 の相手視点で -1）
var cam_sign: float = 1.0

var _sheet: SpriteSheet
var _facing: StringName = &"back"
var _motion: StringName = &"idle"
var _motion_t: float = 0.0
var _oneshot: bool = false
var _base: StringName = &"idle"
var _frame: int = -1
var _flash: float = 0.0
var _hidden_tp: bool = false
var _style: Array = DEFAULT_STYLE

# 手続きモーションの状態
var _seed: float = 0.0
var _clock: float = 0.0
var _walk_phase: float = 0.0
var _move_w: float = 0.0
var _face: float = 1.0
var _face_dir: float = 1.0
var _lean: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _drop_wait: float = -1.0
var _drop_t: float = -1.0
var _land_t: float = 10.0
var _atk_tick: float = -1000.0
var _atk_dir: Vector3 = Vector3.ZERO
var _atk_style: StringName = &"quick"
var _kb: Vector3 = Vector3.ZERO
var _kb_t: float = 0.0
var _hit_sq: float = 0.0
var _dying: float = -1.0
var _want_front: bool = false
# 3D 表示（rig.json の model があるユニットだけ）
var model: UnitModel
var _rig: UnitRig
var _yaw: float = 0.0
var _yaw_dir: Vector3 = Vector3(0, 0, -1)
var _layer: StringName = &""     # 重ねがけ中のモーション（被弾）
var _layer_t: float = 0.0
var _layer_w: float = 1.0
var _bar_hot: float = 0.0        # 被弾直後は HP バーを出す（秒）
var _fade: float = 1.0           # 味方を隠しているときの不透明度（3D）
var _fade_target: float = 1.0
var _bar_block: bool = false     # HP バーが前列のバーと重なって隠れる
var marker: MeshInstance3D       # 足元の陣営マーカー（3D は常時）
static var _marker_mats: Dictionary = {}
static var _marker_mesh: QuadMesh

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
	_want_front = front_
	_style = STYLE.get(unit_id, DEFAULT_STYLE)
	var h := uid_.hash()
	_seed = float(absi(h) % 1000) / 1000.0
	jitter = Vector3((float(absi(h >> 3) % 100) / 100.0 - 0.5) * 0.24, 0, (float(absi(h >> 9) % 100) / 100.0 - 0.5) * 0.16)
	if sprite == null:
		body = Node3D.new()
		add_child(body)
		sprite = Sprite3D.new()
		sprite.centered = true
		sprite.region_enabled = true
		sprite.shaded = false
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(sprite)
		shadow = MeshInstance3D.new()
		if _shadow_mesh == null:
			_shadow_mesh = QuadMesh.new()
			_shadow_mesh.size = Vector2(1, 1)
			_shadow_mat = ShaderMaterial.new()
			_shadow_mat.shader = SHADOW_SHADER
			_shadow_mat.set_shader_parameter("tex", VfxLibrary.tex("blob_shadow"))
			_shadow_mat.render_priority = -1
		shadow.mesh = _shadow_mesh
		shadow.material_override = _shadow_mat
		shadow.rotation = Vector3(-PI / 2.0, 0, 0)
		shadow.position = Vector3(0, 0.05, 0)
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		bar = MeshInstance3D.new()
		if _bar_mesh == null:
			_bar_mesh = QuadMesh.new()
			_bar_mesh.size = Vector2(1, 1)
		bar.mesh = _bar_mesh
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
	_rig = UnitRig.of(unit_id)
	if _rig != null:
		if model == null:
			model = UnitModel.new()
			body.add_child(model)
		model.setup(_rig)
		model.set_team(TsColors.ALLY if side == 0 else TsColors.ENEMY)
		_yaw_dir = Vector3(0, 0, -1) if side == 0 else Vector3(0, 0, 1)
		_yaw = _model_yaw(_yaw_dir)
	if model != null:
		model.visible = _rig != null
	if _rig != null:
		if marker == null:
			marker = MeshInstance3D.new()
			if _marker_mesh == null:
				_marker_mesh = QuadMesh.new()
				_marker_mesh.size = Vector2(1, 1)
			marker.mesh = _marker_mesh
			marker.rotation = Vector3(-PI / 2.0, 0, 0)
			marker.position = Vector3(0, 0.06, 0)
			marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(marker)
		marker.material_override = _marker_material(side)
		var ms := (0.95 if unit_id == &"slime" else 1.5) * _rig.display_scale
		marker.scale = Vector3(ms, ms, 1)
	if marker != null:
		marker.visible = _rig != null
	_fade = 1.0
	_fade_target = 1.0
	_bar_block = false
	if model != null and _rig != null:
		model.set_fade(1.0)
	_facing = &""
	_apply_sheet()
	bar.material_override = _bar_material(side)
	bar.scale = Vector3(CELL_H * BAR_W_RATIO, BAR_H, 1)
	bar.position = Vector3(0, _bar_height(), 0)
	var sw: float = float(_style[3])
	shadow.scale = Vector3(sw, sw * 0.6, 1)
	alive = true
	_flash = 0.0
	_hidden_tp = false
	visible = true
	reset_fx()
	_update_bar()
	_oneshot = false
	_motion = &""
	play_base(&"idle")


## 演出の状態を全部戻す（シーク・再利用時）。
func reset_fx() -> void:
	_layer = &""
	_bar_hot = 0.0
	_drop_wait = -1.0
	_drop_t = -1.0
	_land_t = 10.0
	_atk_tick = -1000.0
	_kb = Vector3.ZERO
	_kb_t = 0.0
	_hit_sq = 0.0
	_dying = -1.0
	_flash = 0.0
	_move_w = 0.0
	_lean = 0.0
	_face_dir = 1.0
	_face = 1.0
	body.position = Vector3.ZERO
	sprite.scale = Vector3(1, Y_COMP, 1)
	sprite.visible = not _hidden_tp
	shadow.visible = not _hidden_tp
	sprite.set_instance_shader_parameter("flash", 0.0)
	sprite.set_instance_shader_parameter("alpha", 1.0)
	sprite.set_instance_shader_parameter("dissolve", 0.0)
	sprite.set_instance_shader_parameter("tint", Color(1, 1, 1, 0))
	sprite.set_instance_shader_parameter("flip", 1.0)
	sprite.set_instance_shader_parameter("skew", 0.0)
	shadow.set_instance_shader_parameter("strength", 0.55)
	if _rig != null:
		model.set_flash(0.0)
		model.set_dissolve(0.0)
		model.set_tint(Color(1, 1, 1, 0))


func _bar_height() -> float:
	if _rig != null:
		var cb := _cam_back()
		var pitch := atan2(cb.y, Vector2(cb.x, cb.z).length())
		return _rig.height_m * UnitModel.MODEL_SCALE * _rig.display_scale * UnitModel.y_comp(pitch) + 0.3
	return CELL_H * Y_COMP * (0.55 if unit_id == &"slime" else 0.82)


func _apply_sheet() -> void:
	var f: StringName = &"front" if _want_front else &"back"
	if f == _facing:
		return
	_facing = f
	if _rig != null:
		sprite.texture = null
		return
	_sheet = SpriteSheet.of(unit_id, f)
	sprite.texture = _sheet.texture
	sprite.pixel_size = CELL_H / float(maxi(1, _sheet.cell.y))
	sprite.offset = Vector2(0, _sheet.cell.y / 2.0)
	sprite.material_override = _material(_sheet.texture, side)
	_frame = -1
	_update_frame()


## 視点の切替（S12 の相手側視点）で既定の向きを入れ替える。
func set_front(f: bool) -> void:
	front = f
	_want_front = f
	_apply_sheet()


static func _material(tex: Texture2D, s: int) -> ShaderMaterial:
	var key := "%d_%d" % [tex.get_instance_id() if tex else 0, s]
	if not _materials.has(key):
		if _noise == null:
			_noise = VfxLibrary.tex("noise_tile")
		var m := ShaderMaterial.new()
		m.shader = SPRITE_SHADER
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("noise", _noise)
		m.set_shader_parameter("outline_color", TsColors.ALLY if s == 0 else TsColors.ENEMY)
		_materials[key] = m
	return _materials[key]


## 足元の陣営マーカー（陣営色の細い輪。前列の足元を常に読めるように）。
static func _marker_material(s: int) -> StandardMaterial3D:
	if not _marker_mats.has(s):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = VfxLibrary.tex("sigil_ring")
		var c: Color = TsColors.ALLY if s == 0 else TsColors.ENEMY
		m.albedo_color = Color(c.r, c.g, c.b, 0.7)
		m.render_priority = -1
		m.no_depth_test = false
		_marker_mats[s] = m
	return _marker_mats[s]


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


## t 付近の速度（world m / Tick。x 右、z 手前）。
func velocity_at(t: float) -> Vector3:
	var a := pos_at(maxf(0.0, t - 2.0))
	var b := pos_at(t + 2.0)
	var d := (b - a) / 4000.0
	return Vector3(d.x, 0, -d.y)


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
	# 重なりを減らす：残り 35% 以下か、直近に被弾したときだけ出す
	var hot := r <= 0.35 or _bar_hot > 0.0
	bar.visible = alive and hp < max_hp and hp > 0 and not _hidden_tp and hot and not _bar_block


func flash() -> void:
	_flash = 1.0


## 被弾の反応：白飛び＋ from（攻撃元の world 位置）から押される＋潰れ。power 1 = 通常、2 以上 = 大技。
func hit_react(from: Vector3, power: float = 1.0) -> void:
	_flash = 1.0
	var d := position - from
	d.y = 0.0
	if d.length() > 0.01:
		_kb = d.normalized() * 0.2 * minf(power, 2.5)
		_kb_t = 0.16
	_hit_sq = minf(1.0, 0.6 * power)
	_bar_hot = 0.6
	_update_bar()
	if _rig != null:
		_hit_sq *= 0.3
		if alive:
			# 軽・重の 2 段。上半身にだけ重ねる（足の接地や攻撃の姿勢は保つ）。後ろから当たったら前へのける
			var heavy := power >= 1.3 and _rig.has_motion(&"hit_heavy")   # 奥義（2.5）と大ダメージ（1.4）
			_layer = &"hit_heavy" if heavy else &"hit"
			_layer_t = 0.0
			var fwd := Vector3(sin(_yaw + _rig.face_yaw), 0, cos(_yaw + _rig.face_yaw))
			var push := d.normalized() if d.length() > 0.01 else -fwd
			var dd := push.dot(fwd)
			_layer_w = 1.0 if dd < 0.2 else -0.7


## 上から降ってくる（召喚）。delay 秒待ってから落ちる。
func drop_in(delay: float) -> void:
	if _rig != null:
		# 同時に出る個体の見た目のピークを 0・2・4 コマ（60fps）ずらす
		delay += [0.0, 0.033, 0.067][int(_seed * 3.0) % 3]
	_drop_wait = delay
	_drop_t = 0.0
	body.position = Vector3(0, DROP_H, 0)
	sprite.visible = false
	shadow.set_instance_shader_parameter("strength", 0.0)


## atk の Tick（at）に打撃が当たるように、溜め→踏み込み→戻りを予約する。target は標的の world 位置。
func queue_attack(at: float, target: Vector3) -> void:
	_atk_tick = at
	_atk_style = _style[2]
	var d := target - position
	d.y = 0.0
	_atk_dir = d.normalized() if d.length() > 0.01 else Vector3(0, 0, -1)
	if absf(d.x) > 0.05:
		_face_dir = signf(d.x) * cam_sign * NATIVE_FACE.get(_facing, 1.0)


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
	if not _has(name):
		return
	_motion = name
	_motion_t = 0.0
	_oneshot = true
	_frame = -1


func _resolve(m: StringName) -> StringName:
	match m:
		&"walk":
			if _has(&"walk"):
				return &"walk"
			if _has(&"run"):
				return &"run"
			if _has(&"move"):
				return &"move"
			return &"idle"
		&"victory":
			return &"victory" if _has(&"victory") else &"idle"
		_:
			return m if _has(m) else &"idle"


func _has(m: StringName) -> bool:
	if _rig != null:
		return _rig.has_motion(m)
	return _sheet != null and _sheet.has(m)


func _dur(m: StringName) -> float:
	if _rig != null:
		return _rig.motion_len(m)
	return _sheet.duration(m)


## 攻撃の予約を何 Tick 前に始めるか（打撃・発射のコマを hit の Tick に合わせる）。BattleView の先読み（8 Tick）以内。
static func attack_lead(unit: StringName, special: bool) -> float:
	var r := UnitRig.of(unit)
	if r == null:
		return ANTICIPATE
	var m: Dictionary = r.motions.get(String(attack_motion(unit, special)), {})
	if m.is_empty():
		return ANTICIPATE
	return clampf(float(m["impact"]) * TPS, 1.0, 8.0)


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
	_layer = &""
	_update_bar()
	play_once(&"death")
	_dying = 0.0
	_flash = 1.0


func set_dead_silent() -> void:
	alive = false
	_dying = -1.0
	visible = false
	_update_bar()


func set_tp_hidden(h: bool) -> void:
	if h == _hidden_tp:
		return
	_hidden_tp = h
	sprite.visible = not h and _drop_wait <= 0.0
	shadow.visible = not h
	_update_bar()


## 残像：今のコマを色付きで残し、life 秒で消す（アサシンの転移・踏み込み）。
func spawn_ghost(col: Color, life: float, offset: Vector3 = Vector3.ZERO) -> void:
	if not is_inside_tree() or not sprite.visible:
		return
	if _rig != null:
		var gm := UnitModel.new()
		get_parent().add_child(gm)
		gm.setup(_rig)
		gm.global_transform = model.global_transform
		gm.global_position += offset
		gm.pose(_motion, _motion_t)
		gm.set_team(TsColors.ALLY if side == 0 else TsColors.ENEMY)
		gm.set_tint(Color(col.r, col.g, col.b, 0.85))
		var tw0 := gm.create_tween()
		tw0.tween_method(func(a: float) -> void: gm.set_dissolve(a), 0.3, 1.0, life)
		tw0.tween_callback(gm.queue_free)
		return
	var g := Sprite3D.new()
	g.centered = true
	g.region_enabled = true
	g.region_rect = sprite.region_rect
	g.texture = sprite.texture
	g.pixel_size = sprite.pixel_size
	g.offset = sprite.offset
	g.material_override = sprite.material_override
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(g)
	g.global_position = sprite.global_position + offset
	g.scale = sprite.scale
	g.set_instance_shader_parameter("flip", _face)
	g.set_instance_shader_parameter("skew", _lean)
	g.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, 0.85))
	var tw := g.create_tween()
	tw.tween_method(func(a: float) -> void: g.set_instance_shader_parameter("alpha", a), 0.6, 0.0, life)
	tw.tween_callback(g.queue_free)


# ---------------------------------------------------------------- per-frame

## 配置プレビュー（S06）など、戦闘の時刻が無いとき。dt は実時間。
func tick(dt: float) -> void:
	animate(-1.0, dt, dt, Vector3.ZERO, false)


## t：戦闘の Tick（float、無いとき -1）。dt_anim：アニメ時間（再生速度込み）。dt_fx：演出の時間（実時間×控えめな速度倍率）。
## vel：world の速度（m / Tick）。moving：移動中か。
func animate(t: float, dt_anim: float, dt_fx: float, vel: Vector3, moving: bool) -> void:
	_clock += dt_fx
	_vel = vel
	# ---- 向き（左右の反転と、手前／奥のシート）
	var vx := vel.x * cam_sign
	var vz := vel.z * cam_sign
	if moving and alive:
		if absf(vx) > 0.004:
			_face_dir = signf(vx) * NATIVE_FACE.get(_facing, 1.0)
		if absf(vz) > absf(vx) * 0.8 and absf(vz) > 0.01:
			var want := vz > 0.0
			if want != _want_front:
				_want_front = want
				var old_native: float = NATIVE_FACE.get(_facing, 1.0)
				_apply_sheet()
				_face_dir *= old_native * NATIVE_FACE.get(_facing, 1.0)
				_face = _face_dir
	_face = move_toward(_face, _face_dir, dt_fx * 14.0)
	# ---- 歩き
	_move_w = move_toward(_move_w, 1.0 if (moving and alive) else 0.0, dt_fx * 6.0)
	var hop_h: float = _style[0]
	if _rig != null:
		hop_h *= 0.25     # 3D は歩きのモーション自体に上下動がある
	var freq: float = float(_style[1]) * (0.92 + _seed * 0.16)
	_walk_phase = fposmod(_walk_phase + dt_anim * freq, 1.0)
	var p := fposmod(_walk_phase + _seed, 1.0)
	var arc := sin(p * PI)
	var contact := pow(1.0 - arc, 6.0)
	var hop := arc * hop_h * _move_w
	var sy := 1.0 + (0.035 * arc - 0.07 * contact) * _move_w * (0.3 if _rig != null else 1.0)
	var lean_t := clampf(vx * 3.0, -1.0, 1.0) * 0.13 * _move_w
	# 待機の呼吸
	var breath := sin(_clock * 2.3 + _seed * TAU) * 0.018 * (1.0 - _move_w) * (0.0 if _rig != null else 1.0)
	sy += breath
	var off := Vector3(0, hop, 0)
	# ---- 攻撃（溜め→踏み込み→戻り）
	if t >= 0.0 and alive:
		var ph := t - _atk_tick
		if ph >= -ANTICIPATE and ph <= STRIKE + RECOVER:
			var a := _attack_pose(ph)
			off += _atk_dir * a.x + Vector3(0, a.y, 0)
			sy *= a.z
			lean_t += clampf(_atk_dir.x * cam_sign, -1, 1) * a.x * 0.35
	_lean = lerpf(_lean, lean_t, minf(1.0, dt_fx * 10.0))
	# ---- 被弾
	if _kb_t > 0.0:
		_kb_t = maxf(0.0, _kb_t - dt_fx)
		var k := _kb_t / 0.16
		off += _kb * k * k
	if _hit_sq > 0.0:
		sy *= 1.0 - 0.12 * _hit_sq
		_hit_sq = maxf(0.0, _hit_sq - dt_fx / 0.14)
	# ---- 降下と着地
	var shadow_k := 1.0
	if _drop_t >= 0.0:
		if _drop_wait > 0.0:
			_drop_wait -= dt_fx
			off.y += DROP_H
			shadow_k = 0.0
			if _drop_wait <= 0.0:
				sprite.visible = not _hidden_tp
		else:
			_drop_t += dt_fx
			var k2 := clampf(_drop_t / DROP_TIME, 0.0, 1.0)
			off.y += DROP_H * (1.0 - k2 * k2)
			sy *= 1.0 + 0.18 * k2 * (1.0 - k2) * 4.0 * 0.5
			shadow_k = k2
			if k2 >= 1.0:
				_drop_t = -1.0
				_land_t = 0.0
				if on_land.is_valid():
					on_land.call(self)
				if _rig != null and alive and _rig.has_motion(&"spawn"):
					play_once(&"spawn")
	if _land_t < 0.45:
		_land_t += dt_fx
		var k3 := _land_t / 0.45
		# 減衰する振動：最初に大きく潰れ、伸びて、落ち着く
		sy *= 1.0 - (0.0 if _rig != null else 0.38) * exp(-k3 * 5.0) * cos(k3 * 11.0)
	# ---- 死亡（白飛び→縦に伸びて光の粒にほどける）
	var alpha := 1.0
	var dis := 0.0
	if _dying >= 0.0:
		_dying += dt_fx
		var k4 := clampf((_dying - 0.06) / 0.38, 0.0, 1.0)
		dis = k4
		sy *= 1.0 + 0.25 * k4
		off.y += 0.35 * k4
		if _rig != null:
			# 3D：倒れるモーションを見せてから短く分解する
			k4 = clampf((_dying - 0.12) / 0.16, 0.0, 1.0)
			dis = k4
			sy = 1.0
			off.y = 0.0
		if _dying > (0.3 if _rig != null else 0.5):
			visible = false
			_dying = -1.0
	# ---- 反映
	var sx := 1.0 / sqrt(maxf(sy, 0.3))
	body.position = off
	sprite.scale = Vector3(sx, sy * Y_COMP, 1)
	sprite.set_instance_shader_parameter("flip", _face)
	sprite.set_instance_shader_parameter("skew", _lean)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt_fx / 0.1)
	sprite.set_instance_shader_parameter("flash", _flash)
	sprite.set_instance_shader_parameter("alpha", alpha)
	sprite.set_instance_shader_parameter("dissolve", dis)
	var air := clampf(off.y / 3.0, 0.0, 1.0)
	var sw: float = float(_style[3]) * (1.0 - air * 0.5) * (0.4 + shadow_k * 0.6)
	shadow.scale = Vector3(sw * sx, sw * 0.6, 1)
	shadow.set_instance_shader_parameter("strength", (0.36 if _rig != null else 0.55) * shadow_k * (1.0 - air * 0.6) * (1.0 - dis) * _hop_shadow())
	if _rig != null:
		_model_update(t, dt_fx, vel, moving, sx, sy, dis)
	# ---- シートのコマ（3D は骨のモーション）
	var rate := 1.0
	if _rig != null and not _oneshot and _motion != &"idle" and _motion != &"victory":
		# 歩幅と移動の速さを合わせる（足が地面を滑らないように）
		var foot: float = float(_rig.motions.get(String(_motion), {}).get("foot", 0.0)) * _rig.px_m * UnitModel.MODEL_SCALE * _rig.display_scale
		if foot > 0.0 and moving:
			rate = clampf(Vector2(vel.x, vel.z).length() * TPS / foot, 0.6, 1.8)
	_motion_t += dt_anim * rate
	if _oneshot and _motion_t >= _dur(_motion):
		if alive:
			_oneshot = false
			_motion = _base
			_motion_t = 0.0
		else:
			_motion_t = _dur(_motion) - 0.001
	_update_frame()


## スライムの跳ね：骨（body）が静止位置より上がった分だけ影を薄くする（頂点で 25% 薄く。MOTION_REVIEW_CR）。
func _hop_shadow() -> float:
	if unit_id != &"slime" or model == null or model.skel == null:
		return 1.0
	var sk: Skeleton3D = model.skel
	var idx := sk.find_bone("body")
	if idx < 0:
		return 1.0
	var lift := (sk.get_bone_global_pose(idx).origin.y - sk.get_bone_global_rest(idx).origin.y) * sk.global_transform.basis.y.length()
	var h := maxf(0.5, bar.position.y * 0.92)
	return 1.0 - 0.25 * clampf(lift / (0.14 * h), 0.0, 1.0)


## 3D：体の向き（移動・攻撃の方向へ回す。真横は避ける）・伸縮・シェーダー値。
func _model_update(t: float, dt_fx: float, vel: Vector3, moving: bool, sx: float, sy: float, dis: float) -> void:
	var want := _yaw_dir
	if t >= 0.0 and alive and t - _atk_tick >= -8.0 and t - _atk_tick <= STRIKE + RECOVER and _atk_dir.length() > 0.01:
		want = _atk_dir
	elif moving and alive and Vector2(vel.x, vel.z).length() > 0.002:
		want = Vector3(vel.x, 0, vel.z).normalized()
	_yaw_dir = want
	var target := _model_yaw(want)
	_yaw = lerp_angle(_yaw, target, minf(1.0, dt_fx * 9.0))
	model.place(_yaw, _cam_back(), Vector3(sx, sy, sx))
	model.visible = sprite.visible
	model.set_flash(_flash)
	model.set_dissolve(dis)
	if marker != null:
		marker.visible = alive and sprite.visible and _drop_wait <= 0.0
	# 隠している味方がいれば 70ms で 65% へ（view_pass が _fade_target を決める）
	if not is_equal_approx(_fade, _fade_target):
		_fade = move_toward(_fade, _fade_target, dt_fx * (0.35 / 0.07))
		model.set_fade(_fade)
	if _layer != &"":
		_layer_t += dt_fx
		if _layer_t >= _rig.motion_len(_layer):
			_layer = &""
	if _bar_hot > 0.0:
		_bar_hot -= dt_fx
		if _bar_hot <= 0.0:
			_update_bar()


## カメラの basis.z（カメラの方へ向かう単位ベクトル）。カメラが無いときは戦闘カメラの既定の俯角。
func _cam_back() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		var p := deg_to_rad(BattleCamera.PITCH)
		return Vector3(0, sin(p), cos(p))
	return cam.global_transform.basis.z


## カメラの方を向く水平の単位ベクトル。
func _cam_axis() -> Vector3:
	var axis := _cam_back()
	axis.y = 0.0
	return axis.normalized() if axis.length() > 0.01 else Vector3(0, 0, 1)


## 向き dir（world xz）へ回す角度。カメラの軸から MODEL_MAX_TURN を超えて横を向かないように丸める。
func _model_yaw(dir: Vector3) -> float:
	var axis := _cam_axis()
	var a := atan2(dir.x, dir.z)
	var ac := atan2(axis.x, axis.z)
	var rel := wrapf(a - ac, -PI, PI)
	# 手前向き（rel≈0）か奥向き（rel≈±PI）のどちらか近い方を基準に、横向きを抑える
	if absf(rel) <= PI * 0.5:
		rel = clampf(rel, -MODEL_MAX_TURN, MODEL_MAX_TURN)
	else:
		var back := wrapf(rel - PI, -PI, PI)
		back = clampf(back, -MODEL_MAX_TURN, MODEL_MAX_TURN)
		rel = back + PI
	return ac + rel - _rig.face_yaw


## 攻撃の姿勢：x = 標的方向への移動（m）、y = 上下（m）、z = 縦の伸縮倍率。ph は打撃の Tick からの経過（負＝溜め中）。
func _attack_pose(ph: float) -> Vector3:
	var amt := {&"heavy": [0.16, 0.5], &"quick": [0.1, 0.42], &"bounce": [0.08, 0.38], &"shoot": [0.12, -0.18], &"cast": [0.05, 0.0]}
	var a: Array = amt.get(_atk_style, [0.1, 0.4])
	var back: float = a[0]
	var lunge: float = a[1]
	if ph < 0.0:
		var k := (ph + ANTICIPATE) / ANTICIPATE
		var e := k * k
		match _atk_style:
			&"cast":
				return Vector3(-back * e, 0.22 * e, 1.0 + 0.1 * e)
			&"bounce":
				return Vector3(-back * e, 0.0, 1.0 - 0.22 * e)
			_:
				return Vector3(-back * e, 0.0, 1.0 - 0.1 * e)
	if ph < STRIKE:
		var k2 := ph / STRIKE
		var e2 := 1.0 - (1.0 - k2) * (1.0 - k2)
		match _atk_style:
			&"cast":
				return Vector3(0.0, 0.22 * (1.0 - e2), 1.0 - 0.14 * e2)
			&"bounce":
				return Vector3(lerpf(-back, lunge, e2), 0.35 * sin(k2 * PI), 1.0 + 0.2 * e2)
			&"shoot":
				return Vector3(lerpf(-back, lunge, e2), 0.0, 1.0 + 0.03 * e2)
			_:
				return Vector3(lerpf(-back, lunge, e2), 0.0, 1.0 + 0.08 * e2)
	var k3 := clampf((ph - STRIKE) / RECOVER, 0.0, 1.0)
	var e3 := (1.0 - k3) * (1.0 - k3)
	match _atk_style:
		&"cast":
			return Vector3(0.0, 0.0, 1.0 - 0.14 * e3)
		_:
			return Vector3(lunge * e3, 0.0, 1.0 + 0.05 * e3)


func _update_frame() -> void:
	if _rig != null:
		var tt := _motion_t
		if not _oneshot:
			# 個体ごとに周期の 0〜25% ずらして足運びが揃いすぎないように
			tt += _seed * 0.25 * _dur(_motion)
		model.pose(_motion, tt, _layer, _layer_t, _layer_w)
		return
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



# ---------------------------------------------------------------- 画面上の重なり（BATTLE_REVIEW_CR_3 #1）

## 全ユニットの画面上の重なりを 1 フレームに 1 回まとめて決める（BattleView から呼ぶ）。
## ・同じ陣営のモデルが前列の味方の胴を 35% 以上隠したら、隠している側（カメラに近い方）を 65% の不透明度へ。
## ・HP バーが重なったら前列（敵陣に近い方）のバーを優先し、後ろのバーを隠す。
static func view_pass(units: Array, cam: Camera3D) -> void:
	if cam == null:
		return
	var list: Array = []
	for u: UnitView in units:
		if u._rig == null or not u.visible or not u.alive or u._hidden_tp:
			if u._rig != null:
				u._fade_target = 1.0
			continue
		var h := u._bar_height() - 0.3
		var foot := cam.unproject_position(u.global_position)
		var top := cam.unproject_position(u.global_position + Vector3(0, h, 0))
		var hp := absf(foot.y - top.y)
		var w := hp * 0.42
		var full := Rect2(foot.x - w * 0.5, top.y, w, hp)
		var torso := Rect2(foot.x - w * 0.3, top.y + hp * 0.3, w * 0.6, hp * 0.35)
		var bar_c := cam.unproject_position(u.bar.global_position)
		var bw := hp * 0.5
		var bar := Rect2(bar_c.x - bw * 0.5, bar_c.y - 4.0, bw, 8.0)
		var depth := cam.global_transform.basis.z.dot(u.global_position - cam.global_position)   # 大きいほどカメラに近い（負の値）
		var adv := -u.global_position.z if u.side == 0 else u.global_position.z               # 敵陣へ進んでいる量
		list.append([u, full, torso, bar, depth, adv])
	for e: Array in list:
		(e[0] as UnitView)._fade_target = 1.0
	for a: Array in list:
		var ta: Rect2 = a[2]
		var area := ta.get_area()
		if area <= 0.0:
			continue
		for b: Array in list:
			if a == b or (a[0] as UnitView).side != (b[0] as UnitView).side:
				continue
			if float(b[4]) <= float(a[4]):
				continue   # b がカメラから遠い（隠していない）
			var ov := (b[1] as Rect2).intersection(ta).get_area()
			if ov / area >= 0.35:
				(b[0] as UnitView)._fade_target = 0.65
	# HP バー：見えているバー同士が重なったら前列を残す
	var shown: Array = []
	for e: Array in list:
		var u: UnitView = e[0]
		var was := u._bar_block
		u._bar_block = false
		if was:
			u._update_bar()
		if u.bar.visible:
			shown.append(e)
	shown.sort_custom(func(x: Array, y: Array) -> bool: return float(x[5]) > float(y[5]))
	var kept: Array[Rect2] = []
	for e: Array in shown:
		var r: Rect2 = e[3]
		var hit := false
		for k: Rect2 in kept:
			if k.intersects(r):
				hit = true
				break
		if hit:
			var u2: UnitView = e[0]
			u2._bar_block = true
			u2._update_bar()
		else:
			kept.append(r)
