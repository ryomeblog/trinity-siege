class_name UnitRig
extends RefCounted
## 3D ユニットの共有データ（ユニット種ごとに 1 つ）：パーツを 1 枚のスキンメッシュにまとめたもの・骨・モーションのサンプル。
## 元データ：assets/characters/<id>/rig.json の model（骨の関節位置・パーツの置き方）と mesh/（inflate_parts.py の出力）。
## 骨の姿勢は平面（組み立て座標 px、y 下向き、回転は時計回りが正）で解き、3D（x 右・y 上・z 手前）に移す。
## モーションは UnitMotions を MOTION_FPS でサンプリングして持つ（IK と揺れものは焼き込み済み）。実行時は補間するだけ。

const MOTION_FPS := 30.0
const MESH_UNIT := 0.01      # inflate_parts.py のメッシュ単位（1 シート px）
const CH := 7                # 骨 1 本あたりの値：x, y, rot(rad), sx, sy, z（px・手前が +）, ry（rad・縦軸のねじり）

static var _cache: Dictionary = {}

var unit_id: String
var px_m: float = 0.0043
var height_m: float = 3.7
var face_yaw: float = 0.6     # モデルの正面（3/4 で描いた向き）が +z から +x へ回っている量（rad）
var mesh: ArrayMesh
var skin: Skin
var material: ShaderMaterial
var bone_names: PackedStringArray = []
var bone_parent: PackedInt32Array = []
var rest_local: Array[Vector2] = []     # 平面の静止位置（親の関節からの px）
var motions: Dictionary = {}            # name -> {frames, loop, impact, len, data: PackedFloat32Array}
var rest_data: PackedFloat32Array        # 静止姿勢（重ねがけの差分の基準）
var layer_mask: PackedByteArray = []     # 重ねがけを受ける骨
var material_fade: ShaderMaterial        # 半透明版（同じパラメータ）
static var _fade_shader: Shader
var display_scale: float = 1.0           # 戦闘での表示倍率（rig.json model.display_scale）

var _joint: Dictionary = {}             # name -> Vector2（組み立て座標）
var _index: Dictionary = {}
var _ground: Vector2
var _ik: Dictionary = {}
var _springs: Array = []


## rig.json に model があるユニットだけ返す（無ければ null：従来のスプライトシート表示）。
static func of(id: StringName) -> UnitRig:
	var key := String(id)
	if _cache.has(key):
		return _cache[key]
	var r: UnitRig = null
	var path := "res://assets/characters/%s/rig.json" % key
	if FileAccess.file_exists(path):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if v is Dictionary and (v as Dictionary).has("model") and not UnitMotions.list(key).is_empty():
			r = UnitRig.new()
			r._build(key, v["model"])
	_cache[key] = r
	return r


static func has_rig(id: StringName) -> bool:
	return of(id) != null


func _build(id: String, m: Dictionary) -> void:
	unit_id = id
	px_m = float(m.get("px_m", 0.0043))
	display_scale = float(m.get("display_scale", 1.0))
	face_yaw = deg_to_rad(float(m.get("face_yaw", 35.0)))
	var g: Array = m["ground"]
	_ground = Vector2(g[0], g[1])
	# 骨（root = 足元）
	bone_names.append("root")
	bone_parent.append(-1)
	rest_local.append(Vector2.ZERO)
	_joint["root"] = _ground
	_index["root"] = 0
	for b: Dictionary in m["bones"]:
		var n: String = b["name"]
		var j: Array = b["joint"]
		_joint[n] = Vector2(j[0], j[1])
		var p: String = b.get("parent", "root")
		_index[n] = bone_names.size()
		bone_names.append(n)
		bone_parent.append(int(_index[p]))
		rest_local.append(_joint[n] - _joint[p])
	_ik = m.get("ik", {})
	_springs = m.get("springs", [])
	_build_mesh(id, m)
	rest_data = _solve({}, {}, 1.0 / MOTION_FPS)
	# 重ねがけ（被弾など）で動かさない骨：root と脚（接地を保つ）
	layer_mask.resize(bone_names.size())
	for i in bone_names.size():
		layer_mask[i] = 1
	layer_mask[0] = 0
	for cname: String in _ik:
		for k in ["up", "lo", "end"]:
			layer_mask[int(_index[_ik[cname][k]])] = 0
	_bake_motions(id)
	# 高さ（HP バーの位置）：静止姿勢の頭の関節より少し上
	height_m = (_ground.y - _joint.get("head", _ground - Vector2(0, 600)).y) * px_m + float(m.get("head_m", 1.1))


