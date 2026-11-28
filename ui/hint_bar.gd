class_name HintBar
extends HBoxContainer
## パッド入力中だけ画面右下に出すボタンヒント（IMPLEMENTATION_PLAN §7.2）。
## set_hints([["a", "決定"], ["b", "戻る"]])。ボタン名は assets/ui/prompts/btn_<name>.png。


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 22)
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -40
	offset_bottom = -12
	visible = InputHints.is_pad
	InputHints.device_changed.connect(func(p: bool) -> void: visible = p)


func set_hints(items: Array) -> void:
	for c in get_children():
		c.queue_free()
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var tr := TextureRect.new()
		tr.texture = InputHints.icon(str(it[0]))
		tr.custom_minimum_size = Vector2(40, 40)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)
		var l := Label.new()
		l.text = str(it[1])
		l.add_theme_font_size_override("font_size", 20)
		row.add_child(l)
		add_child(row)
