class_name TsConfirmDialog
extends Control
## 確認ダイアログ（S06 の配置 0 で開戦、S07 の降参）。はい／いいえ。B・Esc でいいえ。
##   var d := TsConfirmDialog.new(); add_child(d); d.open("本文"); var yes: bool = await d.decided

signal decided(yes: bool)

var _label: Label
var _yes: SlabButton
var _no: SlabButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := TsPanel.new()
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 34)
	panel.add_child(box)
	_label = Label.new()
	_label.add_theme_font_override("font", TsFonts.body_bold())
	_label.add_theme_font_size_override("font_size", 24)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size = Vector2(660, 0)
	box.add_child(_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	_no = _button(BattleView.txt("common.no"), &"dark")
	_yes = _button(BattleView.txt("common.yes"), &"gold")
	row.add_child(_no)
	row.add_child(_yes)
	_no.focus_neighbor_right = _yes.get_path()
	_yes.focus_neighbor_left = _no.get_path()
	_no.focus_neighbor_left = _no.get_path()
	_yes.focus_neighbor_right = _yes.get_path()
	_no.pressed.connect(_done.bind(false))
	_yes.pressed.connect(_done.bind(true))


func _button(s: String, v: StringName) -> SlabButton:
	var b := SlabButton.new()
	b.variant = v
	b.title_jp = s
	b.jp_size = 24
	b.custom_minimum_size = Vector2(260, 72)
	return b


func open(text: String) -> void:
	_label.text = text
	visible = true
	_no.grab_focus()


func _done(yes: bool) -> void:
	decided.emit(yes)
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_done(false)
