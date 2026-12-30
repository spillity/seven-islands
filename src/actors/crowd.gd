class_name Crowd
extends MultiMeshInstance3D
## Background crowd: CROWD_SIZE cheap walkers on the footpaths around the
## player, a few draw calls, no AI. They wrap to the far side of the ring when
## the player moves away. Each has a Gait style that suits their build and what
## they carry, their own pace and height; some walk in pairs, some stop to look
## at a phone or talk. Steps advance by the distance actually covered, so feet
## stay planted. On the real map they are out for something: shop windows,
## stalls, chai, a wall to lean on, a door to go in at (src/world/footways.gd),
## and they mind each other, carts, traffic and Adi. Most just stand somewhere
## (STANDING) for as long as Adi is about; only a few are on their way.

const HURRY := 3.0                   ## m/s when getting away from something
const STANDING := 0.92               ## share who just stand: at a stall, a shop, talking
const STANDING_GRID := 0.13          ## the same on the bench's grid, which has nowhere to stand
const BEHIND_M := 80.0               ## standing people Adi has left this far behind move on ahead
const PAIRS := 0.5                   ## share who walk with the person before them
const FAR_M := 65.0                  ## beyond this, move every other frame or less
const CLOSE_M := 20.0               ## nearer than this everybody moves every frame
const CLOSE_RIDING_M := 9.0         ## the same while Adi drives past them
const MID_M := 35.0                 ## those standing further off move every fourth frame
const REPACK_EVERY := 4             ## frames between looking again at who is near and who is far
const RADIUS := 150.0
const MAP_R := 125.0                 ## the same on the real map, where the street near Adi matters most
const UNSEEN_M := 85.0              ## people may appear this far off in plain view
const ELBOW := 0.85                  ## how close two strangers pass

const LOOK_TICKS := 60               ## how long a place to stand is looked at before it is trusted

enum Job { WALK, GO, DO, IN }        ## on the path, turning off it, busy, indoors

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
var hour := 18.5              ## time of day, for who is about (golden hour)
var _outfit := PackedInt32Array()    ## which of Wardrobe.of(body) they wear
var _e := PackedInt32Array()
var _s := PackedFloat32Array()
var _ws := PackedFloat32Array()      ## footpath side +-1
## Vehicles walkers should get out of the way of: [{pos: Vector3, vel: Vector3}],
## filled by the world each frame (Adi's vehicle, police, nearby traffic).
var threats: Array = []
## Vehicles nobody may stand in: [{pos, side, ahead (unit vectors), half:
## Vector2(width, length) / 2}], also filled by the world each frame.
var solids: Array = []
const BODY_R := 0.3                  ## how close a person's middle comes to a vehicle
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
var _now := 0.0
var _close := CLOSE_M
var _last := PackedFloat64Array()     ## when each was last moved on, see _turn
var _skip := PackedByteArray()        ## frames left alone before they are moved on again
var _put := PackedInt32Array()        ## where in which MultiMesh that was, -1 while hidden
var _new := PackedByteArray()         ## 1: moved since it was last handed to its MultiMesh
var _moved := PackedInt32Array()      ## those, in the order they moved
var _repack := true                   ## somebody came, went or changed: the slots must be dealt out again
# what each walker is up to
var _job := PackedByteArray()
var _still := PackedByteArray()      ## 1 = stands at one spot until driven off it
var _goal: Array = []                ## Footways.Spot they are heading for or at
var _t := PackedFloat32Array()       ## seconds left of what they are doing
var _next := PackedFloat32Array()    ## seconds until they want something again
var _act := PackedInt32Array()       ## pose row for it, -1 = just stand
var _hop := PackedFloat32Array()     ## metres left of a straight bit off the path
var _via := PackedVector3Array()     ## a corner to go round on the way there, or INF
var _hop_dir := PackedVector3Array() ## from its end back to where it began
var _shove := PackedVector3Array()   ## making room for others
var _react_t := PackedFloat32Array() ## seconds left of minding Adi
var _react_row := PackedInt32Array()
var _calm := PackedFloat32Array()    ## seconds before Adi can bother them again
var _dirty := PackedByteArray()      ## colour (what they carry) must be sent again
var _across := PackedFloat32Array()  ## the part of _hop that is over a road, 0 = none of it
var _gy := PackedFloat32Array()      ## ground height under them, -10 = not known
var _space: PhysicsDirectSpaceState3D = null
var _acts: Array = []                ## per body: habit name -> pose row
var _view := Vector3.ZERO            ## where the camera looks, flat; ZERO unknown
var _adi_v := Vector3.ZERO
var _arriving := 10.0                ## seconds left to fill a street Adi has just been put in
var _moved_on := 0                   ## how many were fetched from behind him this frame
var _jumped := true                  ## focus has just moved a long way: fill in at once
## False while Adi rides: nobody bumps into someone in a car.
var adi_on_foot := true
signal jostled(pos: Vector3)         ## Adi walked into someone (audio hook)
signal greeted(pos: Vector3)         ## someone waves at Adi (audio hook)
signal startled(pos: Vector3)        ## someone jumped out of a vehicle's way (audio hook)
signal bumped(pos: Vector3)          ## a vehicle clipped someone (audio hook)


## Body types in the background crowd (walker i has body i % size): a street
## needs heavy, thin, old and young people.
const BODIES := ["male", "female", "male_thin", "male_heavy", "female_heavy", "male_old", "female_old"]

## Walkers this close to the focus get the fuller body on PC, everyone else
## the lightest one. 150 full bodies alone would cost 600k triangles.
const NEAR_M := 16.0
const NEAR_HYST := 3.0

var _mms: Array[MultiMesh] = []      ## near bodies, one per look (body and outfit)
var _far: Array[MultiMesh] = []      ## light bodies (empty when _mms is already light)
var _first := PackedInt32Array()     ## per body: the number of its first look
var _xfs: Array[Transform3D] = []    ## where each walker is
var _near := PackedByteArray()
var _tone := PackedColorArray()
var _custom := PackedColorArray()
var _styles: Array = []               ## per body: [style names, metres or seconds per loop, run row, bone heads, hurry m/s]
static var _pose_tex := {}           ## body -> [ImageTexture, rows]
static var _prop_parts := {}         ## body -> arrays of everything it may carry
var _owner := {}                     ## MultiMesh -> which walker each slot shows
var _nodes := {}                     ## MultiMesh -> the node that draws it


## The crowd's copy of a look (PeopleLooks "_mid" or "_far") with the things
## this body may carry. The vertex shader poses it from a texture (CUSTOM1
## bones, CUSTOM2 weights), dyes it and hides what this walker does not carry.
static func build_mesh(body: String, id: String, light := false) -> ArrayMesh:
	var arr := PeopleLooks.mesh("%s.%s" % [body, id], "_far" if light else "_mid").surface_get_arrays(0)
	var n: int = arr[Mesh.ARRAY_VERTEX].size()
	arr[Mesh.ARRAY_TANGENT] = null
	var ids := PackedVector2Array()       ## x = carried thing
	ids.resize(n)
	arr[Mesh.ARRAY_TEX_UV2] = ids
	var held := _props_of(body)
	for k in held.size():
		if held[k] == null or k == Mesh.ARRAY_INDEX:
			continue
		arr[k].append_array(held[k])
	for i: int in held[Mesh.ARRAY_INDEX]:
		arr[Mesh.ARRAY_INDEX].append(n + i)
	var flags := 0
	for shift in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT]:
		flags |= Mesh.ARRAY_CUSTOM_RGBA8_UNORM << shift
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	m.surface_set_material(0, _material(body, id))
	return m


