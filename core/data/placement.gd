class_name Placement
extends RefCounted
## 配置 1 件（DESIGN §3.2）。cx = 列 0..17、cy = 行 0..12（自陣基準。0 がメイン側）。

var unit_id: StringName
var cx: int
var cy: int


static func make(u: StringName, cx_i: int, cy_i: int) -> Placement:
	var p := Placement.new()
	p.unit_id = u
	p.cx = cx_i
	p.cy = cy_i
	return p


func to_dict() -> Dictionary:
	return {"unit": String(unit_id), "x": cx, "y": cy}


static func from_dict(d: Dictionary) -> Placement:
	return make(StringName(d["unit"]), int(d["x"]), int(d["y"]))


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
