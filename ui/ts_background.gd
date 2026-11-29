@tool
class_name TsBackground
extends Control
## 画面背景：放射グラデーション＋星屑＋光条（wireframes の bg-default 相当）。全面アンカーで使う。

@export var glow_color: Color = Color(0.91, 0.78, 0.48, 0.22)
@export var glow_center: Vector2 = Vector2(0.3, 0.46)
@export var glow2_color: Color = Color(0.61, 0.48, 1.0, 0.16)
@export var glow2_center: Vector2 = Vector2(0.95, 0.1)
@export var top_color: Color = TsColors.NAVY
@export var bottom_color: Color = TsColors.INK
@export var dust: bool = true
@export var shafts: bool = true

var _stars: PackedVector2Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 160:
		_stars.append(Vector2(rng.randf(), rng.randf()))
	resized.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([top_color, top_color, bottom_color, bottom_color]))
	_glow(Vector2(w * glow_center.x, h * glow_center.y), maxf(w, h) * 0.45, glow_color)
	_glow(Vector2(w * glow2_center.x, h * glow2_center.y), maxf(w, h) * 0.35, glow2_color)
	if shafts:
		var x := -h
		while x < w:
			var p := PackedVector2Array([Vector2(x + 120, 0), Vector2(x + 150, 0), Vector2(x + 150 - h * 0.27, h), Vector2(x + 120 - h * 0.27, h)])
			draw_polygon(p, PackedColorArray([Color(1, 0.95, 0.79, 0.045)]))
			x += 260
	if dust:
		for i in _stars.size():
			var c := Color(1, 0.95, 0.79, 0.5) if i % 3 else Color(0.37, 0.83, 1, 0.35)
			draw_circle(Vector2(_stars[i].x * w, _stars[i].y * h), 1.2, c)


func _glow(c: Vector2, r: float, col: Color) -> void:
	var steps := 24
	for i in range(steps, 0, -1):
		var f := float(i) / steps
		draw_circle(c, r * f, Color(col.r, col.g, col.b, col.a * (1.0 - f) * 0.25))