static func _material(body: String, id: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/actors/crowd.gdshader")
	WorldMaterials.paint(mat)
	var o := Wardrobe.find(body, id)
	for slot: String in ["skin", "top", "bottom", "hair", "shoes", "accent"]:
		var cols := Wardrobe.colours(body, o, slot)
		var out := PackedVector3Array()
		for k in Wardrobe.SHADES:
			var c: Color = cols[k % cols.size()]
			out.append(Vector3(c.r, c.g, c.b))
		mat.set_shader_parameter(slot + "_dyes", out)
	var pt := _pose_texture(body)
	mat.set_shader_parameter("poses", pt[0])
	mat.set_shader_parameter("pose_rows", float(pt[1]))
	mat.set_shader_parameter("pose_keys", float(Gait.KEYS))
	return mat


## The things this body's walkers may carry, as arrays to add to a look; the
## shader hides the ones a walker does not have.
static func _props_of(body: String) -> Array:
	if _prop_parts.has(body):
		return _prop_parts[body]
	var heads := Humanoid.rest_heads(body)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arr[Mesh.ARRAY_COLOR] = PackedColorArray()
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arr[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array()
	for k in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2]:
		arr[k] = PackedByteArray()
	var done := []
	for w in styles_of(body):
		var prop: String = Gait.idle(w).prop if Gait.IDLES.has(w) else Gait.style(w).prop
		if prop == "" or done.has(prop):
			continue
		done.append(prop)
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mark := Color(1, 0, 1)            # shopping bags come in every colour
		Gait.add_prop(BodyBuilder.new(st, Humanoid.prop_colours(prop, mark)), prop, heads)
		st.index()
		var pa := st.commit_to_arrays()
		var base: int = arr[Mesh.ARRAY_VERTEX].size()
		arr[Mesh.ARRAY_VERTEX].append_array(pa[Mesh.ARRAY_VERTEX])
		arr[Mesh.ARRAY_NORMAL].append_array(pa[Mesh.ARRAY_NORMAL])
		for i: int in pa[Mesh.ARRAY_VERTEX].size():
			var c: Color = pa[Mesh.ARRAY_COLOR][i]
			var dyed := c.r > 0.2 and c.g < 0.05
			var p: Vector3 = pa[Mesh.ARRAY_VERTEX][i]
			c = Color(c.r, c.r, c.r) if dyed else c
			arr[Mesh.ARRAY_COLOR].append(Color(c.r * 0.7, c.g * 0.7, c.b * 0.7))      # stored at the painters' GAIN
			arr[Mesh.ARRAY_TEX_UV].append(Vector2(p.x + p.z, p.y))
			arr[Mesh.ARRAY_TEX_UV2].append(Vector2(Gait.PROPS.find(prop), 0))
			arr[Mesh.ARRAY_CUSTOM0].append_array([roundi(255.0 * 6.0 / 8.0) if dyed else 0, roundi(255.0 * 5.0 / 16.0), 0, 0])
			for k in 4:
				arr[Mesh.ARRAY_CUSTOM1].append(pa[Mesh.ARRAY_BONES][i * 4 + k])
				arr[Mesh.ARRAY_CUSTOM2].append(roundi(pa[Mesh.ARRAY_WEIGHTS][i * 4 + k] * 255.0))
		for idx: int in pa[Mesh.ARRAY_INDEX]:
			arr[Mesh.ARRAY_INDEX].append(base + idx)
	_prop_parts[body] = arr
	return arr


## Everything a body may do in the crowd, in pose-texture order: its walks,
## then its run, then the standing habits.
static func styles_of(body: String) -> Array[String]:
	var out: Array[String] = []
	out.append_array(Gait.WALKS_FOR[body])
	out.append(Gait.run_for(body))
	for w: String in Gait.WALKS_FOR[body]:
		if not out.has(Gait.stand_for(w)):
			out.append(Gait.stand_for(w))
	out.append_array(Gait.DOINGS)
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


func _exit_tree() -> void:
	for i in _goal.size():
		_leave(i)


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
	if _new[i] == 0:
		_new[i] = 1
		_moved.append(i)
	if (xf.origin.y < -20.0) != (_put[i] < 0):
		_repack = true


## The number of walker i's look among the MultiMeshes.
func _look(i: int) -> int:
	return _first[i % BODIES.size()] + _outfit[i]


## Hand every walker to the near or the far MultiMesh of their look. Slots are
## packed, so walkers in the other set cost nothing. Most frames nobody changes
## slots, and only those who moved are handed over.
func _flush() -> void:
	if not _repack and _tick % REPACK_EVERY != 0:
		for i in _moved:
			var place := _put[i]
			if place >= 0:
				_hand_over(i, _far[place >> 13] if place & 4096 else _mms[place >> 13], place & 4095)
			_new[i] = 0
		_moved.clear()
		return
	_repack = false
	_moved.clear()
	var looks := _mms.size()
	var used := PackedInt32Array()
	used.resize(looks * 2)
	for i in count:
		var k := _look(i)
		var set_i := 0
		if not _far.is_empty():
			var lim := NEAR_M + (NEAR_HYST if _near[i] == 1 else 0.0)
			_near[i] = 1 if _xfs[i].origin.distance_squared_to(focus) < lim * lim else 0
			set_i = 1 - _near[i]
		if _xfs[i].origin.y < -20.0:
			_put[i] = -1
			_new[i] = 0
			continue                          # nobody there just now
		var mm := _far[k] if set_i == 1 else _mms[k]
		var slot := used[k * 2 + set_i]
		used[k * 2 + set_i] = slot + 1
		var own: PackedInt32Array = _owner[mm]
		var place := (k * 2 + set_i) * 4096 + slot
		if _put[i] == place and own[slot] == i and _new[i] == 0 and _dirty[i] == 0:
			continue                          # as the graphics card has them already
		_put[i] = place
		_new[i] = 0
		if own[slot] != i:
			_dirty[i] = 1
			own[slot] = i
			_owner[mm] = own
		_hand_over(i, mm, slot)
	for k in looks:
		_show(_mms[k], used[k * 2])
		if not _far.is_empty():
			_show(_far[k], used[k * 2 + 1])


func _hand_over(i: int, mm: MultiMesh, slot: int) -> void:
	mm.set_instance_transform(slot, _xfs[i].scaled_local(Vector3.ONE * _size[i]))
	if _dirty[i] == 1:
		_dirty[i] = 0
		mm.set_instance_color(slot, _tone[i])
	# where they are in their step, what they do, and the change under way
	var c := _custom[i]
	c.r = _phase[i]
	c.g = _from[i] + 32 * _to[i]
	c.a = _blend[i]
	_custom[i] = c
	mm.set_instance_custom_data(slot, c)


## An empty MultiMesh is hidden, or it would still cost a draw call.
func _show(mm: MultiMesh, n: int) -> void:
	if mm.visible_instance_count != n:
		mm.visible_instance_count = n
	var mi: GeometryInstance3D = _nodes[mm]
	if mi != self and mi.visible != (n > 0):
		mi.visible = n > 0


func _new_mm(body: String, id: String, n: int, light: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	# the instance colour multiplies the vertex colour; left unset it is
	# black on the Compatibility renderer (the "black walkers" bug)
	mm.use_colors = true
	mm.mesh = build_mesh(body, id, light)
	mm.instance_count = n
	mm.visible_instance_count = 0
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
	mi.custom_aabb = AABB(Vector3(-100, -60, -100), Vector3(8000, 120, 10000))
	add_child(mi)
	_nodes[mm] = mi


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
	_nodes.clear()
	_first.clear()
	var kinds := BODIES.size()
	var two_levels := PeopleLooks.tier() == "pc"
	for k in kinds:
		var size := (n - k + kinds - 1) / kinds
		_first.append(_mms.size())
		for o: Dictionary in Wardrobe.of(BODIES[k]):
			var mm := _new_mm(BODIES[k], o.id, size, not two_levels)
			_mms.append(mm)
			if multimesh == null or _nodes.is_empty():
				multimesh = mm
				_nodes[mm] = self
			else:
				_add_child_mm(mm, "Crowd_%s_%s" % [BODIES[k], o.id])
			if two_levels:
				var fm := _new_mm(BODIES[k], o.id, size, true)
				_far.append(fm)
				_add_child_mm(fm, "Crowd_%s_%s_far" % [BODIES[k], o.id])
	_lot.resize(n)
	_e.resize(n)
	_s.resize(n)
	_ws.resize(n)
	_u.resize(n)
	_speed.resize(n)
	_side.resize(n)
	for a in [_pos, _vel, _yaw, _fresh, _size, _phase, _walk, _stand, _from, _to, _blend, _outfit, _pause, _lead, _mate, _dodge, _panic, _job, _still, _goal,
			_t, _next, _act, _hop, _via, _hop_dir, _shove, _react_t, _react_row, _calm, _dirty, _gy, _across, _last, _skip, _new, _put]:
		a.resize(n)
	_act.fill(-1)
	_put.fill(-1)
	_new.fill(0)
	_moved.clear()
	_repack = true
	_via.fill(Vector3.INF)
	_react_row.fill(-1)
	_gy.fill(-10.0)
	_lead.fill(-1)
	_mate.fill(-1)
	_blend.fill(1.0)
	_styles.clear()
	_acts.clear()
	for k in kinds:
		var names := styles_of(BODIES[k])
		var heads := Humanoid.rest_heads(BODIES[k])
		var per := PackedFloat32Array()
		var props := PackedInt32Array()
		var rows := {}
		for nm in names:
			rows[nm] = per.size()
			props.append(Gait.PROPS.find(Gait.idle(nm).prop if Gait.IDLES.has(nm) else Gait.style(nm).prop))
			per.append(Gait.idle(nm).period if Gait.IDLES.has(nm) else Gait.stride(nm, heads))
		_styles.append([names, per, Gait.WALKS_FOR[BODIES[k]].size(), heads,
			minf(HURRY, Gait.pace(Gait.run_for(BODIES[k]), heads)), props])
		_acts.append(rows)
	for i in n:
		var along := i > 0 and _lead[i - 1] < 0 and _still[i - 1] == 0 and _rng.randf() < PAIRS
		_still[i] = int(not along and _rng.randf() < (STANDING if use_map else STANDING_GRID))
		_cast(i)
		_place(i, true)
		var tone := _rng.randf_range(0.82, 1.08)   # a little light and shade per person
		_tone[i] = Color(tone, tone * 0.98, tone * 0.96, 1.0)
		_carry(i, _walk[i])
		if _still[i] == 1:
			_next[i] = 0.0
			if not use_map:
				_speed[i] = 0.0
		elif along:
			_lead[i] = i - 1
			_mate[i - 1] = i
			_fresh[i] = 1
			_skip[i] = 0
	custom_aabb = AABB(Vector3(-100, -60, -100), Vector3(8000, 120, 10000))


## Who this walker is: their walk, height and pace, for good.
func _cast(i: int) -> void:
	_recast(i, "")
	_phase[i] = _rng.randf()
	_to[i] = _walk[i]
	_from[i] = _walk[i]
	_pause[i] = _rng.randf_range(5.0, 60.0)
	_next[i] = _rng.randf_range(0.0, 45.0)


func _dress(i: int, walk: int) -> void:
	var st: Array = _styles[i % _styles.size()]
	_walk[i] = walk
	_stand[i] = st[0].find(Gait.stand_for(st[0][walk]))


## Somebody new for this street: clothes, walk and load that belong in the
## area at this hour.
func _recast(i: int, area: String) -> void:
	var body: String = BODIES[i % _styles.size()]
	var list := Wardrobe.of(body)
	var k := Wardrobe.pick(body, area, hour, _rng)
	for attempt in 3:                 # nobody jogs on the spot, or beside a friend with shopping
		if not (list[k].walks.has("jog") and (_still[i] == 1 or _lead[i] >= 0 or _mate[i] >= 0)):
			break
		k = Wardrobe.pick(body, area, hour, _rng)
	var o: Dictionary = list[k]
	_outfit[i] = k
	_repack = true
	_size[i] = _rng.randf_range(0.93, 1.07) * float(o.get("size", 1.0))
	_custom[i].b = _rng.randi_range(0, 7) + 8 * _rng.randi_range(0, 7) + 64 * _rng.randi_range(0, 7)
	_dirty[i] = 1
	var walk: int = _styles[i % _styles.size()][0].find(Wardrobe.pick_walk(o, _rng))
	if _still[i] == 1 and _styles[i % _styles.size()][0][walk] == "jog":
		walk = 0
	_dress(i, walk)
	_carry(i, walk)


## Show what goes with a pose row: the phone, the bag, a cup, a broom.
func _carry(i: int, row: int) -> void:
	var st: Array = _styles[i % _styles.size()]
	var a: float = 1.0 - st[5][_walk[i] if row == st[2] else row] / 16.0
	if _tone[i].a != a:
		_tone[i].a = a
		_dirty[i] = 1
		_repack = _repack or _new[i] == 0     # not moving: nothing else would show it


func _new_speed(i: int) -> float:
	var st: Array = _styles[i % _styles.size()]
	var sp := Gait.pace(st[0][_walk[i]], st[3]) * sqrt(_size[i]) * _rng.randf_range(0.88, 1.12)
	return sp if _rng.randf() < 0.5 else -sp


func _place(i: int, anywhere: bool) -> void:
	_fresh[i] = 1
	_skip[i] = 0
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


## Put a walker on a footpath within RADIUS: anywhere when nobody is watching
## yet, else far off, out of Adi's sight, or about to come out of a door.
func _place_map(i: int, anywhere: bool) -> void:
	_fresh[i] = 1
	_skip[i] = 0
	_leave(i)
	_hop[i] = 0.0
	_via[i] = Vector3.INF
	_react_t[i] = 0.0
	_e[i] = -1
	var map := MapData.get_map()
	# a quiet area keeps part of the crowd at home
	if fposmod(i * 0.618034, 1.0) > Wardrobe.busy(map.area_id(focus.x, focus.z), hour):
		_t[i] = _rng.randf_range(2.0, 6.0)
		return
	if _still[i] == 1:
		_place_standing(i, anywhere)
		return
	for attempt in 1 if anywhere else 8:
		var pick := Footways.pick_near(focus, MAP_R, _rng, month)
		if pick.is_empty():
			break
		var s: float = pick[2]
		var door: Footways.Spot = null
		var d := map.walk_pos(pick[0], pick[1], s, 0.0) - focus
		var m := Vector2(d.x, d.z).length()
		if not anywhere:
			if m < UNSEEN_M and (m < 35.0 or _view == Vector3.ZERO or d.dot(_view) > 0.3 * m):
				door = _find_spot(i, pick[0], pick[1], ["door"], s, 0.0, 60.0)
				if door == null or door.pos.distance_squared_to(focus) < 144.0:
					continue
		_e[i] = pick[0]
		_ws[i] = pick[1]
		_s[i] = s
		var here := map.walk_pos(pick[0], pick[1], s, 0.0)
		_recast(i, map.area_id(here.x, here.z))
		if _mate[i] >= 0:
			_recast(_mate[i], map.area_id(here.x, here.z))
		_speed[i] = _new_speed(i)
		_side[i] = _rng.randf_range(0.1, 0.9)
		_keep_left(i)
		if door:
			_s[i] = door.s
			_goal[i] = door
			door.users += 1
			_job[i] = Job.IN
			_t[i] = _rng.randf_range(0.0, 5.0)
		return
	_t[i] = _rng.randf_range(0.3, 1.2)       # all in plain view: try again shortly


## Put someone who just stands about at a free stall, shop front, wall or knot
## of people, already there; out of Adi's sight as in _place_map.
func _place_standing(i: int, anywhere: bool) -> void:
	var fits := func(p: Vector3) -> bool:
		var d := p - focus
		var m := Vector2(d.x, d.z).length()
		if anywhere:
			return m > 1.5
		return m > UNSEEN_M or (m > 35.0 and _view != Vector3.ZERO and d.dot(_view) < 0.3 * m)
	var got := Footways.stand_near(focus, MAP_R, _rng, month, fits, 3 if anywhere else 6)
	if got.is_empty():
		_t[i] = 0.1 if anywhere else _rng.randf_range(0.8, 2.5)
		return
	var sp: Footways.Spot = got[2]
	_e[i] = got[0]
	_ws[i] = got[1]
	_s[i] = sp.s
	_recast(i, MapData.get_map().area_id(sp.pos.x, sp.pos.z))
	_speed[i] = _new_speed(i)
	_side[i] = _rng.randf_range(0.1, 0.9)
	_keep_left(i)
	_goal[i] = sp
	sp.users += 1
	_dodge[i] = Vector3.ZERO
	_shove[i] = Vector3.ZERO
	_panic[i] = 0.0
	_gy[i] = -10.0
	_arrive(i)
	# standing already, not walking on the spot for a moment
	_from[i] = _act[i] if _act[i] >= 0 else _stand[i]
	_to[i] = _from[i]
	_blend[i] = 1.0
	_carry(i, _to[i])


## `p` moved out of any vehicle it is inside, by the nearest way out.
static func out_of(p: Vector3, solids: Array, r := BODY_R) -> Vector3:
	for s: Dictionary in solids:
		var rel: Vector3 = p - s.pos
		if absf(rel.y) > 2.0:
			continue
		var x := rel.dot(s.side)
		var z := rel.dot(s.ahead)
		var hx: float = s.half.x + r
		var hz: float = s.half.y + r
		if absf(x) >= hx or absf(z) >= hz:
			continue
		if hx - absf(x) <= hz - absf(z):
			p += s.side * ((hx if x >= 0.0 else -hx) - x)
		else:
			p += s.ahead * ((hz if z >= 0.0 else -hz) - z)
	return p


## Sidestep and hurry when a moving vehicle is coming at this walker.
func _react(i: int, p: Vector3, delta: float) -> Vector3:
	var off := _dodge[i]
	var want := Vector3.ZERO
	for t: Dictionary in threats:
		if t.get("in_lane", false) and _across[i] <= 0.0:
			continue                  # on the footpath, passing traffic is nothing new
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
	if use_map and off != Vector3.ZERO and MapData.get_map().in_building(p + off, 0.3):
		off = _dodge[i] * 0.9         # nowhere to go but the wall
	if off.length() > 4.0:
		off = off.normalized() * 4.0
	_dodge[i] = off
	_panic[i] = maxf(0.0, _panic[i] - delta)
	return off


func _update_map(delta: float) -> void:
	_startle_t = maxf(0.0, _startle_t - delta)
	# just put somewhere new: people fill the street as it loads
	if _jumped:
		_arriving = 10.0
	var fill := _arriving > 0.0
	Footways.prepare(focus, 80 if _jumped else 20 if fill else Footways.ROWS_PER_FRAME, 2500 if fill else Footways.PREPARE_USEC)
	_arriving = _arriving - delta if Footways.reading(focus) else minf(_arriving - delta, 0.5)
	_moved_on = 0
	# but nobody chooses where to stand before they have seen the street
	var settle := fill and (_arriving <= 0.5 or _arriving < 6.0)
	_space = get_world_3d().direct_space_state if is_inside_tree() else null
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		_view = -cam.global_transform.basis.z
		_view.y = 0.0
		_view = _view.normalized()
	if _tick % 2 == 0:
		_make_room()
	_now += delta
	_close = CLOSE_M if _adi_v.length_squared() < 36.0 else CLOSE_RIDING_M
	for i in count:
		if _skip[i] > 0:
			_skip[i] -= 1
			continue
		if _lead[i] >= 0:
			continue
		if _e[i] < 0:
			_last[i] = _now - delta
			_t[i] -= delta
			if fill and _still[i] == 1 and not settle:
				_hide(i)
				continue
			if _t[i] <= 0.0 or _jumped:
				_place_map(i, settle if _still[i] == 1 else _jumped)
			if _e[i] < 0:
				_hide(i)
				continue
		var dt := _turn(i)
		if dt == 0.0:
			continue
		_calm[i] = maxf(0.0, _calm[i] - dt)
		_react_t[i] = maxf(0.0, _react_t[i] - dt)
		var spot: Footways.Spot = _goal[i]
		if _settled(i):
			if _left_behind(i):
				_place_map(i, _jumped)
			else:
				_stand_on(i, dt)
			continue
		if _still[i] == 1 and _job[i] == Job.DO and spot.looked < LOOK_TICKS:
			spot.looked += 1
			if spot.looked % 15 == 5 and _in_the_way(spot.pos):
				_leave(i)
				spot.kind = ""               # nobody else is sent here
				_place_map(i, spot.looked < 30 and fill)
				_hide(i)
				continue
		if _job[i] >= Job.DO:
			_t[i] -= dt
			if _t[i] <= 0.0 or (_panic[i] > 0.0 and _job[i] == Job.DO):
				_done(i)
		if _job[i] == Job.IN:
			_hide(i)
			if spot.pos.distance_squared_to(focus) > MAP_R * MAP_R * 1.2:
				_place_map(i, _jumped)
			if _mate[i] >= 0:
				_follow(_mate[i], dt)
			continue
		var p: Vector3
		var fwd: Vector3
		var go := 0.0
		if _job[i] == Job.DO:
			p = spot.pos
			fwd = Vector3(-sin(spot.yaw), 0, -cos(spot.yaw))
			if _still[i] == 1 and spot.kind == "window" and i % 3 > 0:
				fwd = -fwd                   # back to the shop, watching the street
		else:
			go = _going(i, dt)
			if _hop[i] > 0.0:
				_hop[i] = maxf(0.0, _hop[i] - go * dt)
			elif _via[i] != Vector3.INF:
				_set_off(i, MapData.get_map().walk_pos(_e[i], _ws[i], _s[i], _side[i]))
			elif _job[i] == Job.WALK:
				_walk_on(i, go, dt)
			if _job[i] == Job.GO:
				p = _goal[i].pos
				if _hop[i] <= 0.0 and _pos[i].distance_squared_to(p) < 0.12:
					_arrive(i)
			else:
				var lat := Footways.lane(_e[i], _ws[i], _s[i], _side[i])
				var at := Footways.point(_e[i], _ws[i], _s[i], lat)
				p = at[0]
				if absf(lat - _side[i]) > 0.1:
					# squeezing past a cart: nobody gets elbowed into it
					_shove[i] = Vector3.ZERO
					p += (p - _pos[i]).limit_length(0.5) if _hop[i] <= 0.0 else Vector3.ZERO
				fwd = at[1] * (signf(_speed[i]) if _speed[i] != 0.0 else 1.0)
			if _via[i] != Vector3.INF:
				p = _via[i]
			if _hop[i] > 0.0:
				p += _hop_dir[i] * _hop[i]
				fwd = -_hop_dir[i]
				if _hop[i] > 1.5 and _hop[i] < _across[i]:
					p.y = MapData.ROAD_Y_WALK
		if p.distance_squared_to(focus) > MAP_R * MAP_R * 1.2:
			_place_map(i, _jumped)
			_dodge[i] = Vector3.ZERO
			_panic[i] = 0.0
			continue
		if not threats.is_empty() or _dodge[i] != Vector3.ZERO:
			p += _react(i, p, dt)
		_step(i, p, fwd, go, dt)
		if _mate[i] >= 0:
			_follow(_mate[i], dt)


## Standing at their place with nothing going on: most of the street.
func _settled(i: int) -> bool:
	if _job[i] != Job.DO or _still[i] == 0 or _fresh[i] == 1 or _panic[i] > 0.0 or _react_t[i] > 0.0 or _blend[i] < 1.0 \
			or _vel[i] != Vector3.ZERO or _dodge[i] != Vector3.ZERO or (i + _tick) % 32 == 0:
		return false
	if _goal[i].looked < LOOK_TICKS or _pos[i].distance_squared_to(focus) < 9.0:
		return false                  # the ground may still be loading, or Adi is close
	if out_of(_pos[i], solids) != _pos[i]:
		return false                  # a vehicle has been put down on them
	for t: Dictionary in threats:
		var reach := 3.0 + (t.vel as Vector3).length() * 0.9
		if _pos[i].distance_squared_to(t.pos) < reach * reach:
			return false
	return true


## Is there a counter, a pole or a wall where they would stand?
func _in_the_way(p: Vector3) -> bool:
	if _space == null:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.2
	q.shape = ball
	q.transform.origin = p + Vector3(0, 0.8, 0)
	q.collision_mask = 1
	return not _space.intersect_shape(q, 1).is_empty()


## Out of reach, or out of sight at Adi's back while he moves away from them.
func _left_behind(i: int) -> bool:
	var d := _pos[i] - focus
	var m2 := d.length_squared()
	if m2 > MAP_R * MAP_R * 1.2:
		return true
	if m2 < BEHIND_M * BEHIND_M or _moved_on >= 2 or _view == Vector3.ZERO:
		return false
	var m := sqrt(m2)
	if d.dot(_view) > 0.0 or _adi_v.dot(d) > -0.7 * m:
		return false
	_moved_on += 1
	return true


## Only their habit moves on; body and ground are where they were.
func _stand_on(i: int, dt: float) -> void:
	_calm[i] = maxf(0.0, _calm[i] - dt)
	_phase[i] = fposmod(_phase[i] + dt / float(_styles[i % _styles.size()][1][_to[i]]), 1.0)
	_xf(i, Transform3D(Basis(Vector3.UP, _yaw[i]), _pos[i]))


## Height of the real ground under someone near enough to look at, felt for a
## few times a second.
func _ground(i: int, guess: float) -> float:
	var m2 := _pos[i].distance_squared_to(focus)
	var every := 3 if m2 < 400.0 else 4 if m2 < 3600.0 else 8
	var turn := i if _lead[i] < 0 else _lead[i]      # far off, pairs move on the leader's frames
	if _space != null and ((turn + _tick) % every == 0 or _fresh[i] == 1 or _gy[i] < -9.0):
		_gy[i] = Footing.height(_space, Vector3(_pos[i].x, guess, _pos[i].z) + _vel[i] * 0.05)     # by the time it is asked again
	return _gy[i] if _gy[i] > -9.0 else guess


func _hide(i: int) -> void:
	_xf(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))


## Along the footpath: turn off for an errand when level with it, or round the
## corner at the end.
func _walk_on(i: int, go: float, dt: float) -> void:
	var map := MapData.get_map()
	var dir := signf(_speed[i])
	_s[i] += dir * go * dt
	var spot: Footways.Spot = _goal[i]
	if spot != null:
		if (_s[i] - spot.s) * dir >= -0.4:
			_job[i] = Job.GO
			_set_off(i, spot.pos)
		return
	_next[i] -= dt
	if _next[i] <= 0.0:
		_next[i] = 2.5
		if _panic[i] <= 0.0:
			var got := _find_spot(i, _e[i], _ws[i], _wants(i), _s[i], dir, 30.0)
			if got:
				_goal[i] = got
				got.users += 1
				return
	var sp := Footways.span(_e[i], _ws[i])
	if (_s[i] > sp.y and dir > 0.0) or (_s[i] < sp.x and dir < 0.0):
		var on := Footways.onward(_e[i], dir, _ws[i], _rng, month)
		_e[i] = int(on.x)
		_ws[i] = on.z
		_speed[i] = absf(_speed[i]) * on.y
		sp = Footways.span(_e[i], _ws[i])
		_s[i] = sp.x if on.y > 0.0 else sp.y
		_keep_left(i)
		var to := map.walk_pos(_e[i], _ws[i], _s[i], _side[i])
		_set_off(i, to)
		if _hop[i] > 1.0:
			var round_it := _round_corner(_pos[i], to, map.node_pos[map.e_a[_e[i]] if on.y > 0.0 else map.e_b[_e[i]]])
			if round_it != Vector3.INF:
				_set_off(i, round_it)
				_via[i] = round_it
		var mid := (_pos[i] + to) * 0.5
		if _via[i] == Vector3.INF and _hop[i] > 3.0 and map.on_other_road(mid.x, mid.z, -1):
			_across[i] = _hop[i] - 1.5
			if _panic[i] > 0.0:
				return
			_pause[i] = -_rng.randf_range(0.2, 2.2)       # look before crossing
			for t: Dictionary in threats:
				if (t.pos as Vector3).distance_squared_to(mid) < 200.0:
					_pause[i] -= 2.0
					break


## Where to turn when a house stands in the straight way from `a` to `b`: out
## towards the junction until both legs are clear. INF when the way is clear.
func _round_corner(a: Vector3, b: Vector3, junction: Vector2) -> Vector3:
	if _clear_way(a, b):
		return Vector3.INF
	var mid := (a + b) * 0.5
	var out := Vector3(junction.x, 0, junction.y) - mid
	out.y = 0.0
	for k in range(1, 8):
		var at := mid + out * minf(1.0, k * 1.2 / maxf(out.length(), 0.1))
		if _clear_way(a, at) and _clear_way(at, b):
			return at
	return Vector3.INF


func _clear_way(a: Vector3, b: Vector3) -> bool:
	var map := MapData.get_map()
	var n := ceili(a.distance_to(b) / 0.8)
	for k in range(1, n):
		if map.in_building(a.lerp(b, float(k) / n), 0.3):
			return false
	return true


## Straight from where they are to `to`, which the caller has made their aim.
func _set_off(i: int, to: Vector3) -> void:
	var d := _pos[i] - to
	d.y = 0.0
	_hop[i] = d.length() if _fresh[i] == 0 else 0.0
	_hop_dir[i] = d.normalized()
	_across[i] = 0.0
	_via[i] = Vector3.INF


## Kinds of place this person might turn off for.
func _wants(i: int) -> Array:
	if _still[i] == 1:
		return Footways.DRAW.keys()
	var roll := _rng.randf()
	if roll < 0.42:
		return ["door"]
	if roll < 0.72:
		return ["window", "stall", "chai"]
	if roll < 0.86:
		return ["chai", "stall"]
	return ["wall", "sea"] if _mate[i] < 0 else ["sea"]


## A free place of one of `kinds` on this path; ahead (dir +-1) or either way
## (0) within `reach` metres.
func _find_spot(i: int, e: int, side: float, kinds: Array, s: float, dir: float, reach: float) -> Footways.Spot:
	var list := Footways.spots(e, side)
	if list.is_empty():
		return null
	var from := _rng.randi() % list.size()
	for k in mini(list.size(), 40):
		var sp: Footways.Spot = list[(from + k) % list.size()]
		var ahead := (sp.s - s) * dir if dir != 0.0 else absf(sp.s - s)
		if ahead > (1.0 if dir != 0.0 else -1.0) and ahead < reach and sp.users < (3 if sp.kind == "door" and _still[i] == 0 else 1) and sp.kind in kinds and not Footways.hidden(e, side, sp):
			return sp
	return null


## Reached the place: get on with it.
func _arrive(i: int) -> void:
	var sp: Footways.Spot = _goal[i]
	var rows: Dictionary = _acts[i % _acts.size()]
	_job[i] = Job.DO
	_act[i] = -1
	var secs := Vector2(8, 20)
	match sp.kind:
		"door":
			_job[i] = Job.IN
			secs = Vector2(8, 40)
		"window", "stall":
			if _still[i] == 0 or (sp.kind == "stall" and i % 3 == 0):
				_act[i] = rows["do_browse"]
		"knot":
			var talks := sp.near.all(func(o: Footways.Spot) -> bool: return sp.pos.x + sp.pos.z >= o.pos.x + o.pos.z)
			if _styles[i % _styles.size()][5][_stand[i]] <= 0:       # hands free
				_act[i] = rows["idle_talk" if talks else "idle_listen"]
		"chai":
			_act[i] = rows["do_sip"]
			secs = Vector2(18, 45)
		"wall":
			var habit: int = _stand[i]
			var busy: bool = _styles[i % _styles.size()][5][habit] > 0       # on the phone, leaning on a stick
			_act[i] = habit if busy else rows["do_squat" if i % 3 == 0 and _walk[i] % 2 == 0 else "do_wall"]
			secs = Vector2(20, 70)
		"sea":
			secs = Vector2(20, 70)
	_t[i] = _rng.randf_range(secs.x, secs.y) * (1.0 if _still[i] == 0 else 1e6)       # to stay


## Finished (or frightened off): back to the path, perhaps with shopping.
func _done(i: int) -> void:
	var sp: Footways.Spot = _goal[i]
	if _job[i] == Job.IN:
		_fresh[i] = 0
		_pos[i] = sp.pos
		_vel[i] = Vector3.ZERO
		_yaw[i] = sp.yaw + PI
		_pause[i] = maxf(_pause[i], 4.0)         # does not stop on the step
		if _mate[i] >= 0:
			_fresh[_mate[i]] = 1
		var names: Array = _styles[i % _styles.size()][0]
		var bag: int = maxi(names.find("shopping"), names.find("w_bag"))
		if bag >= 0 and Wardrobe.of(body_of(i))[_outfit[i]].walks.has(names[bag]) and _rng.randf() < 0.45:
			_dress(i, bag)
			_carry(i, bag)
	_leave(i)
	_set_off(i, MapData.get_map().walk_pos(_e[i], _ws[i], _s[i], _side[i]))
	_next[i] = _rng.randf_range(3.0, 12.0) if _still[i] == 1 else _rng.randf_range(15.0, 70.0)


## Give up whatever place they had or were heading for.
func _leave(i: int) -> void:
	if _goal[i] != null:
		_goal[i].users = maxi(0, _goal[i].users - 1)
	_goal[i] = null
	_job[i] = Job.WALK
	_act[i] = -1


## Drop everything and get back to the path, now.
func _abandon(i: int) -> void:
	if _job[i] == Job.IN or _e[i] < 0:
		return
	var off := _job[i] != Job.WALK
	_leave(i)
	if off:
		_set_off(i, MapData.get_map().walk_pos(_e[i], _ws[i], _s[i], _side[i]))


## People near enough to see give each other space as they pass.
func _make_room() -> void:
	var who := PackedInt32Array()
	for i in count:
		_shove[i] = Vector3.ZERO
		if _xfs[i].origin.y > -10.0 and _pos[i].distance_squared_to(focus) < 1600.0:
			who.append(i)
	for a in who.size():
		var i := who[a]
		var p := _pos[i]
		for b in range(a + 1, who.size()):
			var j := who[b]
			var dx := p.x - _pos[j].x
			if dx > ELBOW or dx < -ELBOW:
				continue
			var dz := p.z - _pos[j].z
			var d2 := dx * dx + dz * dz
			if d2 > ELBOW * ELBOW or _lead[i] == j or _lead[j] == i:
				continue
			var d := maxf(sqrt(d2), 0.05)
			var push := Vector3(dx, 0, dz) / d * (1.0 - d / ELBOW) * 3.2
			# meeting head on, both bear left
			_shove[i] += push + Vector3(_vel[i].z, 0, -_vel[i].x) * (0.5 * (1.0 - d / ELBOW))
			_shove[j] += -push + Vector3(_vel[j].z, 0, -_vel[j].x) * (0.5 * (1.0 - d / ELBOW))


## People coming the other way pass on the other half of the footpath instead
## of walking through each other.
func _keep_left(i: int) -> void:
	if use_map and _mate[i] >= 0:
		_side[i] = -0.35          # leaves room for two abreast
	elif _speed[i] != 0.0:
		_side[i] = absf(_side[i]) * signf(_speed[i]) * _ws[i]


## Seconds to move this walker on by. Close ones go every frame; far ones,
## those at the camera's back and those just standing less often, always by the
## full time that has passed. From a moving car nobody is close for long.
func _turn(i: int) -> float:
	if _fresh[i] == 0:
		var off := _pos[i] - focus
		var m2 := off.length_squared()
		var every := 1
		if m2 > _close * _close:
			var idle := _job[i] == Job.DO and _blend[i] >= 1.0
			if m2 > FAR_M * FAR_M or off.dot(_view) < 0.0:
				every = 8 if idle else 4
			else:
				every = 4 if idle and m2 > MID_M * MID_M else 2
		var at := (i + _tick) % every
		_skip[i] = every - 1 - at
		if at != 0:
			return 0.0
	var dt := _now - _last[i]
	_last[i] = _now
	return dt


## Speed along the path this frame: their pace, a hurry when scared, nothing
## while they stand about. Nobody runs ahead of their own feet: the path waits
## when the body is still catching up round a corner.
func _going(i: int, dt: float) -> float:
	var sp := absf(_speed[i])
	if _react_t[i] > 0.0 and _panic[i] <= 0.0:
		return 0.0
	if _panic[i] > 0.0:
		_pause[i] = maxf(_pause[i], 8.0)
		return maxf(sp * 1.4, _styles[i % _styles.size()][4]) if sp > 0.0 else 0.0
	if sp > 0.0:
		var before := _pause[i]
		if before > 0.0:
			_pause[i] = before - dt if _hop[i] <= 0.0 else before     # not in the road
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
	if use_map:
		_calm[i] = maxf(0.0, _calm[i] - dt)
		_react_t[i] = maxf(0.0, _react_t[i] - dt)
		_act[i] = -1
		if _act[l] >= 0:             # the same thing, in their own body's rows
			_act[i] = _acts[i % _acts.size()].get(_styles[l % _styles.size()][0][_act[l]], -1)
		if _job[l] == Job.IN:
			# in after them
			var way: Vector3 = _goal[l].pos - _pos[i]
			way.y = 0.0
			if _fresh[i] == 1 or way.length_squared() < 0.12 or way.length_squared() > 16.0:
				_fresh[i] = 1
				_skip[i] = 0
				_hide(i)
			else:
				_step(i, _goal[l].pos, way.normalized(), 1.1, dt)
			return
	var y := _yaw[l]
	var right := Vector3(cos(y), 0, -sin(y))
	var fwd := Vector3(-sin(y), 0, -cos(y))
	_e[i] = _e[l]
	_s[i] = _s[l]
	_ws[i] = _ws[l]
	_side[i] = _side[l]
	_panic[i] = _panic[l]
	var stopped := _vel[l].length_squared() < 0.04
	# on the side away from the road
	var hand := -_ws[l] * signf(_speed[l]) if use_map else (1.0 if i % 2 == 0 else -1.0)
	var p := _pos[l] + (right * 0.68 * hand + fwd * (0.0 if stopped else -0.12 + 0.05 * (i % 5)))
	if use_map and _job[l] == Job.DO:
		# side by side at the counter, the wall or the railing
		var sp: Footways.Spot = _goal[l]
		fwd = Vector3(-sin(sp.yaw), 0, -cos(sp.yaw))
		p = sp.pos + Vector3(-fwd.z, 0, fwd.x) * 0.72
	elif use_map and _job[l] == Job.WALK and _hop[l] <= 0.0 and _tight(l):
		# single file past a cart or a house that sticks out, in their footsteps
		var s := _s[l] - signf(_speed[l]) * 0.8
		p = Footways.point(_e[l], _ws[l], s, Footways.lane(_e[l], _ws[l], s, _side[l]))[0]
		p += (p - _pos[i]).limit_length(0.5)
		_shove[i] = Vector3.ZERO
	elif stopped and _fresh[i] == 0 and _pos[i].distance_squared_to(_pos[l]) < 1.5:
		p = _pos[i]        # stand still together, do not orbit as they turn
	if use_map and MapData.get_map().in_building(p, 0.25):
		p = _pos[l] - fwd * 0.75       # nor through the corner of one
		if MapData.get_map().in_building(p, 0.25):
			if _fresh[i] == 1:            # still in the shop: let the other get clear
				_hide(i)
				return
			p = _pos[l]
	if _fresh[l] == 1 or _pos[i].distance_squared_to(p) > 64.0:
		_fresh[i] = 1
		_skip[i] = 0
	_step(i, p, fwd, _vel[l].length(), dt)


## No room for two abreast where they are, or where they were a moment ago?
func _tight(l: int) -> bool:
	for back: float in [0.0, 1.2]:
		var s := _s[l] - signf(_speed[l]) * back
		if not is_equal_approx(Footways.lane(_e[l], _ws[l], s, _side[l] + 0.68), _side[l] + 0.68) \
				or not is_equal_approx(Footways.lane(_e[l], _ws[l], s, _side[l]), _side[l]):
			return true
	return false


## Move the body towards where the path says, smoothly: velocity eases, the
## body turns at a human rate, and the step advances by ground covered.
func _step(i: int, p: Vector3, fwd: Vector3, going: float, dt: float) -> void:
	if use_map:
		p.y = _ground(i, p.y)
	if _fresh[i] == 1:
		_fresh[i] = 0
		_pos[i] = p
		_vel[i] = fwd * going
		_yaw[i] = atan2(-fwd.x, -fwd.z)
		if going < 0.1 and _job[i] != Job.DO:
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
	var near := gap.length()
	if near < 1.0 and near > 0.03 and going > 0.0 and adi_on_foot:
		want += (gap / near + Vector3(-fwd.z, 0, fwd.x) * 0.3) * (1.0 - near) * 3.5
	_mind_adi(i, gap, near)
	if going > 0.0:
		want += _shove[i]
	var top := maxf(going * 1.35, 1.3)
	if _panic[i] > 0.0:
		top = 4.2
	want = want.limit_length(top)
	if off > 1.4 and going > 0.0 and _lead[i] < 0:
		if _hop[i] > 0.0:                          # the path waits
			_hop[i] += going * dt
		else:
			_s[i] -= signf(_speed[i]) * going * dt
	var v := _vel[i].lerp(want, 1.0 - exp(-(9.0 if _panic[i] > 0.0 else 4.5) * dt))
	var sp := v.length()
	if want == Vector3.ZERO and sp < 0.06:
		v = Vector3.ZERO
		sp = 0.0
	_vel[i] = v
	here += v * dt
	if use_map and _job[i] == Job.WALK:
		var clear := Footways.beside(_e[i], _ws[i], _s[i], _side[i], here)
		here = here.move_toward(clear, 2.5 * dt)
	var clear_of := out_of(here, solids)
	if clear_of != here:
		var n := (clear_of - here).normalized()
		v -= n * minf(0.0, v.dot(n))       # stop walking into it
		_vel[i] = v
		sp = v.length()
		here = clear_of
	here.y = lerpf(here.y, p.y, minf(1.0, dt * 14.0))
	_pos[i] = here
	var yaw := _yaw[i]
	if sp > 0.2:
		var turn := angle_difference(yaw, atan2(-v.x, -v.z))
		yaw += clampf(turn * minf(1.0, dt * 8.0), -5.0 * dt, 5.0 * dt)
	elif _react_t[i] > 0.0:
		var turn := angle_difference(yaw, atan2(gap.x, gap.z))
		yaw += clampf(turn * minf(1.0, dt * 8.0), -4.0 * dt, 4.0 * dt)
	elif _job[i] == Job.DO or (_lead[i] >= 0 and _job[_lead[i]] == Job.DO):
		var turn := angle_difference(yaw, atan2(-fwd.x, -fwd.z))
		yaw += clampf(turn * minf(1.0, dt * 6.0), -3.0 * dt, 3.0 * dt)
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
		if _react_t[i] > 0.0:
			goal = _react_row[i]
		elif _act[i] >= 0:
			goal = _act[i]
		elif (_lead[i] >= 0 or _mate[i] >= 0) and goal == st[0].find("idle"):
			goal = st[0].size() - (1 if _lead[i] >= 0 else 2)   # one listens, one talks
	if goal != _to[i]:
		_carry(i, goal)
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


## Adi at `gap` metres away (they are at focus + gap): walked into, they step
## back and let him know; standing about beside him, some say hello.
func _mind_adi(i: int, gap: Vector3, near: float) -> void:
	if near > 2.4 or _calm[i] > 0.0 or not adi_on_foot or _panic[i] > 0.0 or not use_map:
		return
	var rows: Dictionary = _acts[i % _acts.size()]
	if near < 0.62 and _adi_v.dot(gap) > 1.0 * maxf(near, 0.05):
		_vel[i] += gap / maxf(near, 0.05) * 1.8
		_react_row[i] = rows["do_what"]
		_react_t[i] = 2.6
		_calm[i] = 9.0
		jostled.emit(_pos[i])
	elif _vel[i].length_squared() < 0.02 and _adi_v.length_squared() < 0.3 and _act[i] < 0:
		_calm[i] = _rng.randf_range(12.0, 40.0)
		_react_t[i] = _rng.randf_range(2.5, 5.0)
		_react_row[i] = _stand[i]
		if _rng.randf() < 0.35 and i % 2 == 0:
			_react_row[i] = rows["do_wave"]
			greeted.emit(_pos[i])


## Someone points a gun along `dir` from `from`: those in front of it run.
func scare(from: Vector3, dir: Vector3, reach := 14.0) -> int:
	var n := 0
	for i in near(from, reach):
		var d := _xfs[i].origin - from
		d.y = 0.0
		if d.dot(dir) > 0.6 * d.length() and _panic[i] < 1.0:
			_run_from(i, d, 5.0)
			n += 1
	return n


## Away from a danger at -rel, along the path if that leads away.
func _run_from(i: int, rel: Vector3, secs: float) -> void:
	_panic[i] = maxf(_panic[i], secs)
	if _speed[i] == 0.0:
		_speed[i] = _new_speed(i)
	if not use_map or _e[i] < 0:
		return
	_abandon(i)
	var f2: Vector2 = MapData.get_map().edge_frame(_e[i], _s[i])[1]
	if Vector3(f2.x, 0, f2.y).dot(rel) * _speed[i] < 0.0:
		_speed[i] = -_speed[i]


## Sends part of the crowd home for good (a slow computer). Those past the new
## count are no longer walked, drawn or shot at.
func thin(share: float) -> void:
	var keep := int(count * share)
	for i in range(keep, count):
		_part(i)
		_xfs[i].origin.y = -50.0
	count = keep
	_repack = true


func update_crowd(delta: float, new_focus: Vector3) -> void:
	var moved := new_focus - focus
	_jumped = moved.length_squared() > 1600.0
	_adi_v = moved / maxf(delta, 0.001) if not _jumped else Vector3.ZERO
	focus = new_focus
	_tick += 1
	if use_map:
		_update_map(delta)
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
		best = {"i": i, "t": t, "pos": from + dir * t, "xf": xf, "body": body_of(i)}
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
	_repack = true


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
		_run_from(i, rel, 6.0)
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


## Walker i as a Humanoid outfit: same look, same colours, same load.
func outfit_of(i: int) -> Dictionary:
	var body := body_of(i)
	var w: Dictionary = Wardrobe.of(body)[_outfit[i]]
	var o := Wardrobe.dressed(body, w.id, _rng)
	var code := int(_custom[i].b)
	var shade := [code % 8, (code >> 3) % 8, (code >> 6) % 8, code % 8, (code >> 6) % 8, (code >> 3) % 8]
	var slots := ["skin", "top", "bottom", "hair", "shoes", "accent"]
	for k in 6:
		var cols := Wardrobe.colours(body, w, slots[k])
		o["cols"][k] = cols[shade[k] % cols.size()]
	o["prop"] = Gait.PROPS[roundi((1.0 - _tone[i].a) * 16.0)]
	return o


func body_of(i: int) -> String:
	return BODIES[i % BODIES.size()]


## Walkers within `radius` of `pos` (witnesses).
func count_near(pos: Vector3, radius: float) -> int:
	var n := 0
	for i in count:
		var p := walker_xf(i).origin
		if p.y > -10.0 and Vector2(p.x - pos.x, p.z - pos.z).length() < radius:
			n += 1
	return n
