extends Control
## S07 戦闘（UI_SPEC S07、wireframes #s07、IMPLEMENTATION_PLAN §4.3・§7）。
## 「ROUND n」の演出中に別スレッドで全 Tick を計算し、BattleView で再生する。終了で flow.commit() → S08。
## 操作：Esc / Start＝一時停止メニュー（再開・速度・降参〔通常のみ〕）、1/2/4 キー・LB/RB＝速度。

const FIELD_SHIFT := Vector2(-2.8, 0.0)   # フィールドを右へ寄せる（wireframes の left:120px）

var flow: MatchFlow
var placements: Array = []
var result: BattleResult
var speed: int = 2

var _bv: BattleViewport
var _view: BattleView
var _timer: Label
var _round_l: Label
var _dest_l: Label
var _lost_l: Label
var _speed_btns: Dictionary = {}
var _pause_btn: TsKit.SqButton
var _menu: Control
var _menu_speed: SlabButton
var _dialog: TsConfirmDialog
var _sending: Label
var _guide: GuideOverlay
var _hud_time: Control
var _speed_row: HBoxContainer
var _started: bool = false
var _done: bool = false
var _warned: bool = false
var initial_focus: Control
var _tid: int = -1


func _exit_tree() -> void:
	if _tid >= 0:
		WorkerThreadPool.wait_for_task_completion(_tid)
		_tid = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var app := get_node("/root/App")
	if not app.match_state.has("flow"):
		MatchFlow.start_normal()
	flow = app.match_state["flow"]
	placements = app.match_state.get("pending_placements", [])
	var ds: Variant = get_node("/root/Settings").get_value("defaultSpeed")
	speed = int(ds) if ds != null else 2
	if not speed in [1, 2, 4]:
		speed = 2
	get_node("/root/Achievements").suppress = true
	get_node("/root/AudioBus").play_bgm(&"bgm_battle")
	_build()
	initial_focus = _pause_btn
	_pause_btn.grab_focus()
	_run()


func _build() -> void:
	var bg := TsBackground.new()
	bg.glow_center = Vector2(0.5, 0.55)
	bg.glow_color = Color(0.91, 0.78, 0.48, 0.1)
	bg.glow2_color = Color(0, 0, 0, 0)
	bg.top_color = Color("#0A1120")
	bg.bottom_color = Color("#04070D")
	bg.shafts = false
	add_child(bg)
	var bd := BattleViewport.make_backdrop(0.45)
	bd.anchor_right = 1.0
	bd.offset_bottom = 420
	add_child(bd)
	_bv = BattleViewport.new()
	_bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bv)
	_view = _bv.view
	_view.play_sound = true
	_view.bgm_layers = true
	_view.camera.shift = FIELD_SHIFT
	_view.camera.apply()
	_view.show_field([flow.controller.leader_id, flow.controller.lineup.leader_id])
	_build_hud()
	_build_speed()
	var note := TsKit.label(BattleView.txt("s07.note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_left = 48
	note.offset_top = -78
	note.offset_bottom = -48
	add_child(note)
	_sending = TsKit.label(BattleView.txt("s07.sending"), TsFonts.body_bold(), 24, TsColors.GOLD)
	_sending.set_anchors_preset(Control.PRESET_CENTER)
	_sending.offset_left = -200
	_sending.offset_right = 200
	_sending.offset_top = 160
	_sending.offset_bottom = 200
	_sending.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sending.visible = false
	add_child(_sending)
	var hints := HintBar.new()
	add_child(hints)
	hints.offset_bottom = -124
	hints.set_hints([["lb", BattleView.txt("s07.hint_speed")], ["rb", ""], ["start", BattleView.txt("s07.hint_pause")]])


func _build_hud() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(40, 40)
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	# 時間
	var tbox := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = TsColors.NAVY
	sb.border_color = Color(TsColors.GOLD, 0.55)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(TsColors.GOLD, 0.3)
	sb.shadow_size = 20
	tbox.add_theme_stylebox_override("panel", sb)
	tbox.custom_minimum_size = Vector2(300, 118)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", -6)
	tbox.add_child(tv)
	_round_l = TsKit.label(BattleView.txt("s07.round", [flow.controller.current_round()]), TsKit.spaced(TsFonts.en(), 5), 20, TsColors.GOLD)
	_round_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_round_l)
	_timer = TsKit.en("1:30", 64, TsColors.TEXT)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_timer)
	col.add_child(tbox)
	_hud_time = tbox
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	col.add_child(spacer)
	col.add_child(_plate(flow.controller.wins[0], BattleView.txt("s07.you"), TsColors.ALLY))
	col.add_child(_plate(flow.controller.wins[1], BattleView.txt("s07.rival"), TsColors.ENEMY))
	# 破壊数
	var drow := HBoxContainer.new()
	drow.position = Vector2(56, 362)
	drow.add_theme_constant_override("separation", 30)
	add_child(drow)
	var d1 := HBoxContainer.new()
	d1.add_theme_constant_override("separation", 8)
	d1.add_child(TsKit.label(BattleView.txt("s07.destroyed"), TsFonts.body(), 18))
	_dest_l = TsKit.en("0", 24, TsColors.ALLY)
	d1.add_child(_dest_l)
	drow.add_child(d1)
	var d2 := HBoxContainer.new()
	d2.add_theme_constant_override("separation", 8)
	d2.add_child(TsKit.label(BattleView.txt("s07.lost"), TsFonts.body(), 18))
	_lost_l = TsKit.en("0", 24, TsColors.ENEMY_SOFT)
	d2.add_child(_lost_l)
	drow.add_child(d2)


