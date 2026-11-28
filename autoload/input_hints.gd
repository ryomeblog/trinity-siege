extends Node
## 最後に使った入力（マウス・キーボード／パッド）を記録する。パッド入力中だけボタンヒントを表示する。

signal device_changed(is_pad: bool)

var is_pad: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var pad: bool = event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4)
	var mouse: bool = event is InputEventMouseButton or event is InputEventKey or (event is InputEventMouseMotion and event.relative.length() > 2.0)
	if pad and not is_pad:
		is_pad = true
		device_changed.emit(true)
	elif mouse and is_pad:
		is_pad = false
		device_changed.emit(false)


## ヒント帯の 1 項目：[ボタン画像のパス, 文言]。
static func icon(button: String) -> Texture2D:
	return load("res://assets/ui/prompts/btn_%s.png" % button)
