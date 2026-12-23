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
## Vehicles walkers should get out of the way of: [{pos: Vector3, vel: Vector3}],
## filled by the world each frame (Adi's vehicle, police, nearby traffic).
var threats: Array = []
var _dodge := PackedVector3Array()   ## world-space sidestep offset per walker
var _panic := PackedFloat32Array()   ## seconds left of hurrying away
var _startle_t := 0.0
signal startled(pos: Vector3)        ## someone jumped out of a vehicle's way (audio hook)
signal bumped(pos: Vector3)          ## a vehicle clipped someone (audio hook)


## Body types in the background crowd, one MultiMesh each (instance i goes
## to body i % size): a street needs heavy, thin, old and young people.
const BODIES := [
	["male", {}], ["female", {"kurta": true, "hem": 0.5, "bun": true}],
	["male_heavy", {"face": "face_mo"}], ["female_old", {"kurta": true, "hem": 0.1, "bun": true}],
	["male_thin", {"sleeves": "long"}], ["male_old", {"face": "face_mo", "kurta": true, "hem": 0.5}],
]

## Walkers this close to the focus get the fuller body on PC, everyone else
## the ~600 triangle one. 150 full bodies alone would cost 780k triangles.
const NEAR_M := 22.0
const NEAR_HYST := 3.0

var _mms: Array[MultiMesh] = []      ## near bodies, one per BODIES entry
var _far: Array[MultiMesh] = []      ## light bodies (empty when _mms is already light)
var _xfs: Array[Transform3D] = []    ## where each walker is
var _near := PackedByteArray()
var _tone := PackedColorArray()
var _custom := PackedColorArray()
var _owner := {}                     ## MultiMesh -> which walker each slot shows


