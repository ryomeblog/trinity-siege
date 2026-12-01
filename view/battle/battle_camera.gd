class_name BattleCamera
extends Camera3D
## 固定カメラ（IMPLEMENTATION_PLAN §5.1、BATTLE_REVIEW_CR_2「カメラ・画面占有率」）。
## 水平から 65° 見下ろす弱い透視（縦 FOV 26°、keep_height）。距離と注視点は「外壁の上端〜手前の外壁の下端が画面高の 82%、
## 下に 5% の余白」になるよう計算で決める（fit）。配置（S06）と戦闘（S07）で同じ投影・位置を使う。
## 画面揺れ（表示のみ）と、S12 の「相手側」視点（フィールド中心で 180° 回転）。

const PITCH := 55.0          # 水平からの見下ろし角（度）。BATTLE_REVIEW_CR_3 #8：65° → 55° で川付近の盤面幅を約 32% に
const FOV := 26.0
## 外壁（自陣側の外壁の下端・敵陣側の外壁の上端、BattleArena と同じ寸法）
const NEAR_EDGE := Vector3(0, -1.4, 19.0)
const FAR_EDGE := Vector3(0, 0.35, -19.0)
## 手前の外壁の下端から、奥のメイン塔の最上部（HP バー込み）までを画面高の 91.5% に収める（BATTLE_REVIEW_CR_3 #8：88〜92%）。
## 奥の塔の最上部は、塔の足元（z = −16）から画面の上方向へ FAR_TOWER_UP m（塔・炉心・HP バーの見かけの高さ）。
const FAR_TOWER := Vector3(0, 0, -16.0)
const FAR_TOWER_UP := 6.6
const SPAN := 1.9
const BOTTOM := -0.96        # 手前の外壁の下端（NDC）。奥の HP バーは画面端から 約 4%

var flipped: bool = false
## 画面上でフィールドをずらす量（m）。既定 0（HUD は盤面の外に置く）。
var shift: Vector2 = Vector2.ZERO
var pitch: float = PITCH
## 寄りの表示（カード詳細の使い方リプレイ）。focus_dist > 0 なら fit() を使わず focus を注視点にする。
var focus_dist: float = 0.0
var focus: Vector3 = Vector3.ZERO
var _target: Vector3 = Vector3.ZERO
var _dist: float = 90.0
var _shake_t: float = 0.0
var _shake_dur: float = 0.0
var _shake_amp: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 12345
	keep_aspect = Camera3D.KEEP_HEIGHT
	fov = FOV
	near = 5.0
	far = 400.0
	apply()


## 盤面の正規化デバイス座標（縦）。p は world（非反転時）。up_m：画面の上方向へ足す長さ（m、ビルボードの塔の高さ）。
func _ndc_y(p: Vector3, t: Vector3, d: float, up_m: float = 0.0) -> float:
	var th := deg_to_rad(pitch)
	var c := t + Vector3(0, sin(th), cos(th)) * d
	var v := p - c
	var up := Vector3(0, cos(th), -sin(th))
	var fwd := Vector3(0, -sin(th), -cos(th))
	return (v.dot(up) + up_m) / (v.dot(fwd) * tan(deg_to_rad(fov) * 0.5))


## 外壁が画面高の SPAN、下端が BOTTOM になる距離と注視点を求める。
func fit() -> void:
	var tz := 0.0
	var d := 90.0
	for _i in 30:
		var lo := 10.0
		var hi := 600.0
		for _j in 50:
			d = (lo + hi) * 0.5
			var span := _ndc_y(FAR_TOWER, Vector3(0, 0, tz), d, FAR_TOWER_UP) - _ndc_y(NEAR_EDGE, Vector3(0, 0, tz), d)
			if span > SPAN:
				lo = d
			else:
				hi = d
		var err := _ndc_y(NEAR_EDGE, Vector3(0, 0, tz), d) - BOTTOM
		if absf(err) < 0.0005:
			break
		# 注視点を奥へずらすと盤面は画面の下へ動く
		tz -= err * 6.0
	_target = Vector3(0, 0, tz)
	_dist = d


func apply() -> void:
	if focus_dist > 0.0:
		_target = focus
		_dist = focus_dist
	else:
		fit()
	var th := deg_to_rad(pitch)
	var off := Vector3(0, sin(th), cos(th)) * _dist
	if flipped:
		position = Vector3(_target.x, _target.y, -_target.z) + Vector3(off.x, off.y, -off.z)
		rotation_degrees = Vector3(-pitch, 180.0, 0.0)
	else:
		position = _target + off
		rotation_degrees = Vector3(-pitch, 0.0, 0.0)
	h_offset = shift.x
	v_offset = shift.y


func set_flipped(on: bool) -> void:
	flipped = on
	apply()


## amp：揺れ幅（m）。設定「揺れ」が off なら呼び出し側で 0 にする。
func shake(amp: float, dur: float) -> void:
	if amp <= 0.0:
		return
	amp *= _dist / 47.0   # 旧カメラ（距離 約 47m）と同じ見かけの揺れ幅にする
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
