class_name FilmSet
extends Node3D
## Mehta-sir's shoot, standing on the maidan while a mission with
## "dressing": "film_set" runs: one camera under a tarp, two big lights, a
## reflector, chairs, the generator tempo, and forty people under umbrellas.

const DARK := Color(0.10, 0.10, 0.11)
const STEEL := Color(0.55, 0.56, 0.58)
const UMBRELLAS := [Color(0.10, 0.11, 0.16), Color(0.10, 0.11, 0.16), Color(0.62, 0.12, 0.14), Color(0.14, 0.24, 0.46), Color(0.85, 0.62, 0.14)]

var _mats := {}
var _crew: Array[Node3D] = []


## `home`: where the actors work, facing the camera (-Z).
func setup(home: Transform3D) -> void:
	name = "FilmSet"
	global_transform = home
	_camera(Vector3(0.0, 0, -6.2))
	_light(Vector3(-3.4, 0, -5.4), 0.5)
	_light(Vector3(3.6, 0, -5.0), -0.55)
	_tarp(Vector3(0.0, 0, -7.0))
	_chair(Vector3(-1.7, 0, -7.2), "MEHTA")
	_chair(Vector3(-2.6, 0, -7.4), "")
	_reflector(Vector3(2.0, 0, -4.4))
	_boxes(Vector3(2.7, 0, -7.6))
	_someone("Spot boy", Vector3(0.05, 0, -6.95), PI, "film", "")
	_someone("Rider", Vector3(2.0, 0, -4.9), PI, "carry", "")
	_someone("Peon", Vector3(-1.0, 0, -7.0), PI, "umbrella", "umbrella")
	_someone("Uncle", Vector3(1.15, 0, -7.1), PI, "umbrella", "umbrella")
	_onlookers()
	var van := MeshInstance3D.new()
	van.mesh = VehicleMeshes.get_mesh("tempo", 1)
	if _open(Vector3(6.5, 0, -8.5), 2.0):
		van.position = Vector3(6.5, 0, -8.5)
		van.rotation.y = 0.5
		add_child(van)


## Nobody from the crew stands in the actors' way.
func keep_clear(spots: Array) -> void:
	for h in _crew:
		h.visible = not spots.any(func(k: Array) -> bool: return h.global_position.distance_to(k[0]) < float(k[1]) * 0.6)


func _open(p: Vector3, r := 0.5) -> bool:
	var w := global_transform * p
	return MapData.get_map().is_land_at(w) and not MapData.get_map().in_building(w, r)


