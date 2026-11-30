class_name TsKit
extends RefCounted
## S06・S07・S12 で使う小さな UI 部品（ラベル・字間・アイコン・顔アイコン）。

static var _spaced: Dictionary = {}

const FACE_SHADER_CODE := "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); float d = length(UV - vec2(0.5)); c.a *= 1.0 - smoothstep(0.47, 0.5, d); COLOR = c * COLOR; }\n"
static var _face_shader: Shader


## 字間付きのフォント（wireframes の letter-spacing 相当）。
static func spaced(base: Font, spacing: int) -> Font:
	var key := "%d_%d" % [base.get_instance_id(), spacing]
	if not _spaced.has(key):
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = spacing
		_spaced[key] = fv
	return _spaced[key]


static func label(text: String, font: Font, size: int, color: Color = TsColors.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 英字の小見出し（Oswald 斜体・金・字間 .3em）。
static func lbl(text: String, size: int = 20, color: Color = TsColors.GOLD) -> Label:
	return label(text, spaced(TsFonts.en(), int(size * 0.3)), size, color)


static func en(text: String, size: int, color: Color = TsColors.TEXT) -> Label:
	return label(text, TsFonts.en(), size, color)


static func icon(name: String, size: float, color: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/icons/%s.svg" % name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(size, size)
	tr.modulate = color
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## 丸い顔アイコン（assets/characters/<id>/<id>_face.png）。
static func face(unit_id: StringName, size: float) -> Control:
	var bg := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#16203a")
	sb.set_corner_radius_all(int(size / 2))
	sb.border_color = Color(TsColors.GOLD, 0.45)
	sb.set_border_width_all(1)
	bg.add_theme_stylebox_override("panel", sb)
	bg.custom_minimum_size = Vector2(size, size)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	var p := "res://assets/characters/%s/%s_face.png" % [unit_id, unit_id]
	tr.texture = load(p) if ResourceLoader.exists(p) else null
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _face_shader == null:
		_face_shader = Shader.new()
		_face_shader.code = FACE_SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = _face_shader
	tr.material = m
	bg.add_child(tr)
	return bg


static func face_path(unit_id: StringName) -> String:
	return "res://assets/characters/%s/%s_face.png" % [unit_id, unit_id]


## codex 製のパネル枠（assets/ui/frames/panel_frame.png、9-slice）を張った PanelContainer。margin は内側の余白。
static func frame_panel(margin: float = 30.0, alpha: float = 0.93) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", frame_style(margin))
	pc.self_modulate = Color(1, 1, 1, alpha)
	return pc


static func frame_style(margin: float = 30.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/frames/panel_frame.png")
	sb.texture_margin_left = 96
	sb.texture_margin_right = 96
	sb.texture_margin_top = 96
	sb.texture_margin_bottom = 96
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


## 平行四辺形の小ボタン（wireframes の .btn-sq）。
static func sq_button(text: String, w: float, h: float = 60.0, font_size: int = 24) -> SqButton:
	var b := SqButton.new()
	b.label = text
	b.font_size = font_size
	b.custom_minimum_size = Vector2(w, h)
	return b


## 秒 → "m:ss"
static func mmss(sec: float) -> String:
	var s := maxi(0, int(ceil(sec)))
	return "%d:%02d" % [s / 60, s % 60]


## 平行四辺形の小ボタン。active で金、icon（白い SVG 名）を中央に描ける。
class SqButton extends Button:
	var label: String = ""
	var icon_name: String = ""
	var font_size: int = 24
	var active: bool = false:
		set(v):
			active = v
			queue_redraw()
	var tint: Color = Color(0.078, 0.118, 0.204, 0.92)
	var fg_override: Color = Color(0, 0, 0, 0)
	var _icon: Texture2D

	func _ready() -> void:
		flat = true
		text = ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if icon_name != "":
			_icon = load("res://assets/ui/icons/%s.svg" % icon_name)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		pressed.connect(func() -> void:
			var ab := BattleView._autoload("AudioBus")
			if ab:
				ab.play_se(&"ui_click"))

	func set_icon_name(n: String) -> void:
		icon_name = n
		_icon = load("res://assets/ui/icons/%s.svg" % n)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := 12.0
		var pts := PackedVector2Array([Vector2(c, 0), Vector2(w, 0), Vector2(w - c, h), Vector2(0, h)])
		var col := tint
		if active:
			draw_polygon(pts, PackedColorArray([TsColors.GOLD_PALE, TsColors.GOLD, TsColors.GOLD_DARK, TsColors.GOLD]))
		else:
			if is_hovered():
				col = col.lightened(0.12)
			draw_polygon(pts, PackedColorArray([col]))
		if has_focus():
			var o := pts.duplicate()
			o.append(pts[0])
			draw_polyline(o, TsColors.GOLD, 3.0, true)
		var fg := TsColors.NAVY if active else TsColors.TEXT
		if fg_override.a > 0.0:
			fg = fg_override
		if disabled:
			fg = Color(1, 1, 1, 0.35)
		if _icon:
			var s := 28.0
			draw_texture_rect(_icon, Rect2((w - s) / 2.0, (h - s) / 2.0, s, s), false, fg)
		elif label != "":
			var cjk := false
			for i in label.length():
				if label.unicode_at(i) >= 0x3000:
					cjk = true
			var f: Font = TsFonts.body_bold() if cjk else TsFonts.en()
			var ts := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			draw_string(f, Vector2((w - ts.x) / 2.0, (h - f.get_height(font_size)) / 2.0 + f.get_ascent(font_size)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fg)