func _plate(v: int, name: String, c: Color) -> Control:
	var p := Control.new()
	p.custom_minimum_size = Vector2(300, 80)
	p.draw.connect(func() -> void:
		var w := 300.0
		var h := 80.0
		var pts := PackedVector2Array([Vector2(18, 0), Vector2(w, 0), Vector2(w - 18, h), Vector2(0, h)])
		p.draw_polygon(pts, PackedColorArray([Color(c, 0.65), Color(c, 0.08), Color(c, 0.08), Color(c, 0.65)])))
	var row := HBoxContainer.new()
	row.position = Vector2(30, 0)
	row.size = Vector2(260, 80)
	row.add_theme_constant_override("separation", 16)
	var n := TsKit.en(str(v), 54, TsColors.TEXT)
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(n)
	var l := TsKit.label(name, TsKit.spaced(TsFonts.body(), 4), 18)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	p.add_child(row)
	return p


func _build_speed() -> void:
	_speed_row = HBoxContainer.new()
	_speed_row.add_theme_constant_override("separation", 8)
	_speed_row.anchor_left = 1.0
	_speed_row.anchor_right = 1.0
	_speed_row.anchor_top = 1.0
	_speed_row.anchor_bottom = 1.0
	_speed_row.offset_left = -420
	_speed_row.offset_right = -48
	_speed_row.offset_top = -108
	_speed_row.offset_bottom = -48
	_speed_row.alignment = BoxContainer.ALIGNMENT_END
	add_child(_speed_row)
	for s in [1, 2, 4]:
		var b := TsKit.sq_button(BattleView.txt("s07.speed", [s]), 84)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_speed.bind(s))
		_speed_row.add_child(b)
		_speed_btns[s] = b
	_pause_btn = TsKit.sq_button("", 100)
	_pause_btn.set_icon_name("pause")
	_pause_btn.focus_mode = Control.FOCUS_ALL
	_pause_btn.pressed.connect(_open_menu)
	_speed_row.add_child(_pause_btn)
	_update_speed_buttons()


func _set_speed(s: int) -> void:
	speed = s
	_view.set_speed(s)
	_update_speed_buttons()


func _update_speed_buttons() -> void:
	for s in _speed_btns:
		(_speed_btns[s] as TsKit.SqButton).active = s == speed
	if _menu_speed:
		_menu_speed.title_jp = BattleView.txt("s07.speed_item", [speed])


# ---------------------------------------------------------------- flow

