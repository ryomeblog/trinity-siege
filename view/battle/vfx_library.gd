class_name VfxLibrary
extends Node3D
## VFX（IMPLEMENTATION_PLAN §5.6）。テクスチャは codex で生成した白基調の画像（assets/vfx/fx/）、色と明るさはシェーダーで乗せる。
## FF 風の 4 層構成：閃光（starburst / flare）→ 本体（斬撃・魔法陣・光柱）→ 粒子（火花・光の粒・破片）→ 残光（リング・亀裂）。
## 明るさ（energy）を 1 より大きくした部分は WorldEnvironment のグローで光る。
## spawn(id, pos, params) で生成し、終わったら自動で消える。粒子数は Settings.particle_scale() 倍。表示のみ（判定に影響しない）。

const VFX_SHADER := preload("res://view/battle/shaders/vfx.gdshader")
const DARK_SHADER := preload("res://view/battle/shaders/vfx_dark.gdshader")

## §5.6 の VFX 一覧。
const VFX_IDS: Array[StringName] = [&"spawn_circle", &"spawn_land", &"knight_slash", &"assassin_slash", &"slime_hit",
	&"wizard_cast", &"wizard_meteor", &"wizard_impact", &"arrow", &"arrow_hit", &"heal_charge", &"heal_pillar",
	&"assassin_tp", &"assassin_special", &"unit_die", &"slime_pop", &"tower_charge", &"tower_shot", &"main_beam",
	&"tower_hit", &"tower_collapse", &"main_collapse", &"sudden_death", &"sudden_strike", &"release_flash", &"impact_flash"]

## イベント種別 → VFX と SE（§5.6 の表を定数化。T-VIEW-1 で照合）。
## move はモーション（walk）のみ、end は勝利側の victory モーションのみで、VFX・SE は持たない（"motion" に記す）。
const EVENT_MAP := {
	&"spawn": {"vfx": [&"spawn_circle", &"spawn_land"], "se": [&"ui_place"]},
	&"move": {"vfx": [], "se": [], "motion": &"walk"},
	&"atk": {"vfx": [&"wizard_cast", &"wizard_meteor", &"arrow", &"heal_charge", &"tower_charge", &"tower_shot", &"main_beam", &"release_flash"],
		"se": [&"sw_knight_attack", &"sw_slime_attack", &"sw_wizard_cast", &"sw_arrow_shot", &"tw_shot_phys", &"tw_shot_magic"]},
	&"hit": {"vfx": [&"knight_slash", &"assassin_slash", &"slime_hit", &"wizard_impact", &"arrow_hit", &"tower_hit",
		&"assassin_special", &"sudden_strike", &"impact_flash"],
		"se": [&"sw_wizard_impact", &"sw_arrow_hit", &"hit_tower", &"sw_assassin_special", &"cutin_whoosh"]},
	&"heal": {"vfx": [&"heal_pillar"], "se": [&"sw_heal"]},
	&"tp_out": {"vfx": [&"assassin_tp"], "se": [&"sw_assassin_tp_out"]},
	&"tp_in": {"vfx": [&"assassin_tp"], "se": [&"sw_assassin_tp_in"]},
	&"die": {"vfx": [&"slime_pop", &"unit_die"], "se": [&"sw_slime_pop", &"sw_unit_die"]},
	&"tower_down": {"vfx": [&"tower_collapse", &"main_collapse"], "se": [&"tw_collapse", &"main_collapse"]},
	&"sudden": {"vfx": [&"sudden_death"], "se": [&"sudden_death"]},
	&"end": {"vfx": [], "se": [], "motion": &"victory"},
}

## ユニットごとの近接攻撃 SE。
const MELEE_SE := {&"guardian": &"sw_knight_attack", &"assassin": &"sw_knight_attack", &"slime": &"sw_slime_attack"}

const C_WHITE_GOLD := Color(1.0, 0.93, 0.78)
const C_GOLD := Color("#E8C77A")
const C_GOLD_WHITE := Color(1.0, 0.9, 0.65)
const C_MAGIC := Color("#9B7BFF")
const C_MAGIC_HOT := Color(0.78, 0.62, 1.0)
const C_HEAL := Color("#69DCA8")
const C_CRIMSON := Color("#FF3D5E")
## 近接の着弾の火花（暖色。回復の緑の上昇粒子と見分ける。BATTLE_REVIEW_CR_3 #5）
const C_WARM := Color(1.0, 0.72, 0.38)
const C_SLIME := Color(0.45, 0.8, 1.0)
const C_ALLY := Color("#64D8F5")
const C_ENEMY := Color("#FA7891")

## 同時に出す VFX の上限（超えたら軽いものから省く）と粒子の上限（品質別、§5.6）。
const MAX_ACTIVE := 220
const PARTICLE_CAP := {"high": 10000, "standard": 4000, "low": 1500}
const LIGHT_IDS: Array[StringName] = [&"knight_slash", &"assassin_slash", &"slime_hit", &"arrow", &"arrow_hit", &"tower_shot",
	&"tower_hit", &"unit_die", &"tower_charge", &"spawn_land", &"heal_charge", &"release_flash", &"impact_flash"]

