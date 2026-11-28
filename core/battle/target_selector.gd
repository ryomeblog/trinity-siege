class_name TargetSelector
extends RefCounted
## 対象の選び方（DESIGN §4.3、IMPLEMENTATION_PLAN §3.3）。


## 距離が同じときの優先：x の小さい方 → 召喚内番号 → 陣営内番号。
static func better(d2a: int, a: Object, d2b: int, b: Object) -> bool:
	if d2a != d2b:
		return d2a < d2b
	if a.x != b.x:
		return a.x < b.x
	var sa: int = a.spawn_index if a is UnitState else -1
	var sb: int = b.spawn_index if b is UnitState else -1
	if sa != sb:
		return sa < sb
	return a.num < b.num


## 視認（または射程）内で最も近い対象。lim は「中心間距離 − 半径の和」の上限。
static func nearest(from: UnitState, cands: Array, lim: int) -> UnitState:
	var best: UnitState = null
	var best_d := 0
	for c: UnitState in cands:
		if not c.targetable():
			continue
		var l: int = lim + from.def.radius + c.def.radius
		var d2 := Fx.dist2(from.sx, from.sy, c.sx, c.sy)
		if d2 > l * l:
			continue
		if best == null or better(d2, c, best_d, best):
			best = c
			best_d = d2
	return best
