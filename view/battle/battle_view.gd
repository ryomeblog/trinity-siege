class_name BattleView
extends Node3D
## 戦闘の再生器（IMPLEMENTATION_PLAN §5）。BattleResult のイベント列を Tick 時刻（20 Tick/s × 速度）に合わせて各 View に配る。
## 判定は一切しない（ヒットストップ・スロー・揺れは表示のみ）。リプレイ（S12）も同じ再生器を使い、seek() で任意 Tick に飛ぶ。
##   play(result, input, speed)、set_speed(1/2/4)、pause(on)、seek(tick)、signal finished
## S06 用：show_field(leader_ids)、show_preview(placements)。マス目と画面の対応は PlacementGrid（view/battle/placement_grid.gd）。

signal finished
signal tower_destroyed(side: int, index: int)
signal sudden_started
signal event_played(e: BattleEvent)

const TPS := 20.0
const NORMAL_TICKS := 1800
const HITSTOP := 0.08
const SLOW_TIME := 0.3
const SLOW_RATE := 0.4
const SE_MIN_GAP := 0.05
## atk の先読み（Tick）。溜め・発射を前倒しにして、打撃と着弾を hit の Tick に合わせる。
const LOOKAHEAD := 14.0
## 遠隔の弾が飛ぶ Tick 数。弓弦・杖先が離れるコマ（モーションの impact）を hit の Tick からこの分だけ前に置き、
## 弾が hit の Tick に着く（MOTION_REVIEW_CR：発射フレーム＝発射、被弾と数字は着弾側）。
const ARROW_ARC := 9.0   # アーチャーの矢が昇る・落ちてくる高さ（m）
const RANGED_FLIGHT := {&"archer": 9.0, &"wizard": 4.0}   # アーチャーは空へ射て落とすので長め（先読み LOOKAHEAD 以内）

var data: GameData
var result: BattleResult
var input: BattleInput
var speed: int = 1
var paused: bool = false
## S07：SE とサドンデスの BGM レイヤーを鳴らす。S12：SE のみ（bgm_layers=false）。
var play_sound: bool = true
## false ならカットインを出さない（カード詳細の小さな再生枠）。
var allow_cutin: bool = true
var bgm_layers: bool = false
var flipped: bool = false

var camera: BattleCamera
var arena: BattleArena
var vfx: VfxLibrary
var numbers: DamageNumbers
var overlay: BattleOverlay

var _units_root: Node3D
var _towers_root: Node3D
var _units: Dictionary = {}          # uid -> UnitView
var _pool: Array[UnitView] = []
var _towers: Dictionary = {}         # uid -> TowerView
var _model: ReplayModel
var _group_heads: Dictionary = {}    # 召喚組の先頭 spawn の uid -> 組の uid 一覧
var _t: float = 0.0
var _cursor: int = 0
var _playing: bool = false
var _ended: bool = false
var _end_wait: float = 0.0
var _preroll: float = 0.0
var _hitstop: float = 0.0
var _pending_heals: Dictionary = {}
var _pending_downs: Array = []     # [実時間の期限, TowerView]：上部が落ちたら破壊数を更新
var _fx_clock: float = 0.0
var _slow: float = 0.0
var _destroyed: Array[int] = [0, 0]
var _sudden: bool = false
var _pre_cursor: int = 0
var _pre_done: Dictionary = {}       # 先読みで始めた atk（BattleEvent の instance id）
var _timed: Array = []               # [Tick, Callable]：先読みで予約した演出
var _land_shake_ok: bool = true
var _last_collapse: float = -1.0
var _last_micro: float = -10.0
var _kills: Dictionary = {}          # "tick:uid" → 決定打（その Tick に倒れた／壊れた）
var _se_last: Dictionary = {}
var _clock: float = 0.0
var _show_numbers: bool = true
var _cutin_on: bool = true
var _shake_mul: float = 1.0


## 文言（autoload が無い環境では key をそのまま返す）。
static func txt(key: String, args: Array = []) -> String:
	var gd := _autoload("GameDataProvider")
	return gd.t(key, args) if gd else key