var particle_scale: float = 1.0
var particle_cap: int = 10000
var speed_scale: float = 1.0
## 画面上の向きの計算に使うカメラ（BattleView が設定する）
var cam: Camera3D

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _quad: QuadMesh

var _active: int = 0
var _particles: int = 0
var _rng := RandomNumberGenerator.new()   # 表示専用（判定に使わない）


static func tex(n: String) -> Texture2D:
	if not _tex_cache.has(n):
		var p := "res://assets/vfx/fx/%s.png" % n
		_tex_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[n]


static func has_vfx(id: StringName) -> bool:
	return VFX_IDS.has(id)


static func side_color(side: int) -> Color:
	return C_ALLY if side == 0 else C_ENEMY


func configure(quality: String, scale: float) -> void:
	particle_scale = scale
	particle_cap = int(PARTICLE_CAP.get(quality, 10000))


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_active = 0
	_particles = 0


## pos：world 座標（足元）。params：from / to（Vector3）、dur（秒、飛翔時間）、angle（画面上の向き rad）、magic（bool）、
## side（int）、big（bool）、kind（StringName）。
func spawn(id: StringName, pos: Vector3, params: Dictionary = {}) -> void:
	if id in LIGHT_IDS and _active > MAX_ACTIVE:
		return
	var side: int = int(params.get("side", 0))
	var ang: float = float(params.get("angle", 0.0))
	match id:
		&"spawn_circle":
			# 開戦：召喚組の足元に陣営紋が短く灯る（DESIGN_REVIEW_CR：部隊を覆う大きな光柱は使わない）
			var sc0 := side_color(side)
			var c := _flat("faction_sigil", pos + Vector3(0, 0.06, 0), 2.6, sc0.lightened(0.2), 2.0)
			c.rotation.y = 0.0 if side == 0 else PI
			_fx(c, 0.9, 0.7, 1.0, 1.0, 0.0, 0.0, 1.0, 0.12)
			var r := _flat("sigil_ring", pos + Vector3(0, 0.07, 0), 3.0, sc0, 1.6)
			_fx(r, 0.7, 0.5, 1.05, 1.0, 1.5)
			_burst("sparkle", pos + Vector3(0, 0.3, 0), 8, sc0.lightened(0.4), 1.2, Vector3(0, 2.0, 0), 0.7, 0.22, 1.8, 1.4)
		&"spawn_land":
			# 着地：足元に陣営色の輪が一瞬光る（MOTION_REVIEW_CR「出現」）＋白い衝撃の輪＋土煙
			var tc := side_color(side)
			var team := _flat("sigil_ring", pos + Vector3(0, 0.075, 0), 1.7, tc.lightened(0.2), 2.4)
			_fx(team, 0.28, 0.7, 1.05, 1.0, 0.0, 0.0, 1.5)
			var ring := _flat("shock_ring", pos + Vector3(0, 0.07, 0), 2.0, Color(1, 1, 1, 0.7), 1.4)
			_fx(ring, 0.3, 0.25, 1.0, 1.0)
			_ground_burst("dust_puff", pos + Vector3(0, 0.25, 0), 7, Color(0.85, 0.82, 0.75, 0.5), 2.6, 0.5, 0.75)
		&"knight_slash":
			# 白金の重い斬撃：残像の弧 3 枚＋地面の亀裂＋火花＋閃光
			var tint := C_WHITE_GOLD
			for i in 3:
				var s := _bill("slash_heavy", pos + Vector3(0, 1.3, 0), Vector2(3.0, 3.0) * (1.0 - i * 0.06),
					Color(tint.r, tint.g, tint.b, 1.0 - i * 0.3), ang - 0.6 - i * 0.32, 2.8 - i * 0.7)
				_fx(s, 0.26 + i * 0.04, 0.8, 1.12, 1.0, -2.5, i * 0.025)
			var cr := _flat("ground_crack", pos + Vector3(0, 0.06, 0), 2.0, C_GOLD_WHITE, 2.2)
			_fx(cr, 0.7, 0.85, 1.0, 1.0, 0.0, 0.05, 2.0)
			_star(pos + Vector3(0, 1.2, 0), 1.6, C_WHITE_GOLD, 0.14)
			_burst("spark", pos + Vector3(0, 1.2, 0), 10, C_WARM, 6.0, Vector3(0, -9, 0), 0.35, 0.32, 2.5)
		&"assassin_slash":
			var s2 := _bill("slash_heavy", pos + Vector3(0, 1.2, 0), Vector2(2.2, 2.2), C_CRIMSON, ang + _rng.randf_range(-0.6, 0.6), 2.6)
			_fx(s2, 0.2, 0.7, 1.15, 1.0, 3.0)
			_burst("spark", pos + Vector3(0, 1.1, 0), 6, C_CRIMSON, 5.0, Vector3(0, -8, 0), 0.3, 0.26, 2.2)
		&"slime_hit":
			var sp := _bill("splat", pos + Vector3(0, 0.9, 0), Vector2(1.3, 1.3), C_SLIME, _rng.randf() * TAU, 1.8)
			_fx(sp, 0.25, 0.5, 1.15, 1.0)
			_burst("glow_dot", pos + Vector3(0, 0.9, 0), 4, C_SLIME, 3.0, Vector3(0, -9, 0), 0.35, 0.2, 1.8)
		&"wizard_cast":
			var wc := _flat("magic_circle", pos + Vector3(0, 0.07, 0), 2.4, C_MAGIC, 2.4)
			_fx(wc, 0.7, 0.4, 1.0, 1.0, 3.0)
			var rt := _bill("sigil_ring", pos + Vector3(0, 3.2, 0), Vector2(1.2, 1.2), C_MAGIC_HOT, 0.0, 2.5)
			_fx(rt, 0.5, 0.3, 1.1, 1.0, 4.0)
			_burst("glow_dot", pos + Vector3(0, 0.2, 0), 10, C_MAGIC_HOT, 1.2, Vector3(0, 4.0, 0), 0.6, 0.22, 2.5)
		&"wizard_meteor":
			var to: Vector3 = params.get("to", pos)
			var from: Vector3 = to + Vector3(-2.5, 8.0, -1.5)
			var dur: float = float(params.get("dur", 0.2))
			var orb := _bill("arcane_orb", from, Vector2(2.2, 2.2), C_MAGIC_HOT, 0.0, 3.0)
			_fly(orb, from, to + Vector3(0, 0.6, 0), dur)
			var halo := _bill("glow_dot", from, Vector2(2.8, 2.8), C_MAGIC, 0.0, 1.6)
			_fly(halo, from, to + Vector3(0, 0.6, 0), dur)
			# 着弾地点の予兆（範囲 1.8m）
			var pre := _flat("magic_circle", to + Vector3(0, 0.08, 0), 3.6, C_MAGIC, 1.4)
			_fx(pre, dur + 0.05, 0.6, 1.0, 0.8, 4.0, 0.0, 1.0, 0.0, true)
		&"wizard_impact":
			# 範囲を示す魔法陣（半径 1.8m ＝直径 3.6m）＋衝撃波＋閃光＋光の粒
			var wi := _flat("magic_circle", pos + Vector3(0, 0.08, 0), 3.6, C_MAGIC, 2.6)
			_fx(wi, 0.75, 0.9, 1.0, 1.0, 1.5)
			var ring2 := _flat("shock_ring", pos + Vector3(0, 0.1, 0), 4.2, C_MAGIC_HOT, 2.5)
			_fx(ring2, 0.4, 0.15, 1.0, 1.0)
			var cr2 := _flat("ground_crack", pos + Vector3(0, 0.07, 0), 3.0, C_MAGIC_HOT, 2.0)
			_fx(cr2, 0.8, 0.9, 1.0, 1.0, 0.0, 0.0, 2.0)
			var col2 := _bill("light_column", pos + Vector3(0, 2.2, 0), Vector2(2.4, 5.0), C_MAGIC_HOT, 0.0, 2.2)
			_fx(col2, 0.35, 0.6, 1.0, 1.0, 0.0, 0.0, 1.0, 0.5)
			_star(pos + Vector3(0, 1.0, 0), 3.2, C_MAGIC_HOT, 0.2)
			_burst("glow_dot", pos + Vector3(0, 0.6, 0), 22, C_MAGIC_HOT, 5.0, Vector3(0, 1.5, 0), 0.7, 0.3, 2.6, 0.6)
		&"arrow":
			var from2: Vector3 = params.get("from", pos)
			var to2: Vector3 = params.get("to", pos)
			var dur2: float = float(params.get("dur", 0.15))
			var arc: float = float(params.get("arc", 0.0))
			if arc > 0.0:
				_sky_arrow(from2, to2, dur2, arc)
				return
			_trail(from2, to2, 0.14, Color(0.75, 0.95, 1.0), 0.12)
			var ar := _bill("arrow_bolt", from2, Vector2(2.0, 0.5), Color(0.75, 0.95, 1.0), _screen_angle(from2, to2), 3.0)
			_fly(ar, from2, to2, dur2)
			var sk := _bill("sparkle", from2, Vector2(0.9, 0.9), C_ALLY, 0.0, 2.5)
			_fx(sk, 0.15, 0.6, 1.2, 1.0)
		&"arrow_hit":
			_star(pos + Vector3(0, 1.1, 0), 1.2, Color(0.7, 0.95, 1.0), 0.12)
			_burst("spark", pos + Vector3(0, 1.1, 0), 4, Color(0.8, 0.95, 1.0), 4.0, Vector3(0, -8, 0), 0.25, 0.22, 2.2)
		&"heal_charge":
			var g := _bill("glow_dot", pos, Vector2(0.55, 0.55), C_HEAL, 0.0, 1.0)
			_fx(g, 0.15, 0.5, 1.0, 0.45)
		&"heal_pillar":
			# 足元のパルス 1 回・150ms、最大径は画面上のユニット全高の 0.55 倍、ピーク不透明度 35%（BATTLE_REVIEW_CR_3 #5）
			var diameter := float(params.get("height", 3.0)) * cos(deg_to_rad(BattleCamera.PITCH)) * 0.55
			var pool := _flat("sigil_ring", pos + Vector3(0, 0.06, 0), diameter, C_HEAL, 1.0)
			_fx(pool, 0.15, 0.45, 1.0, 0.35)
			_burst("glow_dot", pos + Vector3(0, 0.15, 0), 4, C_HEAL, 0.55, Vector3(0, 2.5, 0), 0.24, 0.12, 1.0, 0.55)
		&"assassin_tp":
			var m := _bill("mist", pos + Vector3(0, 1.2, 0), Vector2(3.0, 3.0), Color(0.1, 0.01, 0.05, 0.9), _rng.randf() * TAU, 1.0, true)
			_fx(m, 0.55, 0.6, 1.3, 1.0, 1.5)
			var m2 := _bill("mist", pos + Vector3(0, 1.0, 0), Vector2(2.4, 2.4), C_CRIMSON, _rng.randf() * TAU, 1.2)
			_fx(m2, 0.45, 0.5, 1.2, 0.8, -2.0)
			_burst("spark", pos + Vector3(0, 1.0, 0), 10, C_CRIMSON, 3.5, Vector3(0, 0.5, 0), 0.45, 0.25, 2.4)
		&"assassin_special":
			_star(pos + Vector3(0, 1.3, 0), 4.0, C_GOLD_WHITE, 0.22)
			var x1 := _bill("cross_slash", pos + Vector3(0, 1.3, 0), Vector2(4.6, 4.6), C_CRIMSON, 0.0, 3.2)
			_fx(x1, 0.45, 0.55, 1.15, 1.0)
			var x2 := _bill("cross_slash", pos + Vector3(0, 1.3, 0), Vector2(3.6, 3.6), C_GOLD_WHITE, 0.35, 2.8)
			_fx(x2, 0.38, 0.5, 1.1, 1.0, 0.0, 0.04)
			var rays := _bill("light_rays", pos + Vector3(0, 1.3, 0), Vector2(6.0, 6.0), Color(1.0, 0.55, 0.5), 0.0, 1.6)
			_fx(rays, 0.6, 0.6, 1.15, 0.9, 0.8)
			var cr3 := _flat("ground_crack", pos + Vector3(0, 0.07, 0), 2.6, C_CRIMSON, 2.2)
			_fx(cr3, 0.9, 0.9, 1.0, 1.0, 0.0, 0.0, 2.0)
			_burst("light_shard", pos + Vector3(0, 1.3, 0), 16, C_GOLD_WHITE, 7.0, Vector3(0, -6, 0), 0.6, 0.35, 2.5)
		&"unit_die":
			var sc := side_color(side)
			_star(pos + Vector3(0, 1.0, 0), 1.8, Color(1, 1, 1), 0.12)
			_burst("light_shard", pos + Vector3(0, 1.0, 0), 12, sc.lightened(0.35), 5.0, Vector3(0, -5, 0), 0.6, 0.3, 2.4)
			_burst("glow_dot", pos + Vector3(0, 0.8, 0), 8, sc.lightened(0.5), 1.5, Vector3(0, 2.5, 0), 0.8, 0.2, 2.0)
			var wisp := _bill("soul_wisp", pos + Vector3(0, 1.0, 0), Vector2(0.9, 1.2), sc.lightened(0.55), 0.0, 2.2)
			_rise(wisp, 2.6, 1.0)
			_ground_burst("dust_puff", pos + Vector3(0, 0.2, 0), 4, Color(0.8, 0.8, 0.85, 0.4), 1.6, 0.4, 0.6)
		&"slime_pop":
			var sp2 := _bill("splat", pos + Vector3(0, 0.5, 0), Vector2(1.6, 1.6), C_SLIME, _rng.randf() * TAU, 2.0)
			_fx(sp2, 0.4, 0.4, 1.2, 1.0)
			_burst("glow_dot", pos + Vector3(0, 0.5, 0), 8, C_SLIME, 3.5, Vector3(0, -9, 0), 0.45, 0.24, 2.0)
			var w2 := _bill("soul_wisp", pos + Vector3(0, 0.6, 0), Vector2(0.6, 0.8), C_SLIME.lightened(0.4), 0.0, 1.8)
			_rise(w2, 1.6, 0.7)
		&"tower_charge":
			var sc2 := side_color(side)
			var dur3: float = float(params.get("dur", 0.15))
			var ch := _bill("glow_dot", pos, Vector2(2.4, 2.4), sc2.lightened(0.4), 0.0, 2.6)
			_fx(ch, dur3 + 0.05, 0.3, 1.1, 1.0, 0.0, 0.0, 1.0, 0.0, true)
			var rt3 := _bill("sigil_ring", pos, Vector2(1.8, 1.8), sc2.lightened(0.3), 0.0, 2.2)
			_fx(rt3, dur3 + 0.05, 1.2, 0.6, 1.0, 6.0, 0.0, 1.0, 0.0, true)
		&"tower_shot":
			var sc3 := side_color(side)
			var from3: Vector3 = params.get("from", pos)
			var to3: Vector3 = params.get("to", pos)
			var dur4: float = float(params.get("dur", 0.15))
			var a3 := _screen_angle(from3, to3)
			if bool(params.get("burst", false)):
				for i in 3:
					var offset := Vector3(0, float(i - 1) * 0.26, 0)
					var pellet := _bill("arrow_bolt", from3 + offset, Vector2(0.9, 0.28), sc3.lightened(0.35), a3, 2.4)
					_fly(pellet, from3 + offset, to3 + offset * 0.3, dur4 * (0.7 + 0.15 * i))
			else:
				# サイド塔：単発の長い軌跡（発射元から着弾先まで一度に見せる）
				_trail(from3, to3, 0.32, sc3.lightened(0.35), 0.2)
				var bolt := _bill("arrow_bolt", from3, Vector2(2.6, 0.75), sc3.lightened(0.45), a3, 3.2)
				_fly(bolt, from3, to3, dur4)
			_star(from3, 1.6, sc3.lightened(0.5), 0.1)
		&"main_beam":
			# 裁きの光：コア→標的の光線＋天からの光柱＋足元の魔法陣
			var sc4 := side_color(side)
			var from4: Vector3 = params.get("from", pos)
			var to4: Vector3 = params.get("to", pos)
			var beam := _beam(from4, to4, 0.9, Color(1.0, 0.93, 0.75), 3.0)
			_fx(beam, 0.3, 1.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0, false, true)
			var col3 := _bill("light_column", to4 + Vector3(0, 4.0, 0), Vector2(1.8, 9.0), C_GOLD_WHITE, 0.0, 2.6)
			_fx(col3, 0.4, 0.6, 1.0, 1.0, 0.0, 0.0, 1.0, 0.5)
			var mc := _flat("magic_circle", Vector3(to4.x, 0.08, to4.z), 2.2, sc4.lightened(0.3), 2.2)
			_fx(mc, 0.5, 1.2, 0.9, 1.0, 3.0)
			_star(to4 + Vector3(0, 1.0, 0), 2.2, C_GOLD_WHITE, 0.15)
			_burst("light_shard", to4 + Vector3(0, 1.0, 0), 8, C_GOLD_WHITE, 4.5, Vector3(0, -7, 0), 0.45, 0.28, 2.4)
		&"tower_hit":
			_star(pos + Vector3(0, 1.8, 0), 1.5, Color(1, 0.97, 0.9), 0.1)
			_burst("spark", pos + Vector3(0, 1.8, 0), 6, Color(1, 0.95, 0.85), 5.0, Vector3(0, -9, 0), 0.35, 0.28, 2.2)
			if bool(params.get("big", false)):   # 破片は重い一撃だけ（スライムの連打で石が舞い続けないように）
				_debris(pos + Vector3(0, 1.8, 0), 3, 3.0, 0.22, 0.6)
		&"tower_collapse", &"main_collapse":
			# 崩壊（BATTLE_REVIEW_CR_3 #6）：80ms の閃光 → 上部が 300ms で落ちる（TowerView）→ 落ち切った瞬間に
			# リング 1 本（台座径の 1.4 倍まで）・主要な破片 5〜7 個・煙。光の柱は弱く短く。
			var big: bool = id == &"main_collapse"
			var base_d: float = float(params.get("base", 5.2 if big else 3.4))
			var k: float = 1.4 if big else 1.0
			var d0 := TowerView.TOP_FALL
			_star(pos + Vector3(0, 2.0 * k, 0), 3.0 * k, C_GOLD_WHITE, TowerView.FLASH_TIME)
			_burst("spark", pos + Vector3(0, 2.0 * k, 0), int(8 * k), C_WARM, 3.0, Vector3(0, -6, 0), 0.4, 0.3, 2.0)
			var sw := _flat("shock_ring", pos + Vector3(0, 0.12, 0), base_d * 1.4, C_GOLD_WHITE, 1.8)
			_fx(sw, 0.45, 0.4, 1.0, 1.0, 0.0, d0)
			var pil := _bill("light_column", pos + Vector3(0, 4.0 * k, 0), Vector2(1.6 * k, 9.0 * k), C_GOLD_WHITE, 0.0, 1.3)
			_fx(pil, 0.5, 0.6, 1.0, 0.5, 0.0, d0, 1.0, 0.1)
			var cr4 := _flat("ground_crack", pos + Vector3(0, 0.07, 0), base_d * 1.2, C_GOLD_WHITE, 1.4)
			_fx(cr4, 1.2, 0.8, 1.0, 0.8, 0.0, d0, 2.0)
			var dtw := create_tween()
			dtw.tween_interval(d0 / maxf(speed_scale, 0.01))
			dtw.tween_callback(func() -> void:
				_debris(pos + Vector3(0, 1.6 * k, 0), 7 if big else 6, 5.0 * k, 0.75 * k, 1.2, 1.0)
				_burst("light_shard", pos + Vector3(0, 2.0 * k, 0), int(6 * k), C_GOLD_WHITE, 5.0 * k, Vector3(0, -8, 0), 0.7, 0.3, 1.8)
				_ground_burst("smoke", pos + Vector3(0, 0.6, 0), int(8 * k), Color(0.6, 0.62, 0.68, 0.5), 3.0 * k, 1.3 * k, 1.5))
		&"release_flash":
			var color: Color = params.get("color", Color(1, 0.97, 0.9))
			_flash50(pos, float(params.get("size", 0.9)), color)
		&"impact_flash":
			var color: Color = params.get("color", Color(1, 0.97, 0.9))
			_flash50(pos, float(params.get("size", 1.1)), color)
		&"sudden_death":
			var sr := _flat("shock_ring", Vector3(0, 0.15, 0), 30.0, C_CRIMSON, 2.2)
			_fx(sr, 1.2, 0.05, 1.0, 1.0)
			var rays3 := _bill("light_rays", Vector3(0, 2.0, 0), Vector2(22.0, 22.0), C_CRIMSON, 0.0, 1.4)
			_fx(rays3, 1.4, 0.4, 1.2, 0.8, 0.5)
		&"sudden_strike":
			# サドンデスの定期ダメージ：塔の短い紅の明滅（TowerView）＋小さな火花だけ
			_burst("spark", pos + Vector3(0, 2.4, 0), 5, C_CRIMSON, 3.5, Vector3(0, -8, 0), 0.3, 0.25, 1.8)
		_:
			push_warning("unknown vfx: %s" % id)


