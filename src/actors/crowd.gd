class_name Crowd
extends MultiMeshInstance3D
## Background crowd: CROWD_SIZE cheap walkers on the footpath loops around
## the player, one draw call, no AI. They wrap to the far side of the 3x3
## ring when the player moves away.

const SPEED_MIN := 0.9
const SPEED_MAX := 1.6
const RADIUS := 150.0

var count := 150
var focus := Vector3.ZERO
var _lot := PackedVector2Array()     ## lot min per walker
var _u := PackedFloat32Array()       ## loop parameter 0..1
var _speed := PackedFloat32Array()   ## m/s, negative = other direction
var _side := PackedFloat32Array()    ## lateral offset on the footpath
var _rng := RandomNumberGenerator.new()
## true: walk the real-street map's footpaths (MapData); false: grid lots (bench)
var use_map := false
var month := 12
var _e := PackedInt32Array()
var _s := PackedFloat32Array()
var _ws := PackedFloat32Array()      ## footpath side +-1


static func build_mesh() -> ArrayMesh:
	# the same lofted body as the full NPCs, minus face texture; limbs swing
	# rigidly in the vertex shader, so UV carries swing and pivot per vertex
	var marker := Color(1, 0, 1)
	var o := Humanoid.outfit(Color(0.56, 0.42, 0.34), marker, Color(0.25, 0.25, 0.3))
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Humanoid._build_body(BodyBuilder.new(st, o["cols"]), o)
	st.index()
	var src := st.commit_to_arrays()
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR]
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()     ## x = 1 for parts tinted per instance
	uvs.resize(verts.size())
	uv2s.resize(verts.size())
	for i in verts.size():
		var best := 0
		var bw := -1.0
		for k in 4:
			if weights[i * 4 + k] > bw:
				bw = weights[i * 4 + k]
				best = bones[i * 4 + k]
		var sw := Vector2.ZERO
		if best >= 14 and best <= 16:
			sw = Vector2(1.0, 0.92)
		elif best >= 17:
			sw = Vector2(-1.0, 0.92)
		elif best >= 7 and best <= 9:
			sw = Vector2(-0.7, 1.44)
		elif best >= 11 and best <= 13:
			sw = Vector2(0.7, 1.44)
		uvs[i] = sw
		var c := colors[i]
		var tinted := c.g < 0.05 and c.r > 0.8 and c.b > 0.8
		uv2s[i] = Vector2(1.0 if tinted else 0.0, 0.0)
		if tinted:
			colors[i] = Color(1, 1, 1)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/actors/crowd.gdshader")
	var tints := PackedVector3Array()
	for c in Humanoid.TOPS:
		tints.append(Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("tints", tints)
	m.surface_set_material(0, mat)
	return m


func setup(n: int, seed_value: int, start_focus: Vector3, on_map := false, open_month := 12) -> void:
	use_map = on_map
	month = open_month
	count = n
	focus = start_focus
	_rng.seed = seed_value
	name = "Crowd"
	# moved every rendered frame, not per physics tick
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = build_mesh()
	mm.instance_count = n
	multimesh = mm
	_lot.resize(n)
	_e.resize(n)
	_s.resize(n)
	_ws.resize(n)
	_u.resize(n)
	_speed.resize(n)
	_side.resize(n)
	for i in n:
		_place(i, true)
		var standing := _rng.randf() < 0.15
		mm.set_instance_custom_data(i, Color(_rng.randf(), 0.0 if standing else absf(_speed[i]), _rng.randi_range(0, 7) / 8.0 + 0.01, 0))
		if standing:
			_speed[i] = 0.0
	custom_aabb = AABB(Vector3(-100, -60, -100), Vector3(8000, 120, 8000))


func _place(i: int, anywhere: bool) -> void:
	if use_map:
		_place_map(i, anywhere)
		return
	var fl := CityLayout.lot_min_of(focus)
	var r := 1
	var lx := fl.x
	var lz := fl.y
	for attempt in 8:
		lx = clampf(fl.x + _rng.randi_range(-r, r) * CityLayout.ROAD_SPACING, 0, (CityLayout.LOTS_X - 1) * CityLayout.ROAD_SPACING)
		lz = clampf(fl.y + _rng.randi_range(-r, r) * CityLayout.ROAD_SPACING, 0, (CityLayout.LOTS_Z - 1) * CityLayout.ROAD_SPACING)
		if MapLayout.is_land(MapLayout.lot_kind(Vector2i(int(lx / 100.0), int(lz / 100.0)))):
			break
	_lot[i] = Vector2(lx, lz)
	_u[i] = _rng.randf()
	var sp := _rng.randf_range(SPEED_MIN, SPEED_MAX)
	_speed[i] = sp if _rng.randf() < 0.5 else -sp
	_side[i] = _rng.randf_range(-1.4, 1.4)


## Footpath spot within RADIUS (anywhere) or out near the edge of it.
func _place_map(i: int, anywhere: bool) -> void:
	var map := MapData.get_map()
	var pick := map.random_walk_edge(focus, RADIUS * (1.0 if anywhere else 0.9), _rng, month)
	if pick.is_empty():
		_e[i] = -1
		return
	_e[i] = pick[0]
	_ws[i] = pick[1]
	_s[i] = _rng.randf() * map.edge_length(pick[0])
	var sp := _rng.randf_range(SPEED_MIN, SPEED_MAX)
	_speed[i] = sp if _rng.randf() < 0.5 else -sp
	_side[i] = _rng.randf_range(-0.9, 0.9)


func _update_map(delta: float) -> void:
	var map := MapData.get_map()
	var mm := multimesh
	for i in count:
		if _e[i] < 0:
			_place_map(i, true)
			if _e[i] < 0:
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
				continue
		var e := _e[i]
		var L := map.edge_length(e)
		_s[i] += _speed[i] * delta
		if _s[i] > L or _s[i] < 0.0:
			var node := map.e_b[e] if _s[i] > L else map.e_a[e]
			var nx := map.next_walk(node, e, _rng)
			var side := _ws[i]
			if not map.walk_side_ok(nx.x, side):
				side = -side
			if not map.walk_side_ok(nx.x, side):
				_place_map(i, false)
				continue
			_e[i] = nx.x
			_ws[i] = side
			_s[i] = 0.0 if nx.y > 0 else map.edge_length(nx.x)
			_speed[i] = absf(_speed[i]) * nx.y
			e = nx.x
		var p := map.walk_pos(e, _ws[i], _s[i], _side[i])
		if p.distance_to(focus) > RADIUS * 1.15:
			_place_map(i, false)
			continue
		var f2: Vector2 = map.edge_frame(e, _s[i])[1]
		var fwd := Vector3(f2.x, 0, f2.y) * (signf(_speed[i]) if _speed[i] != 0.0 else 1.0)
		var right := fwd.cross(Vector3.UP)
		mm.set_instance_transform(i, Transform3D(Basis(right, Vector3.UP, -fwd), p))


func update_crowd(delta: float, new_focus: Vector3) -> void:
	focus = new_focus
	if use_map:
		_update_map(delta)
		return
	var mm := multimesh
	var loop_len := CityLayout.lot_loop_length()
	for i in count:
		var lot_center := Vector3(_lot[i].x + 50.0, 0, _lot[i].y + 50.0)
		if absf(lot_center.x - focus.x) > RADIUS or absf(lot_center.z - focus.z) > RADIUS:
			_place(i, false)
		_u[i] = fposmod(_u[i] + _speed[i] * delta / loop_len, 1.0)
		var p := CityLayout.lot_loop_point(_lot[i], _u[i])
		var q := CityLayout.lot_loop_point(_lot[i], _u[i] + 0.001 * signf(_speed[i] if _speed[i] != 0.0 else 1.0))
		var fwd := (q - p)
		fwd.y = 0
		if fwd.length_squared() < 1e-8:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP)
		p += right * _side[i]
		var basis := Basis(right, Vector3.UP, -fwd)
		mm.set_instance_transform(i, Transform3D(basis, p))
