class_name LiveStats
extends RefCounted
## 戦闘中・リプレイ中のユニット別集計（S07・S12 のライブ表示）。UI・Node 非依存。
## BattleResult.events を再生位置まで順に読み、BattleSimulator と同じ規則で集計する（DESIGN §4.6 の集計）：
##   dmg = 与ダメージ、taken = 被ダメージ（サドンデスの固定ダメージを含む）、heal = 回復量、
##   kills = 死亡した Tick に、その対象へ最大の 1 撃（乱数後。固定ダメージは除く。同値なら先の 1 撃）を与えたユニット、
##   death = 死亡 Tick（生存は −1）。HP = 最大 HP − 被ダメージ ＋ 回復（Tick ごとに同時適用し、最大 HP で頭打ち）。
## uid → 配置の組：BattleInput の配置順に、陣営ごとに 1 から番号（1 配置 = def.count 体）。
##   live.setup(input, data); live.sync(events, tick)   # tick が戻ったら 0 から数え直す

const TPS := 20

var stats: Dictionary = {}        # uid -> {unit, side, group, dmg, taken, heal, kills, death}
var hp: Dictionary = {}           # uid -> 現在 HP
var max_hp: Dictionary = {}       # uid -> 最大 HP
var groups: Array = [[], []]      # [side] -> Array[{group, unit, uids: Array[String]}]
var tick: int = -1                # ここまで読んだ Tick
var exits: Array = []             # 組の全滅（退場）：{side, group, unit, t}（起きた順）
var _cursor: int = 0
var _pend_dmg: Dictionary = {}    # uid -> この Tick の被ダメージ合計
var _pend_heal: Dictionary = {}
var _top: Dictionary = {}         # uid -> [src, amount]（この Tick で最大の 1 撃）
var _pend_t: int = -1


func setup(inp: BattleInput, data: GameData) -> void:
	groups = [[], []]
	max_hp.clear()
	for side in 2:
		var num := 1
		var g := 0
		for pl: Placement in inp.placements[side]:
			var def := data.unit(pl.unit_id)
			if def == null:
				continue
			var uids: Array[String] = []
			for sub in def.count:
				var uid := "%s%d" % ["A" if side == 0 else "B", num]
				num += 1
				uids.append(uid)
				max_hp[uid] = def.hp
				stats[uid] = {}
			groups[side].append({"group": g, "unit": def.id, "uids": uids})
			g += 1
	reset()


## 0 Tick の状態に戻す。
func reset() -> void:
	for side in 2:
		for gr: Dictionary in groups[side]:
			for uid: String in gr["uids"]:
				stats[uid] = {"unit": String(gr["unit"]), "side": side, "group": int(gr["group"]), "dmg": 0, "taken": 0, "heal": 0, "kills": 0, "death": -1}
				hp[uid] = int(max_hp[uid])
	exits.clear()
	tick = -1
	_cursor = 0
	_pend_dmg.clear()
	_pend_heal.clear()
	_top.clear()
	_pend_t = -1


## 再生位置 t まで読む。t が読んだ位置より前なら 0 から読み直す（シーク）。
func sync(events: Array, t: int) -> void:
	if t < tick:
		reset()
	while _cursor < events.size():
		var e: BattleEvent = events[_cursor]
		if e.t > t:
			break
		feed(e)
		_cursor += 1
	_flush()
	tick = t


