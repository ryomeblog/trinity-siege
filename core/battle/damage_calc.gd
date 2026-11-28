class_name DamageCalc
extends RefCounted
## DESIGN §4.1 のダメージ式。


## 基礎 = floor(ATK × (100 − 耐性) / 100 + 0.5)
static func base(atk: int, resist: int) -> int:
	return (atk * (100 - resist) + 50) / 100


## 最終 = max(1, floor(基礎 × (1000 + r) / 1000 + 0.5))、r ∈ [−10, +10]
static func apply_variance(b: int, r: int) -> int:
	return maxi(1, (b * (1000 + r) + 500) / 1000)


## 乱数 r を「ラウンドのシード・Tick・攻撃元番号・対象番号・矢番号」から決める。
## 陣営に依存しない番号を使うので、陣営を入れ替えても同じ値になる（対称性）。
static func variance(round_seed: int, tick: int, src_num: int, tgt_num: int, k: int) -> int:
	# Fx.mix と同じ考え方（FNV 風の混合＋xorshift32 1 段）を割り当てなしで行う
	var h: int = 0x811C9DC5
	h = ((h ^ (round_seed & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
	h = _xs(h)
	h = ((h ^ tick) * 0x01000193) & 0xFFFFFFFF
	h = _xs(h)
	h = ((h ^ src_num) * 0x01000193) & 0xFFFFFFFF
	h = _xs(h)
	h = ((h ^ tgt_num) * 0x01000193) & 0xFFFFFFFF
	h = _xs(h)
	h = ((h ^ k) * 0x01000193) & 0xFFFFFFFF
	h = _xs(h)
	return -10 + _xs(h) % 21


static func _xs(x: int) -> int:
	if x == 0:
		x = 0x9E3779B9
	x = (x ^ ((x << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
	x = (x ^ (x >> 17)) & 0xFFFFFFFF
	return (x ^ ((x << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF


static func roll(b: int, round_seed: int, tick: int, src_num: int, tgt_num: int, k: int) -> int:
	return apply_variance(b, variance(round_seed, tick, src_num, tgt_num, k))
