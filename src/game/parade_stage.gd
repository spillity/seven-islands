class_name ParadeStage
extends Node3D
## A procession down a real street with the whole city out to see it, played
## under a rhythm step ("parade"): kind "bus", the open-top bus along Marine
## Drive, or "truck", the mandal's flower truck on Visarjan. It drives itself;
## the camera cuts round it. The better the beat, the harder they jump.

const SPEED := 3.1
const CHUNK := 12.0              ## metres of kerb per crowd batch
const DECK := 2.42               ## floor of the open top deck
const CUT_Y := 3.22              ## the bus roof comes off above this
const FLOWERS := [Color(1.0, 0.55, 0.06), Color(1.0, 0.76, 0.12), Color(0.93, 0.22, 0.12)]
const CONFETTI := [Color(1.0, 0.55, 0.06), Color(1.0, 0.80, 0.15), Color(0.95, 0.20, 0.45), Color(0.20, 0.65, 0.55), Color(0.97, 0.95, 0.88)]
const SHOT_S := 6.5

var kind := "bus"
var camera: Camera3D
var energy := 0.5                ## 0..1 from how well the beat is going
var bpm := 100.0
var t := 0.0
var _path := PackedVector3Array()
var _len := PackedFloat32Array()
var _s := 22.0
var _float: Node3D               ## the bus or truck
var _crowds: Array = []          ## [node, base y, phase]
var _people: Array[Humanoid] = []
var _marchers: Array = []        ## [Humanoid, metres ahead, metres across]
var _confetti: CPUParticles3D
var _shot := -1


## `from` and `to`: story places the route runs between.
func setup(kind_: String, from: Vector3, to: Vector3, month: int, who: Array, banner := "") -> bool:
	kind = kind_
	name = "Parade"
	_path = route(from, to, month)
	if _path.size() < 2:
		return false
	_len = PackedFloat32Array([0.0])
	for i in range(1, _path.size()):
		_len.append(_len[i - 1] + _path[i - 1].distance_to(_path[i]))
	_float = Node3D.new()
	add_child(_float)
	if kind == "bus":
		_build_bus(banner)
	else:
		_build_truck()
	var spots := [Vector3(0.05, 0, -3.6), Vector3(-0.72, 0, -2.9), Vector3(0.74, 0, -2.8), Vector3(-0.6, 0, -1.8), Vector3(0.62, 0, -1.6), Vector3(0.0, 0, -0.9), Vector3(-0.7, 0, 0.0), Vector3(0.7, 0, 0.2)]
	for i in mini(who.size(), spots.size() if kind == "bus" else 99):
		var h := SceneCast.create(who[i])
		h.set_shadows(true)
		if kind == "bus":
			h.position = spots[i] + Vector3(0, DECK, 0)
			_float.add_child(h)
		else:
			add_child(h)
			_dhol(h)
			_marchers.append([h, 5.0 + (i / 3) * 1.7, (i % 3 - 1) * 1.6])
		_people.append(h)
	_build_crowd()
	_build_confetti()
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.far = 500.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	_place(0.0)
	return true


## Lane points along the streets between two places.
static func route(from: Vector3, to: Vector3, month: int) -> PackedVector3Array:
	var map := MapData.get_map()
	var out := PackedVector3Array()
	for st: Vector2i in map.route(map.node_near(from), map.node_near(to), month, 3000, true):
		var length := map.edge_length(st.x)
		var n := maxi(1, int(length / 8.0))
		for i in range(1, n + 1):
			var s := length * i / n
			out.append(map.lane_point(st.x, st.y, 0, s if st.y > 0 else length - s))
	return out


func length() -> float:
	return _len[-1] if not _len.is_empty() else 0.0


func at(s: float) -> Vector3:
	s = clampf(s, 0.0, length() - 0.01)
	var i := clampi(_len.bsearch(s) - 1, 0, _path.size() - 2)
	return _path[i].lerp(_path[i + 1], clampf((s - _len[i]) / maxf(_len[i + 1] - _len[i], 0.01), 0.0, 1.0))


func frame(s: float) -> Transform3D:
	var f := at(s + 5.0) - at(s - 5.0)
	f.y = 0.0
	return Transform3D(Basis.looking_at(f.normalized() if f.length() > 0.1 else Vector3.FORWARD, Vector3.UP), at(s))


func position_now() -> Vector3:
	return at(_s)


# ------------------------------------------------------------------ building

