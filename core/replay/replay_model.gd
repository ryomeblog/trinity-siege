class_name ReplayModel
extends RefCounted
## イベント列から任意 Tick の状態を復元する（IMPLEMENTATION_PLAN §2.5）。ステップは 10 Tick 単位。

const STEP := 10

var events: Array = []
var ticks: int = 0
var _hp_max: Dictionary = {}
var _unit_of: Dictionary = {}


func _init(evs: Array, data: GameData = null, leader_ids: Array = [&"lumia", &"lumia"]) -> void:
	events = evs
	for e: BattleEvent in evs:
		ticks = maxi(ticks, e.t)
		if e.k == &"spawn" and data != null:
			_unit_of[e.s] = e.r
			_hp_max[e.s] = data.unit(StringName(e.r)).hp
	if data != null:
		for side in 2:
			var ids := data.leader(leader_ids[side]).tower_ids()
			for i in 4:
				_hp_max["%s_T%d" % ["A" if side == 0 else "B", i]] = data.tower(ids[i]).hp


## tick 時点の {uid: {x, y, hp, alive}}。
func state_at(tick: int) -> Dictionary:
	var st := {}
	for uid in _hp_max:
		st[uid] = {"x": 0, "y": 0, "hp": int(_hp_max[uid]), "alive": true}
	for e: BattleEvent in events:
		if e.t > tick:
			break
		match e.k:
			&"spawn", &"move", &"tp_in", &"tp_out":
				if st.has(e.s) and e.p.size() == 2:
					st[e.s]["x"] = e.p[0]
					st[e.s]["y"] = e.p[1]
			&"hit":
				for i in e.tg.size():
					if st.has(e.tg[i]):
						st[e.tg[i]]["hp"] = int(st[e.tg[i]]["hp"]) - int(e.v[i])
			&"heal":
				for i in e.tg.size():
					if st.has(e.tg[i]):
						st[e.tg[i]]["hp"] = mini(int(_hp_max[e.tg[i]]), int(st[e.tg[i]]["hp"]) + int(e.v[i]))
			&"die", &"tower_down":
				if st.has(e.s):
					st[e.s]["alive"] = false
	for uid in st:
		st[uid]["hp"] = maxi(0, int(st[uid]["hp"]))
	return st


## タイムラインのマーカー：[{t, side}]（side は壊されたタワーの陣営）。
func markers() -> Array:
	var out: Array = []
	for e: BattleEvent in events:
		if e.k == &"tower_down":
			out.append({"t": e.t, "side": 0 if e.s.begins_with("A") else 1})
	return out


func step_count() -> int:
	return ticks / STEP + 1
