extends RefCounted
## UI の崩れ（はみ出し・押しつぶし・重なり）を LayoutAudit で検出する。
## - キャラ情報（S03・S06 の右パネル、S05 のモーダル）：全ユニット × 1920×1080 / 1920×1200（16:10）
## - VS 画面（S05）・称号獲得バナー
## smoke_ui と同じく、ルートがツリーに入る前に呼ばれたら ready まで遅らせ、失敗があれば終了コードを 1 にする。

const SIZES := [Vector2(1920, 1080), Vector2(1920, 1200)]

var t: Object
var data: GameData
var _pending: Array[Callable] = []
var _failed := 0
static var _keep: Object = null


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	return ["layout_unit_detail", "layout_unit_modal", "layout_vs", "layout_title_banner", "layout_screens"]


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _defer(f: Callable) -> void:
	var root := _root()
	if root.is_inside_tree():
		f.call()
		return
	if _pending.is_empty():
		_keep = self
		root.ready.connect(_run_pending, CONNECT_ONE_SHOT)
	_pending.append(f)


func _run_pending() -> void:
	print("  (layout checks after root ready)")
	for f in _pending:
		var before := _failed
		f.call()
		print(("  ok   " if _failed == before else "  FAIL ") + "layout: " + f.get_method())
	if _failed > 0:
		(Engine.get_main_loop() as SceneTree).quit(1)
	_keep = null


func _check(cond: bool, msg: String) -> void:
	t.check(cond, msg)
	if not cond:
		_failed += 1


## host（指定サイズ）を作ってルートに置く。
func _host(sz: Vector2) -> Control:
	var host := Control.new()
	host.size = sz
	_root().add_child(host)
	host.size = sz
	return host


func _report(what: String, host: Control) -> void:
	LayoutAudit.settle(host)
	var found := LayoutAudit.issues(host)
	_check(found.is_empty(), "LAYOUT %s: %s" % [what, "; ".join(found.slice(0, 6))])


func test_layout_unit_detail() -> void:
	_defer(_unit_detail)


func _unit_detail() -> void:
	for sz: Vector2 in SIZES:
		for uid: StringName in data.unit_order:
			var host := _host(sz)
			var box := UnitDetail.scroll_box(UnitDetail.right_panel(host))
			UnitDetail.build(box, uid)
			_report("unit detail %s %dx%d" % [uid, sz.x, sz.y], host)
			host.free()


func test_layout_unit_modal() -> void:
	_defer(_unit_modal)


func _unit_modal() -> void:
	for sz: Vector2 in SIZES:
		var host := _host(sz)
		UnitDetail.open_modal(host, &"slime", "敵のデッキ", TsColors.ENEMY_SOFT)
		_report("unit modal %dx%d" % [sz.x, sz.y], host)
		host.free()


func test_layout_vs() -> void:
	_defer(_vs)


func _vs() -> void:
	var app: Node = _root().get_node_or_null("App")
	if app == null:
		_check(false, "LAYOUT vs: App autoload")
		return
	var saved: Dictionary = app.match_state
	app.match_state = {"flow": MatchFlow.start_normal()}
	var packed: PackedScene = load(app.SCREENS[&"s05"])
	for sz: Vector2 in SIZES:
		var host := _host(sz)
		var scene: Control = packed.instantiate()
		host.add_child(scene)
		scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_report("vs %dx%d" % [sz.x, sz.y], host)
		host.free()
	app.match_state = saved


func test_layout_title_banner() -> void:
	_defer(_banner)


func _banner() -> void:
	var toast: Node = _root().get_node_or_null("Toast")
	var ach: Node = _root().get_node_or_null("Achievements")
	if toast == null or ach == null:
		_check(false, "LAYOUT banner: autoloads")
		return
	for dd: Dictionary in ach.defs:
		var host := _host(Vector2(1920, 1080))
		var b: Control = toast.title_banner(str(dd["id"]))
		b.clip_contents = true   # 板の外に文字が出たら検出する
		host.add_child(b)
		_report("title banner %s" % dd["id"], host)
		host.free()


## 主な画面を丸ごと（試合の準備が要らないもの）。画面の外へのはみ出しも調べる。
const SCREENS := ["s01", "s02", "s03", "s10", "s11", "s12"]


func test_layout_screens() -> void:
	_defer(_screens)


func _screens() -> void:
	var app: Node = _root().get_node_or_null("App")
	var save: Node = _root().get_node_or_null("SaveData")
	var saved_path: String = save.path
	save.path = "user://layout_test_save.json"
	for sc: String in SCREENS:
		var packed: PackedScene = load(app.SCREENS[StringName(sc)])
		for sz: Vector2 in SIZES:
			var host := _host(sz)
			host.clip_contents = true   # 画面の外＝はみ出し
			var scene: Control = packed.instantiate()
			host.add_child(scene)
			scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			# 画面全体では「中身で横に押し広げられた」ものだけを失敗にする（戻るボタンの左への張り出しや、
			# 見出しの装飾文字が枠より高いのは意図した表現）
			LayoutAudit.settle(host)
			var found := LayoutAudit.issues(host).filter(func(m: String) -> bool: return m.contains("grew wider"))
			_check(found.is_empty(), "LAYOUT screen %s %dx%d: %s" % [sc, sz.x, sz.y, "; ".join(found.slice(0, 6))])
			host.free()
	save.path = saved_path