func _build_bus(banner: String) -> void:
	var src := VehicleMeshes.get_mesh("bus", 0)
	var mi := MeshInstance3D.new()
	mi.mesh = _without_roof(src)
	_float.add_child(mi)
	var mb := MeshBuilder.new()
	mb.box(Vector3(0, DECK - 0.03, 0), Vector3(2.3, 0.06, 9.6), Color(0.34, 0.22, 0.16))
	for z: float in [-4.9, 4.9]:
		mb.box(Vector3(0, CUT_Y + 0.05, z), Vector3(2.44, 0.07, 0.07), Color(0.86, 0.82, 0.74))
	for x: float in [-1.2, 1.2]:
		mb.box(Vector3(x, CUT_Y + 0.05, 0), Vector3(0.07, 0.07, 9.8), Color(0.86, 0.82, 0.74))
	_garland(mb, Vector3(-1.26, CUT_Y, -4.9), Vector3(-1.26, CUT_Y, 4.9), 8)
	_garland(mb, Vector3(1.26, CUT_Y, -4.9), Vector3(1.26, CUT_Y, 4.9), 8)
	_garland(mb, Vector3(-1.2, CUT_Y - 0.05, -5.16), Vector3(1.2, CUT_Y - 0.05, -5.16), 2)
	var node := MeshInstance3D.new()
	node.mesh = mb.build(WorldMaterials.world())
	_float.add_child(node)
	if banner != "":
		for side: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.text = banner
			l.font = UiFonts.main()
			l.font_size = 120
			l.outline_size = 26
			l.pixel_size = 0.0052
			l.modulate = Color(1.0, 0.93, 0.76)
			l.outline_modulate = Color(0.35, 0.05, 0.04)
			l.position = Vector3(1.29 * side, 2.44, 0)
			l.rotation.y = PI * 0.5 * side
			_float.add_child(l)


## The mandal's truck: a flatbed under an arch of flowers, the seat of honour
## behind a curtain of marigolds.
func _build_truck() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh("hathi", 1)
	_float.add_child(mi)
	var top := mi.mesh.get_aabb().end.y
	var back := mi.mesh.get_aabb().end.z
	var mb := MeshBuilder.new()
	var z0 := back * 0.05
	var z1 := back - 0.2
	for x: float in [-1.15, 1.15]:
		for z: float in [z0, z1]:
			mb.box(Vector3(x, top * 0.5 + 1.3, z), Vector3(0.12, top + 0.6, 0.12), Color(0.95, 0.66, 0.14))
	mb.box(Vector3(0, top + 1.65, (z0 + z1) * 0.5), Vector3(2.7, 0.18, z1 - z0 + 0.5), Color(0.80, 0.12, 0.14))
	mb.box(Vector3(0, top + 1.85, (z0 + z1) * 0.5), Vector3(1.7, 0.24, (z1 - z0) * 0.6), Color(0.98, 0.72, 0.16))
	for x: float in [-1.2, 1.2]:
		_garland(mb, Vector3(x, top + 1.5, z0), Vector3(x, top + 1.5, z1), 3)
	for i in 9:
		var x := -1.0 + i * 0.25
		for k in 9:
			_flower(mb, Vector3(x, top + 1.5 - k * 0.17, z0 - 0.06), (i + k) % 3)
	var node := MeshInstance3D.new()
	node.mesh = mb.build(WorldMaterials.world())
	_float.add_child(node)


func _flower(mb: MeshBuilder, p: Vector3, c: int) -> void:
	mb.box(p, Vector3(0.12, 0.12, 0.12), FLOWERS[c], Basis(Vector3(1, 1, 0).normalized(), 0.8))


func _garland(mb: MeshBuilder, a: Vector3, b: Vector3, swags: int) -> void:
	for s in swags:
		for k in 9:
			var u := k / 9.0
			var p := a.lerp(b, (s + u) / swags)
			p.y -= sin(u * PI) * 0.30
			_flower(mb, p, (s + k / 3) % 3)


## A drum on a strap across the front of a marcher.
func _dhol(h: Humanoid) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.24
	c.bottom_radius = 0.24
	c.height = 0.56
	m.mesh = c
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.22, 0.12)
	mat.roughness = 0.6
	m.material_override = mat
	m.rotation_degrees = Vector3(0, 0, 90)
	m.position = Vector3(0, 0.98, -0.34)
	h.add_child(m)
	for x: float in [-0.285, 0.285]:
		var skin := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.235
		cc.bottom_radius = 0.235
		cc.height = 0.01
		skin.mesh = cc
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.93, 0.88, 0.76)
		skin.material_override = sm
		skin.rotation_degrees = Vector3(0, 0, 90)
		skin.position = Vector3(x, 0.98, -0.34)
		h.add_child(skin)


