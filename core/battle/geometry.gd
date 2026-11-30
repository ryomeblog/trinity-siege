class_name BattleGeometry
extends RefCounted
## 戦場の座標（DESIGN §3、IMPLEMENTATION_PLAN §3.1）。絶対座標：side 0 のメインが y=0、side 1 のメインが y=32000。
## x は鏡映しない（左右は両陣営で共通）。

const FIELD_Y := 32000
const FIELD_HALF_X := 9500          # 戦場の端（中心がこの内側）
const RIVER_LO := 14000             # 川（RIVER_LO < y < RIVER_HI は水）
const RIVER_HI := 18000
const BRIDGE_X: Array[int] = [-6000, 0, 6000]
const LANE_X: Array[int] = [-6000, 0, 6000]   # 見た目の道の中心（橋と同じ）
const BRIDGE_HALF := 1200           # 橋の上とみなす x の幅（中心 ±）
const TOWER_POS: Array[Vector2i] = [Vector2i(-6000, 5000), Vector2i(0, 5000), Vector2i(6000, 5000), Vector2i(0, 0)]
const TOWER_FOOT: Array[int] = [1500, 1500, 1500, 2000]   # 配置禁止の範囲に使う半径（DESIGN §3.1）

# 配置マス（DESIGN §3.2）
const CELL := 1000
const CELL_COLS := 18
const CELL_ROWS := 13
const CELL_X0 := -8500              # cx = 0 の中心 x
const CELL_Y0 := 1500               # cy = 0 の中心 y（自陣基準）
const SPAWN_MIN_Y := 500


static func mirror_y(y: int, side: int) -> int:
	return y if side == 0 else FIELD_Y - y


## 自陣基準の y（side 1 は鏡映）。
static func rel_y(y: int, side: int) -> int:
	return mirror_y(y, side)


static func tower_pos(side: int, index: int) -> Vector2i:
	var p := TOWER_POS[index]
	return Vector2i(p.x, mirror_y(p.y, side))


# ---------------------------------------------------------------- 配置マス

## マスの中心（自陣基準）。
static func cell_center_rel(cx: int, cy: int) -> Vector2i:
	return Vector2i(CELL_X0 + cx * CELL, CELL_Y0 + cy * CELL)


## マスの中心（絶対座標）。
static func cell_center(side: int, cx: int, cy: int) -> Vector2i:
	var p := cell_center_rel(cx, cy)
	return Vector2i(p.x, mirror_y(p.y, side))


## 配置できるマスか（範囲内かつタワーの上でない）。
static func cell_ok(cx: int, cy: int) -> bool:
	if cx < 0 or cx >= CELL_COLS or cy < 0 or cy >= CELL_ROWS:
		return false
	var p := cell_center_rel(cx, cy)
	for i in 4:
		var t := TOWER_POS[i]
		var lim: int = TOWER_FOOT[i] + CELL / 2
		if absi(p.x - t.x) < lim and absi(p.y - t.y) < lim:
			return false
	return true


## 自陣基準の座標に最も近いマス（範囲外なら (-1,-1)）。UI のドロップ判定用。
static func cell_at_rel(x: int, ry: int) -> Vector2i:
	var cx: int = floori(float(x - CELL_X0 + CELL / 2) / CELL)
	var cy: int = floori(float(ry - CELL_Y0 + CELL / 2) / CELL)
	if cx < 0 or cx >= CELL_COLS or cy < 0 or cy >= CELL_ROWS:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


