@tool
class_name SlabButton
extends Button
## 平行四辺形ボタン（ART_DIRECTION §5、IMPLEMENTATION_PLAN §2.8）。
## variant：&"gold"（主要アクション）/ &"dark" / &"red"（チャレンジ）。title_en（Oswald 斜体）と title_jp を重ねて描く。

const CUT := 26.0

@export var variant: StringName = &"dark":
	set(v):
		variant = v
		queue_redraw()
@export var title_en: String = "":
	set(v):
		title_en = v
		queue_redraw()
@export var title_jp: String = "":
	set(v):
		title_jp = v
		queue_redraw()
@export var en_size: int = 44
@export var jp_size: int = 20
@export var align_center: bool = true
@export var accent_left: bool = false   # 左端に赤線（CHALLENGE）

var _flash: float = 0.0


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	text = ""
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button_down.connect(_on_down)
	button_up.connect(func() -> void: scale = Vector2.ONE)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	pivot_offset = size / 2.0


func _on_down() -> void:
	scale = Vector2(0.96, 0.96)
	_flash = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_flash", 0.0, 0.12)
	tw.parallel().tween_method(func(_v: float) -> void: queue_redraw(), 0.0, 1.0, 0.12)
	if has_node("/root/AudioBus"):
		get_node("/root/AudioBus").play_se(&"ui_click")


func _colors() -> Array:
	match variant:
		&"gold":
			return [TsColors.GOLD_PALE, TsColors.GOLD_DARK, TsColors.NAVY]
		&"red":
			return [Color("#FF6B86"), Color("#B81E3C"), Color.WHITE]
		_:
			return [Color(0.086, 0.125, 0.22, 0.95), Color(0.04, 0.063, 0.118, 0.95), TsColors.TEXT]


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cut := minf(CUT, h * 0.4)
	var pts := PackedVector2Array([Vector2(cut, 0), Vector2(w, 0), Vector2(w - cut, h), Vector2(0, h)])
	var cols := _colors()
	var hl := is_hovered() or has_focus()
	var c0: Color = cols[0].lightened(0.12) if hl and variant == &"dark" else cols[0]
	var c1: Color = cols[1]
	var grad := PackedColorArray([c0, c0.lerp(c1, 0.4), c1, c1.lerp(c0, 0.2)])
	if disabled:
		grad = PackedColorArray([Color(0.1, 0.12, 0.16, 0.7), Color(0.1, 0.12, 0.16, 0.7), Color(0.07, 0.08, 0.1, 0.7), Color(0.07, 0.08, 0.1, 0.7)])
	draw_polygon(pts, grad)
	if variant == &"dark":
		draw_line(Vector2(cut, 0), Vector2(w, 0), Color(TsColors.GOLD, 0.45), 1.5)
	if accent_left:
		draw_line(Vector2(cut, 0), Vector2(0, h), TsColors.ENEMY, 6.0)
	if has_focus():
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, TsColors.GOLD, 3.0, true)
	if _flash > 0.0:
		draw_polygon(pts, PackedColorArray([Color(1, 0.95, 0.75, 0.5 * _flash)]))
	var fg: Color = cols[2] if not disabled else Color(1, 1, 1, 0.35)
	var en_font := TsFonts.en()
	var jp_font := TsFonts.jp_display()
	var has_en := title_en != ""
	var has_jp := title_jp != ""
	var en_h := en_font.get_height(en_size) if has_en else 0.0
	var jp_h := jp_font.get_height(jp_size) if has_jp else 0.0
	var total := en_h + jp_h
	var y := (h - total) / 2.0
	if has_en:
		var ew := en_font.get_string_size(title_en, HORIZONTAL_ALIGNMENT_LEFT, -1, en_size).x
		var ex := (w - ew) / 2.0 if align_center else cut + 24.0
		draw_string(en_font, Vector2(ex, y + en_font.get_ascent(en_size)), title_en, HORIZONTAL_ALIGNMENT_LEFT, -1, en_size, fg)
		y += en_h
	if has_jp:
		var jw := jp_font.get_string_size(title_jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jp_size).x
		var jx := (w - jw) / 2.0 if align_center else cut + 26.0
		draw_string(jp_font, Vector2(jx, y + jp_font.get_ascent(jp_size)), title_jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jp_size, fg)
