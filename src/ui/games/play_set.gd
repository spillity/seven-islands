class_name PlaySet
extends Node3D
## The little stage a hands-on step is played on: real people, a few props and
## its own camera, on open ground in the real street. Local space: the scene
## faces -Z, where the camera is; x runs to the camera's left.

const SKIN := Color(0.52, 0.37, 0.28)
const TEAL := Color(0.10, 0.46, 0.45)

var camera: Camera3D
var _shake := 0.0
var _cam_home := Transform3D.IDENTITY
var _mats := {}


func _init() -> void:
	name = "PlaySet"
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 300.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var fill := OmniLight3D.new()         # faces read at dusk, as in the scenes
	fill.light_color = Color(1.0, 0.86, 0.72)
	fill.light_energy = 0.7
	fill.light_specular = 0.0
	fill.omni_range = 7.0
	fill.position = Vector3(-0.4, 0.5, 0.0)
	camera.add_child(fill)


func look(from: Vector3, to: Vector3, fov := 50.0) -> void:
	_cam_home = Transform3D(Basis.looking_at((to - from).normalized(), Vector3.UP), from)
	camera.transform = _cam_home
	camera.fov = fov


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 1.8)
	var t := Time.get_ticks_msec() / 1000.0
	camera.transform = _cam_home * Transform3D(Basis.IDENTITY, Vector3(sin(t * 47.0), sin(t * 61.0), 0) * 0.03 * _shake)


func person(who: String, at: Vector3, yaw := 0.0) -> Humanoid:
	var h := SceneCast.create(who)
	h.set_shadows(true)
	h.position = at
	h.rotation.y = yaw
	add_child(h)
	h.acting().energy = SceneCast.energy(who)
	return h


func _mat(col: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s_%.2f" % [col.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		if col.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]


func box(at: Vector3, size: Vector3, col: Color, parent: Node3D = null, rough := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, rough)
	mi.position = at
	(parent if parent else self).add_child(mi)
	return mi


func rod(at: Vector3, r: float, h: float, col: Color, parent: Node3D = null, rough := 0.7, r_top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = h
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = _mat(col, rough)
	mi.position = at
	(parent if parent else self).add_child(mi)
	return mi


func ball(at: Vector3, size: Vector3, col: Color, parent: Node3D = null, rough := 0.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 14
	sm.rings = 8
	mi.mesh = sm
	mi.scale = size
	mi.material_override = _mat(col, rough)
	mi.position = at
	(parent if parent else self).add_child(mi)
	return mi


## Adi's right arm seen from his own eyes: fingers at the origin, the sleeve
## running back towards the camera.
func arm() -> Node3D:
	var a := Node3D.new()
	add_child(a)
	ball(Vector3(0, 0, -0.07), Vector3(0.085, 0.045, 0.11), SKIN, a)
	for i in 4:
		var f := rod(Vector3(-0.030 + i * 0.020, 0.002, 0.012), 0.0095, 0.085 - absf(i - 1.4) * 0.010, SKIN, a, 0.8, 0.008)
		f.rotation_degrees = Vector3(90, 0, 0)
	var th := rod(Vector3(0.048, -0.004, -0.055), 0.011, 0.07, SKIN, a, 0.8, 0.009)
	th.rotation_degrees = Vector3(90, 0, -38)
	var fore := rod(Vector3(0, 0, -0.27), 0.040, 0.36, SKIN, a, 0.8, 0.030)
	fore.rotation_degrees = Vector3(90, 0, 0)
	var sleeve := rod(Vector3(0, 0, -0.60), 0.072, 0.40, TEAL, a, 0.95, 0.060)
	sleeve.rotation_degrees = Vector3(90, 0, 0)
	return a


## Where a point of the set is on screen.
func on_screen(local: Vector3) -> Vector2:
	return camera.unproject_position(to_global(local))
