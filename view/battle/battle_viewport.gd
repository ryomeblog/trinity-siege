class_name BattleViewport
extends SubViewportContainer
## BattleView を 2D 画面に置くための入れ物（SubViewport＋BattleView）。S06・S07 は全画面、S12 は縮小表示。
## SubViewport の大きさ = この Control の大きさ（基準解像度の座標）なので、PlacementGrid（カメラの投影）の座標は
## この Control のローカル座標と一致する。背景は透過（遠景は make_backdrop() で背面に置く）。

const BACKDROP_SHADER := preload("res://view/battle/shaders/backdrop.gdshader")

var viewport: SubViewport
var view: BattleView


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.handle_input_locally = false
	viewport.physics_object_picking = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	view = BattleView.new()
	viewport.add_child(view)


## 遠景（assets/arena/field/backdrop.png）：下端をフェードし、雲を流す。rect は親 Control 内の位置。
static func make_backdrop(fade_start: float = 0.4) -> TextureRect:
	var tr := TextureRect.new()
	var v3 := "res://assets/arena/field/backdrop.png"   # DESIGN_REVIEW_CR：霞で後退させた遠景（codex）
	tr.texture = load(v3 if ResourceLoader.exists(v3) else "res://assets/arena/backdrop.png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BACKDROP_SHADER
	m.set_shader_parameter("clouds", load("res://assets/arena/cloud_noise.png"))
	m.set_shader_parameter("fade_start", fade_start)
	tr.material = m
	tr.resized.connect(func() -> void: m.set_shader_parameter("rect_h", tr.size.y))
	return tr