func _rest_global3(name: String) -> Vector3:
	var p: Vector2 = _joint[name] - _ground
	return Vector3(p.x * px_m, -p.y * px_m, 0.0)


func _build_mesh(id: String, m: Dictionary) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	for pd: Dictionary in m["parts"]:
		var pm: Mesh = load("res://assets/characters/%s/mesh/%s.obj" % [id, pd["name"]])
		if pm == null:
			push_error("UnitRig: mesh missing %s/%s" % [id, pd["name"]])
			continue
		var bone: String = pd["bone"]
		var bi: int = _index[bone]
		var piv: Array = pd["pivot"]
		var at: Array = pd["at"]
		var sc: float = float(pd.get("scale", 1.0))
		var k := sc * px_m / MESH_UNIT
		var flip := bool(pd.get("flip", false))
		var width := k * float(pd.get("width_scale", 1.0))
		var team_col := Color(1, 0, 0, 1) if bool(pd.get("team", false)) else Color(0, 0, 0, 1)
		# パーツ → 骨の静止姿勢（モデル空間）
		var off: Vector2 = (Vector2(at[0], at[1]) - _joint[bone])
		var holder := Transform3D(Basis(Vector3(0, 0, 1), -deg_to_rad(float(pd.get("rot", 0.0)))).scaled_local(Vector3(-width if flip else width, k, k)),
			Vector3(off.x * px_m, -off.y * px_m, float(pd.get("z", 0.0)) * px_m))
		var shift := Vector3(-float(piv[0]) * MESH_UNIT, float(piv[1]) * MESH_UNIT, 0.0)
		var xf := Transform3D(Basis(), _rest_global3(bone)) * holder * Transform3D(Basis(), shift)
		var nb := xf.basis.inverse().transposed()
		for s in pm.get_surface_count():
			var a: Array = pm.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var base := verts.size()
			for i in v.size():
				verts.append(xf * v[i])
				norms.append((nb * n[i]).normalized())
				uvs.append(uv[i])
				bones.append_array([bi, 0, 0, 0])
				weights.append_array([1.0, 0.0, 0.0, 0.0])
				colors.append(team_col)
			if ii.is_empty():
				for i in v.size():
					ii.append(i)
			if flip:
				for t in range(0, ii.size(), 3):
					idx.append_array([base + ii[t], base + ii[t + 2], base + ii[t + 1]])
			else:
				for t in ii.size():
					idx.append(base + ii[t])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	skin = Skin.new()
	for i in bone_names.size():
		skin.add_bind(i, Transform3D(Basis(), _rest_global3(bone_names[i])).affine_inverse())
	material = ShaderMaterial.new()
	material.shader = preload("res://view/battle/shaders/unit_toon.gdshader")
	material.set_shader_parameter("atlas", load("res://assets/characters/%s/mesh/%s_atlas.png" % [id, id]))
	material.set_shader_parameter("noise", VfxLibrary.tex("noise_tile"))
	var th: Array = m.get("team_hue", [])
	if th.size() == 2:
		material.set_shader_parameter("team_hue", float(th[0]))
		material.set_shader_parameter("team_hue_w", float(th[1]))
	# 半透明版（味方に隠れた手前の味方を薄くする）。奥の面が透けないよう深度を先に書く
	if _fade_shader == null:
		var base: Shader = preload("res://view/battle/shaders/unit_toon.gdshader")
		_fade_shader = Shader.new()
		_fade_shader.code = base.code.replace("render_mode depth_draw_opaque,", "render_mode depth_prepass_alpha,").replace("// FADE", "ALPHA = fade;")
	material_fade = material.duplicate()
	material_fade.shader = _fade_shader


## Skeleton3D を作る（骨の名前・親・静止姿勢）。
func make_skeleton() -> Skeleton3D:
	var sk := Skeleton3D.new()
	for i in bone_names.size():
		sk.add_bone(bone_names[i])
		if bone_parent[i] >= 0:
			sk.set_bone_parent(i, bone_parent[i])
		var r := rest_local[i]
		var rest := Transform3D(Basis(), Vector3(r.x * px_m, -r.y * px_m, 0.0))
		if i == 0:
			rest = Transform3D()
		sk.set_bone_rest(i, rest)
	sk.reset_bone_poses()
	return sk


