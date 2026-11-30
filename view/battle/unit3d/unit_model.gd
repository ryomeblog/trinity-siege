class_name UnitModel
extends Node3D
## 3D ユニット 1 体の見た目：Skeleton3D ＋ スキンメッシュ 1 枚（パーツをまとめたもの・描画 1 回）。
## 共有データ（メッシュ・スキン・マテリアル・モーション）は UnitRig。陣営色・白飛び・分解はインスタンスごとのシェーダー値。
## 原点は足元。+z が絵の正面（手前）、回すときは yaw()（絵の 3/4 の向きを補正する）。

## 斜投影のずらし：カメラの俯角の tan にこの率を掛けた分だけ、奥行き（カメラへ向かう水平成分）に比例して持ち上げる
const SHEAR_K := 0.75
## 縦の伸ばし：俯角で縦が詰まって見える分（1/cos）をこの指数で補う（1 で完全に打ち消す＝板に近くなる）
const YCOMP_EXP := 0.7
## 読みやすさのための拡大（実寸より少し大きく）
const MODEL_SCALE := 1.35

var rig: UnitRig
var skel: Skeleton3D
var mesh_inst: MeshInstance3D


func setup(r: UnitRig) -> void:
	if rig == r and skel != null:
		return
	if skel != null:
		skel.queue_free()
	rig = r
	skel = r.make_skeleton()
	add_child(skel)
	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = r.mesh
	mesh_inst.skin = r.skin
	mesh_inst.material_override = r.material
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skel.add_child(mesh_inst)
	mesh_inst.skeleton = NodePath("..")
	pose(&"idle", 0.0)


## 向き・伸縮をまとめて当てる。cam_back = カメラの basis.z（カメラの方へ向かう単位ベクトル。俯角を含む）。
## 奥行きに比例して少し持ち上げる斜投影のずらしを入れ、膨らみで絵が上下にずれて見えないようにする
## （パーツ画は正面から見る前提で描かれているため）。縦は俯角の分だけ伸ばす。
func place(yaw: float, cam_back: Vector3, scl: Vector3) -> void:
	var a := Vector3(cam_back.x, 0.0, cam_back.z)
	var h := a.length()
	a = a / h if h > 0.01 else Vector3(0, 0, 1)
	var pitch := atan2(cam_back.y, maxf(h, 0.01))
	var k := SHEAR_K * tan(clampf(pitch, 0.0, 1.3))
	var sh := Basis(Vector3(1, k * a.x, 0), Vector3(0, 1, 0), Vector3(0, k * a.z, 1))
	var s := scl * (MODEL_SCALE * (rig.display_scale if rig != null else 1.0))
	s.y *= y_comp(pitch)
	transform = Transform3D(sh * Basis(Vector3.UP, yaw) * Basis.from_scale(s), position)


## 俯角 pitch（rad）での縦の伸ばし率。
static func y_comp(pitch: float) -> float:
	return pow(1.0 / maxf(cos(clampf(pitch, 0.0, 1.3)), 0.2), YCOMP_EXP)


## motion の t 秒目。layer（被弾など）を weight で上半身に重ねる。
func pose(motion: StringName, t: float, layer: StringName = &"", layer_t: float = 0.0, weight: float = 1.0) -> void:
	rig.apply(skel, motion, t, layer, layer_t, weight)


## world の向き dir（xz）へ体を向ける角度（rad）。絵の正面は +z から face_yaw だけ +x 側に回っている。
func yaw_for(dir: Vector3) -> float:
	return atan2(dir.x, dir.z) - rig.face_yaw


func set_team(c: Color) -> void:
	mesh_inst.set_instance_shader_parameter("team_color", c)


func set_flash(f: float) -> void:
	mesh_inst.set_instance_shader_parameter("flash", f)


func set_dissolve(d: float) -> void:
	mesh_inst.set_instance_shader_parameter("dissolve", d)


func set_tint(c: Color) -> void:
	mesh_inst.set_instance_shader_parameter("tint", c)


## 不透明度（1 = 不透明）。1 未満のときだけ半透明版のマテリアルに替える。
func set_fade(a: float) -> void:
	var want: Material = rig.material if a >= 0.999 else rig.material_fade
	if mesh_inst.material_override != want:
		mesh_inst.material_override = want
	mesh_inst.set_instance_shader_parameter("fade", a)
