class_name TowerState
extends RefCounted

var uid: String          # "A_T0".."A_T3"（左・中央・右・メイン）
var num: int             # 1000 + index（陣営に依存しない）
var index: int
var side: int
var def: TowerDef
var lane: int            # 0..2、メインは -1
var x: int
var y: int
var hp: int
var max_hp: int
var cd: int = 0
var target: UnitState = null
var alive: bool = true


func is_tower() -> bool:
	return true


func targetable() -> bool:
	return alive


func radius() -> int:
	return def.radius
