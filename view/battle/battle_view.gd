class_name BattleView
extends Node3D
## 戦闘の再生器（IMPLEMENTATION_PLAN §5）。BattleResult のイベント列を Tick 時刻（20 Tick/s × 速度）に合わせて各 View に配る。
## 判定は一切しない（ヒットストップ・スロー・揺れは表示のみ）。リプレイ（S12）も同じ再生器を使い、seek() で任意 Tick に飛ぶ。
##   play(result, input, speed)、set_speed(1/2/4)、pause(on)、seek(tick)、signal finished
## S06 用：show_field(leader_ids)、show_preview(placements)、slot_polygon(lane, row)、pick_slot(pos)。

signal finished
signal tower_destroyed(side: int, index: int)
signal sudden_started
signal event_played(e: BattleEvent)

const TPS := 20.0
const NORMAL_TICKS := 1800
const HITSTOP := 0.08
const SLOW_TIME := 0.3
const SLOW_RATE := 0.4
const SLOT_HALF := Vector2(1.65, 0.8)     # 配置枠の半径（タイル）：幅 3.3 × 奥行 1.6
const SE_MIN_GAP := 0.05

var data: GameData
var result: BattleResult
var input: BattleInput
var speed: int = 1
var paused: bool = false
## S07：SE とサドンデスの BGM レイヤーを鳴らす。S12：SE のみ（bgm_layers=false）。
var play_sound: bool = true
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
var _slow: float = 0.0
var _destroyed: Array[int] = [0, 0]
var _sudden: bool = false
var _slime_sum: Dictionary = {}      # 同一 Tick・同一対象へのスライムのダメージ合算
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
	e.glow_intensity = 0.8
	e.glow_bloom = 0.1
	e.glow_hdr_threshold = 1.0
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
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
	vfx.configure(str(st.get_value("quality")), float(st.particle_scale()))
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


## 自陣の配置プレビュー（S06）：placements の各ユニットを待機モーションで置く。
func show_preview(placements: Array, side: int = 0) -> void:
	_release_units()
	var slot_count := {}
	var n := 0
	for pl: Placement in placements:
		var d := data.unit(pl.unit_id)
		if d == null:
			continue
		var key := pl.lane * 3 + pl.row
		var k: int = slot_count.get(key, 0)
		slot_count[key] = k + 1
		for sub in d.count:
			var p := BattleGeometry.spawn_pos(side, pl.lane, pl.row, k, sub, d.count)
			var uv := _take_unit()
			uv.setup("P%d" % n, d, side, _front_for(side))
			uv.clear_track()
			uv.add_point(0, p.x, p.y)
			uv.position = world_of(p.x, p.y)
			_units["P%d" % n] = uv
			n += 1


## 配置枠（lane 0..2、row 0=前 1=中 2=後）の 4 隅（world、地面）。
func slot_corners(lane: int, row: int, side: int = 0) -> Array[Vector3]:
	var cx: float = BattleGeometry.LANE_X[lane] / 1000.0
	var cy: float = BattleGeometry.mirror_y(BattleGeometry.ROW_Y[row], side) / 1000.0
	var z := 16.0 - cy
	return [Vector3(cx - SLOT_HALF.x, 0.05, z - SLOT_HALF.y), Vector3(cx + SLOT_HALF.x, 0.05, z - SLOT_HALF.y),
		Vector3(cx + SLOT_HALF.x, 0.05, z + SLOT_HALF.y), Vector3(cx - SLOT_HALF.x, 0.05, z + SLOT_HALF.y)]