## The bus mesh without the triangles that make up its roof.
static func _without_roof(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for k in src.get_surface_count():
		var arr := src.surface_get_arrays(k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			var hi := maxf(v[idx[i]].y, maxf(v[idx[i + 1]].y, v[idx[i + 2]].y))
			var lo := minf(v[idx[i]].y, minf(v[idx[i + 1]].y, v[idx[i + 2]].y))
			if lo > CUT_Y or (hi > CUT_Y + 0.25 and lo > DECK - 0.4):
				continue
			for j in 3:
				keep.append(idx[i + j])
		if keep.is_empty():
			continue
		for i in v.size():
			v[i].y = minf(v[i].y, CUT_Y)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(k))
	return out


func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kinds := ["kid_wave", "kid_wave_f", "phone_m", "phone_f", "kid_wave", "kid_wave_f", "talk_m", "talk_f"]
	var meshes: Array[MeshInstance3D] = []
	for m in 4:
		var mb := MeshBuilder.new()
		for row in 3:
			var x := -CHUNK * 0.5 + rng.randf() * 0.5
			while x < CHUNK * 0.5:
				var k: String = kinds[rng.randi() % (6 if row == 0 else 8)]
				var grown := 1.52 if StreetPeople.KIDS.has(k) and (row > 0 or rng.randf() < 0.6) else 1.0
				var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)).scaled(Vector3.ONE * grown), Vector3(x, 0, row * 0.72 + rng.randf() * 0.2))
				var c := StreetPeople.clothes(k, rng)
				StreetPeople.add(mb, k, xf, c[0], c[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
				x += rng.randf_range(0.62, 1.0)
		meshes.append(StreetPeople.make_node(mb, "Cheer", 110.0))
	var map := MapData.get_map()
	var s := 0.0
	var i := 0
	while s < length():
		var f := frame(s)
		var r := map.nearest_road(f.origin, 20.0)
		for side: float in [-1.0, 1.0]:
			# on the kerb if there is one, else on the edge of the lane
			for off: float in [6.2, 5.0, 4.0]:
				var p := f.origin + f.basis.x * side * off
				if not r.is_empty() and off > 4.5 and map.in_building(p + f.basis.x * side * 1.6, 0.3):
					continue
				if not map.is_land_at(p + f.basis.x * side * 2.0):
					continue
				var n: MeshInstance3D = meshes[i % 4].duplicate()
				add_child(n)
				# people face -Z: turn them to the road
				var y := MapData.KERB_H if map.off_road(p, 0.0) else 0.0
				n.global_transform = Transform3D(Basis.looking_at(-f.basis.x * side, Vector3.UP), Vector3(p.x, y, p.z))
				_crowds.append([n, y, rng.randf() * 0.5])
				i += 1
				break
		s += CHUNK
	for m in meshes:
		m.free()


func _build_confetti() -> void:
	_confetti = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.05)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	_confetti.mesh = q
	_confetti.amount = 700
	_confetti.lifetime = 5.0
	_confetti.preprocess = 4.0
	_confetti.local_coords = false
	_confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_confetti.emission_box_extents = Vector3(9, 0.6, 14)
	_confetti.position = Vector3(0, 8.5, -4)
	_confetti.direction = Vector3(0, -1, 0)
	_confetti.spread = 60.0
	_confetti.gravity = Vector3(0.3, -0.9, 0.0)
	_confetti.initial_velocity_min = 0.3
	_confetti.initial_velocity_max = 1.2
	_confetti.angular_velocity_min = -360.0
	_confetti.angular_velocity_max = 360.0
	_confetti.angle_max = 360.0
	_confetti.particle_flag_rotate_y = true
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray(CONFETTI)
	_confetti.color_initial_ramp = g
	_float.add_child(_confetti)


# ------------------------------------------------------------------ running

func _process(delta: float) -> void:
	if _path.is_empty():
		return
	t += delta
	_s = minf(_s + SPEED * delta, length() - 20.0)
	_place(delta)


func _place(_delta: float) -> void:
	var f := frame(_s)
	_float.global_transform = f
	var beat := t * bpm / 60.0
	for c in _crowds:
		c[0].position.y = c[1] + absf(sin((beat * 0.5 + c[2]) * PI)) * lerpf(0.02, 0.24, energy)
	for i in _people.size():
		var h := _people[i]
		if kind == "bus":
			h.set_state("wave" if int(beat / 8.0 + i * 0.7) % 3 != 0 else "loco")
			h.rotation.y = sin(t * 0.5 + i * 1.7) * 0.9
			h.position.y = DECK + absf(sin((beat * 0.5 + i * 0.13) * PI)) * 0.07 * energy
		else:
			var m: Array = _marchers[i]
			var fm := frame(_s + m[1])
			h.global_transform = Transform3D(fm.basis, fm.origin + fm.basis.x * m[2])
			h.set_speed(SPEED * 0.5)
			h.acting().pose = "drum_a" if int(beat * 2.0 + i % 2) % 2 == 0 else "drum_b"
	if camera == null:
		return
	# cut round the float
	var n := int(t / SHOT_S)
	var u := fmod(t, SHOT_S) / SHOT_S
	var top := DECK + 1.25 if kind == "bus" else 1.6
	var ahead := -3.0 if kind == "bus" else -6.0
	var from: Vector3
	var to: Vector3
	match n % 4:
		0:
			from = Vector3(3.6 - u * 1.4, top + 0.5, -13.0 + u * 2.0)
			to = Vector3(0, top - 0.5, ahead)
		1:
			from = Vector3(-0.9 + u * 0.5, top + 1.3, 1.8)
			to = Vector3(0.4, top - 0.5, -9.0)
			if kind != "bus":
				from = Vector3(3.8, 1.5, -6.0 - u * 2.0)
				to = Vector3(0, 1.1, -6.0)
		2:
			from = Vector3(-3.1, 3.5 if kind == "bus" else 1.9, -9.0 + u * 3.0)
			to = Vector3(0.2, top - 0.3, ahead + 0.8)
		_:
			from = Vector3(6.0 - u * 3.0, 8.4, -15.0)
			to = Vector3(0, 1.6, 2.0)
	camera.global_position = f * from
	camera.look_at(f * to, Vector3.UP)
