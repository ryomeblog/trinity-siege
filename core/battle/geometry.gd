class_name BattleGeometry
extends RefCounted
## 戦場の座標（DESIGN §3、IMPLEMENTATION_PLAN §3.1）。絶対座標：side 0 のメインが y=0、side 1 のメインが y=32000。

const FIELD_Y := 32000
const LANE_X: Array[int] = [-6000, 0, 6000]
const HALF_WIDTH := 2000
const ROW_Y: Array[int] = [12000, 10000, 8000]          # 前・中・後（side 0）
const TOWER_POS: Array[Vector2i] = [Vector2i(-6000, 5000), Vector2i(0, 5000), Vector2i(6000, 5000), Vector2i(0, 0)]
const SLOT_X: Array[int] = [0, -1200, 1200, -600, 600]
const ENEMY_TOWER_Y := 27000


static func mirror_y(y: int, side: int) -> int:
	return y if side == 0 else FIELD_Y - y


## 自陣基準の y（side 1 は鏡映）。
static func rel_y(y: int, side: int) -> int:
	return mirror_y(y, side)


static func tower_pos(side: int, index: int) -> Vector2i:
	var p := TOWER_POS[index]
	return Vector2i(p.x, mirror_y(p.y, side))


## index_in_slot：同じ枠の何番目の召喚組か、sub：組の中の番号（スライム 0..9）。
static func spawn_pos(side: int, lane: int, row: int, index_in_slot: int, sub: int, count: int) -> Vector2i:
	var x: int = LANE_X[lane] + SLOT_X[index_in_slot % 5]
	var y: int = ROW_Y[row] - 400 * (index_in_slot / 5)
	if count > 1:
		x += (sub % 5 - 2) * 500
		y += (sub / 5) * -500
	x = clampi(x, LANE_X[lane] - HALF_WIDTH, LANE_X[lane] + HALF_WIDTH)
	return Vector2i(x, mirror_y(y, side))


## 建物へ向かう経路（自分の位置より先のウェイポイント）。
static func path(side: int, lane: int) -> Array[Vector2i]:
	return [Vector2i(LANE_X[lane], mirror_y(ENEMY_TOWER_Y, side)), Vector2i(0, mirror_y(FIELD_Y, side))]


## レーンの回廊（中心線 ±2000）に収める。敵レーン塔より奥はメインへ斜めに合流する。
static func clamp_to_corridor(side: int, lane: int, x: int, y: int) -> Vector2i:
	y = clampi(y, 0, FIELD_Y)
	var ry: int = rel_y(y, side)
	var cx: int = LANE_X[lane]
	if ry > ENEMY_TOWER_Y:
		cx = LANE_X[lane] * (FIELD_Y - ry) / (FIELD_Y - ENEMY_TOWER_Y)
	return Vector2i(clampi(x, cx - HALF_WIDTH, cx + HALF_WIDTH), y)