## world 2 点の画面上の角度（billboard の spin 用）。
func _screen_angle(from: Vector3, to: Vector3) -> float:
	var c := _cam()
	if c == null:
		return 0.0
	var a := c.unproject_position(from)
	var b := c.unproject_position(to)
	return atan2(-(b.y - a.y), b.x - a.x)


func _cam() -> Camera3D:
	if cam != null and cam.is_inside_tree():
		return cam
	return get_viewport().get_camera_3d() if is_inside_tree() else null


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


func _new_quad(t: String, pos: Vector3, size: Vector2, col: Color, billboard: bool, dark: bool, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh()
	mi.material_override = _material(t, billboard, dark)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3(size.x, size.y, 1)
	add_child(mi)
	mi.set_instance_shader_parameter("tint", col)
	if not dark:
		mi.set_instance_shader_parameter("energy", energy)
	_active += 1
	mi.tree_exiting.connect(func() -> void: _active -= 1)
	return mi


func _bill(t: String, pos: Vector3, size: Vector2, col: Color, spin: float = 0.0, energy: float = 1.5, dark: bool = false) -> MeshInstance3D:
	var mi := _new_quad(t, pos, size, col, true, dark, energy)
	mi.set_instance_shader_parameter("spin", spin)
	return mi


## 地面に平置き（size は直径 m）。
func _flat(t: String, pos: Vector3, size: float, col: Color, energy: float = 1.5) -> MeshInstance3D:
	var mi := _new_quad(t, pos, Vector2(size, size), col, false, false, energy)
	mi.rotation = Vector3(-PI / 2.0, _rng.randf() * TAU, 0)
	return mi


## from → to の光線（地面と平行でない線も可。画面に向けて回す）。
func _beam(from: Vector3, to: Vector3, width: float, col: Color, energy: float) -> MeshInstance3D:
	var mid := (from + to) * 0.5
	var mi := _bill("beam", mid, Vector2(1, 1), col, _screen_angle(from, to), energy)
	var c := _cam()
	var len := from.distance_to(to)
	if c:
		# 画面上の長さに合わせる（ビルボードは画面平面なので、視線方向の成分を除いた長さ）
		var d := to - from
		var fwd := -c.global_transform.basis.z
		len = (d - fwd * d.dot(fwd)).length()
	mi.scale = Vector3(len, width, 1)
	return mi


## 汎用アニメ：dur 秒で拡大（s0→s1、ease-out）しながら消える。spin_speed（rad/s）で回る。
## delay：開始を遅らせる。fade_pow：消え方（大きいほど最後に急に消える）。pop：最初の pop 秒で明るさを 0→1 にする。
## hold：最後まで明るさを保ち、終わりで消す（予兆・チャージ）。stretch_x：横方向だけ縮める（光線）。
func _fx(mi: MeshInstance3D, dur: float, s0: float, s1: float, a0: float, spin_speed: float = 0.0, delay: float = 0.0,
		fade_pow: float = 1.0, pop: float = 0.0, hold: bool = false, thin: bool = false) -> void:
	var base := mi.scale
	var col: Color = mi.get_instance_shader_parameter("tint")
	var flat := mi.rotation.x != 0.0
	var rot0 := mi.rotation.y
	var spin0: float = 0.0 if flat else float(mi.get_instance_shader_parameter("spin"))
	var apply := func(k: float) -> void:
		var e := 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)
		var s := lerpf(s0, s1, e)
		if thin:
			mi.scale = Vector3(base.x, base.y * (1.0 - k * 0.85), 1)
		else:
			mi.scale = Vector3(base.x * s, base.y * s, 1)
		var a: float
		if hold:
			a = a0 * minf(1.0, k * 4.0)
		else:
			a = a0 * (1.0 - pow(k, fade_pow * 1.5))
			if pop > 0.0:
				a *= minf(1.0, k * dur / pop) if k * dur < pop else 1.0
		mi.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, col.a * a))
		if spin_speed != 0.0:
			if flat:
				mi.rotation = Vector3(-PI / 2.0, rot0 + spin_speed * k * dur, 0)
			else:
				mi.set_instance_shader_parameter("spin", spin0 + spin_speed * k * dur)
	apply.call(0.0)
	if delay > 0.0:
		mi.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, 0.0))
	var tw := mi.create_tween()
	tw.set_speed_scale(speed_scale)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(apply, 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)


