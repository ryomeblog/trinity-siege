@tool
class_name MagicCircle
extends TextureRect
## 回転する魔法陣（1 周 90 秒、reverse で 140 秒の逆回転）。

@export var reverse: bool = false
@export var tint: Color = Color(1, 1, 1, 0.5)


func _ready() -> void:
	texture = load("res://assets/ui/magic_circle.svg")
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = tint
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	pivot_offset = size / 2.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var period := 140.0 if reverse else 90.0
	rotation += (TAU / period) * delta * (-1.0 if reverse else 1.0)
