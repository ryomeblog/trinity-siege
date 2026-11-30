class_name PlacementGrid
extends RefCounted
## 配置マス（DESIGN §3.2）と画面座標の対応（S06 のドラッグ＆ドロップ・カーソル用）。
## world は BattleView.world_of と同じ：1000 単位 = 1 m、x はそのまま、z = 16 − y/1000、地面は y = 0。
## 画面座標は BattleView のカメラがあるビューポート（BattleViewport）のローカル座標。

const GROUND_Y := 0.02


## マスの列 → 近い橋（0=左・1=中央・2=右）。表示用。
static func lane_of(cx: int) -> int:
	var x := BattleGeometry.cell_center_rel(cx, 0).x
	var best := 0
	for b in 3:
		if absi(x - BattleGeometry.BRIDGE_X[b]) < absi(x - BattleGeometry.BRIDGE_X[best]):
			best = b
	return best


## 論理座標（絶対）→ world。
static func world_of(x: float, y: float, h: float = GROUND_Y) -> Vector3:
	return Vector3(x / 1000.0, h, 16.0 - y / 1000.0)


## world → 論理座標（絶対、整数）。
static func logic_of(w: Vector3) -> Vector2i:
	return Vector2i(roundi(w.x * 1000.0), roundi((16.0 - w.z) * 1000.0))


## 画面座標から地面（y = 0）への交点。地面に当たらなければ null。
static func ground_at(camera: Camera3D, pos: Vector2) -> Variant:
	if camera == null or not camera.is_inside_tree():
		return null
	var o := camera.project_ray_origin(pos)
	var n := camera.project_ray_normal(pos)
	if absf(n.y) < 0.0001:
		return null
	var t := -o.y / n.y
	if t <= 0.0:
		return null
	return o + n * t


## 画面座標 → 自陣（side）のマス。マス目の外は (-1, -1)。
static func cell_at_screen(camera: Camera3D, pos: Vector2, side: int = 0) -> Vector2i:
	var g: Variant = ground_at(camera, pos)
	if g == null:
		return Vector2i(-1, -1)
	var l := logic_of(g)
	return BattleGeometry.cell_at_rel(l.x, BattleGeometry.rel_y(l.y, side))


## 占有範囲（w×h）を置くときの左下のマス（DESIGN §3.2）：ポインターが占有範囲の中心に来るように吸着する。
## 自陣のマス目の外なら (-1, -1)。マス目の中なら、占有範囲がマス目に収まるように寄せる。
static func anchor_at_screen(camera: Camera3D, pos: Vector2, w: int, h: int, side: int = 0) -> Vector2i:
	var g: Variant = ground_at(camera, pos)
	if g == null:
		return Vector2i(-1, -1)
	var l := logic_of(g)
	var rx: int = l.x
	var ry: int = BattleGeometry.rel_y(l.y, side)
	if BattleGeometry.cell_at_rel(rx, ry).x < 0:
		return Vector2i(-1, -1)
	# マスの連続座標（マス k は [k, k+1)）
	var fx := float(rx - BattleGeometry.CELL_X0 + BattleGeometry.CELL / 2) / BattleGeometry.CELL
	var fy := float(ry - BattleGeometry.CELL_Y0 + BattleGeometry.CELL / 2) / BattleGeometry.CELL
	var cx := roundi(fx - w / 2.0)
	var cy := roundi(fy - h / 2.0)
	return Vector2i(clampi(cx, 0, BattleGeometry.CELL_COLS - w), clampi(cy, 0, BattleGeometry.CELL_ROWS - h))


## 占有範囲の中心（world）。
static func footprint_world(cx: int, cy: int, w: int, h: int, side: int = 0) -> Vector3:
	var a := cell_world(cx, cy, side)
	var b := cell_world(cx + w - 1, cy + h - 1, side)
	return (a + b) / 2.0


## 占有範囲の外形の 4 隅（画面）。
static func footprint_polygon(camera: Camera3D, cx: int, cy: int, w: int, h: int, side: int = 0, inset: float = 0.0) -> PackedVector2Array:
	var a := cell_world(cx, cy, side)
	var b := cell_world(cx + w - 1, cy + h - 1, side)
	var x0 := minf(a.x, b.x) - 0.5 + inset
	var x1 := maxf(a.x, b.x) + 0.5 - inset
	var z0 := minf(a.z, b.z) - 0.5 + inset
	var z1 := maxf(a.z, b.z) + 0.5 - inset
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		out.append(camera.unproject_position(Vector3(p.x, GROUND_Y, p.y)))
	return out


## マスの中心（world）。
static func cell_world(cx: int, cy: int, side: int = 0) -> Vector3:
	var p := BattleGeometry.cell_center(side, cx, cy)
	return world_of(p.x, p.y)


## マスの中心（画面）。
static func cell_screen(camera: Camera3D, cx: int, cy: int, side: int = 0) -> Vector2:
	return camera.unproject_position(cell_world(cx, cy, side))


## マスの 4 隅（画面）。inset は内側へ縮める量（タイル）。
static func cell_polygon(camera: Camera3D, cx: int, cy: int, side: int = 0, inset: float = 0.0) -> PackedVector2Array:
	var c := cell_world(cx, cy, side)
	var h := 0.5 - inset
	var out := PackedVector2Array()
	for d: Vector2 in [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]:
		out.append(camera.unproject_position(c + Vector3(d.x, 0.0, d.y)))
	return out


## 自陣のマス目全体の 4 隅（画面）。
static func area_polygon(camera: Camera3D, side: int = 0) -> PackedVector2Array:
	var a := cell_world(0, 0, side)
	var b := cell_world(BattleGeometry.CELL_COLS - 1, BattleGeometry.CELL_ROWS - 1, side)
	var x0 := minf(a.x, b.x) - 0.5
	var x1 := maxf(a.x, b.x) + 0.5
	var z0 := minf(a.z, b.z) - 0.5
	var z1 := maxf(a.z, b.z) + 0.5
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		out.append(camera.unproject_position(Vector3(p.x, GROUND_Y, p.y)))
	return out


## 地面の円（world の中心と半径 m）を画面の折れ線にする（射程の輪）。
static func ring_screen(camera: Camera3D, center: Vector3, radius: float, seg: int = 64) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in seg + 1:
		var a := TAU * i / seg
		out.append(camera.unproject_position(center + Vector3(cos(a) * radius, 0.0, sin(a) * radius)))
	return out


## 画面上で 1 m がおよそ何 px か（world の点で縦横の平均）。ゴーストの大きさに使う。
static func px_per_m(camera: Camera3D, at: Vector3) -> float:
	var a := camera.unproject_position(at)
	var b := camera.unproject_position(at + Vector3(1, 0, 0))
	return a.distance_to(b)
