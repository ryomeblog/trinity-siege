class_name BattleEvent
extends RefCounted
## 戦闘イベント（TECH_ARCH §4）：{t,k,s,tg,v,p}（＋ end の r、奥義の sk）。

var t: int
var k: StringName
var s: String = ""
var tg: Array = []
var v: Array = []
var p: Array = []
var r: String = ""
var sk: int = 0


static func make(t_: int, k_: StringName, s_: String = "", tg_: Array = [], v_: Array = [], p_: Array = []) -> BattleEvent:
	var e := BattleEvent.new()
	e.t = t_
	e.k = k_
	e.s = s_
	e.tg = tg_
	e.v = v_
	e.p = p_
	return e


## キー順 t,k,s,tg,v,p,r,sk。空のキーは出さない（ハッシュの正規形）。
func to_dict() -> Dictionary:
	var d := {"t": t, "k": String(k)}
	if s != "":
		d["s"] = s
	if not tg.is_empty():
		d["tg"] = tg
	if not v.is_empty():
		d["v"] = v
	if not p.is_empty():
		d["p"] = p
	if r != "":
		d["r"] = r
	if sk != 0:
		d["sk"] = sk
	return d


static func from_dict(d: Dictionary) -> BattleEvent:
	var e := make(int(d["t"]), StringName(d["k"]), str(d.get("s", "")), d.get("tg", []), d.get("v", []), d.get("p", []))
	e.r = str(d.get("r", ""))
	e.sk = int(d.get("sk", 0))
	e.v = e.v.map(func(x) -> int: return int(x))
	e.p = e.p.map(func(x) -> int: return int(x))
	return e
