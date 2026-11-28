class_name Fx
extends RefCounted
## 固定小数点のヘルパー。1 タイル = 1000、1 Tick = 50ms（20Hz）。

const ONE := 1000
const TPS := 20


static func from_tiles(t: float) -> int:
	return roundi(t * ONE)


static func sec_to_ticks(s: float) -> int:
	return roundi(s * TPS)


static func speed_per_tick(tiles_per_sec: float) -> int:
	return roundi(tiles_per_sec * ONE / TPS)


static func dist2(ax: int, ay: int, bx: int, by: int) -> int:
	var dx: int = ax - bx
	var dy: int = ay - by
	return dx * dx + dy * dy


## 「中心間距離 − 双方の半径 ≤ range」（DESIGN §3.1）。
static func in_range(ax: int, ay: int, ar: int, bx: int, by: int, br: int, rng: int) -> bool:
	var lim: int = rng + ar + br
	return dist2(ax, ay, bx, by) <= lim * lim


## 整数の平方根（切り捨て）。浮動小数点を使わない。
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	# 浮動小数点で近い値を出し、整数で正確に補正する（結果は環境に依存しない）
	var s: int = int(sqrt(float(n)))
	while s * s > n:
		s -= 1
	while (s + 1) * (s + 1) <= n:
		s += 1
	return s


## ラウンドごとのシード（IMPLEMENTATION_PLAN §2.1）。
static func hash_seed(match_seed: int, round_index: int) -> int:
	var h: int = (match_seed ^ ((round_index * 0x9E3779B9) & XorShift32.MASK)) & XorShift32.MASK
	if h == 0:
		h = XorShift32.ZERO_REPLACEMENT
	for i in 3:
		h = XorShift32.step(h)
	if h == 0:
		h = XorShift32.ZERO_REPLACEMENT
	return h


## 複数の整数から決定論的に 32bit 値を作る（順序に依存しない乱数の取り出しに使う）。
static func mix(values: Array) -> int:
	var h: int = 0x811C9DC5
	for v in values:
		h = (h ^ (int(v) & XorShift32.MASK)) & XorShift32.MASK
		h = (h * 0x01000193) & XorShift32.MASK
		h = XorShift32.step(h if h != 0 else XorShift32.ZERO_REPLACEMENT)
	return h
