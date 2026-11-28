class_name XorShift32
extends RefCounted
## 戦闘用の決定論的な 32bit 乱数（DESIGN §4.1）。Godot の RNG には依存しない。

const MASK := 0xFFFFFFFF
const ZERO_REPLACEMENT := 0x9E3779B9

var _x: int


func _init(seed: int) -> void:
	_x = seed & MASK
	if _x == 0:
		_x = ZERO_REPLACEMENT


static func step(x: int) -> int:
	x = (x ^ ((x << 13) & MASK)) & MASK
	x = (x ^ (x >> 17)) & MASK
	x = (x ^ ((x << 5) & MASK)) & MASK
	return x


func next_u32() -> int:
	_x = step(_x)
	return _x


## lo〜hi（両端含む）の一様な整数。
func range_int(lo: int, hi: int) -> int:
	var span: int = hi - lo + 1
	return lo + next_u32() % span
