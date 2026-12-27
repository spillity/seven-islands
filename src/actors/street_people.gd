class_name StreetPeople
extends RefCounted
## Static people baked into the city cells: aunties on balconies, uncles
## with chai, kids waving from galleries, people waiting at bus stops. Each
## (look, pose) is posed once on the CPU from Humanoid's pose
## functions and the far crowd's copy of a look (PeopleLooks), then copied into one
## merged mesh per cell quadrant, so a whole street of them is one draw call.
## Shirt and trouser colours are baked per person; a vertex shader gives each
## a small head sway (and the wavers a waving hand) from a per-person phase.
##
## Vertex layout in the batch: COLOR.rgb = body colour (clothes in grey),
## COLOR.a = slot (1 skin and hair, 0.5 top, 0 bottom), UV = head sway and
## waving-hand weights, UV2 = per-person code (see encode() and the shader).

## Pose name -> [look, pose, accessory]. Accessories are small props held in
## the right hand: "cup", "can" (watering can), "cloth", "phone".
const KINDS := {
	"lean_m": ["male.local", "lean", ""],
	"lean_f": ["female.salwar", "lean", ""],
	"lean_old": ["male_old.pensioner", "lean", ""],
	"chai_vest": ["dhobi", "chai", "cup"],
	"chai_heavy": ["male_heavy.uncle", "chai", "cup"],
	"water_aunty": ["female_heavy.saree", "water", "can"],
	"water_old": ["female_old.saree", "water", "can"],
	"laundry_f": ["female.saree", "laundry", "cloth"],
	"cross_old": ["male_old.pensioner", "cross", ""],
	"cross_f": ["female_old.pale_saree", "cross", ""],
	"back_old": ["male_old.topi", "back", ""],
	"phone_m": ["male_thin.lad", "phone", "phone"],
	"phone_f": ["female.salwar", "phone", "phone"],
	"kid_wave": ["male_thin.schoolboy", "wave", ""],
	"kid_wave_f": ["female.schoolgirl", "wave", ""],
	"talk_m": ["male_thin.lad", "talk", ""],
	"talk_f": ["female_heavy.salwar", "talk", ""],
	"sit_m": ["male.local", "sit", ""],
	"fish_sit": ["male_old.topi", "fish_sit", ""],
	"fish_stand": ["male_thin.lad", "fish_stand", ""],
	"sit_old": ["male_old.topi", "sit", ""],
	"sit_f": ["female.salwar", "sit", ""],
	"sit_phone": ["male_thin.lad", "sit_phone", "phone"],
}
## Kinds whose pose is a waving kid: drawn at child scale.
const KIDS := ["kid_wave", "kid_wave_f"]
const SKIN_TONES := [0.86, 0.94, 1.0, 1.08]

static var _cache := {}
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://src/actors/street_people.gdshader")
		_material.resource_name = "street_people"
	return _material


## Hip height above the feet for a kind's body, to seat it: origin y = seat - this.
static func seat_height(kind: String) -> float:
	return Humanoid.rest_heads(PeopleLooks.body_of(KINDS[kind][0]))[1].y


