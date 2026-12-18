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


static func build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()     ## x = 1 for parts tinted per instance
	var indices := PackedInt32Array()
	var skin := Color(0.5, 0.35, 0.25)
	var bottom := Color(0.25, 0.25, 0.3)
	var tint := Color(1, 1, 1, 0.5)   # alpha < 0.75: tinted per instance
	# [centre, size, colour, swing, pivot]
	var parts := [
		[Vector3(0, 1.25, 0), Vector3(0.36, 0.5, 0.2), tint, 0.0, 0.0],
		[Vector3(0, 0.95, 0), Vector3(0.32, 0.15, 0.19), bottom, 0.0, 0.0],
		[Vector3(0, 1.65, 0), Vector3(0.19, 0.24, 0.2), skin, 0.0, 0.0],
		[Vector3(0, 1.775, 0), Vector3(0.2, 0.06, 0.21), Color(0.06, 0.05, 0.05), 0.0, 0.0],
		[Vector3(0.1, 0.46, 0), Vector3(0.13, 0.9, 0.14), bottom, 1.0, 0.92],
		[Vector3(-0.1, 0.46, 0), Vector3(0.13, 0.9, 0.14), bottom, -1.0, 0.92],
		[Vector3(0.23, 1.15, 0), Vector3(0.09, 0.58, 0.09), skin, -0.7, 1.44],
		[Vector3(-0.23, 1.15, 0), Vector3(0.09, 0.58, 0.09), skin, 0.7, 1.44],
	]
	for p in parts:
		var mb := MeshBuilder.new()
		mb.box(p[0], p[1], p[2], Basis.IDENTITY, false, true)
		var base := verts.size()
		verts.append_array(mb.verts)
		normals.append_array(mb.normals)
		for c in mb.colors:
			var cc: Color = c
			cc.a = p[2].a
			colors.append(cc)
		for i in mb.verts.size():
			uvs.append(Vector2(p[3], p[4]))
			uv2s.append(Vector2(1.0 if p[2].a < 0.75 else 0.0, 0.0))
		for i in mb.indices:
			indices.append(i + base)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = indices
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


func setup(n: int, seed_value: int, start_focus: Vector3) -> void:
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
	_u.resize(n)
	_speed.resize(n)
	_side.resize(n)
	for i in n:
		_place(i, true)
		var standing := _rng.randf() < 0.15
		mm.set_instance_custom_data(i, Color(_rng.randf(), 0.0 if standing else absf(_speed[i]), _rng.randi_range(0, 7) / 8.0 + 0.01, 0))
		if standing:
			_speed[i] = 0.0
	custom_aabb = AABB(Vector3(-100, -10, -100), Vector3(CityLayout.WORLD_X + 200, 40, CityLayout.WORLD_Z + 200))


func _place(i: int, anywhere: bool) -> void:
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


func update_crowd(delta: float, new_focus: Vector3) -> void:
	focus = new_focus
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