## 占有範囲（左下の角 (cx,cy) から w×h マス）のマス一覧（DESIGN §3.2）。
static func footprint_cells(cx: int, cy: int, w: int, h: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in h:
		for dx in w:
			out.append(Vector2i(cx + dx, cy + dy))
	return out


## 占有範囲のすべてのマスが配置可能か。
static func footprint_ok(cx: int, cy: int, w: int, h: int) -> bool:
	for c in footprint_cells(cx, cy, w, h):
		if not cell_ok(c.x, c.y):
			return false
	return true


## 占有範囲が配置可能で、used（マスのキー y*100+x → true）と重ならないか。
static func fits(cx: int, cy: int, w: int, h: int, used: Dictionary) -> bool:
	if not footprint_ok(cx, cy, w, h):
		return false
	for c in footprint_cells(cx, cy, w, h):
		if used.has(c.y * 100 + c.x):
			return false
	return true


## 占有範囲のマスを used に記録する。
static func mark(cx: int, cy: int, w: int, h: int, used: Dictionary) -> void:
	for c in footprint_cells(cx, cy, w, h):
		used[c.y * 100 + c.x] = true


## 配置一覧の置き方を検査する。問題なければ ""、マスが置けない → "cell"、占有範囲が重なる → "overlap"。
static func layout_error(placements: Array, data: GameData) -> String:
	var used := {}
	for pl: Placement in placements:
		var def := data.unit(pl.unit_id)
		var w: int = def.footprint_w if def != null else 1
		var h: int = def.footprint_h if def != null else 1
		if not footprint_ok(pl.cx, pl.cy, w, h):
			return "cell"
		for c in footprint_cells(pl.cx, pl.cy, w, h):
			var key: int = c.y * 100 + c.x
			if used.has(key):
				return "overlap"
			used[key] = true
	return ""


## 召喚組の sub 番目の出現位置。1 体の組は占有範囲の中心、複数体の組は各マスの中心に 1 体ずつ（行 → 列の順）。
static func spawn_pos(side: int, cx: int, cy: int, w: int, h: int, sub: int, count: int) -> Vector2i:
	var p := cell_center_rel(cx, cy)
	var x: int = p.x
	var y: int = p.y
	if count > 1:
		# 占有範囲を「h 行 × 必要な列数」に等分し、その格子の中心に 1 体ずつ（10 体・4×2 なら 5 列 × 2 行）
		var rows: int = h
		var cols: int = (count + rows - 1) / rows
		var col: int = sub % cols
		var row: int = sub / cols
		var left: int = p.x - CELL / 2
		var bottom: int = p.y - CELL / 2
		x = left + (col * 2 + 1) * w * CELL / (cols * 2)
		y = bottom + (row * 2 + 1) * h * CELL / (rows * 2)
	else:
		x += (w - 1) * CELL / 2
		y += (h - 1) * CELL / 2
	x = clampi(x, -FIELD_HALF_X, FIELD_HALF_X)
	y = maxi(y, SPAWN_MIN_Y)
	return Vector2i(x, mirror_y(y, side))


# ---------------------------------------------------------------- 川と橋

static func in_water(x: int, y: int) -> bool:
	if y <= RIVER_LO or y >= RIVER_HI:
		return false
	return bridge_at(x) < 0


## x が橋の範囲に入っている橋の番号（なければ -1）。
static func bridge_at(x: int) -> int:
	for b in 3:
		if absi(x - BRIDGE_X[b]) <= BRIDGE_HALF:
			return b
	return -1


## 川をはさんで反対側にあるか。
static func across_river(y1: int, y2: int) -> bool:
	return (y1 <= RIVER_LO and y2 > RIVER_LO) or (y1 >= RIVER_HI and y2 < RIVER_HI)


## (px,py) から (gx,gy) へ向かうときに使う橋（距離の合計が最小、同じなら x の小さい橋）。
static func pick_bridge(px: int, py: int, gx: int, gy: int) -> int:
	var up: bool = gy > py
	var in_y: int = RIVER_LO if up else RIVER_HI
	var out_y: int = RIVER_HI if up else RIVER_LO
	var best := 0
	var best_d := -1
	for b in 3:
		var ex: int = clampi(px, BRIDGE_X[b] - BRIDGE_HALF, BRIDGE_X[b] + BRIDGE_HALF)
		var d: int = Fx.isqrt(Fx.dist2(px, py, ex, in_y)) + (RIVER_HI - RIVER_LO) + Fx.isqrt(Fx.dist2(ex, out_y, gx, gy))
		if best_d < 0 or d < best_d:
			best = b
			best_d = d
	return best


## (px,py) から (gx,gy) へ向かう次の中継点（川を渡る必要がなければ目標そのもの）。
static func next_waypoint(px: int, py: int, gx: int, gy: int) -> Vector2i:
	if py > RIVER_LO and py < RIVER_HI:
		# 橋の上：橋の範囲で出口へ（目標が同じ側の岸を越えていれば目標へ）
		var b := bridge_at(px)
		if b < 0:
			return Vector2i(gx, gy)
		var lo: int = BRIDGE_X[b] - BRIDGE_HALF
		var hi: int = BRIDGE_X[b] + BRIDGE_HALF
		if gy >= RIVER_HI:
			return Vector2i(clampi(gx, lo, hi), RIVER_HI + 1) if gy > RIVER_HI + 1 else Vector2i(clampi(gx, lo, hi), gy)
		if gy <= RIVER_LO:
			return Vector2i(clampi(gx, lo, hi), RIVER_LO - 1) if gy < RIVER_LO - 1 else Vector2i(clampi(gx, lo, hi), gy)
		return Vector2i(clampi(gx, lo, hi), gy)
	if not across_river(py, gy):
		return Vector2i(gx, gy)
	var b2 := pick_bridge(px, py, gx, gy)
	var ex: int = clampi(px, BRIDGE_X[b2] - BRIDGE_HALF, BRIDGE_X[b2] + BRIDGE_HALF)
	# 岸から 1 だけ橋に入った点（次の Tick から橋の上の扱い）
	return Vector2i(ex, RIVER_LO + 1 if gy > py else RIVER_HI - 1)


## 移動先を戦場の端と川で制限する。(ox,oy) は移動前。
static func constrain(ox: int, oy: int, nx: int, ny: int) -> Vector2i:
	nx = clampi(nx, -FIELD_HALF_X, FIELD_HALF_X)
	ny = clampi(ny, 0, FIELD_Y)
	if oy > RIVER_LO and oy < RIVER_HI:
		var b := bridge_at(ox)
		if b >= 0 and ny > RIVER_LO and ny < RIVER_HI:
			nx = clampi(nx, BRIDGE_X[b] - BRIDGE_HALF, BRIDGE_X[b] + BRIDGE_HALF)
		return Vector2i(nx, ny)
	if in_water(nx, ny):
		# 岸に沿って滑る
		ny = RIVER_LO if oy <= RIVER_LO else RIVER_HI
	return Vector2i(nx, ny)


## 転移先などの点を戦場の内側・水の外へ置く（水の上なら ref 側の岸）。
static func place_point(x: int, y: int, ref_y: int) -> Vector2i:
	x = clampi(x, -FIELD_HALF_X, FIELD_HALF_X)
	y = clampi(y, 0, FIELD_Y)
	if in_water(x, y):
		y = RIVER_LO if ref_y <= (RIVER_LO + RIVER_HI) / 2 else RIVER_HI
	return Vector2i(x, y)