## Pose for a pose name at a fixed phase: bone name -> Quaternion.
static func pose(name: String) -> Dictionary:
	var q := Humanoid._q
	match name:
		"lean":
			# forearms on the railing, looking down at the street
			var p := Humanoid._idle(0.4)
			p["Spine"] = q.call(-16.0)
			p["Chest"] = q.call(-12.0)
			p["Neck"] = q.call(4.0)
			p["Head"] = q.call(16.0, 8.0, 0.0)
			p["L_UpperArm"] = q.call(48.0, 0.0, 14.0)
			p["R_UpperArm"] = q.call(48.0, 0.0, -14.0)
			p["L_LowerArm"] = q.call(62.0, 0.0, 34.0)
			p["R_LowerArm"] = q.call(62.0, 0.0, -34.0)
			return p
		"chai":
			var p := Humanoid._idle(1.1)
			p["R_UpperArm"] = q.call(18.0, 0.0, -10.0)
			p["R_LowerArm"] = q.call(108.0, 0.0, -18.0)
			p["L_UpperArm"] = q.call(4.0, 0.0, 6.0)
			p["Head"] = q.call(4.0, -12.0, 0.0)
			p["Hips"] = q.call(0.0, 0.0, 3.0)
			return p
		"water":
			var p := _pose_hips(0.3)
			p["Spine"] = q.call(-10.0)
			p["Head"] = q.call(20.0, 0.0, 0.0)
			p["R_UpperArm"] = q.call(52.0, 0.0, -8.0)
			p["R_LowerArm"] = q.call(18.0)
			p["R_Hand"] = q.call(-30.0)
			return p
		"laundry":
			var p := Humanoid._idle(0.2)
			p["L_UpperArm"] = q.call(150.0, 0.0, 14.0)
			p["R_UpperArm"] = q.call(150.0, 0.0, -14.0)
			p["L_LowerArm"] = q.call(22.0)
			p["R_LowerArm"] = q.call(22.0)
			p["Head"] = q.call(-14.0)
			p["Chest"] = q.call(3.0)
			return p
		"cross":
			return _pose_cross(0.7)
		"back":
			return _pose_back(0.4)
		"phone":
			return _pose_phone(0.5)
		"wave":
			return Humanoid._wave(0.8)
		"talk":
			return Humanoid._talk(1.0)
		"fish_sit":
			var p := Humanoid._sit(0.4)
			p["R_UpperArm"] = q.call(34.0, 0.0, -10.0)
			p["R_LowerArm"] = q.call(62.0, 0.0, -20.0)
			p["L_UpperArm"] = q.call(30.0, 0.0, 10.0)
			p["L_LowerArm"] = q.call(66.0, 0.0, 30.0)
			return p
		"fish_stand":
			var p := Humanoid._idle(0.6)
			p["R_UpperArm"] = q.call(40.0, 0.0, -10.0)
			p["R_LowerArm"] = q.call(55.0, 0.0, -18.0)
			p["L_UpperArm"] = q.call(34.0, 0.0, 10.0)
			p["L_LowerArm"] = q.call(60.0, 0.0, 30.0)
			p["Head"] = q.call(10.0)
			return p
		"sit":
			return Humanoid._sit(0.4)
		"sit_phone":
			var p := Humanoid._sit(1.2)
			p["R_UpperArm"] = q.call(30.0, 0.0, -12.0)
			p["R_LowerArm"] = q.call(100.0, 0.0, -20.0)
			p["Neck"] = q.call(-14.0)
			p["Head"] = q.call(-18.0)
			return p
	return Humanoid._idle(0.0)


## Looking at a phone held in the right hand, thumb scrolling, weight on one leg.
static func _pose_phone(ph: float) -> Dictionary:
	var p := Humanoid._idle(ph)
	var s := sin(ph * 3.0)
	p["R_UpperArm"] = Humanoid._q(28.0, 0, -12.0)
	p["R_LowerArm"] = Humanoid._q(95.0, 0, -20.0)
	p["R_Hand"] = Humanoid._q(-20.0 + 4.0 * s, 0, 0)
	p["L_UpperArm"] = Humanoid._q(6.0, 0, 6.0)
	p["Neck"] = Humanoid._q(-14.0, 0, 0)
	p["Head"] = Humanoid._q(-16.0 + 2.0 * sin(ph), 4.0 * sin(ph * 0.5), 0)
	p["Hips"] = Humanoid._q(0, 0, 4.0)
	p["R_UpperLeg"] = Humanoid._q(-2.0, 0, -3.0)
	p["L_LowerLeg"] = Humanoid._q(-10.0)
	return p


## Hands on the hips, looking around.
static func _pose_hips(ph: float) -> Dictionary:
	var p := Humanoid._idle(ph)
	p["L_UpperArm"] = Humanoid._q(-12.0, 0, 38.0)
	p["R_UpperArm"] = Humanoid._q(-12.0, 0, -38.0)
	p["L_LowerArm"] = Humanoid._q(95.0, 0, 0)
	p["R_LowerArm"] = Humanoid._q(95.0, 0, 0)
	p["Head"] = Humanoid._q(0, 28.0 * sin(ph), 0)
	p["Chest"] = Humanoid._q(2.0, 6.0 * sin(ph), 0)
	return p


## Arms folded across the chest, weight shifting.
static func _pose_cross(ph: float) -> Dictionary:
	var p := Humanoid._idle(ph)
	p["L_UpperArm"] = Humanoid._q(22.0, 0, 14.0)
	p["R_UpperArm"] = Humanoid._q(22.0, 0, -14.0)
	p["L_LowerArm"] = Humanoid._q(110.0, 0, 52.0)
	p["R_LowerArm"] = Humanoid._q(110.0, 0, -52.0)
	p["Hips"] = Humanoid._q(0, 0, 3.5 * sin(ph))
	p["Head"] = Humanoid._q(-3.0, 12.0 * sin(ph * 0.5), 3.0 * sin(ph))
	return p