## 閃光（starburst）：一瞬で開いて消える。FF 風の 1 層目。
func _star(pos: Vector3, size: float, col: Color, dur: float, delay: float = 0.0) -> void:
	var s := _bill("starburst", pos, Vector2(size, size), col, _rng.randf_range(-0.3, 0.3), 2.6)
	_fx(s, dur, 0.6, 1.25, 1.0, 0.0, delay, 2.0)
	var f := _bill("flare", pos, Vector2(size, size) * 0.7, col, 0.0, 1.6)
	_fx(f, dur * 1.4, 0.8, 1.1, 0.8, 0.0, delay)


## 発射元から着弾先までの軌跡（実時間 dur で細くなって消える。4× でも経路が見える）。
func _trail(from: Vector3, to: Vector3, width: float, col: Color, dur: float) -> void:
	var tr := _beam(from, to, width, col, 1.6)
	var tw := tr.create_tween()
	tw.tween_method(func(k: float) -> void:
		tr.scale.y = width * (1.0 - k)
		tr.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, 0.8 * (1.0 - k))), 0.0, 1.0, dur)
	tw.tween_callback(tr.queue_free)


## 実時間 65ms だけ光る閃光（再生速度で縮めない。MOTION_REVIEW_CR：発射光・着弾は実時間で約 50ms 残す）。
func _flash50(pos: Vector3, size: float, col: Color) -> void:
	var s := _bill("starburst", pos, Vector2(size, size), col, _rng.randf_range(-0.4, 0.4), 2.6)
	var g := _bill("glow_dot", pos, Vector2(size, size) * 0.9, col, 0.0, 2.0)
	for mi in [s, g]:
		var tw: Tween = (mi as MeshInstance3D).create_tween()
		tw.tween_interval(0.065)   # 主要な着弾の芯は 4× でも実時間 60ms 以上
		tw.tween_callback((mi as MeshInstance3D).queue_free)


