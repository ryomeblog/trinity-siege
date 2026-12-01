extends Node
## 画面遷移（三角ワイプ 0.30s）・入力アクションの登録・共通キー（F11）・テーマ設定。
## goto(&"s05", {mode = &"normal"}) で遷移。遷移先は App.params で受け取る。

const SCREENS := {
	&"s01": "res://scenes/s01_home/s01_home.tscn",
	&"s02": "res://scenes/s02_leader/s02_leader.tscn",
	&"s03": "res://scenes/s03_deck/s03_deck.tscn",
	&"s05": "res://scenes/s05_match/s05_match.tscn",
	&"s06": "res://scenes/s06_placement/s06_placement.tscn",
	&"s07": "res://scenes/s07_battle/s07_battle.tscn",
	&"s08": "res://scenes/s08_round_result/s08_round_result.tscn",
	&"s09": "res://scenes/s09_final/s09_final.tscn",
	&"s10": "res://scenes/s10_settings/s10_settings.tscn",
	&"s11": "res://scenes/s11_challenge/s11_challenge.tscn",
	&"s12": "res://scenes/s12_history/s12_history.tscn",
	&"s13": "res://scenes/s13_training/s13_training.tscn",
}

var params: Dictionary = {}
var current: StringName = &""
var history: Array[StringName] = []
## 試合中の状態（S05〜S09 で共有）：{controller: MatchController, mode, last_result, ...}
var match_state: Dictionary = {}

var _layer: CanvasLayer
var _wipe: Control
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# シーン切替の 1 コマに出る既定の灰色（#4D4D4D）を Ink にする（S07→S08 の灰色のコマ対策）
	RenderingServer.set_default_clear_color(TsColors.INK)
	get_tree().root.theme = TsTheme.build()
	_setup_input()
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_wipe = WipeOverlay.new()
	_layer.add_child(_wipe)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		Settings.toggle_fullscreen()
		get_viewport().set_input_as_handled()


func goto(screen: StringName, p: Dictionary = {}, push: bool = true) -> void:
	if _busy or not SCREENS.has(screen):
		return
	_busy = true
	if push and current != &"":
		history.append(current)
	params = p
	AudioBus.play_se(&"ui_wipe")
	await _wipe.play(true, 0.15)
	get_tree().change_scene_to_file(SCREENS[screen])
	current = screen
	await get_tree().process_frame
	await _wipe.play(false, 0.15)
	_busy = false


## 履歴をさかのぼって screen へ戻る（途中の画面は履歴から消す）。履歴に無ければ screen へ移るだけ。
func back_to(screen: StringName) -> void:
	var i := history.rfind(screen)
	if i >= 0:
		history.resize(i)
	goto(screen, {}, false)


func back() -> void:
	var prev: StringName = history.pop_back() if not history.is_empty() else &"s01"
	goto(prev, {}, false)


func home() -> void:
	history.clear()
	goto(&"s01", {}, false)


func t(key: String, args: Array = []) -> String:
	return GameDataProvider.t(key, args)


func _setup_input() -> void:
	_action("act_secondary", [KEY_DELETE, KEY_R], [JOY_BUTTON_X])
	_action("act_tertiary", [KEY_TAB], [JOY_BUTTON_Y])
	_action("tab_prev", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_action("tab_next", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START])
	_action("hand_1", [KEY_1], [])
	_action("hand_2", [KEY_2], [])
	_action("hand_3", [KEY_3], [])
	_action("hand_4", [KEY_4], [])
	_action("hand_5", [KEY_5], [])
	# ui_accept / ui_cancel は既定（Enter・Space・A / Esc・B）に Space と B を確実に足す
	_add_key("ui_accept", KEY_SPACE)
	_add_joy("ui_accept", JOY_BUTTON_A)
	_add_joy("ui_cancel", JOY_BUTTON_B)


func _action(name: String, keys: Array, joys: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name)
	for k in keys:
		_add_key(name, k)
	for j in joys:
		_add_joy(name, j)


func _add_key(name: String, key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	if not InputMap.action_has_event(name, e):
		InputMap.action_add_event(name, e)


func _add_joy(name: String, b: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	if not InputMap.action_has_event(name, e):
		InputMap.action_add_event(name, e)


## 三角ワイプ（ART_DIRECTION §6）：左下から斜めの三角が画面を覆い、次の画面で抜ける。
class WipeOverlay extends Control:
	var progress := 0.0
	var covering := true

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func play(cover: bool, dur: float) -> void:
		covering = cover
		mouse_filter = Control.MOUSE_FILTER_STOP if cover else Control.MOUSE_FILTER_IGNORE
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		progress = 0.0
		tw.tween_method(func(v: float) -> void:
			progress = v
			queue_redraw(), 0.0, 1.0, dur)
		await tw.finished
		if not cover:
			covering = true
			progress = 0.0
			queue_redraw()

	func _draw() -> void:
		# 大きさは画面全体（CanvasLayer 直下で size が 0 のままにならないように）
		var vs := get_viewport_rect().size
		var w := maxf(size.x, vs.x)
		var h := maxf(size.y, vs.y)
		var span := (w + h) * 1.2
		var p := progress if covering else 1.0 - progress
		if p <= 0.0:
			return
		var d := span * p
		var poly: PackedVector2Array
		if covering:
			# 左下から斜めに覆う
			poly = PackedVector2Array([Vector2(-10, h + 10), Vector2(-10, h + 10 - d), Vector2(-10 + d, h + 10)])
		else:
			# 右上へ抜ける
			poly = PackedVector2Array([Vector2(w + 10, -10), Vector2(w + 10, -10 + d), Vector2(w + 10 - d, -10)])
		draw_polygon(poly, PackedColorArray([TsColors.NAVY]))
		draw_line(poly[1], poly[2], TsColors.GOLD, 4.0, true)
