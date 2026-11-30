class_name UnitDef
extends RefCounted
## ユニット定義（距離は 1/1000 タイル、時間は Tick の整数）。

var id: StringName
var name: String
var name_en: String
var cost: int
var hp: int
var atk: int
var heal: int
var damage_type: StringName  # &"phys" / &"magic" / &"none"
var interval_ticks: int
var speed: int               # 単位/Tick
var range: int
var sight: int
var radius: int
var phys_resist: int
var magic_resist: int
var count: int
var footprint_w: int = 1     # 占有マスの幅（DESIGN §3.2）
var footprint_h: int = 1     # 占有マスの奥行き
var target_count: int
var target_mode: StringName  # &"buildings" / &"units_then_buildings" / &"allies"
var skill_id: StringName
var skill_atk: int
var skill_cooldown_ticks: int
var splash_radius: int
var arrows: int
var teleport_ticks: int
var behind_offset: int


static func from_dict(d: Dictionary) -> UnitDef:
	var u := UnitDef.new()
	u.id = StringName(d["id"])
	u.name = str(d.get("name", d["id"]))
	u.name_en = str(d.get("nameEn", ""))
	u.cost = int(d.get("cost", 0))
	u.hp = int(d.get("hp", 1))
	u.atk = int(d.get("atk", 0))
	u.heal = int(d.get("heal", 0))
	u.damage_type = StringName(d.get("damageType", "phys"))
	u.interval_ticks = maxi(1, Fx.sec_to_ticks(float(d.get("interval", 1.0))))
	u.speed = Fx.speed_per_tick(float(d.get("speed", 0.0)))
	u.range = Fx.from_tiles(float(d.get("range", 0.0)))
	u.sight = Fx.from_tiles(float(d.get("sight", 0.0)))
	u.radius = Fx.from_tiles(float(d.get("radius", 0.4)))
	u.phys_resist = int(d.get("physResist", 0))
	u.magic_resist = int(d.get("magicResist", 0))
	u.count = maxi(1, int(d.get("count", 1)))
	u.footprint_w = maxi(1, int(d.get("footprintW", 1)))
	u.footprint_h = maxi(1, int(d.get("footprintH", 1)))
	u.target_count = maxi(1, int(d.get("targetCount", 1)))
	u.target_mode = StringName(d.get("targetMode", "units_then_buildings"))
	u.skill_id = StringName(d.get("skillId", ""))
	u.skill_atk = int(d.get("skillAtk", 0))
	u.skill_cooldown_ticks = Fx.sec_to_ticks(float(d.get("skillCooldown", 0.0)))
	u.splash_radius = Fx.from_tiles(float(d.get("splashRadius", 0.0)))
	u.arrows = int(d.get("arrows", 0))
	u.teleport_ticks = Fx.sec_to_ticks(float(d.get("teleportTime", 0.0)))
	u.behind_offset = Fx.from_tiles(float(d.get("behindOffset", 0.0)))
	return u


func resist(dt: StringName) -> int:
	if dt == &"magic":
		return magic_resist
	if dt == &"phys":
		return phys_resist
	return 0


## 攻撃可能ユニット（DESIGN §2：ヒーラー以外）。
func can_attack() -> bool:
	return target_mode != &"allies"
