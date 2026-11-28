class_name Placement
extends RefCounted
## 配置 1 件。lane：0=左 1=中央 2=右、row：0=前 1=中 2=後。

var unit_id: StringName
var lane: int
var row: int


static func make(u: StringName, lane_i: int, row_i: int) -> Placement:
	var p := Placement.new()
	p.unit_id = u
	p.lane = lane_i
	p.row = row_i
	return p


func to_dict() -> Dictionary:
	return {"unit": String(unit_id), "lane": lane, "row": row}


static func from_dict(d: Dictionary) -> Placement:
	return make(StringName(d["unit"]), int(d["lane"]), int(d["row"]))


static func list_from(a: Array) -> Array:
	var out: Array = []
	for d in a:
		out.append(d if d is Placement else from_dict(d))
	return out


static func list_to(a: Array) -> Array:
	var out: Array = []
	for p: Placement in a:
		out.append(p.to_dict())
	return out
