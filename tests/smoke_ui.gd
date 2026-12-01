extends RefCounted
## T-INPUT-1：各画面をヘッドレスで生成し、初期フォーカスがあること・フォーカス可能な部品すべてに
## 有効な隣接（focus_neighbor_*）があり、初期フォーカスから辿れることを確かめる（IMPLEMENTATION_PLAN §7.2）。
## セーブは一時ファイルに逃がし、終了後に元へ戻す。
## run_tests.gd は SceneTree._initialize の中（ルートがまだツリーに入っておらず autoload の _ready 前）で
## テストを呼ぶため、その場合はルートの ready まで遅らせて実行し、失敗があれば終了コードを 1 にする。

const SCREENS := ["s01", "s02", "s03", "s05", "s08", "s09", "s10", "s06", "s07", "s11", "s12", "s13"]
## 試合の準備が要る画面
const NEED_FLOW := ["s05", "s06", "s07", "s08", "s09"]
## 他の担当の画面（シーンが無ければ飛ばす）。結果は警告として表示し、失敗には数えない。
const OPTIONAL := ["s06", "s07", "s11", "s12"]

var t: Object
var data: GameData
var _pending: Array[String] = []
var _failed := 0
var _soft := false
var _warned := 0
static var _keep: Object = null


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	var out: Array[String] = []
	for s: String in SCREENS:
		out.append("ui_focus_" + s)
	return out


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _run(screen: String) -> void:
	var root := _root()
	if not root.is_inside_tree():
		if _pending.is_empty():
			_keep = self
			root.ready.connect(_run_pending, CONNECT_ONE_SHOT)
		_pending.append(screen)
		return
	_run_now(screen)


func _run_pending() -> void:
	print("  (T-INPUT-1: UI smoke after root ready)")
	for s: String in _pending:
		var before: int = _failed
		var wbefore: int = _warned
		_run_now(s)
		print(("  ok   " if _failed == before else "  FAIL ") + "ui_focus_" + s + ("  (warnings, other owner)" if _warned != wbefore else ""))
	print("T-INPUT-1: %d failures, %d warnings" % [_failed, _warned])
	if _failed > 0:
		(Engine.get_main_loop() as SceneTree).quit(1)
	_keep = null


func _check(cond: bool, msg: String) -> void:
	if _soft:
		if not cond:
			_warned += 1
			print("    WARN " + msg)
		return
	t.check(cond, msg)
	if not cond:
		_failed += 1


func _run_now(screen: String) -> void:
	_soft = screen in OPTIONAL
	var root := _root()
	var app: Node = root.get_node_or_null("App")
	var save: Node = root.get_node_or_null("SaveData")
	if app == null or save == null:
		_check(false, "T-INPUT-1 autoloads available")
		return
	var path: String = app.SCREENS.get(StringName(screen), "")
	if not ResourceLoader.exists(path):
		if screen in OPTIONAL:
			return
		_check(false, "T-INPUT-1 %s scene exists" % screen)
		return
	# セーブ・試合状態の退避
	var saved_d: Dictionary = save.d.duplicate(true)
	var saved_path: String = save.path
	var saved_state: Dictionary = app.match_state
	var saved_params: Dictionary = app.params
	save.path = "user://smoke_ui_save.json"
	app.params = {}
	if screen in NEED_FLOW:
		_setup_match(screen)
	var packed: PackedScene = load(path)
	_check(packed != null and packed.can_instantiate(), "T-INPUT-1 %s instantiates" % screen)
	if packed == null:
		_restore(save, app, saved_d, saved_path, saved_state, saved_params)
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	_check_focus(screen, scene)
	root.remove_child(scene)
	scene.free()
	_restore(save, app, saved_d, saved_path, saved_state, saved_params)


func _restore(save: Node, app: Node, d: Dictionary, path: String, state: Dictionary, params: Dictionary) -> void:
	if FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	save.d = d
	save.path = path
	app.match_state = state
	app.params = params


func _setup_match(screen: String) -> void:
	var flow := MatchFlow.start_normal()
	if screen == "s08":
		_play_round(flow)
	elif screen == "s09":
		var guard := 0
		while not flow.is_over() and guard < 5:
			_play_round(flow)
			guard += 1


func _play_round(flow: MatchFlow) -> void:
	var r := flow.controller.current_round()
	var p: Array = flow.controller.opponent_placements(r).filter(func(x: Placement) -> bool: return flow.controller.deck.has(x.unit_id))
	var res := flow.compute_round(p)
	flow.commit(p, res)


func _focusable(n: Node, out: Array[Control]) -> void:
	for c in n.get_children():
		if c is Control:
			var cc := c as Control
			if not cc.is_visible_in_tree():
				continue
			if cc.focus_mode == Control.FOCUS_ALL:
				out.append(cc)
		_focusable(c, out)


func _neighbors(c: Control) -> Array[Control]:
	var out: Array[Control] = []
	for np: NodePath in [c.focus_neighbor_left, c.focus_neighbor_top, c.focus_neighbor_right, c.focus_neighbor_bottom]:
		if np.is_empty():
			continue
		var n := c.get_node_or_null(np)
		if n is Control and (n as Control).is_visible_in_tree() and (n as Control).focus_mode != Control.FOCUS_NONE:
			out.append(n)
	return out


func _check_focus(screen: String, scene: Node) -> void:
	var init: Control = null
	var v: Variant = scene.get("initial_focus")
	if v is Control:
		init = v
	if init == null:
		init = scene.get_viewport().gui_get_focus_owner()
	_check(init != null, "T-INPUT-1 %s has initial focus" % screen)
	if init == null:
		return
	_check(init.is_inside_tree() and init.focus_mode != Control.FOCUS_NONE and init.is_visible_in_tree(), "T-INPUT-1 %s initial focus is focusable" % screen)
	var list: Array[Control] = []
	_focusable(scene, list)
	_check(list.size() >= 1, "T-INPUT-1 %s has focusable controls" % screen)
	var bad: Array[String] = []
	for c in list:
		if c == init and list.size() == 1:
			continue
		if _neighbors(c).is_empty():
			bad.append(str(scene.get_path_to(c)))
	_check(bad.is_empty(), "T-INPUT-1 %s every focusable control has a neighbor: %s" % [screen, ", ".join(bad)])
	# 初期フォーカスから隣接をたどって全部に届くか
	var seen := {init: true}
	var queue: Array[Control] = [init]
	while not queue.is_empty():
		var cur: Control = queue.pop_front()
		for n in _neighbors(cur):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	var unreached: Array[String] = []
	for c in list:
		if not seen.has(c):
			unreached.append(str(scene.get_path_to(c)))
	_check(unreached.is_empty(), "T-INPUT-1 %s all focusable controls reachable from initial focus: %s" % [screen, ", ".join(unreached)])


func test_ui_focus_s01() -> void:
	_run("s01")


func test_ui_focus_s02() -> void:
	_run("s02")


func test_ui_focus_s03() -> void:
	_run("s03")


func test_ui_focus_s05() -> void:
	_run("s05")


func test_ui_focus_s06() -> void:
	_run("s06")


func test_ui_focus_s07() -> void:
	_run("s07")


func test_ui_focus_s08() -> void:
	_run("s08")


func test_ui_focus_s09() -> void:
	_run("s09")


func test_ui_focus_s10() -> void:
	_run("s10")


func test_ui_focus_s11() -> void:
	_run("s11")


func test_ui_focus_s12() -> void:
	_run("s12")


func test_ui_focus_s13() -> void:
	_run("s13")