static func _autoload(n: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var node := tree.root.get_node_or_null(n)
	return node if node != null and node.is_node_ready() else null


static func world_of(x: float, y: float) -> Vector3:
	return Vector3(x / 1000.0, 0.0, 16.0 - y / 1000.0)


func _ready() -> void:
	_ensure_built()


var _built: bool = false


## 子ノードを作る（ツリー外でも呼べる。テスト用）。
func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if data == null:
		var gd := _autoload("GameDataProvider")
		data = gd.data if gd else GameData.load_default()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_strength = 1.05
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	BattleArena.apply_ambient(e)
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	add_child(env)
	camera = BattleCamera.new()
	camera.current = true
	add_child(camera)
	arena = BattleArena.new()
	add_child(arena)
	_towers_root = Node3D.new()
	_towers_root.name = "Towers"
	add_child(_towers_root)
	_units_root = Node3D.new()
	_units_root.name = "Units"
	add_child(_units_root)
	vfx = VfxLibrary.new()
	vfx.name = "Vfx"
	vfx.cam = camera
	add_child(vfx)
	numbers = DamageNumbers.new()
	add_child(numbers)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	overlay = BattleOverlay.new()
	layer.add_child(overlay)
	_read_settings()
	show_field([&"lumia", &"lumia"])


func _read_settings() -> void:
	var st := _autoload("Settings")
	if st == null:
		return
	var ps := float(st.particle_scale())
	vfx.configure(str(st.get_value("quality")), ps)
	arena.configure(ps, str(st.get_value("quality")))
	for uid in _towers:
		(_towers[uid] as TowerView).particle_scale = ps
	_show_numbers = bool(st.get_value("damageNumbers")) if st.get_value("damageNumbers") != null else true
	_cutin_on = bool(st.get_value("cutin")) if st.get_value("cutin") != null else true
	match str(st.get_value("shake")):
		"off":
			_shake_mul = 0.0
		"weak", "low":
			_shake_mul = 0.5
		_:
			_shake_mul = 1.0


# ---------------------------------------------------------------- field / S06

## side の生存ユニットの中心（world）。いなければ null。
func side_center(side: int) -> Variant:
	var sum := Vector3.ZERO
	var n := 0
	for uid in _units:
		var u: UnitView = _units[uid]
		if u.visible and u.alive and u.side == side:
			sum += u.position
			n += 1
	return sum / n if n > 0 else null


## タワーだけを満タンで並べる（S06 の配置画面・再生前）。
func show_field(leader_ids: Array) -> void:
	_ensure_built()
	for side in 2:
		var lid: StringName = StringName(leader_ids[side]) if side < leader_ids.size() else &"lumia"
		var ld := data.leader(lid) if data else null
		if ld == null and data:
			ld = data.leader(&"lumia")
		var ids: Array[StringName] = ld.tower_ids() if ld else [&"", &"", &"", &""]
		for i in 4:
			var uid := "%s_T%d" % ["A" if side == 0 else "B", i]
			var tv: TowerView = _towers.get(uid)
			if tv == null:
				tv = TowerView.new()
				_towers_root.add_child(tv)
				_towers[uid] = tv
			var td := data.tower(ids[i]) if data else null
			tv.setup(side, i, td.hp if td else 1000)
			var p := BattleGeometry.tower_pos(side, i)
			tv.position = world_of(p.x, p.y)


## 自陣の配置プレビュー（S06）：placements（マス目）の各ユニットを待機モーションで置く。
## others：反対側（1 − side）にも置く配置（トレーニングで両陣営を並べる）。
func show_preview(placements: Array, side: int = 0, others: Array = []) -> void:
	_release_units()
	var n := 0
	for pass_i in 2:
		n = _preview_side(placements if pass_i == 0 else others, side if pass_i == 0 else 1 - side, n)


func _preview_side(placements: Array, side: int, n: int) -> int:
	for pl: Placement in placements:
		var d := data.unit(pl.unit_id)
		if d == null:
			continue
		for sub in d.count:
			var p := BattleGeometry.spawn_pos(side, pl.cx, pl.cy, d.footprint_w, d.footprint_h, sub, d.count)
			var uv := _take_unit()
			uv.setup("P%d" % n, d, side, _front_for(side))
			uv.clear_track()
			uv.add_point(0, p.x, p.y)
			uv.position = world_of(p.x, p.y)
			_units["P%d" % n] = uv
			n += 1
	return n


## world 座標 → このビューポートの画面座標。
func screen_of(world: Vector3) -> Vector2:
	return camera.unproject_position(world)


## タワーの HP バーの表示（S06 の配置画面では出さない）。
func show_tower_bars(on: bool) -> void:
	_ensure_built()
	for uid in _towers:
		(_towers[uid] as TowerView).bar_enabled = on


func set_flipped(on: bool) -> void:
	flipped = on
	camera.set_flipped(on)
	for uid in _units:
		var u: UnitView = _units[uid]
		u.cam_sign = camera_sign()
		u.set_front(_front_for(u.side))


func _front_for(side: int) -> bool:
	return (side == 1) != flipped


# ---------------------------------------------------------------- units pool

func _take_unit() -> UnitView:
	var u: UnitView
	if _pool.is_empty():
		u = UnitView.new()
		_units_root.add_child(u)
	else:
		u = _pool.pop_back()
		u.visible = true
	u.cam_sign = -1.0 if flipped else 1.0
	u.on_land = _on_unit_land
	return u


func _release_units() -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		u.visible = false
		_pool.append(u)
	_units.clear()


func _on_unit_land(u: UnitView) -> void:
	vfx.spawn(&"spawn_land", u.position, {"side": u.side})
	if _land_shake_ok:
		_land_shake_ok = false
		camera.shake(0.1 * _shake_mul, 0.15)


# ---------------------------------------------------------------- playback

func play(res: BattleResult, inp: BattleInput, spd: int = 1, preroll: float = 0.0) -> void:
	_ensure_built()
	result = res
	input = inp
	_read_settings()
	show_field(inp.leader_ids if inp else [&"lumia", &"lumia"])
	_release_units()
	vfx.clear()
	numbers.clear()
	_pending_heals.clear()
	_pending_downs.clear()
	overlay.reset()
	arena.set_sudden(false, true)
	_group_heads.clear()
	_timed.clear()
	_clear_glows()
	_pre_done.clear()
	_land_shake_ok = true
	_last_collapse = -1.0
	_model = ReplayModel.new(res.events, data, inp.leader_ids if inp else [&"lumia", &"lumia"])
	# 軌跡と召喚組
	var last_spawn: Dictionary = {}   # side -> [r, count_left, head uid]
	var tp_out: Dictionary = {}
	_kills.clear()
	for e: BattleEvent in res.events:
		if e.k == &"die" or e.k == &"tower_down":
			_kills["%d:%s" % [e.t, e.s]] = true
		match e.k:
			&"spawn":
				var d := data.unit(StringName(e.r))
				if d == null:
					continue
				var side := 0 if e.s.begins_with("A") else 1
				var u := _take_unit()
				u.setup(e.s, d, side, _front_for(side))
				u.clear_track()
				u.add_point(e.t, e.p[0], e.p[1])
				u.position = world_of(e.p[0], e.p[1])
				u.visible = false
				_units[e.s] = u
				var ls: Array = last_spawn.get(side, [])
				if ls.is_empty() or ls[0] != e.r or int(ls[1]) <= 0:
					ls = [e.r, d.count, e.s]
					_group_heads[e.s] = []
				ls[1] = int(ls[1]) - 1
				_group_heads[ls[2]].append(e.s)
				last_spawn[side] = ls
			&"move":
				if _units.has(e.s) and e.p.size() == 2:
					_units[e.s].add_point(e.t, e.p[0], e.p[1])
			&"tp_out":
				if _units.has(e.s):
					_units[e.s].add_point(e.t, e.p[0], e.p[1])
					tp_out[e.s] = e.t
			&"tp_in":
				if _units.has(e.s) and e.p.size() == 2:
					_units[e.s].add_point(e.t, e.p[0], e.p[1], true)
					_units[e.s].add_tp_window(int(tp_out.get(e.s, e.t)), e.t)
	_t = 0.0
	_cursor = 0
	_pre_cursor = 0
	_destroyed = [0, 0]
	_sudden = false
	_ended = false
	_hitstop = 0.0
	_slow = 0.0
	_preroll = preroll
	set_speed(spd)
	paused = false
	_set_vfx_paused(false)
	_playing = true
	_dispatch_until(0, false)
	_update_units(0.0, 0.0)


func set_speed(s: int) -> void:
	speed = clampi(s, 1, 4)
	vfx.speed_scale = 1.0 + (speed - 1) * 0.5
	numbers.speed_scale = vfx.speed_scale


func pause(on: bool) -> void:
	paused = on
	_set_vfx_paused(on)


func _set_vfx_paused(on: bool) -> void:
	var m := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	vfx.process_mode = m
	numbers.process_mode = m


func is_playing() -> bool:
	return _playing and not paused


func is_ended() -> bool:
	return _ended


func current_tick() -> int:
	return int(_t)


func total_ticks() -> int:
	return result.ticks if result else 0


func is_sudden() -> bool:
	return _sudden


## [自分が壊した数, 自分が壊された数]
func destroyed() -> Array[int]:
	return _destroyed


## 任意の Tick に飛ぶ（演出なし）。リプレイのステップ・タイムライン。
func seek(tick: int) -> void:
	if result == null:
		return
	tick = clampi(tick, 0, result.ticks)
	vfx.clear()
	numbers.clear()
	_pending_heals.clear()
	_pending_downs.clear()
	_timed.clear()
	_clear_glows()
	var st := _model.state_at(tick)
	for uid in _units:
		var u: UnitView = _units[uid]
		var s: Dictionary = st.get(uid, {})
		u.alive = true
		u.visible = true
		u.reset_fx()
		u.set_hp(int(s.get("hp", u.max_hp)))
		u.play_base(&"idle")
		if not bool(s.get("alive", true)):
			u.set_dead_silent()
	for uid in _towers:
		var tv: TowerView = _towers[uid]
		var s2: Dictionary = st.get(uid, {})
		tv.alive = bool(s2.get("alive", true))
		tv.set_hp(int(s2.get("hp", tv.max_hp)))
		if tv.alive:
			tv.revive_full()
			tv.set_hp(int(s2.get("hp", tv.max_hp)))
		else:
			tv.destroy()
	_destroyed = [0, 0]
	_sudden = false
	_cursor = 0
	var evs: Array = result.events
	while _cursor < evs.size() and (evs[_cursor] as BattleEvent).t <= tick:
		var e: BattleEvent = evs[_cursor]
		if e.k == &"tower_down":
			_destroyed[0 if e.s.begins_with("B") else 1] += 1
		elif e.k == &"sudden":
			_sudden = true
		_cursor += 1
	_pre_cursor = _cursor
	_pre_done.clear()
	if _sudden:
		_hide_units_for_sudden()
	overlay.reset()
	overlay.set_sudden(_sudden, false)
	arena.set_sudden(_sudden, true)
	_t = float(tick)
	_ended = tick >= result.ticks
	_end_wait = 0.0
	_hitstop = 0.0
	_slow = 0.0
	_preroll = 0.0
	_playing = true
	_update_units(0.0, 0.0)


func _process(delta: float) -> void:
	_clock += delta
	for uid in _towers:
		(_towers[uid] as TowerView).tick(delta * (1.0 if paused else vfx.speed_scale))
	if result == null or not _playing:
		_tick_anims(delta)
		return
	if paused:
		return
	advance(delta)


## 時間を進める（テストからも直接呼べる）。
func advance(delta: float) -> void:
	_fx_clock += delta
	_run_downs(false)
	if _hitstop > 0.0:
		_hitstop -= delta
		return
	var rate := TPS * speed
	var anim := delta * speed
	var fx := delta * vfx.speed_scale
	if _slow > 0.0:
		_slow -= delta
		rate *= SLOW_RATE
		anim *= SLOW_RATE
		fx *= SLOW_RATE
	if _preroll > 0.0:
		_preroll -= delta
	elif not _ended:
		_t = minf(_t + delta * rate, float(result.ticks))
		_pre_dispatch(_t + LOOKAHEAD)
		_run_timed()
		_dispatch_until(int(_t), false)
	_update_units(anim, fx)
	_flush_heals(int(_t), _ended)
	_update_glows()
	if _ended:
		_end_wait -= delta
		if _end_wait <= 0.0 and _playing:
			_run_downs(true)
			_playing = false
			finished.emit()


func _tick_anims(dt: float) -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		if u.visible:
			u.tick(dt)


func _update_units(anim_dt: float, fx_dt: float) -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		if not u.visible:
			continue
		var moving := false
		var vel := Vector3.ZERO
		if u.alive:
			var p := u.pos_at(_t)
			u.position = world_of(p.x, p.y) + u.jitter
			u.set_tp_hidden(u.in_teleport(_t))
			if not _ended:
				moving = u.moving_at(_t)
				vel = u.velocity_at(_t) if moving else Vector3.ZERO
				u.play_base(&"walk" if moving else &"idle")
		u.animate(_t, anim_dt, fx_dt, vel, moving)
	UnitView.view_pass(_units.values(), get_viewport().get_camera_3d())


func _dispatch_until(tick: int, silent: bool) -> void:
	var evs: Array = result.events
	while _cursor < evs.size():
		var e: BattleEvent = evs[_cursor]
		if e.t > tick:
			break
		_cursor += 1
		_apply(e, silent)
		event_played.emit(e)


# ---------------------------------------------------------------- anticipation（先読み）
# atk と hit は同じ Tick に起きる。打撃・着弾の瞬間を hit に合わせるため、atk を LOOKAHEAD Tick 先読みして
# 溜め・発射を前倒しで始める（表示のみ。判定・HP の変化は hit の Tick のまま）。

func _pre_dispatch(until: float) -> void:
	var evs: Array = result.events
	if _pre_cursor < _cursor:
		_pre_cursor = _cursor
	while _pre_cursor < evs.size():
		var e: BattleEvent = evs[_pre_cursor]
		if float(e.t) > until:
			break
		_pre_cursor += 1
		if e.k == &"atk":
			_pre_attack(e)


func _at(tick: float, f: Callable) -> void:
	if tick <= _t:
		f.call()
	else:
		_timed.append([tick, f])


func _run_timed() -> void:
	if _timed.is_empty():
		return
	var keep: Array = []
	var due: Array = []
	for it: Array in _timed:
		if float(it[0]) <= _t:
			due.append(it)
		else:
			keep.append(it)
	_timed = keep
	for it: Array in due:
		(it[1] as Callable).call()


## Tick 数 → 実時間（秒）。
func _secs(ticks: float) -> float:
	return maxf(0.02, ticks / (TPS * speed))


## 未来の Tick での位置（world、足元）。
func _pos_at_tick(uid: String, tick: float) -> Vector3:
	if _units.has(uid):
		var u: UnitView = _units[uid]
		var p := u.pos_at(tick)
		return world_of(p.x, p.y) + u.jitter
	return _pos_of(uid)


func _aim_height(uid: String) -> float:
	if _towers.has(uid):
		return 2.2
	if _units.has(uid) and (_units[uid] as UnitView).unit_id == &"slime":
		return 0.6
	return 1.3


func _pre_attack(e: BattleEvent) -> void:
	_pre_done[e.get_instance_id()] = true
	var ta := float(e.t)
	if e.tg.is_empty():
		return
	var tgt0: String = e.tg[0]
	if _towers.has(e.s):
		var tv: TowerView = _towers[e.s]
		var side := tv.side
		var flight := 3.0 if tv.kind == &"side" else 2.0
		var charge_ticks := 2.4
		var t_fire := ta - flight
		_at(t_fire - charge_ticks, func() -> void:
			tv.aim(_pos_at_tick(tgt0, ta), camera_sign())
			tv.charge(_secs(charge_ticks))
			if tv.kind != &"center":
				vfx.spawn(&"tower_charge", tv.top_position(), {"side": side, "dur": _secs(charge_ticks)}))
		_at(t_fire, func() -> void:
			tv.fire()
			var to := _pos_at_tick(tgt0, ta) + Vector3(0, _aim_height(tgt0), 0)
			if tv.kind == &"main":
				vfx.spawn(&"main_beam", to, {"from": tv.top_position(), "to": to, "side": side})
			else:
				vfx.spawn(&"tower_shot", to, {"from": tv.top_position(), "to": to, "dur": _secs(ta - _t),
					"side": side, "burst": tv.kind == &"center"})
			_se(&"tw_shot_magic" if _tower_magic(e.s) else &"tw_shot_phys"))
		return
	if not _units.has(e.s):
		return
	var u: UnitView = _units[e.s]
	var target_pos := _pos_at_tick(tgt0, ta)
	var lead := UnitView.attack_lead(u.unit_id, e.sk == 1)
	var flight: float = 0.0 if e.sk == 1 else float(RANGED_FLIGHT.get(u.unit_id, 0.0))
	var t_rel := ta - flight
	_at(t_rel - lead, func() -> void:
		if not u.alive:
			return
		u.queue_attack(t_rel, target_pos)
		u.play_once(UnitView.attack_motion(u.unit_id, e.sk == 1)))
	match u.unit_id:
		&"wizard":
			_at(t_rel - 6.0, func() -> void:
				if u.alive:
					vfx.spawn(&"wizard_cast", u.position)
					_se(&"sw_wizard_cast"))
			# 杖先の光：放出の 7F 前から 3F 前まで直径 0.06H → 0.15H に育て、放出で消す
			_at(t_rel - 2.33, func() -> void:
				if u.alive:
					_start_glow(u, t_rel - 2.33, t_rel - 1.0, t_rel, VfxLibrary.C_MAGIC_HOT))
			_at(t_rel, func() -> void:
				if not u.alive:
					return
				vfx.spawn(&"release_flash", _staff_tip(u), {"color": VfxLibrary.C_MAGIC_HOT, "size": 1.0})
				vfx.spawn(&"wizard_meteor", target_pos, {"to": _pos_at_tick(tgt0, ta), "dur": _secs(ta - _t)}))
		&"archer":
			# 3 本：弓弦が離れるコマから、実際の着弾順に少しずつずらして放つ
			for i in e.tg.size():
				var tg: String = e.tg[i]
				_at(t_rel + i * 0.35, func() -> void:
					if not u.alive:
						return
					var bow := _bone_world(u, "wpn", 0.55)
					vfx.spawn(&"release_flash", bow, {"color": Color(0.8, 0.96, 1.0), "size": 0.8})
					var to := _pos_at_tick(tg, ta) + Vector3(0, _aim_height(tg), 0)
					vfx.spawn(&"arrow", to, {"from": bow, "to": to, "dur": _secs(ta - _t), "arc": ARROW_ARC}))
			_at(t_rel, func() -> void: _se(&"sw_arrow_shot"))
		&"healer":
			_at(ta - 3.0, func() -> void:
				if u.alive:
					vfx.spawn(&"heal_charge", _staff_tip(u)))
		&"assassin":
			if e.sk != 1:
				_at(ta - 1.0, func() -> void:
					if u.alive:
						u.spawn_ghost(VfxLibrary.C_CRIMSON, 0.18))


# ---------------------------------------------------------------- 杖先・手元の位置と、追従する光

## ユニットの高さ（m、HP バーの位置から）。
func _unit_h(u: UnitView) -> float:
	return maxf(1.0, u.bar.position.y * 0.92) if u.bar else 3.0


## 骨の world 位置（3D モデルのとき）。無ければ足元から高さ hf×H の点。
func _bone_world(u: UnitView, bone: String, hf: float) -> Vector3:
	if u.model != null and u.model.skel != null and u.model.is_inside_tree():
		var sk: Skeleton3D = u.model.skel
		var idx := sk.find_bone(bone)
		if idx >= 0:
			return sk.global_transform * sk.get_bone_global_pose(idx).origin
	return u.position + Vector3(0, _unit_h(u) * hf, 0)


## 杖先：武器の骨から骨の向き（縦軸）に沿って 0.35H 先。
func _staff_tip(u: UnitView) -> Vector3:
	if u.model != null and u.model.skel != null and u.model.is_inside_tree():
		var sk: Skeleton3D = u.model.skel
		var idx := sk.find_bone("wpn")
		if idx >= 0:
			var g: Transform3D = sk.global_transform * sk.get_bone_global_pose(idx)
			return g.origin + g.basis.y.normalized() * _unit_h(u) * 0.35
	return u.position + Vector3(0.3 * camera_sign(), _unit_h(u) * 1.05, 0)


var _glows: Array = []   # [{mi, u, t0, t1, t_end}]


func _start_glow(u: UnitView, t0: float, t1: float, t_end: float, col: Color) -> void:
	var mi := vfx.make_glow(col)
	_glows.append({"mi": mi, "u": u, "t0": t0, "t1": t1, "t_end": t_end})
	_update_glows()


func _update_glows() -> void:
	if _glows.is_empty():
		return
	var keep: Array = []
	for g: Dictionary in _glows:
		var mi: MeshInstance3D = g["mi"]
		var u: UnitView = g["u"]
		if not is_instance_valid(mi):
			continue
		if _t >= float(g["t_end"]) or not u.alive or not u.visible:
			mi.queue_free()
			continue
		var k := clampf((_t - float(g["t0"])) / maxf(0.01, float(g["t1"]) - float(g["t0"])), 0.0, 1.0)
		var d := lerpf(0.06, 0.15, k) * _unit_h(u) * 2.2   # glow_dot の芯は四角の約 45%
		mi.position = _staff_tip(u)
		mi.scale = Vector3(d, d, 1)
		keep.append(g)
	_glows = keep


func _clear_glows() -> void:
	for g: Dictionary in _glows:
		if is_instance_valid(g["mi"]):
			(g["mi"] as MeshInstance3D).queue_free()
	_glows.clear()


func camera_sign() -> float:
	return -1.0 if flipped else 1.0


# ---------------------------------------------------------------- events

func _se(id: StringName) -> void:
	if not play_sound:
		return
	var last: float = _se_last.get(id, -10.0)
	if _clock - last < SE_MIN_GAP:
		return
	_se_last[id] = _clock
	var ab := _autoload("AudioBus")
	if ab:
		ab.play_se(id)


func _pos_of(uid: String) -> Vector3:
	if _units.has(uid):
		return (_units[uid] as UnitView).position
	if _towers.has(uid):
		return (_towers[uid] as TowerView).position
	return Vector3.ZERO


func _unit_kind(uid: String) -> StringName:
	if _units.has(uid):
		return (_units[uid] as UnitView).unit_id
	return &""


func _tower_magic(uid: String) -> bool:
	if not _towers.has(uid) or data == null or input == null:
		return false
	var tv: TowerView = _towers[uid]
	var ld := data.leader(input.leader_ids[tv.side])
	if ld == null:
		return false
	var td := data.tower(ld.tower_ids()[tv.index])
	return td != null and td.damage_type == &"magic"


func _damage_kind(src: String, sk: int) -> StringName:
	if sk == 1:
		return &"special"
	if _units.has(src):
		var u: UnitView = _units[src]
		return &"magic" if u.def.damage_type == &"magic" else &"phys"
	if _towers.has(src):
		return &"magic" if _tower_magic(src) else &"phys"
	return &"phys"


func _screen_angle(a: Vector3, b: Vector3) -> float:
	var pa := camera.unproject_position(a)
	var pb := camera.unproject_position(b)
	return atan2(-(pb.y - pa.y), pb.x - pa.x)


func _apply(e: BattleEvent, silent: bool) -> void:
	match e.k:
		&"spawn":
			if _units.has(e.s):
				var u: UnitView = _units[e.s]
				u.visible = true
				u.play_base(&"idle")
				if not silent and _group_heads.has(e.s):
					var grp: Array = _group_heads[e.s]
					var c := Vector3.ZERO
					var gi := 0
					for g in grp:
						var gp: UnitView = _units.get(g)
						if gp:
							var p := gp.pos_at(float(e.t))
							c += world_of(p.x, p.y)
					# 組の中で少しずつずらして降らせる（群れが同時に動かないように）
					for g in _group_heads[e.s]:
						var gu: UnitView = _units.get(g)
						if gu:
							gu.visible = true
							gu.drop_in(0.05 + gi * 0.035 + (float(absi(String(g).hash()) % 7) * 0.012))
							gi += 1
					vfx.spawn(&"spawn_circle", c / maxf(1.0, grp.size()), {"side": u.side})
					_se(&"ui_place")
		&"atk":
			_on_atk(e, silent)
		&"hit":
			_on_hit(e, silent)
		&"heal":
			for i in e.tg.size():
				var tg: String = e.tg[i]
				if _units.has(tg):
					var u2: UnitView = _units[tg]
					var before := u2.hp
					u2.set_hp(u2.hp + int(e.v[i]))
					var restored := u2.hp - before
					if not silent and restored > 0:
						var pos := u2.pos_at(float(e.t))
						vfx.spawn(&"heal_pillar", world_of(pos.x, pos.y) + u2.jitter, {"height": _unit_h(u2)})
						if _show_numbers:
							_flush_heal(tg, e.t)
							var batch: Vector2i = _pending_heals.get(tg, Vector2i(e.t + roundi(0.25 * TPS), 0))
							_pending_heals[tg] = batch + Vector2i(0, restored)
			if not silent:
				_se(&"sw_heal")
		&"tp_out":
			if _units.has(e.s):
				var u3: UnitView = _units[e.s]
				u3.play_once(&"tp_out")
				if not silent:
					u3.spawn_ghost(VfxLibrary.C_CRIMSON, 0.35)
					u3.spawn_ghost(Color(0.15, 0.02, 0.08), 0.5, Vector3(-0.3, 0, 0))
					vfx.spawn(&"assassin_tp", u3.position)
					_se(&"sw_assassin_tp_out")
		&"tp_in":
			if _units.has(e.s):
				var u4: UnitView = _units[e.s]
				u4.set_tp_hidden(false)
				if e.p.size() == 2:
					u4.position = world_of(e.p[0], e.p[1]) + u4.jitter
				u4.play_once(&"tp_in")
				if not silent:
					u4.flash()
					vfx.spawn(&"assassin_tp", u4.position)
					_se(&"sw_assassin_tp_in")
		&"die":
			if _units.has(e.s):
				var u5: UnitView = _units[e.s]
				u5.die()
				if not silent:
					if u5.unit_id == &"slime":
						vfx.spawn(&"slime_pop", u5.position)
						_se(&"sw_slime_pop")
					else:
						vfx.spawn(&"unit_die", u5.position, {"side": u5.side})
						_se(&"sw_unit_die")
		&"tower_down":
			if _towers.has(e.s):
				var tv: TowerView = _towers[e.s]
				_last_collapse = _clock
				if silent:
					_count_down(tv)
					tv.destroy()
				else:
					# 破壊数は上部が落ち切った瞬間に更新する（BATTLE_REVIEW_CR_3 #6）
					_pending_downs.append([_fx_clock + TowerView.TOP_FALL / maxf(vfx.speed_scale, 0.01), tv])
					tv.collapse()
					if tv.index == 3:
						vfx.spawn(&"main_collapse", tv.position, {"base": TowerView.BASE_D[tv.kind]})
						_se(&"main_collapse")
						overlay.main_flash()
						camera.shake(1.0 * _shake_mul, 0.7)
						_hitstop = HITSTOP * 1.5
						_slow = SLOW_TIME * 1.3
					else:
						vfx.spawn(&"tower_collapse", tv.position, {"base": TowerView.BASE_D[tv.kind]})
						_se(&"tw_collapse")
						camera.shake(0.5 * _shake_mul, 0.45)
						_hitstop = HITSTOP
						_slow = SLOW_TIME
		&"sudden":
			_sudden = true
			_hide_units_for_sudden()
			overlay.set_sudden(true, not silent)
			arena.set_sudden(true, silent)
			sudden_started.emit()
			if not silent:
				vfx.spawn(&"sudden_death", Vector3.ZERO)
				_se(&"sudden_death")
				camera.shake(0.3 * _shake_mul, 0.5)
				if bgm_layers:
					var ab := _autoload("AudioBus")
					if ab:
						ab.set_layer(&"bgm_battle_sd", true)
		&"end":
			_ended = true
			var w: int = int(e.v[0]) if not e.v.is_empty() else -1
			for uid in _units:
				var u6: UnitView = _units[uid]
				if u6.alive:
					u6.play_base(&"victory" if u6.side == w else &"idle")
			_end_wait = 1.5 if e.r == "main" else 1.0
			# 最後に崩れた塔の残骸と空いたレーンを 0.6s 見せてから結果へ（BATTLE_REVIEW_CR_2）
			if _last_collapse >= 0.0:
				var done := _last_collapse + TowerView.COLLAPSE_TIME / vfx.speed_scale + SLOW_TIME + 0.6
				_end_wait = maxf(_end_wait, done - _clock)
			if silent:
				_end_wait = 0.0


func _on_atk(e: BattleEvent, silent: bool) -> void:
	if silent:
		return
	if not _pre_done.has(e.get_instance_id()):
		_pre_attack(e)     # 先読みできなかった（シーク直後など）：その場で始める
	_pre_done.erase(e.get_instance_id())
	if _towers.has(e.s) or not _units.has(e.s):
		return
	var u: UnitView = _units[e.s]
	if u.unit_id in [&"guardian", &"assassin", &"slime"] and e.sk != 1:
		_se(VfxLibrary.MELEE_SE.get(u.unit_id, &"sw_knight_attack"))


func _hide_units_for_sudden() -> void:
	# 時間切れで攻撃役が生存している場合は、停止時の戦場を表示する。
	for unit: UnitView in _units.values():
		if unit.alive and unit.def.can_attack():
			return
	for unit: UnitView in _units.values():
		unit.hide()


func _on_hit(e: BattleEvent, silent: bool) -> void:
	var kind := _damage_kind(e.s, e.sk)
	var src_unit := _unit_kind(e.s)
	var src_pos := _pos_of(e.s)
	var tower_hit := false
	var fx_count := 0
	var sd := e.s == "SD"
	for i in e.tg.size():
		var tg: String = e.tg[i]
		var v: int = int(e.v[i]) if i < e.v.size() else 0
		var pos := _pos_of(tg)
		var on_tower := _towers.has(tg)
		if _units.has(tg):
			var u: UnitView = _units[tg]
			u.set_hp(u.hp - v)
			if not silent:
				u.hit_react(src_pos, 2.5 if e.sk == 1 else (1.4 if v >= 300 else 1.0))
		elif on_tower:
			var tv: TowerView = _towers[tg]
			tv.set_hp(tv.hp - v)
			tv.flash(Color(1.2, 0.3, 0.4) if sd else Color(1.3, 1.3, 1.3))
			tower_hit = true
		if silent:
			continue
		if not sd:   # サドンデスの定量ダメージは HP バーだけで見せる（8 基に同時に数字が並ぶのを避ける）
			_number(_head_side(_units[tg]) if _units.has(tg) else pos + Vector3(0.8 * camera_sign(), 3.2, 0), v,
				&"tower" if on_tower and kind == &"phys" else kind, tg,
				_kills.has("%d:%s" % [e.t, tg]))
		if fx_count >= 4:
			continue
		fx_count += 1
		var ang := _screen_angle(src_pos, pos)
		if not sd:
			# 命中・着弾のコマに実時間 50ms の閃光（再生速度によらず見える）
			vfx.spawn(&"impact_flash", pos + Vector3(0, _aim_height(tg), 0),
				{"size": 1.6 if on_tower else 1.0, "color": VfxLibrary.C_MAGIC_HOT if src_unit == &"wizard"
					else (VfxLibrary.C_WARM if src_unit in [&"guardian", &"assassin", &"slime"] else Color(1, 0.97, 0.9))})
		if sd:
			vfx.spawn(&"sudden_strike", pos)
		elif e.sk == 1:
			vfx.spawn(&"assassin_special", pos)
		else:
			match src_unit:
				&"guardian":
					vfx.spawn(&"knight_slash", pos, {"angle": ang})
				&"assassin":
					vfx.spawn(&"assassin_slash", pos, {"angle": ang})
				&"slime":
					vfx.spawn(&"slime_hit", pos)
				&"archer":
					vfx.spawn(&"arrow_hit", pos)
				_:
					if on_tower and src_unit == &"":
						pass
		if on_tower:
			vfx.spawn(&"tower_hit", pos, {"big": v >= 200})
	if silent:
		return
	if e.sk == 1:
		_se(&"sw_assassin_special")
		if _cutin_on and allow_cutin:
			_se(&"cutin_whoosh")
			var side := 0 if e.s.begins_with("A") else 1
			overlay.cutin(side)
		camera.shake(0.3 * _shake_mul, 0.22)
		_micro_hitstop(0.06)
	elif src_unit == &"wizard" and not e.tg.is_empty():
		vfx.spawn(&"wizard_impact", _pos_of(e.tg[0]))
		_se(&"sw_wizard_impact")
		camera.shake(0.12 * _shake_mul, 0.15)
	elif src_unit == &"guardian" and tower_hit:
		camera.shake(0.07 * _shake_mul, 0.1)
		_micro_hitstop(0.035)
	elif src_unit == &"archer":
		_se(&"sw_arrow_hit")
	if tower_hit:
		_se(&"hit_tower")


## 重い一撃の一瞬の停止（表示のみ）。連発しないよう間隔を空ける。
func _micro_hitstop(d: float) -> void:
	if _clock - _last_micro < 0.6 or speed >= 4:
		return
	_last_micro = _clock
	_hitstop = maxf(_hitstop, d)


## 数字（BATTLE_REVIEW_CR_2）：通常の単発は HP の減少と局所の明滅で伝え、数字は出さない。
## 出すのは大きな一撃（再生速度で基準が上がる）・決定打（その Tick に倒れた／壊れた）・奥義。
## 対象の斜め上（画面の右上）へ逃がし、同じ対象への 120ms 以内の数字は DamageNumbers が合算する。
func _number(pos: Vector3, v: int, kind: StringName, key: String, finishing: bool) -> void:
	if not _show_numbers:
		return
	var big_limit: int = [0, 250, 250, 300, 400][speed]
	var show := kind == &"special" or finishing or v >= big_limit
	if not show:
		return
	if finishing and kind != &"special":
		kind = &"finish"
	numbers.show_number(pos, v, kind, key)


## 数字の位置：頭の横（体の上に重ねない。MOTION_REVIEW_CR：頭の横へ 0.15〜0.25H 逃がす）。
func _head_side(u: UnitView) -> Vector3:
	var h := _unit_h(u)
	return u.position + Vector3((0.2 * h + 0.45) * camera_sign(), 0.88 * h, 0)


func _count_down(tv: TowerView) -> void:
	_destroyed[0 if tv.side == 1 else 1] += 1
	tower_destroyed.emit(tv.side, tv.index)


func _run_downs(force: bool) -> void:
	while not _pending_downs.is_empty() and (force or float(_pending_downs[0][0]) <= _fx_clock):
		var it: Array = _pending_downs.pop_front()
		_count_down(it[1])


func _flush_heals(tick: int, force: bool) -> void:
	for uid: String in _pending_heals.keys():
		_flush_heal(uid, tick, force)


func _flush_heal(uid: String, tick: int, force: bool = false) -> void:
	if not _pending_heals.has(uid):
		return
	var batch: Vector2i = _pending_heals[uid]
	if not force and tick < batch.x:
		return
	_pending_heals.erase(uid)
	var u: UnitView = _units[uid]
	# 回復の数字は最大 HP の 30% 以上だけ（橋で +180 が連発して見づらいため。BATTLE_REVIEW_CR_3 #5 の 10% から引き上げ）
	if _show_numbers and u.alive and batch.y * 10 >= u.max_hp * 3:
		numbers.show_number(_head_side(u), batch.y, &"heal", uid)
