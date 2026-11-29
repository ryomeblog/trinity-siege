extends Node
## SaveData.d.settings を実機に反映する（UI_SPEC S10）。set_value は即時反映＋保存。

signal changed(key: String, value: Variant)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	apply_all()
	get_window().focus_entered.connect(_on_focus.bind(true))
	get_window().focus_exited.connect(_on_focus.bind(false))


func s() -> Dictionary:
	return SaveData.d["settings"]


func get_value(key: String) -> Variant:
	return s().get(key)


func set_value(key: String, v: Variant) -> void:
	s()[key] = v
	_apply(key)
	SaveData.save()
	changed.emit(key, v)


func apply_all() -> void:
	for k in ["master", "windowMode", "vsync", "fpsCap", "muteInactive"]:
		_apply(k)


func _apply(key: String) -> void:
	var st := s()
	match key:
		"master", "bgm", "se":
			AudioBus.set_volumes(int(st["master"]), int(st["bgm"]), int(st["se"]))
		"windowMode", "windowSize":
			if DisplayServer.get_name() == "headless":
				return
			if st["windowMode"] == "fullscreen":
				get_window().mode = Window.MODE_FULLSCREEN
			else:
				get_window().mode = Window.MODE_WINDOWED
				var sz: Array = st.get("windowSize", [1600, 900])
				get_window().size = Vector2i(int(sz[0]), int(sz[1]))
				get_window().move_to_center()
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if st["vsync"] else DisplayServer.VSYNC_DISABLED)
		"fpsCap":
			Engine.max_fps = int(st["fpsCap"])
		"muteInactive":
			_on_focus(get_window().has_focus())


func toggle_fullscreen() -> void:
	set_value("windowMode", "windowed" if s()["windowMode"] == "fullscreen" else "fullscreen")


## 品質ごとの粒子倍率（IMPLEMENTATION_PLAN §5.6）。
func particle_scale() -> float:
	match str(s()["quality"]):
		"high": return 1.0
		"standard": return 0.4
		_: return 0.15


func _on_focus(focused: bool) -> void:
	if not bool(s().get("muteInactive", true)):
		AudioServer.set_bus_mute(0, false)
		return
	AudioServer.set_bus_mute(0, not focused)
