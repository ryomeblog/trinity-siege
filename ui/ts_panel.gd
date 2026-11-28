@tool
class_name TsPanel
extends PanelContainer
## 対角 2 か所を切ったパネル（ART_DIRECTION §5）。中身は通常の PanelContainer と同じく子に置く。

const CUT := 34.0

@export var tint: Color = Color(0, 0, 0, 0)   # 透明でなければ縁の色を変える（チャレンジは赤）


func _ready() -> void:
	add_theme_stylebox_override("panel", _margin_box())


func _margin_box() -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = 40
	s.content_margin_right = 40
	s.content_margin_top = 34
	s.content_margin_bottom = 34
	return s


func _draw() -> void:
	var w := size.x
	var h := size.y
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(w - CUT, 0), Vector2(w, CUT), Vector2(w, h), Vector2(CUT, h), Vector2(0, h - CUT)])
	draw_polygon(pts, PackedColorArray([TsColors.PANEL_TOP, TsColors.PANEL_TOP, TsColors.PANEL_BOTTOM, TsColors.PANEL_BOTTOM, TsColors.PANEL_BOTTOM, TsColors.PANEL_TOP]))
	var border := Color(TsColors.GOLD, 0.28) if tint.a == 0 else tint
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, border, 1.5, true)
