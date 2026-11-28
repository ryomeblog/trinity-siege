class_name LineupDef
extends RefCounted
## 防衛編成（5 ラウンド分の配置）。

var id: StringName
var name: String
var band: StringName
var leader_id: StringName
var deck: Array[StringName] = []
var rounds: Array = []  # Array[Array[Placement]]


static func from_dict(d: Dictionary) -> LineupDef:
	var l := LineupDef.new()
	l.id = StringName(d.get("id", ""))
	l.name = str(d.get("name", ""))
	l.band = StringName(d.get("band", "beginner"))
	l.leader_id = StringName(d.get("leaderId", "lumia"))
	for u in d.get("deck", []):
		l.deck.append(StringName(u))
	for r in d.get("rounds", []):
		l.rounds.append(Placement.list_from(r))
	return l


func to_dict() -> Dictionary:
	var rs: Array = []
	for r in rounds:
		rs.append(Placement.list_to(r))
	return {"id": String(id), "name": name, "band": String(band), "leaderId": String(leader_id),
		"deck": deck.map(func(s: StringName) -> String: return String(s)), "rounds": rs}
