class_name LandmarkLayer
extends Node3D
## Puts the landmarks into the running game (see Landmarks for the data).
##
## * Near: a landmark within LOAD_R of the focus gets its full node (mesh
##   with Godot's import LODs, collision boxes); freed again past FREE_R.
## * Skyline: a tall landmark beyond the camera's far plane is drawn as a
##   scaled copy along the same view ray at PROXY_D (same size on screen),
##   with a shader that does its own haze, so the clock tower, the domes,
##   the sea bridge and the cave island stand on the skyline.
## * Linear: the Sea Curve module (lamp, benches, tetrapods) repeated along
##   the sea front as one MultiMesh.
## Only districts open by `month` are built, plus the skyline set pieces.

const LOAD_R := 420.0
const FREE_R := 520.0
const SKYLINE_MIN_H := 18.0      ## lower ones never show over the roofs
const SKYLINE_MAX_D := 4200.0

var month := 6
var focus := Vector3.ZERO
var camera: Camera3D
var _sites: Array[Dictionary] = []
var _tall: Array[Dictionary] = []   ## one-off tall buildings, see _find_tall
var _near := {}          ## id -> Node3D
var _proxies := {}       ## id -> MeshInstance3D
var _linear: Array[Node3D] = []
var _tick := 0.0


func _ready() -> void:
	name = "Landmarks"
	_find_tall()
	rebuild(month)


## One-off buildings of the areas that mark the skyline (areas.json specials).
## Their cell draws them up close; past the far plane they need a stand-in too.
func _find_tall() -> void:
	var map := MapData.get_map()
	for row: Array in map.buildings:
		if not CityCell.SKYLINE_STYLES.has(CityCell.STYLE_NAMES[int(row[6])]):
			continue
		var bd := CityCell._building_of(row, Vector3.ZERO)
		var m := MeshBuilder.new()
		Facades.far(bd, Areas.at(float(row[0]), float(row[1])), m)
		var mesh := m.build(null)
		var box := mesh.get_aabb()
		_tall.append({"id": bd.style, "mesh": mesh, "xf": bd.xf,
			"info": {"min": [box.position.x, box.position.y, box.position.z], "max": [box.end.x, box.end.y, box.end.z]}})


func rebuild(m: int) -> void:
	month = m
	for n in _near.values():
		n.queue_free()
	for n in _proxies.values():
		n.queue_free()
	for n in _linear:
		n.queue_free()
	_near.clear()
	_proxies.clear()
	_linear.clear()
	_sites = Landmarks.open_by(month)
	for s in _sites:
		if s.placement == "linear":
			_build_linear(s)
	update_focus(focus, true)


func site_transform(s: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(s.yaw)), s.pos)


func _build_linear(s: Dictionary) -> void:
	var mesh := Landmarks.mesh(s.id)
	if mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var path: Array = s.path
	mm.instance_count = path.size()
	for i in path.size():
		var p: Array = path[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(p[2])), Vector3(p[0], MapData.KERB_H, p[1])))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Linear_" + s.id
	mmi.multimesh = mm
	mmi.visibility_range_end = 900.0
	add_child(mmi)
	_linear.append(mmi)


func is_loaded(id: String) -> bool:
	return _near.has(id)


func loaded_ids() -> Array:
	return _near.keys()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		update_focus(focus)
	_update_proxies()


func update_focus(p: Vector3, force := false) -> void:
	focus = p
	for s in _sites:
		if s.placement == "linear":
			continue
		var d := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		var r := _radius(s)
		if not _near.has(s.id) and d < LOAD_R + r:
			var n := Landmarks.make_node(s.id, s.placement != "skyline")
			n.transform = site_transform(s)
			add_child(n)
			_near[s.id] = n
		elif _near.has(s.id) and d > FREE_R + r:
			_near[s.id].queue_free()
			_near.erase(s.id)


func _radius(s: Dictionary) -> float:
	var inf := Landmarks.info(s.id)
	if inf.is_empty():
		return 0.0
	return Vector2(inf.max[0] - inf.min[0], inf.max[2] - inf.min[2]).length() * 0.5


func _update_proxies() -> void:
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var far := cam.far
	var proxy_d := far * 0.78
	for s in _sites + _tall:
		if s.get("placement", "") == "linear":
			continue
		var inf: Dictionary = s.info if s.has("info") else Landmarks.info(s.id)
		if inf.is_empty() or float(inf.max[1]) < SKYLINE_MIN_H:
			continue
		var xf: Transform3D = s.xf if s.has("xf") else site_transform(s)
		var ctr: Vector3 = xf * Vector3((inf.min[0] + inf.max[0]) * 0.5, 0, (inf.min[2] + inf.max[2]) * 0.5)
		var d := eye.distance_to(ctr)
		var want := d > far * 0.82 and d < SKYLINE_MAX_D
		if _near.has(s.id):
			_near[s.id].visible = not want
		if not want:
			if _proxies.has(s.id):
				_proxies[s.id].visible = false
			continue
		var pm: MeshInstance3D = _proxies.get(s.id)
		if pm == null:
			pm = MeshInstance3D.new()
			pm.name = "Skyline_" + s.id
			pm.mesh = s.mesh if s.has("mesh") else Landmarks.mesh(s.id)
			pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pm.material_override = Landmarks.skyline_material()
			add_child(pm)
			_proxies[s.id] = pm
		var k := proxy_d / d
		# scale the landmark about the eye: same ray, same size on screen
		pm.global_transform = Transform3D(xf.basis.scaled(Vector3.ONE * k), eye + (xf.origin - eye) * k)
		pm.set_instance_shader_parameter("haze", clampf((d - far) / 3500.0 + 0.15, 0.15, 0.45))
		pm.set_instance_shader_parameter("lift", k)
		pm.visible = true


func proxy_count() -> int:
	var n := 0
	for p in _proxies.values():
		if p.visible:
			n += 1
	return n