## イベント 1 件を足す（Tick 順に呼ぶこと）。
func feed(e: BattleEvent) -> void:
	if e.t != _pend_t:
		_flush()
		_pend_t = e.t
	match e.k:
		&"hit":
			for i in e.tg.size():
				var tg: String = str(e.tg[i])
				var amt: int = int(e.v[i])
				if stats.has(tg):
					stats[tg]["taken"] = int(stats[tg]["taken"]) + amt
					_pend_dmg[tg] = int(_pend_dmg.get(tg, 0)) + amt
					if e.s != "SD":
						var cur: Array = _top.get(tg, [])
						if cur.is_empty() or amt > int(cur[1]):
							_top[tg] = [e.s, amt]
				if stats.has(e.s):
					stats[e.s]["dmg"] = int(stats[e.s]["dmg"]) + amt
		&"heal":
			for i in e.tg.size():
				var tg2: String = str(e.tg[i])
				var amt2: int = int(e.v[i])
				if stats.has(tg2):
					_pend_heal[tg2] = int(_pend_heal.get(tg2, 0)) + amt2
				if stats.has(e.s):
					stats[e.s]["heal"] = int(stats[e.s]["heal"]) + amt2
		&"die":
			if stats.has(e.s):
				var killer: Array = _top.get(e.s, [])
				if not killer.is_empty() and stats.has(str(killer[0])):
					var ks: Dictionary = stats[str(killer[0])]
					ks["kills"] = int(ks["kills"]) + 1
				stats[e.s]["death"] = e.t
				_pend_dmg.erase(e.s)
				_pend_heal.erase(e.s)
				hp[e.s] = 0
				_check_exit(e.s, e.t)
		&"tower_down":
			pass


## 溜めた Tick の被ダメージ・回復を同時に適用する。
func _flush() -> void:
	var touched := {}
	for k in _pend_dmg:
		touched[k] = true
	for k in _pend_heal:
		touched[k] = true
	for uid: String in touched:
		if int(stats[uid]["death"]) >= 0:
			continue
		hp[uid] = clampi(int(hp[uid]) - int(_pend_dmg.get(uid, 0)) + int(_pend_heal.get(uid, 0)), 0, int(max_hp[uid]))
	_pend_dmg.clear()
	_pend_heal.clear()
	_top.clear()


func _check_exit(uid: String, t: int) -> void:
	var st: Dictionary = stats[uid]
	var side: int = st["side"]
	var g: int = st["group"]
	for gr: Dictionary in groups[side]:
		if int(gr["group"]) != g:
			continue
		for u: String in gr["uids"]:
			if int(stats[u]["death"]) < 0:
				return
		exits.append({"side": side, "group": g, "unit": gr["unit"], "t": t})
		return


## 組ごとの行（side の配置順）。{side, group, unit, count, alive, hp, max_hp, dmg, taken, heal, kills, dps, death}
## dps = 与ダメージ ÷ ここまでの生存秒数（組は最も長く生きた個体）。death = 全滅した Tick（生存がいれば −1）。
func rows(side: int) -> Array:
	var out: Array = []
	var now := maxi(tick, 0)
	for gr: Dictionary in groups[side]:
		var r := {"side": side, "group": gr["group"], "unit": gr["unit"], "count": 0, "alive": 0, "hp": 0, "max_hp": 0,
			"dmg": 0, "taken": 0, "heal": 0, "kills": 0, "death": -1}
		var alive_ticks := 0
		var last_death := -1
		for uid: String in gr["uids"]:
			var st: Dictionary = stats[uid]
			r["count"] = int(r["count"]) + 1
			r["max_hp"] = int(r["max_hp"]) + int(max_hp[uid])
			r["hp"] = int(r["hp"]) + int(hp[uid])
			for k in ["dmg", "taken", "heal", "kills"]:
				r[k] = int(r[k]) + int(st[k])
			var d: int = st["death"]
			if d < 0:
				r["alive"] = int(r["alive"]) + 1
				alive_ticks = maxi(alive_ticks, now)
			else:
				alive_ticks = maxi(alive_ticks, d)
				last_death = maxi(last_death, d)
		if int(r["alive"]) == 0 and int(r["count"]) > 0:
			r["death"] = last_death
		var sec := float(alive_ticks) / TPS
		r["dps"] = float(r["dmg"]) / sec if sec > 0.0 else 0.0
		out.append(r)
	return out
