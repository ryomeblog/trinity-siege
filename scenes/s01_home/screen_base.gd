class_name ScreenBase
extends Control
## 画面の共通処理：Space＝主要アクション、Esc/B＝戻る、初期フォーカス（IMPLEMENTATION_PLAN §7.2）。
## 派生クラスは _build() で UI を組み、initial_focus を決め、_primary() / _cancel() を実装する。

var initial_focus: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	if initial_focus and is_inside_tree():
		initial_focus.grab_focus()
	InputHints.device_changed.connect(_on_device_changed)


func _build() -> void:
	pass


## Space（キーボード）。既定は何もしない。
func _primary() -> void:
	pass


## Esc / B。既定は前の画面へ。
func _cancel() -> void:
	AudioBus.play_se(&"ui_cancel")
	App.back()


func _on_device_changed(is_pad: bool) -> void:
	if is_pad and get_viewport() and get_viewport().gui_get_focus_owner() == null and initial_focus and initial_focus.is_visible_in_tree():
		initial_focus.grab_focus()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_SPACE:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		get_viewport().set_input_as_handled()
		_primary()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()
	elif event.is_action_pressed("act_secondary"):
		get_viewport().set_input_as_handled()
		_secondary()
	elif event.is_action_pressed("tab_prev"):
		get_viewport().set_input_as_handled()
		_tab(-1)
	elif event.is_action_pressed("tab_next"):
		get_viewport().set_input_as_handled()
		_tab(1)


## X（パッド）／Delete・R（キーボード）。
func _secondary() -> void:
	pass


## LB/RB（Q/E）。
func _tab(_dir: int) -> void:
	pass