## A crowd body: the modelled people at crowd detail (~600 triangles) when
## present, else the lofted body. Limbs swing rigidly in the vertex shader,
## so UV carries swing and pivot per vertex; marked shirt and trouser colours
## are tinted per instance.
static func build_mesh(body := "male", opts := {}, light := false) -> ArrayMesh:
	var top_mark := Color(1, 0, 1)
	var bot_mark := Color(0, 1, 1)
	var o := Humanoid.outfit(Color(0.56, 0.42, 0.34), top_mark, bot_mark, opts)
	o["body"] = body
	o["detail"] = "crowd"
	# PC tier: walkers get the realistic skin and scalp hair too
	o["crowd_masks"] = PeopleMesh.tier() == "pc" and not light
	var src: Array
	var heads: Array[Vector3] = Humanoid.rest_heads(body)
	if PeopleMesh.available():
		src = PeopleMesh.build(body, o).surface_get_arrays(0)
	else:
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Humanoid._build_body(BodyBuilder.new(st, o["cols"]), o)
		st.index()
		src = st.commit_to_arrays()
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR]
	var hip_y := heads[14].y
	var arm_y := heads[7].y
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()     ## x = 1 shirt tint, 2 trouser tint
	uvs.resize(verts.size())
	uv2s.resize(verts.size())
	for i in verts.size():
		# swing by the share of leg / arm bones, so hips and shoulders bend softly
		var sw := 0.0
		var piv := 0.0
		var share := 0.0
		for k in 4:
			var bone := bones[i * 4 + k]
			var w := weights[i * 4 + k]
			if bone >= 14 and bone <= 16:
				sw += w
				piv = hip_y
			elif bone >= 17:
				sw -= w
				piv = hip_y
			elif bone >= 7 and bone <= 9:
				sw -= 0.7 * w
				piv = arm_y
			elif bone >= 11 and bone <= 13:
				sw += 0.7 * w
				piv = arm_y
			share += w
		uvs[i] = Vector2(sw, piv)
		var c := colors[i]
		var tint := 0.0
		if c.r > 0.8 * c.a and c.b > 0.8 * c.a and c.g < 0.05:
			tint = 1.0
		elif c.g > 0.8 * c.a and c.b > 0.8 * c.a and c.r < 0.05:
			tint = 2.0
		uv2s[i] = Vector2(tint, 0.0)
		if tint > 0.0:
			# keep the baked shading (cloth texture is not sampled in the crowd)
			var shade := maxf(c.b, 0.0)
			colors[i] = Color(shade, shade, shade)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	var flags := 0
	if src.size() > Mesh.ARRAY_CUSTOM0 and src[Mesh.ARRAY_CUSTOM0] != null:
		arr[Mesh.ARRAY_CUSTOM0] = src[Mesh.ARRAY_CUSTOM0]
		flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/actors/crowd.gdshader")
	var tints := PackedVector3Array()
	for c in Humanoid.TOPS:
		tints.append(Vector3(c.r, c.g, c.b))
	var btints := PackedVector3Array()
	for k in 8:
		var c: Color = Humanoid.BOTTOMS[k % Humanoid.BOTTOMS.size()]
		btints.append(Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("tints", tints)
	mat.set_shader_parameter("bottom_tints", btints)
	mat.set_shader_parameter("skin_masks", load("res://art/people/skin_masks.png"))
	m.surface_set_material(0, mat)
	return m


func instance_total() -> int:
	return _xfs.size()


func _xf(i: int, xf: Transform3D) -> void:
	_xfs[i] = xf


## Hand every walker to the near or the far MultiMesh of its body. Slots are
## packed, so walkers in the other set cost nothing.
func _flush() -> void:
	var kinds := _mms.size()
	var used := PackedInt32Array()
	used.resize(kinds * 2)
	for i in count:
		var k := i % kinds
		var set_i := 0
		if not _far.is_empty():
			var lim := NEAR_M + (NEAR_HYST if _near[i] == 1 else 0.0)
			_near[i] = 1 if _xfs[i].origin.distance_squared_to(focus) < lim * lim else 0
			set_i = 1 - _near[i]
		var mm := _far[k] if set_i == 1 else _mms[k]
		var slot := used[k * 2 + set_i]
		used[k * 2 + set_i] = slot + 1
		mm.set_instance_transform(slot, _xfs[i])
		var own: PackedInt32Array = _owner[mm]
		if own[slot] != i:
			own[slot] = i
			_owner[mm] = own
			mm.set_instance_color(slot, _tone[i])
			mm.set_instance_custom_data(slot, _custom[i])
	for k in kinds:
		_mms[k].visible_instance_count = used[k * 2]
		if not _far.is_empty():
			_far[k].visible_instance_count = used[k * 2 + 1]


func _new_mm(k: int, n: int, light: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	# the instance colour multiplies the vertex colour; left unset it is
	# black on the Compatibility renderer (the "black walkers" bug)
	mm.use_colors = true
	mm.mesh = build_mesh(BODIES[k][0], BODIES[k][1], light)
	mm.instance_count = n
	var own := PackedInt32Array()
	own.resize(n)
	own.fill(-1)
	_owner[mm] = own
	return mm


func _add_child_mm(mm: MultiMesh, label: String) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.name = label
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3(-100, -60, -100), Vector3(8000, 120, 8000))
	add_child(mi)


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
	_mms.clear()
	_far.clear()
	_owner.clear()
	_xfs.resize(n)
	_xfs.fill(Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
	_near.resize(n)
	_near.fill(0)
	_tone.resize(n)
	_custom.resize(n)
	var kinds := BODIES.size() if PeopleMesh.available() else 1
	var two_levels := PeopleMesh.available() and PeopleMesh.tier() == "pc"
	for k in kinds:
		var size := (n - k + kinds - 1) / kinds
		var mm := _new_mm(k, size, false)
		_mms.append(mm)
		if k == 0:
			multimesh = mm
		else:
			_add_child_mm(mm, "Crowd_%s" % BODIES[k][0])
		if two_levels:
			var fm := _new_mm(k, size, true)
			_far.append(fm)
			_add_child_mm(fm, "Crowd_%s_far" % BODIES[k][0])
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
		var tone := _rng.randf_range(0.82, 1.08)   # a little light and shade per person
		_tone[i] = Color(tone, tone * 0.98, tone * 0.96)
		_custom[i] = Color(_rng.randf(), 0.0 if standing else absf(_speed[i]),
			_rng.randi_range(0, 7) / 8.0 + 0.01, _rng.randi_range(0, 7) / 8.0 + 0.01)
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


## Sidestep and hurry when a moving vehicle is coming at this walker.
func _react(i: int, p: Vector3, delta: float) -> Vector3:
	if _dodge.size() != count:
		_dodge.resize(count)
		_panic.resize(count)
	var off := _dodge[i]
	var want := Vector3.ZERO
	for t: Dictionary in threats:
		var vel: Vector3 = t.vel
		var sp := vel.length()
		if sp < 2.0:
			continue
		var rel: Vector3 = p + off - t.pos
		rel.y = 0.0
		var d := rel.length()
		var reach := 3.0 + sp * 0.9
		if d > reach:
			continue
		var dir := vel / sp
		var ahead := rel.dot(dir)
		if ahead < -1.5:
			continue
		var lat := rel - dir * ahead
		var side := lat.normalized() if lat.length() > 0.05 else dir.cross(Vector3.UP)
		var need := clampf(2.6 - lat.length(), 0.0, 2.6)
		want += side * need
		if _panic[i] <= 0.0:
			if _startle_t <= 0.0:
				startled.emit(p)
				_startle_t = 0.6
		_panic[i] = 2.5
		if d < 1.2 and sp > 5.0:
			want += side * 1.5
			bumped.emit(p)
	if want.length() > 3.5:
		want = want.normalized() * 3.5
	if want == Vector3.ZERO and _panic[i] <= 0.0:
		off = off.lerp(Vector3.ZERO, minf(1.0, delta * 0.8))
	else:
		off = off.lerp(off + want, minf(1.0, delta * 9.0))
	if off.length() > 4.0:
		off = off.normalized() * 4.0
	_dodge[i] = off
	_panic[i] = maxf(0.0, _panic[i] - delta)
	return off


func _update_map(delta: float) -> void:
	var map := MapData.get_map()
	_startle_t = maxf(0.0, _startle_t - delta)
	for i in count:
		if _e[i] < 0:
			_place_map(i, true)
			if _e[i] < 0:
				_xf(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
				continue
		var e := _e[i]
		var L := map.edge_length(e)
		var hurry := 1.0
		if _panic.size() == count and _panic[i] > 0.0:
			hurry = 2.2
		_s[i] += _speed[i] * delta * hurry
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
			if _dodge.size() == count:
				_dodge[i] = Vector3.ZERO
				_panic[i] = 0.0
			continue
		if not threats.is_empty() or (_dodge.size() == count and _dodge[i] != Vector3.ZERO):
			p += _react(i, p, delta)
		var f2: Vector2 = map.edge_frame(e, _s[i])[1]
		var fwd := Vector3(f2.x, 0, f2.y) * (signf(_speed[i]) if _speed[i] != 0.0 else 1.0)
		var right := fwd.cross(Vector3.UP)
		_xf(i, Transform3D(Basis(right, Vector3.UP, -fwd), p))


func update_crowd(delta: float, new_focus: Vector3) -> void:
	focus = new_focus
	if use_map:
		_update_map(delta)
		_flush()
		return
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
		_xf(i, Transform3D(basis, p))
	_flush()


# ------------------------------------------------------------------ combat
# (src/combat/) Walkers have no collision; a shot is tested against each
# one as a standing capsule. A hit walker is "promoted": Combat puts a full
# Victim in its place and this one is sent off to the edge of the ring.

const HIT_R := 0.32
const HIT_H := 1.72


## The nearest walker the ray from `from` along unit `dir` passes through,
## within `max_d`: {"i", "t" (distance along the ray), "pos" (hit point),
## "xf" (walker transform), "body" (body type)}; empty if none.
func hit_test(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best := {}
	var best_t := max_d
	var d2 := Vector2(dir.x, dir.z)
	var dl := d2.length()
	for i in count:
		var xf := walker_xf(i)
		var p := xf.origin
		if p.y < -10.0:
			continue
		# closest approach of the ray to the walker's vertical axis (2D)
		var rel := Vector2(p.x - from.x, p.z - from.z)
		if dl < 1e-4:
			continue
		var along := rel.dot(d2 / dl)
		if along < 0.0 or along / dl > best_t + HIT_R:
			continue
		var perp := (rel - d2 / dl * along).length()
		if perp > HIT_R:
			continue
		var t := (along - sqrt(maxf(HIT_R * HIT_R - perp * perp, 0.0))) / dl
		var y := from.y + dir.y * t
		if y < p.y or y > p.y + HIT_H or t > best_t:
			continue
		best_t = t
		best = {"i": i, "t": t, "pos": from + dir * t, "xf": xf, "body": BODIES[i % _mms.size()][0] if _mms.size() > 0 else "male"}
	return best


func walker_xf(i: int) -> Transform3D:
	return _xfs[i]


## Take walker i off this street (it reappears at the edge of the ring).
func remove_walker(i: int) -> void:
	if use_map:
		_place_map(i, false)
	else:
		_place(i, false)
	if _dodge.size() == count:
		_dodge[i] = Vector3.ZERO
		_panic[i] = 0.0


## Gunfire at `pos`: everyone within `radius` hurries away from it.
func panic_from(pos: Vector3, radius: float) -> int:
	if _dodge.size() != count:
		_dodge.resize(count)
		_panic.resize(count)
	var n := 0
	for i in count:
		var p := walker_xf(i).origin
		var rel := p - pos
		rel.y = 0.0
		var d := rel.length()
		if d > radius or p.y < -10.0:
			continue
		n += 1
		_panic[i] = maxf(_panic[i], 6.0)
		# run the way they were going if that's away from the shot, else turn
		var f2: Vector2 = MapData.get_map().edge_frame(_e[i], _s[i])[1] if use_map and _e[i] >= 0 else Vector2.ZERO
		var fwd := Vector3(f2.x, 0, f2.y) * signf(_speed[i] if _speed[i] != 0.0 else 1.0)
		if use_map and fwd.dot(rel) < 0.0:
			_speed[i] = -_speed[i]
		if _speed[i] == 0.0:
			_speed[i] = SPEED_MAX if _rng.randf() < 0.5 else -SPEED_MAX
		_dodge[i] += rel.normalized() * minf(2.5, 30.0 / maxf(d, 3.0)) if d > 0.01 else Vector3.ZERO
	return n


## Which walkers are within `radius` of `pos`.
func near(pos: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r2 := radius * radius
	for i in count:
		if _xfs[i].origin.distance_squared_to(pos) < r2:
			out.append(i)
	return out


func body_of(i: int) -> String:
	return BODIES[i % _mms.size()][0]


## Walkers within `radius` of `pos` (witnesses).
func count_near(pos: Vector3, radius: float) -> int:
	var n := 0
	for i in count:
		var p := walker_xf(i).origin
		if p.y > -10.0 and Vector2(p.x - pos.x, p.z - pos.z).length() < radius:
			n += 1
	return n
