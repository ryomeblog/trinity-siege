class_name UnitDemo
extends Control
## カード詳細の「使い方リプレイ」（S03・S06・S05 のキャラ情報）。
## data/unit_demos.json の小さな布陣を戦闘シミュレータで計算し（demo：勝敗なし。タワーは towers: true のときだけ撃つ）、
## BattleView で from〜to 秒を繰り返し再生する。カメラは自陣ユニットの中心を追う。表示されたら自動で始まる。

const DEMOS_PATH := "res://data/unit_demos.json"
const TPS := 20

static var _defs: Dictionary = {}
static var _cache: Dictionary = {}     # unit id -> [BattleResult, BattleInput]

var unit_id: StringName = &""
var _bv: BattleViewport
var _demo: Dictionary = {}
var _from: int = 0
var _to: int = 0
var _job: int = 0
var _tid: int = -1
var _cam: Vector3 = Vector3.INF


static func defs() -> Dictionary:
	if _defs.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEMOS_PATH))
		if parsed is Dictionary:
			_defs = (parsed as Dictionary).get("demos", {})
	return _defs


static func has_demo(id: StringName) -> bool:
	return defs().has(String(id))


## 計算だけ（テスト・先読み用）。to 秒まで進めた結果を返す。
static func compute(data: GameData, demo: Dictionary) -> BattleResult:
	var inp := BattleInput.make(7, 1, demo.get("ally", []), demo.get("enemy", []))
	var sim := BattleSimulator.new(data)
	sim.demo = true
	sim.demo_towers = bool(demo.get("towers", false))
	sim.setup(inp)
	# broken：最初から壊れている自陣のタワー（メインタワーの紹介で、手前のタワーを省く）
	for i: Variant in demo.get("broken", []):
		for t: TowerState in sim.towers:
			if t.side == 0 and t.index == int(i):
				t.alive = false
				t.hp = 0
				sim.events.append(BattleEvent.make(0, &"tower_down", t.uid))
	var end_t := int(float(demo.get("to", 8.0)) * TPS)
	while sim.tick < end_t and sim.step():
		pass
	var res := BattleResult.new()
	res.winner = -1
	res.ticks = sim.tick
	res.events = sim.events
	res.stats = sim.stats
	return res


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_bv = BattleViewport.new()
	_bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bv.offset_left = 1
	_bv.offset_top = 1
	_bv.offset_right = -1
	_bv.offset_bottom = -1
	_bv.viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(_bv)
	var v := _bv.view
	v.play_sound = false
	v.bgm_layers = false
	v.allow_cutin = false
	_demo = defs().get(String(unit_id), {})
	if _demo.is_empty():
		return
	_from = int(float(_demo.get("from", 0.0)) * TPS)
	_to = int(float(_demo.get("to", 8.0)) * TPS)
	v.camera.focus_dist = float(_demo.get("view_m", 30.0))
	v.camera.focus = Vector3(0, 0, 3)
	v.camera.apply()
	_start()


func _exit_tree() -> void:
	_job += 1
	if _tid >= 0:
		WorkerThreadPool.wait_for_task_completion(_tid)
		_tid = -1


func _start() -> void:
	var key := String(unit_id)
	if not _cache.has(key):
		_job += 1
		var job := _job
		var gd: GameData = _bv.view.data
		var demo := _demo
		var box := {}
		_tid = WorkerThreadPool.add_task(func() -> void:
			box["r"] = UnitDemo.compute(gd, demo))
		while not WorkerThreadPool.is_task_completed(_tid):
			await get_tree().process_frame
			if job != _job or not is_inside_tree():
				return
		WorkerThreadPool.wait_for_task_completion(_tid)
		_tid = -1
		var res: BattleResult = box.get("r")
		if res == null:
			return
		_cache[key] = [res, BattleInput.make(7, 1, _demo.get("ally", []), _demo.get("enemy", []))]
	var c: Array = _cache[key]
	var v := _bv.view
	v.play(c[0], c[1], int(_demo.get("speed", 1)))
	if _from > 0:
		v.seek(_from)
	_cam = Vector3.INF


func _process(delta: float) -> void:
	if _bv == null or _bv.view.result == null:
		return
	var v := _bv.view
	var shown := is_visible_in_tree()
	if v.paused == shown:
		v.pause(not shown)
	if not shown:
		return
	# 繰り返し（演出は seek で切る）
	if v.current_tick() >= mini(_to, v.total_ticks()) - 1:
		v.seek(_from)
	# 自陣ユニットの中心を少し敵側に寄せて追う（follow: 1 なら敵ユニットを、少し自陣側に寄せて追う。タワーの紹介）
	var fs := int(_demo.get("follow", 0))
	var c: Variant = v.side_center(fs)
	if c is Vector3:
		var goal: Vector3 = (c as Vector3) + Vector3(0, 0, -3.0 if fs == 0 else 3.0)
		_cam = goal if _cam == Vector3.INF else _cam.lerp(goal, clampf(delta * 3.0, 0.0, 1.0))
		v.camera.focus = _cam
		v.camera.apply()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.15, 0.85))
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(TsColors.GOLD, 0.22), false, 2.0)