## 追従する光（ウィザードの杖先など）。呼び出し側が位置・大きさを毎フレーム動かし、終わったら queue_free する。
func make_glow(col: Color, energy: float = 2.4) -> MeshInstance3D:
	return _bill("glow_dot", Vector3.ZERO, Vector2(0.1, 0.1), col, 0.0, energy)


## from → to へ dur 秒（実時間）で飛んで消える。
## 空へ射て、空から落ちて当たる矢（アーチャー）。最初の 35% で弓から真上へ昇って消え、
## 残りで目標の真上（arc m）から落ちて当たる。落ちる矢は下向きで、短い光の尾を引く。
func _sky_arrow(from: Vector3, to: Vector3, dur: float, arc: float) -> void:
	var col := Color(0.75, 0.95, 1.0)
	var t_up := dur * 0.35
	var top := from + Vector3(0, arc, 0)
	var up := _bill("arrow_bolt", from, Vector2(2.0, 0.5), col, _screen_angle(from, top), 3.0)
	var tw := up.create_tween()
	tw.tween_property(up, "position", top, maxf(t_up, 0.02)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(up.queue_free)
	_trail(from, from + Vector3(0, arc * 0.5, 0), 0.12, col, 0.12)
	var sky := to + Vector3(0, arc, 0)
	var down := _bill("arrow_bolt", sky, Vector2(2.0, 0.5), col, _screen_angle(sky, to), 3.0)
	down.visible = false
	var tw2 := down.create_tween()
	tw2.tween_interval(maxf(t_up, 0.01))
	tw2.tween_callback(func() -> void:
		down.visible = true
		_trail(sky.lerp(to, 0.35), to, 0.12, col, maxf(dur - t_up, 0.05)))
	tw2.tween_property(down, "position", to, maxf(dur - t_up, 0.02)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw2.tween_callback(down.queue_free)
	var sk := _bill("sparkle", from, Vector2(0.9, 0.9), C_ALLY, 0.0, 2.5)
	_fx(sk, 0.15, 0.6, 1.2, 1.0)


func _fly(mi: MeshInstance3D, from: Vector3, to: Vector3, dur: float) -> void:
	mi.position = from
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", to, maxf(dur, 0.02)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## 上へ昇りながら消える（魂・湯気）。
func _rise(mi: MeshInstance3D, height: float, dur: float) -> void:
	var col: Color = mi.get_instance_shader_parameter("tint")
	var p0 := mi.position
	var tw := mi.create_tween()
	tw.set_speed_scale(speed_scale)
	tw.tween_method(func(k: float) -> void:
		mi.position = p0 + Vector3(sin(k * 9.0) * 0.12, height * (1.0 - (1.0 - k) * (1.0 - k)), 0)
		mi.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, col.a * minf(1.0, k * 6.0) * (1.0 - k))), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)