func _mat(col: Color, glow := 0.0, rough := 0.8) -> StandardMaterial3D:
	var key := "%s%.1f%.1f" % [col.to_html(), glow, rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


func _put(mesh: Mesh, at: Vector3, mat: Material, rot := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _box(at: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _put(b, at, _mat(col), rot, parent)


func _rod(a: Vector3, b: Vector3, r: float, col: Color, parent: Node3D = self) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	c.radial_segments = 8
	c.rings = 0
	var mi := _put(c, (a + b) * 0.5, _mat(col), Vector3.ZERO, parent)
	var up := (b - a).normalized()
	if absf(up.y) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, up))


func _camera(at: Vector3) -> void:
	var n := Node3D.new()
	n.position = at
	add_child(n)
	for a: float in [0.4, 2.5, 4.6]:
		_rod(Vector3(0, 1.25, 0), Vector3(sin(a) * 0.55, 0.0, cos(a) * 0.55), 0.022, STEEL, n)
	_box(Vector3(0, 1.45, 0.0), Vector3(0.24, 0.30, 0.52), DARK, Vector3.ZERO, n)
	_box(Vector3(0, 1.70, -0.08), Vector3(0.10, 0.22, 0.40), DARK, Vector3.ZERO, n)
	_rod(Vector3(0, 1.45, 0.24), Vector3(0, 1.45, 0.50), 0.085, DARK, n)
	_box(Vector3(0, 1.45, 0.58), Vector3(0.36, 0.28, 0.03), DARK, Vector3.ZERO, n)
	# a short track
	for x: float in [-0.4, 0.4]:
		_box(Vector3(x, 0.05, 0.0), Vector3(0.05, 0.05, 3.2), STEEL, Vector3(0, PI * 0.5, 0), n).position = Vector3(0, 0.05, x)


func _light(at: Vector3, turn: float) -> void:
	if not _open(at):
		return
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	add_child(n)
	for a: float in [0.0, 2.1, 4.2]:
		_rod(Vector3(0, 0.9, 0), Vector3(sin(a) * 0.6, 0.0, cos(a) * 0.6), 0.02, STEEL, n)
	_rod(Vector3(0, 0.6, 0), Vector3(0, 2.7, 0), 0.028, STEEL, n)
	_box(Vector3(0, 2.8, 0), Vector3(0.75, 0.75, 0.34), DARK, Vector3(0.35, 0, 0), n)
	var q := QuadMesh.new()
	q.size = Vector2(0.66, 0.66)
	_put(q, Vector3(0, 2.735, 0.175), _mat(Color(1.0, 0.93, 0.78), 2.2), Vector3(0.35, 0, 0), n)
	var l := SpotLight3D.new()
	l.position = Vector3(0, 2.75, 0.2)
	l.rotation = Vector3(0.35 - PI, 0, PI)
	l.light_color = Color(1.0, 0.92, 0.78)
	l.light_energy = 2.2
	l.spot_range = 11.0
	l.spot_angle = 34.0
	l.shadow_enabled = false
	n.add_child(l)
	l.look_at_from_position(n.global_transform * Vector3(0, 2.75, 0.2), n.global_transform * Vector3(0, 1.0, 6.0))


## The tarp that keeps the only VIP dry.
func _tarp(at: Vector3) -> void:
	for x: float in [-2.1, 2.1]:
		for z: float in [-1.3, 1.5]:
			_rod(at + Vector3(x, 0, z), at + Vector3(x, 2.65 if z > 0.0 else 2.35, z), 0.03, Color(0.62, 0.45, 0.26))
	_box(at + Vector3(0, 2.53, 0.1), Vector3(4.6, 0.03, 3.2), Color(0.13, 0.32, 0.62), Vector3(-0.107, 0, 0))


func _chair(at: Vector3, label: String) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = 0.2
	add_child(n)
	for x: float in [-0.26, 0.26]:
		_rod(Vector3(x, 0, -0.2), Vector3(x, 0.55, 0.2), 0.015, Color(0.60, 0.42, 0.24), n)
		_rod(Vector3(x, 0, 0.2), Vector3(x, 0.55, -0.2), 0.015, Color(0.60, 0.42, 0.24), n)
		_rod(Vector3(x, 0.5, -0.22), Vector3(x, 1.0, -0.26), 0.015, Color(0.60, 0.42, 0.24), n)
	_box(Vector3(0, 0.54, 0), Vector3(0.52, 0.02, 0.42), Color(0.12, 0.12, 0.13), Vector3.ZERO, n)
	_box(Vector3(0, 0.88, -0.25), Vector3(0.52, 0.20, 0.02), Color(0.12, 0.12, 0.13), Vector3.ZERO, n)
	if label != "":
		var l := Label3D.new()
		l.text = label
		l.font_size = 40
		l.pixel_size = 0.0028
		l.position = Vector3(0, 0.88, -0.265)
		l.rotation.y = PI
		n.add_child(l)


func _reflector(at: Vector3) -> void:
	_box(at + Vector3(0, 1.25, 0), Vector3(1.15, 1.15, 0.03), Color(0.93, 0.93, 0.95), Vector3(-0.25, 0.3, 0))


func _boxes(at: Vector3) -> void:
	_box(at + Vector3(0, 0.25, 0), Vector3(0.8, 0.5, 0.5), DARK)
	_box(at + Vector3(0.1, 0.68, 0), Vector3(0.6, 0.36, 0.45), Color(0.30, 0.31, 0.34), Vector3(0, 0.2, 0))
	_box(at + Vector3(0.95, 0.2, 0.2), Vector3(0.6, 0.4, 0.45), Color(0.20, 0.21, 0.23), Vector3(0, -0.3, 0))


func _someone(who: String, at: Vector3, yaw: float, pose: String, prop: String) -> void:
	if not _open(at, 0.3):
		return
	var h := SceneCast.create(who)
	h.set_shadows(true)
	h.position = at
	h.rotation.y = yaw
	add_child(h)
	h.acting().pose = pose
	if prop != "":
		var hand := BoneAttachment3D.new()
		hand.bone_name = "L_Hand"          # the rig's L is the person's right
		h.skeleton.add_child(hand)
		hand.add_child(SceneProps.make(prop))
	_crew.append(h)


## Extras and crew in clumps behind the camera, each with an umbrella.
func _onlookers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var kinds := ["phone_m", "talk_m", "talk_f", "phone_f", "cross_old", "chai_vest", "talk_m", "cross_f"]
	var tops := {}
	var n := 0
	for i in 60:
		if n >= 34:
			break
		var a := rng.randf_range(-1.35, 1.35)
		var r := rng.randf_range(8.8, 13.5)
		var p := Vector3(sin(a) * r * 1.05, 0, -cos(a) * r)
		if not _open(p, 0.7) or not MapData.get_map().off_road(global_transform * p, 0.3) or p.distance_to(Vector3(6.5, 0, -8.5)) < 3.0:
			continue
		if tops.values().any(func(q: Vector3) -> bool: return q.distance_to(p) < 0.85):
			continue
		tops[n] = p
		var k: String = kinds[rng.randi() % kinds.size()]
		var c := StreetPeople.clothes(k, rng)
		var mb := MeshBuilder.new()
		StreetPeople.add(mb, k, Transform3D(Basis.looking_at(Vector3(0, 0, -1.0) - p, Vector3.UP), Vector3.ZERO), c[0], c[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
		var one := StreetPeople.make_node(mb, "Crew", 120.0)
		one.position = p
		add_child(one)
		_crew.append(one)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.03
		cone.bottom_radius = 0.56
		cone.height = 0.20
		cone.radial_segments = 8
		cone.rings = 0
		var tilt := Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
		_put(cone, Vector3(0.12, 2.02, 0), _mat(UMBRELLAS[rng.randi() % UMBRELLAS.size()]), tilt, one)
		_rod(Vector3(0.2, 1.15, 0), Vector3(0.12, 2.0, 0), 0.01, STEEL, one)
		n += 1
