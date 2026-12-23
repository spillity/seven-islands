class_name Crowd
extends MultiMeshInstance3D
## Background crowd: CROWD_SIZE cheap walkers on the footpaths around the
## player, a few draw calls, no AI. They wrap to the far side of the ring when
## the player moves away. Each has a Gait style that suits their build and what
## they carry, their own pace and height; some walk in pairs, some stop to look
## at a phone or talk. Steps advance by the distance actually covered, so feet
## stay planted.

const HURRY := 3.0                   ## m/s when getting away from something
const STANDING := 0.13               ## share who stay put
const PAIRS := 0.3                   ## share who walk with the person before them
const FAR_M := 65.0                  ## beyond this, move every other frame
const RADIUS := 150.0

var count := 150
var focus := Vector3.ZERO
var _lot := PackedVector2Array()     ## lot min per walker
var _u := PackedFloat32Array()       ## loop parameter 0..1
var _speed := PackedFloat32Array()   ## walking pace m/s, negative = other direction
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
# how each walker is moving right now
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _yaw := PackedFloat32Array()
var _fresh := PackedByteArray()      ## 1 = just placed: jump there, no walking
var _size := PackedFloat32Array()    ## height, 1 = the body's own
var _phase := PackedFloat32Array()   ## place in the step, 0..1
var _walk := PackedInt32Array()      ## rows in the pose texture: their walk,
var _stand := PackedInt32Array()     ## their standing habit,
var _from := PackedInt32Array()      ## and what is on show, easing _from -> _to
var _to := PackedInt32Array()
var _blend := PackedFloat32Array()
var _pause := PackedFloat32Array()   ## > 0 walking until a stop, < 0 stopped
var _lead := PackedInt32Array()      ## who they walk with (-1 nobody)
var _mate := PackedInt32Array()      ## who walks with them
var _tick := 0
var _skipped := 0.0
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
var _styles: Array = []               ## per body: [style names, metres or seconds per loop, run row, bone heads, hurry m/s]
static var _pose_tex := {}           ## body -> [ImageTexture, rows]
var _owner := {}                     ## MultiMesh -> which walker each slot shows


## A crowd body: the modelled people at crowd detail (~600 triangles) when
## present, else the lofted body. The vertex shader poses it from a texture
## (CUSTOM1 bones, CUSTOM2 weights); marked shirt and trouser colours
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
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()     ## x = 1 shirt tint, 2 trouser tint
	uvs.resize(verts.size())
	uv2s.resize(verts.size())
	for i in verts.size():
		var c := colors[i]
		var tint := 0.0
		if c.r > 0.8 * c.a and c.b > 0.8 * c.a and c.g < 0.05:
			tint = 1.0
		elif c.g > 0.8 * c.a and c.b > 0.8 * c.a and c.r < 0.05:
			tint = 2.0
		uv2s[i] = Vector2(tint, 0.0)
		c.a = 1.0
		colors[i] = c
		if tint > 0.0:
			# keep the baked shading (cloth texture is not sampled in the crowd)
			var shade := maxf(c.b, 0.0)
			colors[i] = Color(shade, shade, shade)
	var b8 := PackedByteArray()
	var w8 := PackedByteArray()
	b8.resize(bones.size())
	w8.resize(bones.size())
	for i in verts.size():
		var left := 255          # rounded weights must still add up to one
		for k in range(3, -1, -1):
			var w := left if k == 0 else mini(roundi(weights[i * 4 + k] * 255.0), left)
			b8[i * 4 + k] = bones[i * 4 + k]
			w8[i * 4 + k] = w
			left -= w
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_CUSTOM1] = b8
	arr[Mesh.ARRAY_CUSTOM2] = w8
	var flags := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	if src.size() > Mesh.ARRAY_CUSTOM0 and src[Mesh.ARRAY_CUSTOM0] != null:
		arr[Mesh.ARRAY_CUSTOM0] = src[Mesh.ARRAY_CUSTOM0]
		flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	_append_props(arr, body, o, heads)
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
	var pt := _pose_texture(body)
	mat.set_shader_parameter("poses", pt[0])
	mat.set_shader_parameter("pose_rows", float(pt[1]))
	mat.set_shader_parameter("pose_keys", float(Gait.KEYS))
	m.surface_set_material(0, mat)
	return m


