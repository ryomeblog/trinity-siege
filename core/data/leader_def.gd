class_name LeaderDef
extends RefCounted

var id: StringName
var name: String
var enabled: bool
var allowed_unit_ids: Array[StringName] = []
var side_tower_id: StringName
var center_tower_id: StringName
var main_tower_id: StringName


static func from_dict(d: Dictionary) -> LeaderDef:
	var l := LeaderDef.new()
	l.id = StringName(d["id"])
	l.name = str(d.get("name", d["id"]))
	l.enabled = bool(d.get("enabled", false))
	for u in d.get("allowedUnitIds", []):
		l.allowed_unit_ids.append(StringName(u))
	l.side_tower_id = StringName(d.get("sideTowerId", ""))
	l.center_tower_id = StringName(d.get("centerTowerId", ""))
	l.main_tower_id = StringName(d.get("mainTowerId", ""))
	return l


## T0..T3（左サイド・中央・右サイド・メイン）のタワー定義 ID。
func tower_ids() -> Array[StringName]:
	return [side_tower_id, center_tower_id, side_tower_id, main_tower_id]