## 配置枠の画面上の四角形（このビューポートの座標）。
func slot_polygon(lane: int, row: int, side: int = 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in slot_corners(lane, row, side):
		out.append(camera.unproject_position(c))
	return out


## 画面座標 → 自陣の枠（Vector2i(lane, row)）。枠外は (-1, -1)。
func pick_slot(pos: Vector2, side: int = 0) -> Vector2i:
	for lane in 3:
		for row in 3:
			if Geometry2D.is_point_in_polygon(pos, slot_polygon(lane, row, side)):
				return Vector2i(lane, row)
	return Vector2i(-1, -1)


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
	return u


func _release_units() -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		u.visible = false
		_pool.append(u)
	_units.clear()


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
	overlay.reset()
	_group_heads.clear()
	_model = ReplayModel.new(res.events, data, inp.leader_ids if inp else [&"lumia", &"lumia"])
	# 軌跡と召喚組
	var last_spawn: Dictionary = {}   # side -> [r, count_left, head uid]
	var tp_out: Dictionary = {}
	for e: BattleEvent in res.events:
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
	_update_units(0.0)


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
	var st := _model.state_at(tick)
	for uid in _units:
		var u: UnitView = _units[uid]
		var s: Dictionary = st.get(uid, {})
		u.alive = true
		u.visible = true
		u.set_hp(int(s.get("hp", u.max_hp)))
		u.sprite.set_instance_shader_parameter("alpha", 1.0)
		u.play_base(&"idle")
		if not bool(s.get("alive", true)):
			u.set_dead_silent()
	for uid in _towers:
		var tv: TowerView = _towers[uid]
		var s2: Dictionary = st.get(uid, {})
		tv.alive = bool(s2.get("alive", true))
		tv.set_hp(int(s2.get("hp", tv.max_hp)))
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
	overlay.reset()
	overlay.set_sudden(_sudden, false)
	_t = float(tick)
	_ended = tick >= result.ticks
	_end_wait = 0.0
	_hitstop = 0.0
	_slow = 0.0
	_preroll = 0.0
	_playing = true
	_update_units(0.0)


func _process(delta: float) -> void:
	_clock += delta
	for uid in _towers:
		(_towers[uid] as TowerView).tick(delta)
	if result == null or not _playing:
		_tick_anims(delta)
		return
	if paused:
		return
	advance(delta)


## 時間を進める（テストからも直接呼べる）。
func advance(delta: float) -> void:
	if _hitstop > 0.0:
		_hitstop -= delta
		return
	var rate := TPS * speed
	var anim := delta * speed
	if _slow > 0.0:
		_slow -= delta
		rate *= SLOW_RATE
		anim *= SLOW_RATE
	if _preroll > 0.0:
		_preroll -= delta
	elif not _ended:
		_t = minf(_t + delta * rate, float(result.ticks))
		_dispatch_until(int(_t), false)
	_update_units(anim)
	if _ended:
		_end_wait -= delta
		if _end_wait <= 0.0 and _playing:
			_playing = false
			finished.emit()


func _tick_anims(dt: float) -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		if u.visible:
			u.tick(dt)


func _update_units(anim_dt: float) -> void:
	for uid in _units:
		var u: UnitView = _units[uid]
		if not u.visible:
			continue
		if u.alive:
			var p := u.pos_at(_t)
			u.position = world_of(p.x, p.y)
			u.set_tp_hidden(u.in_teleport(_t))
			if not _ended:
				u.play_base(&"walk" if u.moving_at(_t) else &"idle")
		u.tick(anim_dt)


func _dispatch_until(tick: int, silent: bool) -> void:
	var evs: Array = result.events
	while _cursor < evs.size():
		var e: BattleEvent = evs[_cursor]
		if e.t > tick:
			break
		_cursor += 1
		_apply(e, silent)
		event_played.emit(e)
		if _cursor < evs.size() and (evs[_cursor] as BattleEvent).t != e.t:
			_flush_slime()
	_flush_slime()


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
					for g in grp:
						var gp: UnitView = _units.get(g)
						if gp:
							var p := gp.pos_at(float(e.t))
							c += world_of(p.x, p.y)
					vfx.spawn(&"spawn_circle", c / maxf(1.0, grp.size()))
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
					u2.set_hp(u2.hp + int(e.v[i]))
					if not silent:
						vfx.spawn(&"heal_pillar", u2.position)
						_number(u2.position, int(e.v[i]), &"heal")
			if not silent:
				_se(&"sw_heal")
		&"tp_out":
			if _units.has(e.s):
				var u3: UnitView = _units[e.s]
				u3.play_once(&"tp_out")
				if not silent:
					vfx.spawn(&"assassin_tp", u3.position)
					_se(&"sw_assassin_tp_out")
		&"tp_in":
			if _units.has(e.s):
				var u4: UnitView = _units[e.s]
				u4.set_tp_hidden(false)
				if e.p.size() == 2:
					u4.position = world_of(e.p[0], e.p[1])
				u4.play_once(&"tp_in")
				if not silent:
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
						vfx.spawn(&"unit_die", u5.position)
						_se(&"sw_unit_die")
		&"tower_down":
			if _towers.has(e.s):
				var tv: TowerView = _towers[e.s]
				tv.destroy()
				_destroyed[0 if tv.side == 1 else 1] += 1
				tower_destroyed.emit(tv.side, tv.index)
				if not silent:
					if tv.index == 3:
						vfx.spawn(&"main_collapse", tv.position)
						_se(&"main_collapse")
						overlay.main_flash()
						camera.shake(0.9 * _shake_mul, 0.6)
						_hitstop = HITSTOP
						_slow = SLOW_TIME
					else:
						vfx.spawn(&"tower_collapse", tv.position)
						_se(&"tw_collapse")
						camera.shake(0.45 * _shake_mul, 0.35)
						_hitstop = HITSTOP
						_slow = SLOW_TIME
		&"sudden":
			_sudden = true
			overlay.set_sudden(true, not silent)
			sudden_started.emit()
			if not silent:
				vfx.spawn(&"sudden_death", Vector3.ZERO)
				_se(&"sudden_death")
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
			if silent:
				_end_wait = 0.0


func _on_atk(e: BattleEvent, silent: bool) -> void:
	if _towers.has(e.s):
		if silent or e.tg.is_empty():
			return
		var tv: TowerView = _towers[e.s]
		var magic := _tower_magic(e.s)
		vfx.spawn(&"tower_shot", tv.position, {"from": tv.top_position(), "to": _pos_of(e.tg[0]) + Vector3(0, 1.2, 0), "magic": magic})
		_se(&"tw_shot_magic" if magic else &"tw_shot_phys")
		return
	if not _units.has(e.s):
		return
	var u: UnitView = _units[e.s]
	u.play_once(UnitView.attack_motion(u.unit_id, e.sk == 1))
	if silent:
		return
	match u.unit_id:
		&"wizard":
			vfx.spawn(&"wizard_cast", u.position)
			_se(&"sw_wizard_cast")
		&"archer":
			for tg in e.tg:
				vfx.spawn(&"arrow", u.position, {"from": u.position + Vector3(0, 1.6, 0), "to": _pos_of(tg) + Vector3(0, 1.2, 0)})
			_se(&"sw_arrow_shot")
		&"healer":
			pass
		_:
			if e.sk != 1:
				_se(VfxLibrary.MELEE_SE.get(u.unit_id, &"sw_knight_attack"))


func _on_hit(e: BattleEvent, silent: bool) -> void:
	var kind := _damage_kind(e.s, e.sk)
	var src_unit := _unit_kind(e.s)
	var tower_hit := false
	var slashes := 0
	for i in e.tg.size():
		var tg: String = e.tg[i]
		var v: int = int(e.v[i]) if i < e.v.size() else 0
		var pos := _pos_of(tg)
		if _units.has(tg):
			var u: UnitView = _units[tg]
			u.set_hp(u.hp - v)
			u.flash()
		elif _towers.has(tg):
			var tv: TowerView = _towers[tg]
			tv.set_hp(tv.hp - v)
			tv.flash()
			tower_hit = true
		if silent:
			continue
		if src_unit == &"slime":
			_slime_sum[tg] = int(_slime_sum.get(tg, 0)) + v
		else:
			_number(pos + Vector3(0, 2.4 if _towers.has(tg) else 1.8, 0), v, kind)
		if e.sk == 1:
			vfx.spawn(&"assassin_special", pos)
		elif src_unit in [&"guardian", &"assassin", &"slime"] and slashes < 3:
			vfx.spawn(&"slash_phys", pos)
			slashes += 1
		if _towers.has(tg):
			vfx.spawn(&"tower_hit", pos)
	if silent:
		return
	if e.sk == 1:
		_se(&"sw_assassin_special")
		if _cutin_on:
			_se(&"cutin_whoosh")
			var side := 0 if e.s.begins_with("A") else 1
			overlay.cutin(side)
		camera.shake(0.25 * _shake_mul, 0.2)
	elif src_unit == &"wizard" and not e.tg.is_empty():
		vfx.spawn(&"wizard_impact", _pos_of(e.tg[0]))
		_se(&"sw_wizard_impact")
	elif src_unit == &"archer":
		_se(&"sw_arrow_hit")
	if tower_hit:
		_se(&"hit_tower")


func _number(pos: Vector3, v: int, kind: StringName) -> void:
	if _show_numbers:
		numbers.show_number(pos, v, kind)


func _flush_slime() -> void:
	if _slime_sum.is_empty():
		return
	for tg in _slime_sum:
		_number(_pos_of(tg) + Vector3(0, 2.4 if _towers.has(tg) else 1.8, 0), int(_slime_sum[tg]), &"phys")
	_slime_sum.clear()
