class_name BattleCamera
extends Camera3D
## 固定カメラ（IMPLEMENTATION_PLAN §5.1）：fov 40（keep_height）、位置 (0, 35.2, 31.6)、俯角 −50°。
## 画面揺れ（表示のみ）と、S12 の「相手側」視点（フィールド中心で 180° 回転）。

const BASE_POS := Vector3(0, 35.2, 31.6)
const PITCH := -49.0   # §5.1 の −50 から wireframes に合わせて調整（許容 ±5）
const FOV := 43.0     # §5.1 の 40 から調整（許容 ±3）

var flipped: bool = false
## 画面上でフィールドを横にずらす量（m、S07 は右へ寄せる）。
var shift: Vector2 = Vector2.ZERO
var _shake_t: float = 0.0
var _shake_dur: float = 0.0
var _shake_amp: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 12345
	keep_aspect = Camera3D.KEEP_HEIGHT
	fov = FOV
	near = 0.5
	far = 300.0
	apply()


func apply() -> void:
	if flipped:
		position = Vector3(BASE_POS.x, BASE_POS.y, -BASE_POS.z)
		rotation_degrees = Vector3(PITCH, 180.0, 0.0)
	else:
		position = BASE_POS
		rotation_degrees = Vector3(PITCH, 0.0, 0.0)
	h_offset = shift.x
	v_offset = shift.y


func set_flipped(on: bool) -> void:
	flipped = on
	apply()


## amp：揺れ幅（m）。設定「揺れ」が off なら呼び出し側で 0 にする。
func shake(amp: float, dur: float) -> void:
	if amp <= 0.0:
		return
	_shake_amp = maxf(_shake_amp if _shake_t > 0.0 else 0.0, amp)
	_shake_dur = maxf(dur, 0.01)
	_shake_t = dur


func _process(delta: float) -> void:
	if _shake_t <= 0.0:
		return
	_shake_t -= delta
	if _shake_t <= 0.0:
		h_offset = shift.x
		v_offset = shift.y
		return
	var k := _shake_t / _shake_dur
	h_offset = shift.x + _rng.randf_range(-1.0, 1.0) * _shake_amp * k
	v_offset = shift.y + _rng.randf_range(-1.0, 1.0) * _shake_amp * k