func _run() -> void:
	var box := {}
	var pl := placements
	var f := flow
	var tid := WorkerThreadPool.add_task(func() -> void: box["r"] = f.compute_round(pl))
	_tid = tid
	await _intro()
	if not is_inside_tree():
		return
	while not WorkerThreadPool.is_task_completed(tid):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(tid)
	_tid = -1
	if not is_inside_tree():
		return
	result = box.get("r")
	if result == null:
		push_error("S07: battle computation failed")
		return
	_view.play(result, flow.last_input, speed, 0.6)
	_started = true
	_view.finished.connect(_on_finished)
	var app := get_node("/root/App")
	if GuideOverlay.should_show(&"s07", flow.mode, flow.is_first_guide, flow.controller.current_round(), app.match_state):
		_view.pause(true)
		_guide = GuideOverlay.new()
		add_child(_guide)
		_guide.start([
			{"rect": func() -> Rect2: return _hud_time.get_global_rect(), "text": BattleView.txt("guide.s07_1")},
			{"rect": func() -> Rect2: return _speed_row.get_global_rect(), "text": BattleView.txt("guide.s07_2")},
		])
		var skipped: bool = await _guide.finished
		GuideOverlay.mark(&"s07", skipped, get_node("/root/SaveData").d, app.match_state)
		get_node("/root/SaveData").save()
		_guide = null
		_view.pause(false)


