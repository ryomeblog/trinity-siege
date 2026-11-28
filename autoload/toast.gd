extends CanvasLayer
## 画面右上のトースト（称号獲得など）。3.0 秒、複数は縦に積む。

var _box: VBoxContainer


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = VBoxContainer.new()
	_box.anchor_left = 1.0
	_box.anchor_right = 1.0
	_box.offset_left = -560
	_box.offset_right = -40
	_box.offset_top = 40
	_box.add_theme_constant_override("separation", 10)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	Achievements.unlocked.connect(_on_unlocked)


func _on_unlocked(id: String) -> void:
	var d := Achievements.def_of(id)
	show_message(GameDataProvider.t("toast.title_unlocked", [str(d.get("name", id))]), load("res://" + str(d.get("icon", "assets/ui/title_badge.png"))))
	AudioBus.play_se(&"result_stamp")


func show_message(text: String, icon: Texture2D = null) -> void:
	var panel := TsPanel.new()
	panel.custom_minimum_size = Vector2(520, 96)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	if icon:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.custom_minimum_size = Vector2(56, 56)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TsFonts.body_bold())
	l.add_theme_font_size_override("font_size", 22)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	_box.add_child(panel)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.6)
	tw.tween_property(panel, "modulate:a", 0.0, 0.2)
	tw.tween_callback(panel.queue_free)
