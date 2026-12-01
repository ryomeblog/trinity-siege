extends CanvasLayer
## 画面右上のトースト（短いお知らせ）。3.0 秒、複数は縦に積む。
## 称号の獲得は画面上部の大きなバナー（紋章・称号名・獲得条件）で 1 件ずつ順に見せる。

const BANNER_TEX := "res://assets/ui/title_banner.png"
const BANNER_SIZE := Vector2(1100, 204)
const BANNER_HOLD := 3.2

var _box: VBoxContainer
var _banner_queue: Array[String] = []
var _banner_busy: bool = false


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
	_banner_queue.append(id)
	if not _banner_busy:
		_next_banner()


func _next_banner() -> void:
	if _banner_queue.is_empty():
		_banner_busy = false
		return
	_banner_busy = true
	var id: String = _banner_queue.pop_front()
	var b := title_banner(id)
	add_child(b)
	AudioBus.play_se(&"result_stamp")
	# 左から斜めに滑り込み → 保持 → 右へ抜ける
	var vp := get_viewport().get_visible_rect().size
	var x := (vp.x - BANNER_SIZE.x) / 2.0
	b.position = Vector2(x - 260.0, 96.0)
	b.modulate.a = 0.0
	var tw := b.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "position:x", x, 0.28)
	tw.parallel().tween_property(b, "modulate:a", 1.0, 0.2)
	tw.tween_interval(BANNER_HOLD)
	tw.set_ease(Tween.EASE_IN)
	tw.tween_property(b, "position:x", x + 260.0, 0.24)
	tw.parallel().tween_property(b, "modulate:a", 0.0, 0.24)
	tw.tween_callback(func() -> void:
		b.queue_free()
		_next_banner())


## 称号獲得のバナー（テスト・撮影からも作れる）。左に紋章、右に「称号獲得」・称号名・獲得条件。
static func title_banner(id: String) -> Control:
	var d := Achievements.def_of(id)
	var root := Control.new()
	root.size = BANNER_SIZE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BANNER_TEX):
		var bg := TextureRect.new()
		bg.texture = load(BANNER_TEX)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.size = BANNER_SIZE
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)
	else:
		var panel := TsPanel.new()
		panel.size = BANNER_SIZE
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(panel)
	var ip := "res://" + str(d.get("icon", "assets/ui/title_badge.png"))
	var icon := TextureRect.new()
	icon.texture = load(ip) if ResourceLoader.exists(ip) else load("res://assets/ui/title_badge.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(48, 22)
	icon.size = Vector2(160, 160)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(icon)
	var v := VBoxContainer.new()
	v.position = Vector2(250, 26)
	v.size = Vector2(BANNER_SIZE.x - 310, 152)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	v.add_child(_label(GameDataProvider.t("toast.title_head"), TsFonts.body_bold(), 22, TsColors.GOLD))
	v.add_child(_label(str(d.get("name", id)), TsFonts.jp_display(), 48, TsColors.LIGHT))
	var how := _label(GameDataProvider.t("s12.how", [str(d.get("desc", ""))]), TsFonts.body(), 20, Color(TsColors.TEXT, 0.9))
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(BANNER_SIZE.x - 310, 0)
	v.add_child(how)
	return root


static func _label(text: String, font: Font, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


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
