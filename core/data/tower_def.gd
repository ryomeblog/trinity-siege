class_name TowerDef
extends RefCounted

var id: StringName
var name: String
var kind: StringName  # &"side" / &"center" / &"main"
var hp: int
var atk: int
var damage_type: StringName
var interval_ticks: int
var range: int
var radius: int
var target_count: int
var splash_radius: int


static func from_dict(d: Dictionary) -> TowerDef:
	var t := TowerDef.new()
	t.id = StringName(d["id"])
	t.name = str(d.get("name", d["id"]))
	t.kind = StringName(d.get("kind", "side"))
	t.hp = int(d.get("hp", 1))
	t.atk = int(d.get("atk", 0))
	t.damage_type = StringName(d.get("damageType", "phys"))
	t.interval_ticks = maxi(1, Fx.sec_to_ticks(float(d.get("interval", 1.0))))
	t.range = Fx.from_tiles(float(d.get("range", 0.0)))
	t.radius = Fx.from_tiles(float(d.get("radius", 1.0)))
	t.target_count = maxi(1, int(d.get("targetCount", 1)))
	t.splash_radius = Fx.from_tiles(float(d.get("splashRadius", 0.0)))
	return t