## 斜めの帯 0.35s → 「ROUND n」0.55s → 角笛（IMPLEMENTATION_PLAN §4.3）。
func _intro() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	var st := {"band": 0.0, "fade": 1.0}
	layer.draw.connect(func() -> void:
		var w := layer.size.x
		var h := layer.size.y
		var cy := h * 0.5
		var bh := 220.0
		var k: float = st["band"]
		var x1 := lerpf(-w * 0.2, w * 1.2, k)
		var a: float = st["fade"]
		var pts := PackedVector2Array([Vector2(-200, cy - bh / 2 + 60), Vector2(x1, cy - bh / 2 - 40), Vector2(x1, cy + bh / 2 - 40), Vector2(-200, cy + bh / 2 + 60)])
		layer.draw_polygon(pts, PackedColorArray([Color(0.04, 0.07, 0.13, 0.92 * a), Color(0.08, 0.12, 0.21, 0.92 * a), Color(0.08, 0.12, 0.21, 0.92 * a), Color(0.04, 0.07, 0.13, 0.92 * a)]))
		layer.draw_line(pts[0], pts[1], Color(TsColors.GOLD, a), 4.0, true)
		layer.draw_line(pts[3], pts[2], Color(TsColors.GOLD, 0.6 * a), 2.0, true))
	var text := TsKit.en(BattleView.txt("s07.round_intro", [flow.controller.current_round()]), 132, TsColors.LIGHT)
	text.add_theme_color_override("font_outline_color", Color(TsColors.GOLD, 0.6))
	text.add_theme_constant_override("outline_size", 8)
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.modulate.a = 0.0
	text.rotation = deg_to_rad(-4.0)
	layer.add_child(text)
	text.pivot_offset = layer.size / 2.0
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		st["band"] = v
		layer.queue_redraw(), 0.0, 1.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(func() -> void:
		text.pivot_offset = layer.size / 2.0
		text.scale = Vector2(1.25, 1.25))
	tw.tween_property(text, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(text, "scale", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.43)
	tw.tween_callback(func() -> void: get_node("/root/AudioBus").play_se(&"round_horn"))
	tw.tween_method(func(v: float) -> void:
		st["fade"] = v
		text.modulate.a = v
		layer.queue_redraw(), 1.0, 0.0, 0.25)
	await tw.finished
	layer.queue_free()


func _on_finished() -> void:
	if _done:
		return
	_done = true
	_close_menu()
	get_node("/root/AudioBus").set_layer(&"bgm_battle_sd", false)
	if flow.mode == &"challenge":
		_sending.visible = true
	var r: Dictionary = await flow.commit(placements, result)
	get_node("/root/App").match_state["last_commit"] = r
	_sending.visible = false
	get_node("/root/App").match_state.erase("pending_placements")
	get_node("/root/App").goto(&"s08")


func _process(_delta: float) -> void:
	if not _started or result == null:
		return
	var t := _view.current_tick()
	if _view.is_sudden() or t > BattleView.NORMAL_TICKS:
		_timer.text = BattleView.txt("s07.sudden_short")
		_timer.add_theme_color_override("font_color", TsColors.ENEMY_SOFT)
	else:
		var rem := (BattleView.NORMAL_TICKS - t) / BattleView.TPS
		_timer.text = TsKit.mmss(rem)
		if rem <= 10.0 and not _warned and not _view.is_ended():
			_warned = true
			get_node("/root/AudioBus").play_se(&"time_warning")
		_timer.add_theme_color_override("font_color", TsColors.ENEMY_SOFT if rem <= 10.0 else TsColors.TEXT)
	var d := _view.destroyed()
	_dest_l.text = str(d[0])
	_lost_l.text = str(d[1])


# ---------------------------------------------------------------- pause menu

func _open_menu() -> void:
	if _menu != null or _done or not _started or _guide != null:
		return
	_view.pause(true)
	get_node("/root/AudioBus").play_se(&"ui_click")
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	var panel := TsPanel.new()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var t := TsKit.en(BattleView.txt("s07.pause_title"), 64, TsColors.LIGHT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := TsKit.label(BattleView.txt("s07.pause_sub"), TsKit.spaced(TsFonts.jp_display(), 7), 18, TsColors.GOLD)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var buttons: Array[SlabButton] = []
	var resume := _menu_button(BattleView.txt("s07.resume"), &"gold")
	resume.pressed.connect(_close_menu)
	buttons.append(resume)
	_menu_speed = _menu_button(BattleView.txt("s07.speed_item", [speed]), &"dark")
	_menu_speed.pressed.connect(func() -> void:
		_set_speed(2 if speed == 1 else (4 if speed == 2 else 1)))
	buttons.append(_menu_speed)
	if flow.mode == &"normal":
		var sur := _menu_button(BattleView.txt("s07.surrender"), &"red")
		sur.pressed.connect(_surrender)
		buttons.append(sur)
	for i in buttons.size():
		box.add_child(buttons[i])
		var up := buttons[(i - 1 + buttons.size()) % buttons.size()]
		var dn := buttons[(i + 1) % buttons.size()]
		buttons[i].focus_neighbor_top = up.get_path()
		buttons[i].focus_neighbor_bottom = dn.get_path()
		buttons[i].focus_neighbor_left = buttons[i].get_path()
		buttons[i].focus_neighbor_right = buttons[i].get_path()
	resume.grab_focus()


func _menu_button(s: String, v: StringName) -> SlabButton:
	var b := SlabButton.new()
	b.variant = v
	b.title_jp = s
	b.jp_size = 24
	b.custom_minimum_size = Vector2(480, 76)
	return b


func _close_menu() -> void:
	if _menu == null:
		return
	_menu.queue_free()
	_menu = null
	_menu_speed = null
	_pause_btn.grab_focus()
	if not _done:
		_view.pause(false)


func _surrender() -> void:
	_dialog = TsConfirmDialog.new()
	add_child(_dialog)
	_dialog.open(BattleView.txt("s07.surrender_confirm"))
	var yes: bool = await _dialog.decided
	_dialog = null
	if _menu == null:
		_pause_btn.grab_focus()
	if not yes or _done:
		return
	_done = true
	flow.surrender()
	get_node("/root/AudioBus").set_layer(&"bgm_battle_sd", false)
	get_node("/root/Achievements").release_pending()
	get_node("/root/App").match_state.erase("pending_placements")
	get_node("/root/App").goto(&"s09")


func _unhandled_input(event: InputEvent) -> void:
	if _dialog != null or _guide != null:
		return
	if event.is_action_pressed("pause"):
		if _menu:
			_close_menu()
		else:
			_open_menu()
	elif _menu != null and event.is_action_pressed("ui_cancel"):
		_close_menu()
	elif _menu == null and event.is_action_pressed("hand_1"):
		_set_speed(1)
	elif _menu == null and event.is_action_pressed("hand_2"):
		_set_speed(2)
	elif _menu == null and event.is_action_pressed("hand_4"):
		_set_speed(4)
	elif _menu == null and event.is_action_pressed("tab_prev"):
		_set_speed(maxi(1, speed / 2))
	elif _menu == null and event.is_action_pressed("tab_next"):
		_set_speed(mini(4, speed * 2))
	else:
		return
	accept_event()
