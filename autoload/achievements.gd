extends Node
## ゲーム内の称号（IMPLEMENTATION_PLAN §6.3）。Steam とは連携しない。
## 戦闘中（suppress=true）に獲得したものは保留し、release_pending() で通知する。

signal unlocked(id: String)

var defs: Array = []
var suppress: bool = false
var _pending: Array = []


func _ready() -> void:
	defs = GameDataProvider.data.achievements.duplicate()
	defs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("order", 0)) < int(b.get("order", 0)))


func has(id: String) -> bool:
	return SaveData.d["achievements"].has(id)


func def_of(id: String) -> Dictionary:
	for dd: Dictionary in defs:
		if dd["id"] == id:
			return dd
	return {}


func _grant(id: String) -> void:
	if has(id):
		return
	SaveData.d["achievements"][id] = Time.get_datetime_string_from_system(false, true)
	SaveData.save()
	if suppress:
		_pending.append(id)
	else:
		unlocked.emit(id)


func release_pending() -> void:
	suppress = false
	for id in _pending:
		unlocked.emit(id)
	_pending.clear()


## ctx: {mode, result("win"/"lose"/"draw"), reason}
func on_round_end(ctx: Dictionary) -> void:
	for dd: Dictionary in defs:
		if dd["trigger"] != "round_end":
			continue
		var c: Dictionary = dd["cond"]
		if str(ctx.get("result")) == str(c.get("result")) and str(ctx.get("reason")) == str(c.get("reason")):
			_grant(dd["id"])


## ctx: {mode, result, score:[w,l], deck:[ids], submitted(bool, チャレンジ送信成功)}
func on_match_end(ctx: Dictionary) -> void:
	var stats: Dictionary = SaveData.d["stats"]
	if ctx.get("result") == "win":
		stats["wins"] = int(stats.get("wins", 0)) + 1
		var wbu: Dictionary = stats["winsByUnit"]
		for u in ctx.get("deck", []):
			wbu[str(u)] = int(wbu.get(str(u), 0)) + 1
	for dd: Dictionary in defs:
		if dd["trigger"] != "match_end":
			continue
		var c: Dictionary = dd["cond"]
		match str(dd["id"]):
			"all_units":
				var wbu2: Dictionary = stats["winsByUnit"]
				var ok := true
				for u in GameDataProvider.data.unit_order:
					if int(wbu2.get(String(u), 0)) < 1:
						ok = false
				if ok:
					_grant("all_units")
			"challenger":
				if ctx.get("mode") == "challenge" and ctx.get("result") == "win" and bool(ctx.get("submitted", false)):
					_grant("challenger")
			_:
				if c.has("mode") and str(c["mode"]) != str(ctx.get("mode")):
					continue
				if c.has("result") and str(c["result"]) != str(ctx.get("result")):
					continue
				if c.has("score") and Array(ctx.get("score", [])) != Array(c["score"]):
					continue
				_grant(dd["id"])
	SaveData.save()


func on_rank_changed(rp: int) -> void:
	for dd: Dictionary in defs:
		if dd["trigger"] == "rank" and rp >= int(dd["cond"].get("rpAtLeast", 1 << 30)):
			_grant(dd["id"])


func on_challenge_champion() -> void:
	_grant("champion")