## Everything a body may do in the crowd, in pose-texture order: its walks,
## then its run, then the standing habits.
static func styles_of(body: String) -> Array[String]:
	var out: Array[String] = []
	out.append_array(Gait.WALKS_FOR[body])
	out.append(Gait.run_for(body))
	for w: String in Gait.WALKS_FOR[body]:
		if not out.has(Gait.stand_for(w)):
			out.append(Gait.stand_for(w))
	for extra in ["idle_talk", "idle_listen"]:
		out.append(extra)
	return out


## Skinning matrices of every style of a body, baked once: 60 texels across
## (20 bones x 3 rows), KEYS + 1 rows per style. Around 250 KB a body.
static func _pose_texture(body: String) -> Array:
	if _pose_tex.has(body):
		return _pose_tex[body]
	var heads := Humanoid.rest_heads(body)
	var names := styles_of(body)
	var rows := names.size() * (Gait.KEYS + 1)
	var px := PackedFloat32Array()
	for n in names:
		var first := PackedFloat32Array()
		for key in Gait.KEYS:
			var line := PackedFloat32Array()
			for t in Gait.matrices(Gait.pose(key / float(Gait.KEYS), n, heads), heads):
				for r in 3:
					line.append_array([t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]])
			if key == 0:
				first = line
			px.append_array(line)
		px.append_array(first)
	var img := Image.create_from_data(60, rows, false, Image.FORMAT_RGBAF, px.to_byte_array())
	img.convert(Image.FORMAT_RGBAH)   # half floats: every GPU can filter them
	_pose_tex[body] = [ImageTexture.create_from_image(img), rows]
	return _pose_tex[body]


## The things this body's walkers may carry, all in the one mesh; the shader
## hides the ones a walker does not have.
static func _append_props(arr: Array, body: String, o: Dictionary, heads: Array[Vector3]) -> void:
	var cols: Array = (o["cols"] as Array).duplicate()
	cols[1] = Color(0.62, 0.50, 0.30)    # the load in the basket
	cols[5] = Color(0.52, 0.34, 0.20)    # basket and bag
	var done := []
	for w: String in Gait.WALKS_FOR[body]:
		var prop: String = Gait.style(w).prop
		if prop == "" or done.has(prop):
			continue
		done.append(prop)
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Gait.add_prop(BodyBuilder.new(st, cols), prop, heads)
		st.index()
		var pa := st.commit_to_arrays()
		var base: int = arr[Mesh.ARRAY_VERTEX].size()
		var n: int = pa[Mesh.ARRAY_VERTEX].size()
		arr[Mesh.ARRAY_VERTEX].append_array(pa[Mesh.ARRAY_VERTEX])
		arr[Mesh.ARRAY_NORMAL].append_array(pa[Mesh.ARRAY_NORMAL])
		for i in n:
			var c: Color = pa[Mesh.ARRAY_COLOR][i]
			c.a = 1.0
			arr[Mesh.ARRAY_COLOR].append(c)
			arr[Mesh.ARRAY_TEX_UV].append(Vector2(Gait.PROPS.find(prop), 0))
			arr[Mesh.ARRAY_TEX_UV2].append(Vector2.ZERO)
			arr[Mesh.ARRAY_CUSTOM1].append_array(PackedByteArray([pa[Mesh.ARRAY_BONES][i * 4], 0, 0, 0]))
			arr[Mesh.ARRAY_CUSTOM2].append_array(PackedByteArray([255, 0, 0, 0]))
			if arr[Mesh.ARRAY_CUSTOM0] != null:
				arr[Mesh.ARRAY_CUSTOM0].append_array(PackedFloat32Array([0, 0, 0, 0]))
		for idx: int in pa[Mesh.ARRAY_INDEX]:
			arr[Mesh.ARRAY_INDEX].append(base + idx)


func instance_total() -> int:
	return _xfs.size()


## Circles nobody is drawn in while a scene is being played: [Vector3, radius].
var keep_out: Array = []


