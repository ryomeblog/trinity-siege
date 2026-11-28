class_name BattleInput
extends RefCounted
## 1 ラウンドの入力。side 0 = 自分（攻撃側・挑戦者）、side 1 = 相手。

var seed: int = 1                       # ラウンドのシード（Fx.hash_seed 済み）
var round_index: int = 1
var leader_ids: Array[StringName] = [&"lumia", &"lumia"]
var placements: Array = [[], []]        # [side] -> Array[Placement]


static func make(seed_v: int, round_i: int, p0: Array, p1: Array, l0: StringName = &"lumia", l1: StringName = &"lumia") -> BattleInput:
	var b := BattleInput.new()
	b.seed = seed_v
	b.round_index = round_i
	b.placements = [Placement.list_from(p0), Placement.list_from(p1)]
	b.leader_ids = [l0, l1]
	return b


## 陣営を入れ替えた入力（対称性テスト用）。
func swapped() -> BattleInput:
	return make(seed, round_index, placements[1], placements[0], leader_ids[1], leader_ids[0])
