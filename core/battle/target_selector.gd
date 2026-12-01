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
	var fx: int = from.sx
	var fy: int = from.sy
	var base: int = lim + from.def.radius
	for c: UnitState in cands:
		# 先に矩形で外す（結果は同じ。大量のスライム戦での負荷対策）
		var l: int = base + c.def.radius
		var dx: int = c.sx - fx
		if dx > l or -dx > l:
			continue
		var dy: int = c.sy - fy
		if dy > l or -dy > l:
			continue
		var d2: int = dx * dx + dy * dy
		if d2 > l * l or not c.targetable():
			continue
		if best == null or better(d2, c, best_d, best):
			best = c
			best_d = d2
	return best