# ---------------------------------------------------------------- 平面の姿勢を解く

## pose（UnitMotions の形式）→ 骨ごとの [x, y, rot, sx, sy]（平面・局所）。spr は揺れものの状態（呼び出しをまたいで持つ）。
func _solve(pose: Dictionary, spr: Dictionary, dt: float) -> PackedFloat32Array:
	var nb := bone_names.size()
	var out := PackedFloat32Array()
	out.resize(nb * CH)
	for i in nb:
		var c: Dictionary = pose.get(bone_names[i], {})
		var r := rest_local[i]
		out[i * CH] = r.x + float(c.get("x", 0.0))
		out[i * CH + 1] = r.y + float(c.get("y", 0.0))
		out[i * CH + 2] = deg_to_rad(float(c.get("r", 0.0)))
		out[i * CH + 3] = float(c.get("sx", 1.0))
		out[i * CH + 4] = float(c.get("sy", 1.0))
		out[i * CH + 5] = float(c.get("z", 0.0))
		out[i * CH + 6] = deg_to_rad(float(c.get("ry", 0.0)))
	var gl := _globals(out)
	# 揺れもの：骨のワールド位置の遅れをバネで追い、対象の骨を回す（重心が前へ動くと後ろへなびく）
	for sd: Dictionary in _springs:
		var key: String = sd["param"]
		var b: int = _index[sd["bone"]]
		var p: Vector2 = (gl[b] as Transform2D).origin
		if not spr.has(key):
			spr[key] = [p, Vector2.ZERO]
		var st: Array = spr[key]
		var lag: Vector2 = st[0]
		var vel: Vector2 = st[1]
		var acc := (p - lag) * float(sd.get("k", 100.0)) - vel * float(sd.get("damp", 8.0))
		vel += acc * dt
		lag += vel * dt
		spr[key] = [lag, vel]
		var off := lag - p
		var g := float(sd.get("gain", 1.0))
		var ang := clampf(-off.x * g + absf(off.y) * float(sd.get("lift", 0.0)) * g, -float(sd.get("max", 30.0)), float(sd.get("max", 30.0)))
		ang += float((pose.get("params", {}) as Dictionary).get(key, 0.0))
		var ti: int = _index[sd.get("target", sd["bone"])]
		out[ti * CH + 2] += deg_to_rad(ang)
	if not _springs.is_empty():
		gl = _globals(out)
	# 脚の IK：足首の目標 = 静止時の足首位置（root 基準）＋ 指定オフセット
	var ikp: Dictionary = pose.get("ik", {})
	for cname: String in _ik:
		var ch: Dictionary = _ik[cname]
		var iu: int = _index[ch["up"]]
		var il: int = _index[ch["lo"]]
		var ie: int = _index[ch["end"]]
		var o: Array = ikp.get(cname, [0.0, 0.0])
		var rest_end: Vector2 = _joint[ch["end"]] - _ground
		var tgt: Vector2 = (gl[0] as Transform2D) * (rest_end + Vector2(float(o[0]), float(o[1])))
		var a: Vector2 = (gl[iu] as Transform2D).origin
		var l1: float = (_joint[ch["lo"]] - _joint[ch["up"]]).length()
		var l2: float = (_joint[ch["end"]] - _joint[ch["lo"]]).length()
		var root_sy: float = out[4]
		l1 *= root_sy
		l2 *= root_sy
		var d := tgt - a
		var dist := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
		var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		var ang1 := d.angle() - acos(cos_a) * float(ch.get("bend", 1.0))
		var rest1: float = (_joint[ch["lo"]] - _joint[ch["up"]]).angle()
		var parent_rot: float = (gl[bone_parent[iu]] as Transform2D).get_rotation()
		out[iu * CH + 2] = ang1 - rest1 - parent_rot
		var knee := a + Vector2.from_angle(ang1) * l1
		var ang2 := (tgt - knee).angle()
		var rest2: float = (_joint[ch["end"]] - _joint[ch["lo"]]).angle()
		out[il * CH + 2] = ang2 - rest2 - (ang1 - rest1)
	return out


