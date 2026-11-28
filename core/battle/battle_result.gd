class_name BattleResult
extends RefCounted

var winner: int = -1                     # 0 / 1 / -1（引分）
var reason: StringName = &"draw"         # &"main" / &"towers" / &"sudden" / &"draw"
var destroyed: Array[int] = [0, 0]       # destroyed[s] = 陣営 s が壊した相手タワー数
var tower_hp: Array = [[0, 0, 0, 0], [0, 0, 0, 0]]  # tower_hp[s] = 陣営 s 自身の残 HP（T0..T3）
var ticks: int = 0
var events: Array = []                   # Array[BattleEvent]
var events_hash: String = ""
var stats: Dictionary = {}               # uid -> {unit, side, dmg, heal, kills}


## サーバー送信・履歴用の要約（SERVER_SPEC §4.5）。winner は自分＝A。
func summary() -> Dictionary:
	return {
		"winner": "A" if winner == 0 else ("B" if winner == 1 else "draw"),
		"reason": String(reason),
		"destroyed": [destroyed[0], destroyed[1]],
		"towerHp": [tower_hp[0].duplicate(), tower_hp[1].duplicate()],
		"ticks": ticks,
		"eventsHash": events_hash,
	}


## MVP：与ダメ最大 → 撃破数 → uid（IMPLEMENTATION_PLAN §7 S08）。side の中から選ぶ。
func mvp(side: int) -> Dictionary:
	var best: Dictionary = {}
	var keys: Array = stats.keys()
	keys.sort()
	for uid in keys:
		var s: Dictionary = stats[uid]
		if int(s["side"]) != side:
			continue
		if best.is_empty() or int(s["dmg"]) > int(best["dmg"]) or (int(s["dmg"]) == int(best["dmg"]) and int(s["kills"]) > int(best["kills"])):
			best = s.duplicate()
			best["uid"] = uid
	return best


## 陣営ごとの総ダメージ・総回復。
func totals(side: int) -> Dictionary:
	var dmg := 0
	var heal := 0
	for uid in stats:
		var s: Dictionary = stats[uid]
		if int(s["side"]) == side:
			dmg += int(s["dmg"])
			heal += int(s["heal"])
	return {"dmg": dmg, "heal": heal}