## Hands clasped behind the back (uncles at the sea wall).
static func _pose_back(ph: float) -> Dictionary:
	var p := Humanoid._idle(ph)
	p["L_UpperArm"] = Humanoid._q(-22.0, 0, 10.0)
	p["R_UpperArm"] = Humanoid._q(-22.0, 0, -10.0)
	p["L_LowerArm"] = Humanoid._q(40.0, 0, -40.0)
	p["R_LowerArm"] = Humanoid._q(40.0, 0, 40.0)
	p["Spine"] = Humanoid._q(-4.0, 0, 0)
	p["Head"] = Humanoid._q(-4.0, 18.0 * sin(ph * 0.5), 0)
	return p


## Global bone transforms (model space) for a pose on a body's rest heads.
static func _globals(heads: Array[Vector3], p: Dictionary) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	for i in Humanoid.BONES.size():
		var bone: String = Humanoid.BONES[i][0]
		var parent: int = Humanoid.BONES[i][1]
		var pos: Vector3 = heads[i] - (heads[parent] if parent >= 0 else Vector3.ZERO)
		if bone == "Hips":
			pos = heads[1] + p.get("_pos", Vector3.ZERO)
		var t := Transform3D(Basis(p.get(bone, Quaternion.IDENTITY)), pos)
		g.append(g[parent] * t if parent >= 0 else t)
	return g


## The posed kind in model space (faces -Z, feet at y 0), cached:
## {verts, normals, colors (alpha: 1 skin/hair, 0.5 top, 0 bottom),
## uv (head sway weight, waving-hand weight), indices, hand_xf, acc}.
static func posed(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var spec: Array = KINDS[kind]
	var src := PeopleLooks.mesh(spec[0], "_far").surface_get_arrays(0)
	var heads := Humanoid.rest_heads(PeopleLooks.body_of(spec[0]))
	var g := _globals(heads, pose(spec[1]))
	var skin: Array[Transform3D] = []
	for i in g.size():
		skin.append(g[i] * Transform3D(Basis.IDENTITY, -heads[i]))
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var bones: PackedByteArray = src[Mesh.ARRAY_CUSTOM1]
	var weights: PackedByteArray = src[Mesh.ARRAY_CUSTOM2]
	var tags: PackedByteArray = src[Mesh.ARRAY_CUSTOM0]
	# what is not dyed per person is coloured here
	var dyes := [Color.WHITE, Color(0.62, 0.47, 0.39), Color.WHITE, Color.WHITE, Color(0.62, 0.61, 0.58) if "_old" in spec[0] else Color(0.10, 0.08, 0.08),
		Color(0.25, 0.18, 0.12), Color(0.30, 0.24, 0.22)]
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR]
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var head_w := PackedFloat32Array()
	var hand_w := PackedFloat32Array()
	var n := verts.size()
	out_v.resize(n)
	out_n.resize(n)
	out_c.resize(n)
	head_w.resize(n)
	hand_w.resize(n)
	for i in n:
		var v := Vector3.ZERO
		var nn := Vector3.ZERO
		var hw := 0.0
		var aw := 0.0
		for k in 4:
			var b := bones[i * 4 + k]
			var w := weights[i * 4 + k] / 255.0
			if w <= 0.0:
				continue
			v += (skin[b] * verts[i]) * w
			nn += (skin[b].basis * nrm[i]) * w
			if b == 4 or b == 5:
				hw += w
			elif b == 12 or b == 13:
				aw += w
		out_v[i] = v
		out_n[i] = nn.normalized()
		head_w[i] = hw
		hand_w[i] = aw
		var slot := roundi(tags[i * 4] / 255.0 * 8.0)
		var c: Color = colors[i] * dyes[slot] / 0.7      # the painters' GAIN
		if tags[i * 4 + 1] == 96:
			c = Color(0.16, 0.13, 0.12)                    # an eye, too small to draw
		c.a = 0.5 if slot == 2 else (0.0 if slot == 3 else 1.0)
		out_c[i] = c
	var wave := 1.0 if spec[1] == "wave" else 0.0
	var uv := PackedVector2Array()
	uv.resize(n)
	for i in n:
		uv[i] = Vector2(head_w[i], hand_w[i] * wave)
	var d := {"verts": out_v, "normals": out_n, "colors": out_c, "uv": uv,
		"indices": src[Mesh.ARRAY_INDEX], "hand_xf": g[13], "acc": spec[2]}
	_cache[kind] = d
	return d


