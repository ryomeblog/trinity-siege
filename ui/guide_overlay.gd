class_name GuideOverlay
extends Control
## 初回ガイド（IMPLEMENTATION_PLAN §7.1）。対象を光らせ、横に吹き出し（Panel＋本文 22px）。
## 右下に「次へ（A / クリック）」「スキップ（Y / Esc）」。スキップで全ガイド終了。完了・スキップで flags.guideDone = true を保存。
##   var g := GuideOverlay.new(); add_child(g); g.start([{"rect": Callable→Rect2, "text": "..."}, ...]); await g.finished

signal finished(skipped: bool)

var _steps: Array = []
var _i: int = 0
var _rect: Rect2
var _balloon: TsPanel
var _label: Label
var _next_l: Label
var _skip_l: Label
var _t: float = 0.0


## 出すかどうか（T-GUIDE-1）：通常対戦・初回の試合（flow.is_first_guide）・1 ラウンド目・未スキップ・未完了のときだけ。
## screen：&"s06" / &"s07"。match_state は App.match_state（"guide_skipped" / "guide_s06_done" / "guide_s07_done" を見る）。
static func should_show(screen: StringName, mode: StringName, is_first_guide: bool, round_index: int, match_state: Dictionary) -> bool:
	if mode != &"normal" or not is_first_guide or round_index != 1:
		return false
	if bool(match_state.get("guide_skipped", false)):
		return false
	return not bool(match_state.get("guide_%s_done" % screen, false))


## 完了・スキップの記録。save_d は SaveData.d。
static func mark(screen: StringName, skipped: bool, save_d: Dictionary, match_state: Dictionary) -> void:
	match_state["guide_%s_done" % screen] = true
	if skipped:
		match_state["guide_skipped"] = true
	if not save_d.has("flags"):
		save_d["flags"] = {}
	save_d["flags"]["guideDone"] = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_balloon = TsPanel.new()
	_balloon.custom_minimum_size = Vector2(520, 0)
	_balloon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_balloon)
	_label = Label.new()
	_label.add_theme_font_override("font", TsFonts.body_bold())
	_label.add_theme_font_size_override("font_size", 22)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(440, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_balloon.add_child(col)
	col.add_child(_label)
	# 「次へ」「スキップ」は吹き出しの右下（画面下端のボタンと重ならないように）
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_next_l = _hint_label(BattleView.txt("guide.next"), TsColors.GOLD)
	_skip_l = _hint_label(BattleView.txt("guide.skip"), TsColors.TEXT_DIM)
	row.add_child(_next_l)
	row.add_child(_skip_l)
	visible = false


func _hint_label(s: String, c: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## steps：[{"rect": Callable（Rect2 を返す。この Control の座標）, "text": String}]
func start(steps: Array) -> void:
	_steps = steps
	_i = 0
	visible = true
	grab_focus()
	_show_step()


func _show_step() -> void:
	var st: Dictionary = _steps[_i]
	var rc: Variant = st.get("rect")
	_rect = (rc as Callable).call() if rc is Callable else Rect2(rc)
	_rect = _rect.grow(10)
	_label.text = str(st.get("text", ""))
	_balloon.reset_size()
	await get_tree().process_frame
	var bs := _balloon.get_combined_minimum_size()
	var p := Vector2(_rect.end.x + 28, _rect.position.y)
	if p.x + bs.x > size.x - 24:
		p.x = _rect.position.x - bs.x - 28
	if p.x < 24:
		p = Vector2(clampf(_rect.position.x, 24, size.x - bs.x - 24), _rect.position.y - bs.y - 28)
	if p.y < 24:
		p.y = _rect.end.y + 28
	p.y = clampf(p.y, 24, size.y - bs.y - 110)
	_balloon.position = p
	queue_redraw()


func _next() -> void:
	_i += 1
	if _i >= _steps.size():
		_finish(false)
	else:
		_show_step()


func _finish(skipped: bool) -> void:
	visible = false
	finished.emit(skipped)
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _skip_l.get_global_rect().has_point(event.global_position):
			_finish(true)
		else:
			_next()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("act_tertiary") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_finish(true)
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_next()


func _input(event: InputEvent) -> void:
	# ガイド中は下の画面に入力を通さない（キー・パッド）
	if visible and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		_unhandled_input(event)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var dim := Color(0.01, 0.02, 0.05, 0.62)
	var r := _rect
	draw_rect(Rect2(0, 0, w, r.position.y), dim)
	draw_rect(Rect2(0, r.end.y, w, h - r.end.y), dim)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
	draw_rect(Rect2(r.end.x, r.position.y, w - r.end.x, r.size.y), dim)
	var pulse := 0.6 + 0.4 * sin(_t * 4.0)
	for i in 4:
		draw_rect(r.grow(2 + i * 3), Color(TsColors.GOLD, (0.35 - i * 0.08) * pulse), false, 3.0)
	draw_rect(r, TsColors.GOLD, false, 3.0)