func _xf(i: int, xf: Transform3D) -> void:
	for k in keep_out:
		if Vector2(xf.origin.x - k[0].x, xf.origin.z - k[0].z).length_squared() < k[1] * k[1]:
			xf.origin.y = -50.0
			break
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
		mm.set_instance_transform(slot, _xfs[i].scaled_local(Vector3.ONE * _size[i]))
		var own: PackedInt32Array = _owner[mm]
		if own[slot] != i:
			own[slot] = i
			_owner[mm] = own
			mm.set_instance_color(slot, _tone[i])
		# where they are in their step, what they do, and the change under way
		_custom[i].r = _phase[i]
		_custom[i].g = _from[i] + 32 * _to[i]
		_custom[i].a = _blend[i]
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
	for a in [_pos, _vel, _yaw, _fresh, _size, _phase, _walk, _stand, _from, _to, _blend, _pause, _lead, _mate, _dodge, _panic]:
		a.resize(n)
	_lead.fill(-1)
	_mate.fill(-1)
	_blend.fill(1.0)
	_styles.clear()
	for k in kinds:
		var names := styles_of(BODIES[k][0])
		var heads := Humanoid.rest_heads(BODIES[k][0])
		var per := PackedFloat32Array()
		for nm in names:
			per.append(Gait.idle(nm).period if Gait.IDLES.has(nm) else Gait.stride(nm, heads))
		_styles.append([names, per, Gait.WALKS_FOR[BODIES[k][0]].size(), heads,
			minf(HURRY, Gait.pace(Gait.run_for(BODIES[k][0]), heads))])
	for i in n:
		_cast(i)
		_place(i, true)
		var tone := _rng.randf_range(0.82, 1.08)   # a little light and shade per person
		var prop: String = Gait.style(_styles[i % kinds][0][_walk[i]]).prop
		_tone[i] = Color(tone, tone * 0.98, tone * 0.96, 1.0 - Gait.PROPS.find(prop) / 16.0)
		_custom[i] = Color(0, 0, _rng.randi_range(0, 7) + 8 * _rng.randi_range(0, 7), 1.0)
		if _rng.randf() < STANDING:
			_speed[i] = 0.0
		elif i > 0 and _lead[i - 1] < 0 and _rng.randf() < PAIRS:
			_lead[i] = i - 1
			_mate[i - 1] = i
			_fresh[i] = 1
	custom_aabb = AABB(Vector3(-100, -60, -100), Vector3(8000, 120, 8000))


## Who this walker is: their walk, height and pace, for good.
func _cast(i: int) -> void:
	var st: Array = _styles[i % _styles.size()]
	var walks: int = st[2]
	_walk[i] = (i / _styles.size() + _rng.randi_range(0, 1)) % walks
	var stand := Gait.stand_for(st[0][_walk[i]])
	_stand[i] = st[0].find(stand)
	_size[i] = _rng.randf_range(0.93, 1.07)
	_phase[i] = _rng.randf()
	_to[i] = _walk[i]
	_from[i] = _walk[i]
	_pause[i] = _rng.randf_range(5.0, 60.0)


func _new_speed(i: int) -> float:
	var st: Array = _styles[i % _styles.size()]
	var sp := Gait.pace(st[0][_walk[i]], st[3]) * sqrt(_size[i]) * _rng.randf_range(0.88, 1.12)
	return sp if _rng.randf() < 0.5 else -sp


func _place(i: int, anywhere: bool) -> void:
	_fresh[i] = 1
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
	_speed[i] = _new_speed(i)
	_side[i] = -_rng.randf_range(0.1, 1.4)     # left of the way they go


## Footpath spot within RADIUS (anywhere) or out near the edge of it.
func _place_map(i: int, anywhere: bool) -> void:
	_fresh[i] = 1
	var map := MapData.get_map()
	var pick := map.random_walk_edge(focus, RADIUS * (1.0 if anywhere else 0.9), _rng, month)
	if pick.is_empty():
		_e[i] = -1
		return
	_e[i] = pick[0]
	_ws[i] = pick[1]
	_s[i] = _rng.randf() * map.edge_length(pick[0])
	_speed[i] = _new_speed(i)
	_side[i] = _rng.randf_range(0.1, 0.9)
	_keep_left(i)


