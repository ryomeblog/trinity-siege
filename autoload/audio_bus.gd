extends Node
## 音（IMPLEMENTATION_PLAN §5.7）。バス：Master > BGM / SE / UI。
## play_bgm(id)：assets/audio/bgm/<id>.ogg をループ、play_se(id)：assets/audio/se/<id>.wav（同一 id は同時 4 まで）。

const SE_MAX_SAME := 4

var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _layer: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _current_bgm: StringName = &""
var _se_players: Dictionary = {}   # id -> Array[AudioStreamPlayer]
var _cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["BGM", "SE", "UI"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	_bgm_a = _player("BGM")
	_bgm_b = _player("BGM")
	_layer = _player("BGM")
	_jingle = _player("BGM")
	_jingle.finished.connect(_on_jingle_done)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


func set_volumes(master: int, bgm: int, se: int) -> void:
	_set_bus("Master", master)
	_set_bus("BGM", bgm)
	_set_bus("SE", se)
	_set_bus("UI", se)


func _set_bus(name: String, v: int) -> void:
	var i := AudioServer.get_bus_index(name)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, v / 100.0)))
		AudioServer.set_bus_mute(i, v <= 0)


func play_bgm(id: StringName, fade: float = 0.6) -> void:
	if id == _current_bgm and _bgm_a.playing:
		return
	_current_bgm = id
	var s := _stream("res://assets/audio/bgm/%s.ogg" % id)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = true
	var old := _bgm_a
	_bgm_a = _bgm_b
	_bgm_b = old
	_bgm_a.stream = s
	_bgm_a.volume_db = -40.0
	_bgm_a.play()
	var tw := create_tween()
	tw.tween_property(_bgm_a, "volume_db", 0.0, fade)
	tw.parallel().tween_property(_bgm_b, "volume_db", -40.0, fade)
	tw.tween_callback(_bgm_b.stop)
	set_layer(&"bgm_battle_sd", false)


func stop_bgm(fade: float = 0.6) -> void:
	_current_bgm = &""
	var tw := create_tween()
	tw.tween_property(_bgm_a, "volume_db", -40.0, fade)
	tw.tween_callback(_bgm_a.stop)


## bgm_battle の上に重ねるレイヤー（サドンデス）。
func set_layer(id: StringName, on: bool) -> void:
	if not on:
		_layer.stop()
		return
	var s := _stream("res://assets/audio/bgm/%s.ogg" % id)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = true
	_layer.stream = s
	_layer.play(_bgm_a.get_playback_position() if _bgm_a.playing else 0.0)


## ジングル：BGM を −12dB に下げて鳴らし、終わったら戻す。
func play_jingle(id: StringName) -> void:
	var s := _stream("res://assets/audio/bgm/%s.ogg" % id)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = false
	_jingle.stream = s
	_jingle.play()
	_bgm_a.volume_db = -12.0


func _on_jingle_done() -> void:
	var tw := create_tween()
	tw.tween_property(_bgm_a, "volume_db", 0.0, 0.5)


func play_se(id: StringName, bus: String = "SE") -> void:
	var s := _stream("res://assets/audio/se/%s.wav" % id)
	if s == null:
		return
	var list: Array = _se_players.get(id, [])
	var p: AudioStreamPlayer = null
	for q: AudioStreamPlayer in list:
		if not q.playing:
			p = q
			break
	if p == null:
		if list.size() < SE_MAX_SAME:
			p = _player(bus)
			list.append(p)
			_se_players[id] = list
		else:
			# 最古（再生位置が最も進んでいるもの）を止めて使う
			p = list[0]
			for q: AudioStreamPlayer in list:
				if q.get_playback_position() > p.get_playback_position():
					p = q
	p.bus = "UI" if String(id).begins_with("ui_") else bus
	p.stream = s
	p.play()
