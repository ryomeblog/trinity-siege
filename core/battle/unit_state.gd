class_name UnitState
extends RefCounted

var uid: String          # "A3" / "B12"
var num: int             # 陣営内の通し番号（陣営に依存しない乱数・タイブレーク用）
var side: int
var def: UnitDef
var lane: int
var x: int
var y: int
var sx: int              # Tick 開始時のスナップショット
var sy: int
var hp: int
var max_hp: int
var target: Object = null   # UnitState / TowerState
var cd: int = 0
var skill_cd: int = 0
var tp_left: int = 0
var snap_tp: int = 0       # Tick 開始時の tp_left（対象にできるかの判定はこれを見る）
var tp_done: bool = false
var tp_target: UnitState = null
var spawn_index: int = 0  # 召喚組の中での番号（スライム 0..9）
var group: int = 0        # 配置番号
var waypoint: int = 0
var alive: bool = true
var engaged: bool = false   # この Tick、射程内の対象を攻撃・回復している（進まない・押されない）
var last_ex: int = 0      # 最後に move を記録した位置
var last_ey: int = 0
var path: Array[Vector2i] = []


func is_tower() -> bool:
	return false


func targetable() -> bool:
	return alive and snap_tp == 0


func radius() -> int:
	return def.radius
