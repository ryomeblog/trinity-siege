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
	return ["layout_unit_detail", "layout_unit_modal", "layout_rank_modal", "layout_vs", "layout_title_banner", "layout_screens", "layout_training_s06"]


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
			# スクロールバーと内容のあいだに隙間がある（バーがタイルの枠に重ならない）
			var sc := box.get_parent().get_parent() as ScrollContainer
			var bar := sc.get_v_scroll_bar()
			var gap := sc.get_global_rect().end.x - bar.get_combined_minimum_size().x - box.get_global_rect().end.x
			_check(gap >= UnitDetail.SCROLL_GAP - 1, "LAYOUT unit detail %s %dx%d: gap between content and scrollbar %.0f px" % [uid, sz.x, sz.y, gap])
			host.free()


func test_layout_unit_modal() -> void:
	_defer(_unit_modal)


func _unit_modal() -> void:
	for sz: Vector2 in SIZES:
		var host := _host(sz)
		UnitDetail.open_modal(host, &"slime", "敵のデッキ", TsColors.ENEMY_SOFT)
		_report("unit modal %dx%d" % [sz.x, sz.y], host)
		host.free()
		var ld := data.leader(&"lumia")
		for k: Array in [[ld.side_tower_id, "side"], [ld.center_tower_id, "center"], [ld.main_tower_id, "main"]]:
			var host2 := _host(sz)
			UnitDetail.open_tower_modal(host2, data.tower(k[0]), String(k[1]), "タワー")
			_report("tower modal %s %dx%d" % [k[1], sz.x, sz.y], host2)
			host2.free()


func test_layout_rank_modal() -> void:
	_defer(_rank_modal)


func _rank_modal() -> void:
	for sz: Vector2 in SIZES:
		var host := _host(sz)
		RankLadder.open_modal(host)
		_report("rank modal %dx%d" % [sz.x, sz.y], host)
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
	# 戦闘 → S08（NEXT はトレーニングへ）→ S12 の今の試合のリプレイ
	var fl2 := MatchFlow.start_training({"leaders": ["lumia", "lumia"], "decks": [["guardian", "healer", "wizard", "assassin", "archer"], ["slime", "archer", "wizard", "healer", "guardian"]], })
	var mine := [Placement.make(&"guardian", 8, 11)]
	fl2.controller.set_opponent_round(1, Placement.list_to([Placement.make(&"archer", 8, 10)]))
	var res := fl2.compute_round(mine)
	await fl2.commit(mine, res)
	_check(fl2.controller.rounds.size() == 1 and not fl2.is_over() and fl2.last_input.placements[1].size() == 1, "TRAIN battle uses both placements and the match never ends")
	for sc: StringName in [&"s08", &"s12"]:
		app.params = {"current_match": true, "round": 1} if sc == &"s12" else {}
		var h2 := _host(Vector2(1920, 1080))
		var sn: Control = (load(app.SCREENS[sc]) as PackedScene).instantiate()
		h2.add_child(sn)
		_check(sn.is_inside_tree(), "TRAIN %s opens after a training battle" % sc)
		h2.free()
	app.params = {}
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
const SCREENS := ["s01", "s02", "s03", "s10", "s11", "s12", "s13"]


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


## トレーニングの配置（S06）：自分 → 敵の 2 段階とも崩れずに作れる。
func test_layout_training_s06() -> void:
	_defer(_training_s06)


func _training_s06() -> void:
	var app: Node = _root().get_node_or_null("App")
	var saved: Dictionary = app.match_state
	var packed: PackedScene = load(app.SCREENS[&"s06"])
	var fl := MatchFlow.start_training({"leaders": ["lumia", "lumia"], "decks": [["guardian", "healer", "wizard", "assassin", "archer"], ["slime", "archer", "wizard", "healer", "guardian"]]})
	fl.train_placements = [[Placement.make(&"guardian", 8, 11)], [Placement.make(&"slime", 4, 11), Placement.make(&"archer", 10, 8)]]
	var host := _host(Vector2(1920, 1080))
	var scene: Control = packed.instantiate()
	host.add_child(scene)
	_check(scene.get("placements").size() == 1 and scene.get("controller") == fl.controller, "TRAIN s06 starts on my side with my previous placement")
	scene.call("_set_edit_side", 1)
	_check(scene.get("placements").size() == 2 and scene.get("controller") == fl.enemy_controller and (scene.get("controller") as MatchController).deck.has(&"slime"),
		"TRAIN s06 switches the hand and placements to the enemy")
	_check(not (scene.get("_cost_box") as Control).visible, "TRAIN s06 has no cost limit (cost box hidden)")
	LayoutAudit.settle(host)
	var found := LayoutAudit.issues(host).filter(func(m: String) -> bool: return m.contains("grew wider"))
	_check(found.is_empty(), "LAYOUT training s06: %s" % "; ".join(found.slice(0, 4)))
	host.free()
	# S03 をトレーニングの敵の陣営で開いて保存：トレーニングの敵のデッキだけが変わり、自分のデッキの設定は変わらない
	var save: Node = _root().get_node("SaveData")
	var my_deck: Array = (save.d.get("deck", []) as Array).duplicate()
	var st := MatchFlow.training_state()
	st["decks"][1] = ["guardian", "healer", "wizard", "assassin", "archer"]
	app.params = {"training_side": 1}
	var h3 := _host(Vector2(1920, 1080))
	var s3: Control = (load(app.SCREENS[&"s03"]) as PackedScene).instantiate()
	h3.add_child(s3)
	var picked: Array = s3.get("picked")
	picked[4] = &"slime"
	var saved_path: String = save.path
	save.path = "user://layout_test_save.json"
	s3.call("_save")
	save.path = saved_path
	_check((st["decks"][1] as Array).has("slime") and (save.d.get("deck", []) as Array) == my_deck, "TRAIN S03 edits only the training enemy deck")
	h3.free()
	app.params = {}
	app.match_state = saved