func _globals(loc: PackedFloat32Array) -> Array:
	var nb := bone_names.size()
	var gl: Array = []
	gl.resize(nb)
	for i in nb:
		var t := Transform2D(loc[i * CH + 2], Vector2(loc[i * CH + 3], loc[i * CH + 4]), 0.0, Vector2(loc[i * CH], loc[i * CH + 1]))
		gl[i] = t if bone_parent[i] < 0 else (gl[bone_parent[i]] as Transform2D) * t
	return gl


func _bake_motions(id: String) -> void:
	var dt := 1.0 / MOTION_FPS
	for m: Dictionary in UnitMotions.list(id):
		var name: String = m["name"]
		var L: float = float(m["len"])
		var n: int = maxi(2, roundi(L * MOTION_FPS))
		var loop := bool(m["loop"])
		var spr := {}
		# 揺れものを落ち着かせる：ループは 1 周空回し、単発は待機の姿勢で 0.5 秒
		if loop:
			for k in n:
				_solve(UnitMotions.pose(id, name, k * dt, L), spr, dt)
		else:
			for k in roundi(0.5 * MOTION_FPS):
				_solve(UnitMotions.pose(id, "idle", 0.0, 1.0), spr, dt)
		var data := PackedFloat32Array()
		var count := n if loop else n + 1
		for k in count:
			data.append_array(_solve(UnitMotions.pose(id, name, minf(k * dt, L), L), spr, dt))
		motions[name] = {"frames": count, "loop": loop, "len": L, "impact": float(m.get("impact", L * 0.5)), "foot": float(m.get("foot", 0.0)), "data": data}


func has_motion(name: StringName) -> bool:
	return motions.has(String(name))


func motion_len(name: StringName) -> float:
	var m: Dictionary = motions.get(String(name), {})
	return float(m.get("len", 0.0))


## t 秒目の値（骨ごとに CH 個）。コマ間は線形補間。
func sample(name: StringName, t: float) -> PackedFloat32Array:
	var m: Dictionary = motions.get(String(name), motions.get("idle", {}))
	if m.is_empty():
		return rest_data
	var data: PackedFloat32Array = m["data"]
	var n: int = m["frames"]
	var f := t * MOTION_FPS
	var i0: int
	var i1: int
	var u: float
	if m["loop"]:
		f = fposmod(f, float(n))
		i0 = int(f) % n
		i1 = (i0 + 1) % n
		u = f - floorf(f)
	else:
		f = clampf(f, 0.0, float(n - 1))
		i0 = mini(int(f), n - 1)
		i1 = mini(i0 + 1, n - 1)
		u = f - float(i0)
	var sz := bone_names.size() * CH
	var out := data.slice(i0 * sz, i0 * sz + sz)
	if u > 0.0001:
		var a1 := i1 * sz
		for k in sz:
			out[k] = lerpf(out[k], data[a1 + k], u)
	return out


## 姿勢を Skeleton3D に当てる。layer（被弾など）を重ねるときは、その静止姿勢からの差分を weight 倍して足す
## （root と脚には足さない：接地中の足や発射の姿勢を保つ）。
func apply(sk: Skeleton3D, name: StringName, t: float, layer: StringName = &"", layer_t: float = 0.0, weight: float = 1.0) -> void:
	var v := sample(name, t)
	if layer != &"" and motions.has(String(layer)) and weight > 0.0:
		var l := sample(layer, layer_t)
		for b in bone_names.size():
			if layer_mask[b] == 0:
				continue
			var o := b * CH
			for c in [0, 1, 2, 5, 6]:
				v[o + c] += (l[o + c] - rest_data[o + c]) * weight
			for c in [3, 4]:
				v[o + c] *= lerpf(1.0, l[o + c] / maxf(rest_data[o + c], 0.001), weight)
	for b in bone_names.size():
		var o := b * CH
		sk.set_bone_pose_position(b, Vector3(v[o] * px_m, -v[o + 1] * px_m, v[o + 5] * px_m))
		sk.set_bone_pose_rotation(b, Quaternion(Vector3.UP, v[o + 6]) * Quaternion(Vector3(0, 0, 1), -v[o + 2]))
		sk.set_bone_pose_scale(b, Vector3(v[o + 3], v[o + 4], 1.0))