## Appends one person to `mb` (a MeshBuilder used as plain arrays) at `xf`
## (origin at the feet, model -Z forward), with shirt `top`, trousers
## `bottom` and an overall tone; `phase` 0..1 staggers the sway. The body is
## copied with whole-array operations: the per-person colours and phase go in
## UV2 (decoded in street_people.gdshader), so nothing loops per vertex.
static func add(mb: MeshBuilder, kind: String, xf: Transform3D, top: Color, bottom: Color, tone := 1.0, phase := 0.0) -> void:
	var d := posed(kind)
	if KIDS.has(kind):
		xf = xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.64), Vector3.ZERO)
	var base := mb.verts.size()
	var code := encode(top, bottom, tone, phase)
	var verts: PackedVector3Array = d.verts
	mb.verts.append_array(xf * verts)
	mb.normals.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (d.normals as PackedVector3Array))
	mb.colors.append_array(d.colors)
	mb.uvs.append_array(d.uv)
	var u2 := PackedVector2Array()
	u2.resize(verts.size())
	u2.fill(code)
	mb.uv2s.append_array(u2)
	var idx: PackedInt32Array = d.indices
	if base == 0:
		mb.indices.append_array(idx)
	else:
		var off := PackedInt32Array()
		off.resize(idx.size())
		for i in idx.size():
			off[i] = idx[i] + base
		mb.indices.append_array(off)
	# held things, at the right wrist (not tinted: colour alpha 1 = skin slot)
	if d.acc != "":
		var hx: Transform3D = xf * (d.hand_xf as Transform3D)
		var acc := MeshBuilder.new()
		match d.acc:
			"cup":
				acc.box(Vector3(0, -0.09, -0.03), Vector3(0.06, 0.08, 0.06), Color(0.92, 0.88, 0.78))
				acc.box(Vector3(0, -0.06, -0.03), Vector3(0.05, 0.01, 0.05), Color(0.62, 0.38, 0.18))
			"can":
				acc.box(Vector3(0, -0.14, -0.05), Vector3(0.14, 0.2, 0.24), Color(0.20, 0.55, 0.32))
				acc.beam(Vector3(0, -0.12, -0.17), Vector3(0, -0.02, -0.38), 0.03, Color(0.20, 0.55, 0.32))
			"cloth":
				acc.box(Vector3(0.2, -0.32, -0.05), Vector3(0.5, 0.55, 0.02), Palette.LAUNDRY[int(phase * 97.0) % Palette.LAUNDRY.size()])
			"phone":
				acc.box(Vector3(0, -0.08, -0.02), Vector3(0.07, 0.13, 0.015), Color(0.08, 0.08, 0.1))
		var ab := mb.verts.size()
		for i in acc.verts.size():
			mb.verts.append(hx * acc.verts[i])
			mb.normals.append((hx.basis * acc.normals[i]).normalized())
			mb.colors.append(acc.colors[i])
			mb.uvs.append(Vector2.ZERO)
			mb.uv2s.append(code)
		for i in acc.indices:
			mb.indices.append(ab + i)
	if not KIDS.has(kind):
		mb.folk.append([kind, xf, top, bottom, base, mb.verts.size() - base])


## Per-person UV2: x = top colour (4 bits a channel) + 4096 * skin tone
## index, y = trouser colour + 4096 * phase step (0..63). Exact in float32.
static func encode(top: Color, bottom: Color, tone: float, phase: float) -> Vector2:
	var ti := 0
	for i in SKIN_TONES.size():
		if absf(SKIN_TONES[i] - tone) < absf(SKIN_TONES[ti] - tone):
			ti = i
	return Vector2(_q4(top) + 4096 * ti, _q4(bottom) + 4096 * (int(phase * 63.0) % 64))


static func _q4(c: Color) -> int:
	var r := clampi(roundi(c.r * 15.0), 0, 15)
	var g := clampi(roundi(c.g * 15.0), 0, 15)
	var b := clampi(roundi(c.b * 15.0), 0, 15)
	return r * 256 + g * 16 + b


## Random shirt and trouser colours for a kind, from its outfit's own.
static func clothes(kind: String, rng: RandomNumberGenerator) -> Array:
	var look: String = KINDS[kind][0]
	var o := Wardrobe.find(look.get_slice(".", 0), look.get_slice(".", 1)) if "." in look else {"top": Wardrobe.VESTS, "bottom": Wardrobe.LUNGIS}
	return [o.top[rng.randi() % o.top.size()], o.bottom[rng.randi() % o.bottom.size()]]


## Mesh node for a batch, or null when empty.
static func make_node(mb: MeshBuilder, name: String, range_end: float) -> MeshInstance3D:
	if mb.is_empty():
		return null
	var arr := mb.to_arrays()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material())
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = range_end
	mi.visibility_range_end_margin = 10.0
	mi.set_meta("folk", mb.folk)          # StreetFolk finds them here when one is hit
	mi.add_to_group("street_batches", true)
	return mi
