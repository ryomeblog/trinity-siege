extends Node
## user://save.json の読み書き（IMPLEMENTATION_PLAN §6.2）。書き込みは一時ファイル→リネーム。

const HISTORY_MAX := 50
const VERSION := 1

var path: String = "user://save.json"
var d: Dictionary = {}


func _ready() -> void:
	load_or_default()


static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"player": {"displayName": ""},
		"achievements": {},
		"leaderId": "lumia",
		"deck": ["guardian", "healer", "wizard", "assassin", "archer"],
		"rank": {"rp": 0},
		"recentOpponents": [],
		# ランク戦の相手選び：バトルするまで同じ相手を保ち（入り直しで選び直せない）、「別の敵を探す」の残り回数を持つ
		"matchmaking": {"opponent": "", "rerollsLeft": -1},
		"settings": {"master": 80, "bgm": 70, "se": 90, "muteInactive": true,
			"windowMode": "fullscreen", "windowSize": [1600, 900], "vsync": true, "fpsCap": 60,
			"quality": "high", "cutin": true, "shake": "on", "damageNumbers": true, "defaultSpeed": 2},
		"flags": {"guideDone": false},
		"stats": {"wins": 0, "sweeps": 0, "suddenWins": 0, "winsByUnit": {}},
		"challenge": {"saveId": MatchController._uuid(), "token": "", "playerId": "", "week": "", "attemptsLeftCache": 5,
			"activeAttemptId": "", "pendingSubmit": null, "verifiedEntries": []},
		"history": [],
	}


## 既定値に足りないキーを補う（古いセーブとの互換）。
static func _merge_defaults(cur: Dictionary, def: Dictionary) -> Dictionary:
	for k in def:
		if not cur.has(k):
			cur[k] = def[k]
		elif def[k] is Dictionary and cur[k] is Dictionary:
			_merge_defaults(cur[k], def[k])
	return cur


func load_or_default() -> void:
	if not FileAccess.file_exists(path):
		d = defaults()
		save()
		return
	var txt := FileAccess.get_file_as_string(path)
	var json := JSON.new()  # parse_string と違い、壊れたファイルでもエンジンのエラーログを出さない
	var v: Variant = json.data if json.parse(txt) == OK else null
	if v is Dictionary:
		d = _merge_defaults(v, defaults())
	else:
		# 破損：退避して既定値で起動
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bak"))
		d = defaults()
		save()


func save() -> void:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("save failed: %s" % tmp)
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)
	DirAccess.rename_absolute(abs_tmp, abs_path)


func add_history(rec: Dictionary) -> void:
	var h: Array = d["history"]
	h.push_front(rec)
	# 上限はお気に入り以外で数える（お気に入りは古くても消さない）
	var plain := 0
	for i in h.size():
		if not is_favorite(h[i]):
			plain += 1
	var k := h.size() - 1
	while plain > HISTORY_MAX and k >= 0:
		if not is_favorite(h[k]):
			h.remove_at(k)
			plain -= 1
		k -= 1
	var lid: String = str(rec.get("lineupId", ""))
	if rec.get("mode", "") == "normal" and lid != "":
		var r: Array = d["recentOpponents"]
		r.erase(lid)
		r.push_front(lid)
		while r.size() > 3:
			r.pop_back()
	save()


static func is_favorite(rec: Variant) -> bool:
	return rec is Dictionary and bool((rec as Dictionary).get("favorite", false))


## 履歴の 1 試合のお気に入りを切り替える（S12）。
func set_favorite(index: int, on: bool) -> void:
	var h: Array = d["history"]
	if index < 0 or index >= h.size():
		return
	if on:
		h[index]["favorite"] = true
	else:
		(h[index] as Dictionary).erase("favorite")
	save()


## 履歴の 1 試合を消す（S12 のゴミ箱）。
func delete_history(index: int) -> void:
	var h: Array = d["history"]
	if index < 0 or index >= h.size():
		return
	h.remove_at(index)
	save()


## キャッシュ削除（S10）で消える件数：お気に入り以外の通常対戦の履歴。
func cache_history_count() -> int:
	var n := 0
	for rec in d["history"]:
		if _is_cache(rec):
			n += 1
	return n


## お気に入り以外の通常対戦の履歴を消す。消した件数を返す。
func clear_history_cache() -> int:
	var keep: Array = []
	var n := 0
	for rec in d["history"]:
		if _is_cache(rec):
			n += 1
		else:
			keep.append(rec)
	d["history"] = keep
	save()
	return n


static func _is_cache(rec: Variant) -> bool:
	return rec is Dictionary and str((rec as Dictionary).get("mode", "")) == "normal" and not is_favorite(rec)


func deck() -> Array[StringName]:
	var out: Array[StringName] = []
	for u in d["deck"]:
		out.append(StringName(u))
	return out


func rp() -> int:
	return int(d["rank"]["rp"])