## Sidestep and hurry when a moving vehicle is coming at this walker.
func _react(i: int, p: Vector3, delta: float) -> Vector3:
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
		if _lead[i] >= 0:
			continue
		if _e[i] < 0:
			_place_map(i, true)
			if _e[i] < 0:
				_xf(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
				continue
		var dt := _turn(i, delta)
		if dt == 0.0:
			continue
		var e := _e[i]
		var L := map.edge_length(e)
		var go := _going(i, dt)
		_s[i] += signf(_speed[i]) * go * dt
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
			_keep_left(i)
			e = nx.x
		var p := map.walk_pos(e, _ws[i], _s[i], _side[i])
		if p.distance_squared_to(focus) > RADIUS * RADIUS * 1.32:
			_place_map(i, false)
			_dodge[i] = Vector3.ZERO
			_panic[i] = 0.0
			continue
		if not threats.is_empty() or _dodge[i] != Vector3.ZERO:
			p += _react(i, p, dt)
		var f2: Vector2 = map.edge_frame(e, _s[i])[1]
		_step(i, p, Vector3(f2.x, 0, f2.y) * (signf(_speed[i]) if _speed[i] != 0.0 else 1.0), go, dt)
		if _mate[i] >= 0:
			_follow(_mate[i], dt)


## People coming the other way pass on the other half of the footpath instead
## of walking through each other.
func _keep_left(i: int) -> void:
	if _speed[i] != 0.0:
		_side[i] = absf(_side[i]) * signf(_speed[i]) * _ws[i]


## Seconds to move this walker on by: far ones go every other frame.
func _turn(i: int, delta: float) -> float:
	if _fresh[i] == 1 or _pos[i].distance_squared_to(focus) < FAR_M * FAR_M:
		return delta
	return delta + _skipped if (i + _tick) % 2 == 0 else 0.0


## Speed along the path this frame: their pace, a hurry when scared, nothing
## while they stand about. Nobody runs ahead of their own feet: the path waits
## when the body is still catching up round a corner.
func _going(i: int, dt: float) -> float:
	var sp := absf(_speed[i])
	if _panic[i] > 0.0:
		_pause[i] = maxf(_pause[i], 8.0)
		return maxf(sp * 1.4, _styles[i % _styles.size()][4]) if sp > 0.0 else 0.0
	if sp > 0.0:
		var before := _pause[i]
		if before > 0.0:
			_pause[i] = before - dt
			if _pause[i] <= 0.0:
				_pause[i] = -_rng.randf_range(4.0, 11.0)
		else:
			_pause[i] = before + dt
			if _pause[i] >= 0.0:
				_pause[i] = _rng.randf_range(20.0, 80.0)
		if _pause[i] < 0.0:
			return 0.0
	return sp


## Walks beside their friend, a hand's width apart, whatever the friend does.
func _follow(i: int, dt: float) -> void:
	var l := _lead[i]
	var y := _yaw[l]
	var right := Vector3(cos(y), 0, -sin(y))
	var fwd := Vector3(-sin(y), 0, -cos(y))
	_e[i] = _e[l]
	_s[i] = _s[l]
	_ws[i] = _ws[l]
	_side[i] = _side[l]
	_panic[i] = _panic[l]
	var stopped := _vel[l].length_squared() < 0.04
	var p := _pos[l] + (right * (0.68 if i % 2 == 0 else -0.68) + fwd * (0.0 if stopped else -0.12 + 0.05 * (i % 5)))
	if stopped and _fresh[i] == 0 and _pos[i].distance_squared_to(_pos[l]) < 1.5:
		p = _pos[i]        # stand still together, do not orbit as they turn
	if _fresh[l] == 1 or _pos[i].distance_squared_to(p) > 64.0:
		_fresh[i] = 1
	_step(i, p, fwd, _vel[l].length(), dt)


## Move the body towards where the path says, smoothly: velocity eases, the
## body turns at a human rate, and the step advances by ground covered.
func _step(i: int, p: Vector3, fwd: Vector3, going: float, dt: float) -> void:
	if _fresh[i] == 1:
		_fresh[i] = 0
		_pos[i] = p
		_vel[i] = fwd * going
		_yaw[i] = atan2(-fwd.x, -fwd.z)
		if going < 0.1:
			_yaw[i] += _rng.randf_range(-1.6, 1.6)
	var here := _pos[i]
	var to := p - here
	to.y = 0.0
	var off := to.length()
	var want := fwd * going + to * 1.6
	if going < 0.1 and off < 0.25:
		want = Vector3.ZERO
	# step round Adi rather than through him
	var gap := here - focus
	gap.y = 0.0
	var near := gap.length_squared()
	if near < 1.0 and near > 0.001 and going > 0.0:
		near = sqrt(near)
		want += (gap / near + Vector3(-fwd.z, 0, fwd.x) * 0.3) * (1.0 - near) * 3.5
	var top := maxf(going * 1.35, 1.3)
	if _panic[i] > 0.0:
		top = 4.2
	want = want.limit_length(top)
	if off > 1.4 and going > 0.0 and _lead[i] < 0:
		_s[i] -= signf(_speed[i]) * going * dt     # the path waits
	var v := _vel[i].lerp(want, 1.0 - exp(-(9.0 if _panic[i] > 0.0 else 4.5) * dt))
	var sp := v.length()
	if want == Vector3.ZERO and sp < 0.06:
		v = Vector3.ZERO
		sp = 0.0
	_vel[i] = v
	here += v * dt
	here.y = lerpf(here.y, p.y, minf(1.0, dt * 8.0))
	_pos[i] = here
	var yaw := _yaw[i]
	if sp > 0.2:
		var turn := angle_difference(yaw, atan2(-v.x, -v.z))
		yaw += clampf(turn * minf(1.0, dt * 8.0), -5.0 * dt, 5.0 * dt)
	else:
		# stopped with a friend: turn to face each other
		var pal := _lead[i] if _lead[i] >= 0 else _mate[i]
		if pal >= 0:
			var d := _pos[pal] - here
			var turn := angle_difference(yaw, atan2(-d.x, -d.z))
			if absf(turn) > 0.7:
				yaw += signf(turn) * 1.8 * dt
	_yaw[i] = yaw
	# what they should be doing, and easing into it
	var st: Array = _styles[i % _styles.size()]
	var run_row: int = st[2]
	var goal := _walk[i]
	if sp > 2.2 and _panic[i] > 0.0:
		goal = run_row
	elif sp < 0.15:
		goal = _stand[i]
		if (_lead[i] >= 0 or _mate[i] >= 0) and goal == st[0].find("idle"):
			goal = st[0].size() - (1 if _lead[i] >= 0 else 2)   # one listens, one talks
	if goal != _to[i]:
		if goal == _from[i]:
			_from[i] = _to[i]
			_to[i] = goal
			_blend[i] = 1.0 - _blend[i]
		elif _blend[i] >= 1.0:
			_from[i] = _to[i]
			_to[i] = goal
			_blend[i] = 0.0
	_blend[i] = minf(1.0, _blend[i] + dt * 3.6)
	var per: float = st[1][_to[i]]
	_phase[i] = fposmod(_phase[i] + (dt / per if _to[i] > run_row else sp * dt / (per * _size[i])), 1.0)
	_xf(i, Transform3D(Basis(Vector3.UP, yaw), here))


func update_crowd(delta: float, new_focus: Vector3) -> void:
	focus = new_focus
	_tick += 1
	if use_map:
		_update_map(delta)
		_skipped = delta
		_flush()
		return
	var loop_len := CityLayout.lot_loop_length()
	for i in count:
		if _lead[i] >= 0:
			continue
		var lot_center := Vector3(_lot[i].x + 50.0, 0, _lot[i].y + 50.0)
		if absf(lot_center.x - focus.x) > RADIUS or absf(lot_center.z - focus.z) > RADIUS:
			_place(i, false)
		var go := _going(i, delta)
		_u[i] = fposmod(_u[i] + signf(_speed[i]) * go * delta / loop_len, 1.0)
		var p := CityLayout.lot_loop_point(_lot[i], _u[i])
		var q := CityLayout.lot_loop_point(_lot[i], _u[i] + 0.001 * signf(_speed[i] if _speed[i] != 0.0 else 1.0))
		var fwd := (q - p)
		fwd.y = 0
		if fwd.length_squared() < 1e-8:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		p += fwd.cross(Vector3.UP) * _side[i]
		_step(i, p, fwd, go, delta)
		if _mate[i] >= 0:
			_follow(_mate[i], delta)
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
	_part(i)
	if use_map:
		_place_map(i, false)
	else:
		_place(i, false)
	_dodge[i] = Vector3.ZERO
	_panic[i] = 0.0
	_xfs[i].origin.y = -50.0      # gone this very frame, back once they walk again


## Walker i's companion carries on alone from where they stand.
func _part(i: int) -> void:
	var m := _mate[i]
	if m >= 0:
		_lead[m] = -1
		_speed[m] = _speed[i] if _speed[i] != 0.0 else _new_speed(m)
	if _lead[i] >= 0:
		_mate[_lead[i]] = -1
	_lead[i] = -1
	_mate[i] = -1


## Gunfire at `pos`: everyone within `radius` hurries away from it.
func panic_from(pos: Vector3, radius: float) -> int:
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
			_speed[i] = _new_speed(i)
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
