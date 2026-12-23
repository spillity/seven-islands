class_name ReelLane
extends Node3D
## The Girgaon stall lane: the painted set (tools/art/reel), its people and
## its light. Lane space matches tools/art/reel/lane_plan.py: the reel's camera
## stands over the origin looking along -Z.

const PIECES := ["street", "chawl", "stall", "bridge", "green", "props", "beyond"]
## In the map the road is trimmed to the site and the far scenery is the city's own.
const SITE_PIECES := ["street_site", "chawl", "stall", "bridge", "green", "props"]
const EYE := Vector3(0, 2.22, 0)

## Reel frame 1180 x 2300 px, focal length 2000 px, horizon at y 1032.
## The camera is level; the frame is cut lower instead of tilting it.
const NEAR := 0.05


var in_map := false


func _ready() -> void:
	name = "ReelLane"
	for p: String in (SITE_PIECES if in_map else PIECES):
		PaintedMesh.place(self, p, p.capitalize())
	# the houses on the camera's side of the lane: they keep the stall in shade
	var sh := MeshInstance3D.new()
	sh.name = "ShadeSide"
	var bm := BoxMesh.new()
	bm.size = Vector3(30 if in_map else 70, 19, 1)
	sh.mesh = bm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.position = Vector3(6, 9.5, 9)
	sh.rotation_degrees.y = 41.0
	add_child(sh)
	add_child(LaneCast.new())
	_haze(at(280, 1130, 11.5), Vector2(6.6, 2.6), Color(0.17, 0.13, 0.13, 0.42))
	_haze(at(410, 1120, 12.5), Vector2(2.6, 2.4), Color(0.74, 0.62, 0.56, 0.45))
	_haze(at(200, 1140, 7.6), Vector2(3.2, 1.6), Color(0.48, 0.37, 0.31, 0.12))


## Cooking smoke and street dust: a soft-edged card facing the camera.
func _haze(pos: Vector3, size: Vector2, col: Color) -> void:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	g.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = g
	m.albedo_color = Color(col, col.a * (0.5 if in_map else 1.0))      # walked round, a thick card shows
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = size
	q.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Haze"
	mi.mesh = q
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Lane point behind reel pixel (x, y) at depth d, as lane_plan.at().
static func at(x: float, y: float, d: float) -> Vector3:
	return Vector3((x - 590.0) / 2000.0 * d, EYE.y - (y - 1032.0) / 2000.0 * d, -d)


## The reel's camera, for side-by-side checks and the stall cutscene.
static func reel_camera() -> Camera3D:
	var c := Camera3D.new()
	c.set_frustum(NEAR * 2300.0 / 2000.0, Vector2(0, -NEAR * (1150.0 - 1032.0) / 2000.0), NEAR, 400.0)
	c.position = EYE
	return c