## 粒子（CPUParticles3D、一回だけ）。count は品質倍率を掛け、上限を超えるなら出さない。
func _burst(t: String, pos: Vector3, count: int, col: Color, vel: float, gravity: Vector3, life: float, size: float,
		energy: float = 1.5, explosive: float = 0.95, dark: bool = false) -> CPUParticles3D:
	var n := int(round(count * particle_scale))
	if n <= 0 or _particles + n > particle_cap:
		return null
	var p := CPUParticles3D.new()
	p.mesh = _mesh()
	p.material_override = _particle_material(t, dark, energy)
	p.amount = n
	p.one_shot = true
	p.explosiveness = explosive
	p.lifetime = life
	p.speed_scale = speed_scale
	p.direction = Vector3(0, 1, 0)
	p.spread = 85.0
	p.initial_velocity_min = vel * 0.45
	p.initial_velocity_max = vel
	p.gravity = gravity
	p.damping_min = vel * 0.4
	p.damping_max = vel * 0.8
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = size * 0.55
	p.scale_amount_max = size
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0.35))
	p.scale_amount_curve = sc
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
	return p


## 地面すれすれに輪状に広がる（着地の土煙・崩壊の煙）。
func _ground_burst(t: String, pos: Vector3, count: int, col: Color, vel: float, size: float, life: float) -> void:
	var p := _burst(t, pos, count, col, vel, Vector3(0, 0.6, 0), life, size, 1.0, 1.0, false)
	if p:
		p.direction = Vector3(1, 0.15, 0)
		p.spread = 180.0
		p.flatness = 0.9
		p.material_override = _particle_material(t, true, 1.0)


## 破片（codex の 3×3 シート。色付き、通常合成、回転しながら落ちる）。
## min_scale：品質倍率の下限（崩壊の主要破片は軽量でも数を保つ）。
func _debris(pos: Vector3, count: int, vel: float, size: float, life: float, min_scale: float = 0.0) -> void:
	var n := int(round(count * maxf(particle_scale, min_scale)))
	if n <= 0 or _particles + n > particle_cap:
		return
	var p := CPUParticles3D.new()
	p.mesh = _mesh()
	p.material_override = _debris_material()
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.97
	p.lifetime = life
	p.speed_scale = speed_scale
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = vel * 0.4
	p.initial_velocity_max = vel
	p.gravity = Vector3(0, -16, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.anim_offset_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.add_point(0.8, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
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


static func _particle_material(t: String, dark: bool, energy: float) -> StandardMaterial3D:
	var key := "p_%s_%d_%.1f" % [t, int(dark), energy]
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if dark else BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(energy, energy, energy, 1.0)
		m.albedo_texture = tex(t)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.render_priority = 1
		_mat_cache[key] = m
	return _mat_cache[key]


static func _debris_material() -> StandardMaterial3D:
	if not _mat_cache.has("debris"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.particles_anim_h_frames = 3
		m.particles_anim_v_frames = 3
		m.particles_anim_loop = false
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = tex("debris")
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 1
		_mat_cache["debris"] = m
	return _mat_cache["debris"]
