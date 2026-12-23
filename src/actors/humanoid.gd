class_name Humanoid
extends Node3D
## Humanoid with a 20-bone skeleton, one smooth-skinned low-poly body built
## in code (BodyBuilder: lofted limbs, painted face and hair, about 700
## triangles) and an AnimationTree blending idle, walk and run. Hero models
## from Blender (Rigify) can replace the body later with the same bone names.
##
## The model faces -Z (Godot forward). 1.7m tall.

const BONES := [
	# name, parent, model-space head position
	["Root", -1, Vector3(0, 0, 0)],
	["Hips", 0, Vector3(0, 0.95, 0)],
	["Spine", 1, Vector3(0, 1.08, 0)],
	["Chest", 2, Vector3(0, 1.25, 0)],
	["Neck", 3, Vector3(0, 1.48, 0)],
	["Head", 4, Vector3(0, 1.56, 0)],
	["L_Shoulder", 3, Vector3(0.08, 1.44, 0)],
	["L_UpperArm", 6, Vector3(0.21, 1.44, 0)],
	["L_LowerArm", 7, Vector3(0.22, 1.17, 0)],
	["L_Hand", 8, Vector3(0.22, 0.93, 0)],
	["R_Shoulder", 3, Vector3(-0.08, 1.44, 0)],
	["R_UpperArm", 10, Vector3(-0.21, 1.44, 0)],
	["R_LowerArm", 11, Vector3(-0.22, 1.17, 0)],
	["R_Hand", 12, Vector3(-0.22, 0.93, 0)],
	["L_UpperLeg", 1, Vector3(0.1, 0.92, 0)],
	["L_LowerLeg", 14, Vector3(0.1, 0.5, 0)],
	["L_Foot", 15, Vector3(0.1, 0.08, 0)],
	["R_UpperLeg", 1, Vector3(-0.1, 0.92, 0)],
	["R_LowerLeg", 17, Vector3(-0.1, 0.5, 0)],
	["R_Foot", 18, Vector3(-0.1, 0.08, 0)],
]

## Bag parts as boxes: bone index, centre, size, slot, atlas tile ("" = plain).
## Slots: 0 skin, 1 top, 2 bottom, 3 hair, 4 shoes, 5 bag.
## The model faces -Z, so "back" parts sit at +Z.
const BACKPACK := [
	[3, Vector3(0, 1.28, 0.17), Vector3(0.3, 0.38, 0.14), 5, "cloth"],
	[3, Vector3(0, 1.18, 0.25), Vector3(0.24, 0.14, 0.04), 5, "cloth"],
	[3, Vector3(0.12, 1.36, -0.1), Vector3(0.04, 0.2, 0.03), 5, ""],
	[3, Vector3(-0.12, 1.36, -0.1), Vector3(0.04, 0.2, 0.03), 5, ""],
]
const TOTE := [
	[3, Vector3(-0.27, 1.05, 0.02), Vector3(0.07, 0.34, 0.3), 5, "cloth"],
]

const SKINS := [Color(0.71, 0.55, 0.46), Color(0.62, 0.47, 0.39), Color(0.78, 0.62, 0.52), Color(0.54, 0.41, 0.34)]
## muted city clothes so the hero's colour always stands out (art bible)
const TOPS := [Color(0.92, 0.91, 0.87), Color(0.70, 0.74, 0.86), Color(0.62, 0.56, 0.44), Color(0.80, 0.72, 0.52),
	Color(0.52, 0.62, 0.56), Color(0.74, 0.58, 0.60), Color(0.46, 0.50, 0.58), Color(0.82, 0.62, 0.44)]
const BOTTOMS := [Color(0.24, 0.26, 0.34), Color(0.40, 0.35, 0.29), Color(0.88, 0.86, 0.80), Color(0.18, 0.18, 0.2), Color(0.52, 0.45, 0.36)]
const VARIANTS := 24

## Outfit: skin, top, bottom, hair, shoes, bag colours plus style flags.
## `top_tile` "plaid" or "cloth", `bottom_tile` "denim" or "cloth", `face` an
## atlas face tile.
static func outfit(skin: Color, top: Color, bottom: Color, opts := {}) -> Dictionary:
	var o := {
		"cols": [skin, top, bottom, Color(0.1, 0.08, 0.08), Color(0.25, 0.18, 0.12), Color(0.12, 0.12, 0.14)],
		"top_tile": "cloth", "bottom_tile": "cloth", "face": "face_m",
		"backpack": false, "kurta": false, "braid": false, "tote": false,
		"hem": 0.6, "sash": false, "scarf": false, "cap": false, "bun": false,
		"detail": "lite",   # "full" for Adi, his friend and mission givers
	}
	o.merge(opts, true)
	return o


## Adi: teal checked shirt, rolled denim, white sneakers, black backpack.
static func adi_outfit() -> Dictionary:
	var o := outfit(Color(0.62, 0.47, 0.39), Color(0.30, 0.62, 0.62), Color(0.42, 0.50, 0.70),
		{"top_tile": "plaid", "bottom_tile": "denim", "backpack": true, "detail": "full",
		"hair_volume": 0.022, "watch": true, "idle": "idle"})
	o["cols"][4] = Color(0.95, 0.95, 0.93)
	return o


## Adi's best friend: orange kurta, white pants, braid, tote bag.
static func friend_outfit() -> Dictionary:
	var o := outfit(Color(0.60, 0.45, 0.37), Color(0.84, 0.40, 0.26), Color(0.93, 0.91, 0.85),
		{"face": "face_f", "kurta": true, "braid": true, "tote": true, "detail": "full"})
	o["cols"][4] = Color(0.40, 0.26, 0.16)
	o["cols"][5] = Color(0.24, 0.30, 0.52)  # indigo cotton tote
	return o


## Mission givers. Colours: skin, top, bottom, hair, shoes, accent (slot 5).
static func giver_outfit(giver: String) -> Dictionary:
	var o := _giver_outfit(giver)
	if not o.is_empty():
		o["detail"] = "full"
	return o


static func _giver_outfit(giver: String) -> Dictionary:
	match giver:
		"Aai":       # Adi's mum: maroon saree with the pallu over the shoulder, hair in a bun
			var o := outfit(Color(0.62, 0.46, 0.37), Color(0.60, 0.16, 0.26), Color(0.60, 0.16, 0.26),
				{"face": "face_f", "kurta": true, "hem": 0.1, "sash": true, "bun": true})
			o["cols"][3] = Color(0.12, 0.10, 0.10)
			o["cols"][4] = Color(0.35, 0.22, 0.14)
			return o
		"Pandu-kaka": # tapri owner: white vest-kurta, grey hair and moustache, checked lungi
			var o := outfit(Color(0.55, 0.40, 0.31), Color(0.90, 0.88, 0.82), Color(0.36, 0.46, 0.62),
				{"face": "face_mo", "bottom_tile": "plaid", "kurta": true, "hem": 0.12})
			o["cols"][3] = Color(0.62, 0.62, 0.60)
			o["cols"][4] = Color(0.30, 0.22, 0.15)
			return o
		"Tanvi":     # creator friend: mustard top, jeans, ponytail, white sneakers
			var o := outfit(Color(0.68, 0.52, 0.43), Color(0.86, 0.70, 0.24), Color(0.30, 0.36, 0.58),
				{"face": "face_f", "bottom_tile": "denim", "braid": true, "tote": true})
			o["cols"][4] = Color(0.95, 0.95, 0.93)
			o["cols"][5] = Color(0.20, 0.20, 0.24)
			return o
		"Bhau":      # dhol pathak lead: white kurta-pyjama, saffron scarf
			var o := outfit(Color(0.52, 0.38, 0.30), Color(0.95, 0.92, 0.84), Color(0.95, 0.92, 0.84),
				{"face": "face_mo", "kurta": true, "hem": 0.5, "scarf": true})
			o["cols"][5] = Color(0.95, 0.52, 0.12)
			return o
		"ZipZap":    # delivery rider: orange tee, dark trousers, orange cap, delivery bag
			var o := outfit(Color(0.60, 0.45, 0.36), Color(0.95, 0.46, 0.12), Color(0.16, 0.16, 0.2),
				{"cap": true, "backpack": true})
			o["cols"][5] = Color(0.95, 0.46, 0.12)
			return o
	return {}


## Height of the hips above the feet at rest: put the origin this far below a seat.
func seat_height() -> float:
	return rest_heads(body_type)[1].y


static func create_adi() -> Humanoid:
	return create(0, adi_outfit())


static var _skins := {}             ## body -> Skin
static var _libraries := {}         ## body -> AnimationLibrary
static var _meshes: Array[ArrayMesh] = []
static var _mesh_body: Array[String] = []

var skeleton: Skeleton3D
var anim_tree: AnimationTree
var body_type := "male"
var _blend := 0.0
var _state := "loco"

## Poses the animation tree can switch to besides walking.
const STATES := ["loco", "ride", "sit", "drive", "wave", "talk", "ride_bike", "cower", "crouch", "strike"]
## Upper-body aim layers (combat): blended over whatever the legs do.
const AIMS := ["aim", "aim_two"]
const AIM_BONES := ["Spine", "Chest", "Neck", "Head", "L_Shoulder", "L_UpperArm", "L_LowerArm", "L_Hand",
	"R_Shoulder", "R_UpperArm", "R_LowerArm", "R_Hand"]


## Body type for an outfit: its "body" key (male, male_thin, male_heavy,
## male_strong, male_old, female, female_heavy, female_old), else male or
## female by the face tile.
static func body_of(o: Dictionary) -> String:
	if o.get("body", "") != "":
		return o["body"]
	return "female" if o.get("face", "") == "face_f" else "male"


## Standing habits: each street NPC keeps one, so a crowd reads as people.
const IDLES := ["idle", "idle_phone", "idle_hips", "idle_cross", "idle_back", "idle_shift"]


## Bone head positions for a body: the modelled body's, or the code body's.
static func rest_heads(body: String) -> Array[Vector3]:
	if PeopleMesh.available():
		return PeopleMesh.heads(body)
	var out: Array[Vector3] = []
	for b in BONES:
		out.append(b[2])
	return out


static func create(variant: int, colors_override: Variant = []) -> Humanoid:
	_ensure_shared()
	var custom: bool = (colors_override is Dictionary) or (colors_override is Array and not colors_override.is_empty())
	var spec: Dictionary = _spec(colors_override) if custom else {}
	var body: String = body_of(spec) if custom else _mesh_body[variant % VARIANTS]
	_ensure_body(body)
	var heads := rest_heads(body)
	var h := Humanoid.new()
	h.name = "Humanoid"
	h.body_type = body
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for i in BONES.size():
		sk.add_bone(BONES[i][0])
	for i in BONES.size():
		var parent: int = BONES[i][1]
		sk.set_bone_parent(i, parent)
		var local: Vector3 = heads[i] - (heads[parent] if parent >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	sk.reset_bone_poses()
	h.add_child(sk)
	h.skeleton = sk
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = _build_mesh(spec) if custom else _meshes[variant % VARIANTS]
	mi.skin = _skins[body]
	mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.add_child(mi)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	ap.add_animation_library("", _libraries[body])
	h.add_child(ap)
	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = _tree_root(IDLES[variant % IDLES.size()] if not custom else str(spec.get("idle", "idle")))
	tree.anim_player = NodePath("../AnimationPlayer")
	tree.active = true
	h.add_child(tree)
	h.anim_tree = tree
	tree.set("parameters/state/transition_request", "loco")   # no pose until a state is picked
	return h


## Locomotion blend (idle, walk, run) plus pose states behind one transition.
static func _tree_root(idle := "idle") -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	for pair in [[idle, 0.0], ["walk", 1.4], ["run", 4.5]]:
		var an := AnimationNodeAnimation.new()
		an.animation = pair[0]
		bs.add_blend_point(an, pair[1], -1, StringName(pair[0]))
	bs.min_space = 0.0
	bs.max_space = 6.0
	bt.add_node("loco", bs, Vector2(0, 0))
	var tr := AnimationNodeTransition.new()
	tr.xfade_time = 0.25
	for i in STATES.size():
		tr.add_input(STATES[i])
	bt.add_node("state", tr, Vector2(300, 0))
	bt.connect_node("state", 0, "loco")
	for i in range(1, STATES.size()):
		var an := AnimationNodeAnimation.new()
		an.animation = STATES[i]
		bt.add_node(STATES[i], an, Vector2(0, 120 * i))
		bt.connect_node("state", i, STATES[i])
	# combat: an aim pose over the spine and arms, off (0) unless a gun is up
	var aim_pick := AnimationNodeTransition.new()
	aim_pick.xfade_time = 0.15
	for a in AIMS:
		aim_pick.add_input(a)
		var an := AnimationNodeAnimation.new()
		an.animation = a
		bt.add_node(a, an, Vector2(300, 120 * (STATES.size() + AIMS.find(a))))
	bt.add_node("aim_kind", aim_pick, Vector2(500, 200))
	for i in AIMS.size():
		bt.connect_node("aim_kind", i, AIMS[i])
	var aim := AnimationNodeBlend2.new()
	aim.filter_enabled = true
	for b in AIM_BONES:
		aim.set_filter_path(NodePath("Skeleton3D:%s" % b), true)
	bt.add_node("aim_layer", aim, Vector2(650, 0))
	bt.connect_node("aim_layer", 0, "state")
	bt.connect_node("aim_layer", 1, "aim_kind")
	bt.connect_node("output", 0, "aim_layer")
	return bt


## Ground speed in m/s; picks the idle/walk/run blend.
func set_speed(v: float) -> void:
	_blend = lerpf(_blend, v, 0.25)
	anim_tree.set("parameters/loco/blend_position", _blend)


## Switch pose: "loco" (idle/walk/run by speed), "ride" (scooter or bike),
## "drive" (car seat), "sit" (sea wall, bench), "wave", "talk".
func set_state(state: String) -> void:
	if state == _state or not STATES.has(state):
		return
	_state = state
	anim_tree.set("parameters/state/transition_request", state)


func get_state() -> String:
	return _state


var _aim := 0.0
var _aim_kind := ""


## Raise a gun: kind "aim" (one hand), "aim_two" (both hands) or "" (down).
## The legs keep walking underneath.
func set_aim(kind: String, amount := 1.0) -> void:
	if kind != "" and kind != _aim_kind and AIMS.has(kind):
		_aim_kind = kind
		anim_tree.set("parameters/aim_kind/transition_request", kind)
	var a := amount if kind != "" else 0.0
	if not is_equal_approx(a, _aim):
		_aim = a
		anim_tree.set("parameters/aim_layer/blend_amount", a)


func aim_amount() -> float:
	return _aim


func set_shadows(on: bool) -> void:
	var body: MeshInstance3D = skeleton.get_node("Body")
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ensure_body(body: String) -> void:
	if _skins.has(body):
		return
	var heads := rest_heads(body)
	var skin := Skin.new()
	for i in BONES.size():
		skin.add_named_bind(BONES[i][0], Transform3D(Basis.IDENTITY, heads[i]).affine_inverse())
	_skins[body] = skin
	_libraries[body] = _build_library(heads, body)


static func _ensure_shared() -> void:
	if not _meshes.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for v in VARIANTS:
		var o := street_outfit(v, rng)
		_ensure_body(body_of(o))
		_meshes.append(_build_mesh(o))
		_mesh_body.append(body_of(o))


## One street person: body type, clothes, hair and carried things picked
## together so they fit (an old uncle in a vest and lungi, a college girl in
## kurti and jeans with a tote, a porter in a vest...).
static func street_outfit(v: int, rng: RandomNumberGenerator) -> Dictionary:
	var types := ["male", "female", "male_thin", "male_heavy", "female", "male_old", "female_heavy",
		"male_strong", "female_old", "male", "female", "male_thin"]
	var body: String = types[v % types.size()]
	var female := body.begins_with("female")
	var old := body.ends_with("_old")
	var skin: Color = SKINS[rng.randi() % SKINS.size()]
	var top: Color = TOPS[rng.randi() % TOPS.size()]
	var bottom: Color = BOTTOMS[rng.randi() % BOTTOMS.size()]
	var opts := {"body": body, "face": "face_f" if female else ("face_mo" if old or rng.randf() < 0.4 else "face_m"),
		"top_tile": "plaid" if rng.randf() < 0.35 else "cloth",
		"bottom_tile": "denim" if not old and rng.randf() < 0.35 else "cloth",
		"sleeves": "long" if rng.randf() < 0.35 else "short"}
	if female:
		var saree := old or rng.randf() < 0.35
		opts["kurta"] = true
		opts["hem"] = 0.1 if saree else rng.randf_range(0.45, 0.62)
		opts["sash"] = false   # the pallu box reads as a slab at street scale; Aai keeps hers
		opts["bun"] = old or rng.randf() < 0.4
		opts["braid"] = not opts["bun"]
		opts["tote"] = rng.randf() < 0.35
		if saree:
			bottom = top
	else:
		match body:
			"male_old":
				opts["kurta"] = rng.randf() < 0.5
				opts["hem"] = 0.5
				opts["bottom_tile"] = "plaid" if rng.randf() < 0.5 else "cloth"
				opts["cap"] = rng.randf() < 0.3
				if not opts["cap"] and rng.randf() < 0.35:
					opts["hair_style"] = "none"   # bald uncle
			"male_strong":   # porters and labourers: vest, rolled trousers, head cloth
				opts["sleeves"] = "none"
				opts["scarf"] = rng.randf() < 0.5
			"male_heavy":
				opts["kurta"] = rng.randf() < 0.3
				opts["hem"] = 0.45
			_:
				opts["backpack"] = rng.randf() < 0.35
				opts["cap"] = rng.randf() < 0.2
	var o := outfit(skin, top, bottom, opts)
	if old:
		o["cols"][3] = Color(0.66, 0.65, 0.62) if rng.randf() < 0.7 else Color(0.2, 0.18, 0.17)
	elif rng.randf() < 0.2:
		o["cols"][3] = Color(0.24, 0.15, 0.10)   # henna-brown
	o["cols"][5] = TOPS[rng.randi() % TOPS.size()].darkened(0.3)
	return o


static func _spec(spec: Variant) -> Dictionary:
	var o: Dictionary = spec if spec is Dictionary else outfit(spec[0], spec[1], spec[2])
	if spec is Array and spec.size() >= 5:
		o["cols"][3] = spec[3]
		o["cols"][4] = spec[4]
	return o


static func _build_mesh(spec: Variant) -> ArrayMesh:
	var o := _spec(spec)
	if PeopleMesh.available():
		return PeopleMesh.build(body_of(o), o)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_body(BodyBuilder.new(st, o["cols"]), o)
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, WorldMaterials.actor())
	return mesh


## One continuous smooth-skinned body (see BodyBuilder). Bones:
## 1 Hips 2 Spine 3 Chest 4 Neck 5 Head, 7-9 left arm, 11-13 right arm,
## 14-16 left leg, 17-19 right leg.
static func _build_body(bb: BodyBuilder, o: Dictionary) -> void:
	var R := BodyBuilder
	var top_t: Array = [o["top_tile"], 0.22]
	var bot_t: Array = [o["bottom_tile"], 0.3]
	var skin_t: Array = ["skin", 0.2]
	var kurta: bool = o["kurta"]
	var fem: bool = o["face"] == "face_f"
	var sh := 0.92 if fem else 1.0       # shoulder width
	var hp := 1.04 if fem else 1.0       # hip width
	# legs: ankle to hip, knee weights split so the bend stays smooth
	for s: float in [1.0, -1.0]:
		var up := 14 if s > 0 else 17
		var lo := up + 1
		var ft := up + 2
		var x := 0.1 * s
		bb.loft([
			R.ring(Vector3(x, 0.1, 0), 0.046, 0.05, {ft: 0.5, lo: 0.5}),
			R.ring(Vector3(x, 0.3, 0.005), 0.058, 0.064, {lo: 1.0}),
			R.ring(Vector3(x, 0.5, -0.005), 0.06, 0.062, {lo: 0.5, up: 0.5}),
			R.ring(Vector3(x * 0.98, 0.72, 0), 0.078, 0.08, {up: 1.0}),
			R.ring(Vector3(x * 0.9, 0.92, 0), 0.094 * hp, 0.092, {up: 0.6, 1: 0.4}),
		], [2, 2, 2, 2], [bot_t, bot_t, bot_t, bot_t])
		# shoe: toe box plus heel, flat sole
		bb.box(ft, Vector3(x, 0.05, -0.035), Vector3(0.105, 0.1, 0.25), 4, "shoe", 1.0, true)
	# torso: crotch to neck, belt line at the waist
	var torso_slots := [2, 2, 1, 1, 1, 1, 0, 0]
	if kurta:
		torso_slots = [1, 1, 1, 1, 1, 1, 0, 0]
	bb.loft([
		R.ring(Vector3(0, 0.86, 0), 0.15 * hp, 0.1, {1: 1.0}),
		R.ring(Vector3(0, 0.96, 0), 0.172 * hp, 0.112, {1: 1.0}),
		R.ring(Vector3(0, 1.05, 0), 0.158, 0.104, {1: 0.4, 2: 0.6}),
		R.ring(Vector3(0, 1.15, -0.004), 0.162 * sh, 0.11, {2: 0.5, 3: 0.5}),
		R.ring(Vector3(0, 1.3, -0.008), 0.188 * sh, 0.122, {3: 1.0}),
		R.ring(Vector3(0, 1.41, 0), 0.198 * sh, 0.112, {3: 1.0}),
		R.ring(Vector3(0, 1.47, 0.005), 0.12 * sh, 0.085, {3: 0.7, 4: 0.3}),
		R.ring(Vector3(0, 1.51, 0.008), 0.048, 0.048, {4: 1.0}),
		R.ring(Vector3(0, 1.58, 0.01), 0.045, 0.045, {4: 0.4, 5: 0.6}),
	], torso_slots, [bot_t, bot_t, top_t, top_t, top_t, top_t, skin_t, skin_t], true, false)
	if kurta:
		# kurta skirt flaring to the hem (knee for a kurta, ankle for a
		# saree or lungi), on the hips so it swings with them
		var hem: float = o["hem"]
		var long := hem < 0.4
		var rings := [R.ring(Vector3(0, hem, 0), 0.2 if long else 0.215, 0.15 if long else 0.15, {1: 0.6, 14: 0.2, 17: 0.2})]
		if long:
			rings.append(R.ring(Vector3(0, 0.45, 0), 0.19, 0.14, {1: 0.7, 14: 0.15, 17: 0.15}))
		rings.append(R.ring(Vector3(0, 0.8, 0), 0.21 * hp, 0.135, {1: 1.0}))
		rings.append(R.ring(Vector3(0, 0.98, 0), 0.196 * hp, 0.124, {1: 1.0}))
		var slot := 2 if long else 1
		var t: Array = bot_t if long else top_t
		var sl: Array = []
		var tl: Array = []
		for i in rings.size() - 1:
			sl.append(slot)
			tl.append(t)
		bb.loft(rings, sl, tl, true, false)
	if o["sash"]:
		# saree pallu: a band from the right hip over the left shoulder
		bb.box(3, Vector3(0.0, 1.22, -0.005), Vector3(0.1, 0.62, 0.27), 1, top_t[0], 0.22, false, Basis(Vector3.FORWARD, 0.62))
	if o["scarf"]:
		bb.loft([
			R.ring(Vector3(0, 1.45, 0.005), 0.1, 0.085, {3: 1.0}),
			R.ring(Vector3(0, 1.52, 0.008), 0.065, 0.065, {4: 1.0}),
		], [5, 5], [["cloth", 0.2], ["cloth", 0.2]])
		for s: float in [1.0, -1.0]:
			bb.box(3, Vector3(0.07 * s, 1.3, -0.12), Vector3(0.07, 0.3, 0.02), 5, "cloth", 0.2)
	# arms: shoulder ball to wrist, short sleeve to mid upper arm
	for s: float in [1.0, -1.0]:
		var ua := 7 if s > 0 else 11
		var la := ua + 1
		var hd := ua + 2
		bb.loft([
			R.ring(Vector3(0.17 * s * sh, 1.44, 0), 0.05, 0.055, {3: 0.5, ua: 0.5}),
			R.ring(Vector3(0.205 * s * sh, 1.4, 0), 0.06, 0.06, {ua: 1.0}),
			R.ring(Vector3(0.218 * s * sh, 1.29, 0), 0.056, 0.058, {ua: 1.0}),
			R.ring(Vector3(0.222 * s * sh, 1.28, 0), 0.043, 0.045, {ua: 1.0}),
			R.ring(Vector3(0.224 * s * sh, 1.17, 0), 0.038, 0.04, {ua: 0.5, la: 0.5}),
			R.ring(Vector3(0.224 * s * sh, 1.04, -0.004), 0.036, 0.038, {la: 1.0}),
			R.ring(Vector3(0.224 * s * sh, 0.94, -0.006), 0.027, 0.03, {la: 0.5, hd: 0.5}),
		], [1, 1, 1, 0, 0, 0], [top_t, top_t, top_t, skin_t, skin_t, skin_t])
		bb.box(hd, Vector3(0.224 * s * sh, 0.875, -0.006), Vector3(0.05, 0.11, 0.075), 0, "skin", 0.2)
	# head, painted face and hair
	bb.head(Vector3(0, 1.672, -0.008), 0.094, 0.12, 0.104, o["face"])
	# hair volume: a low cap over the crown so the silhouette is not a ball
	bb.loft([
		R.ring(Vector3(0, 1.735, 0.008), 0.099, 0.108, {5: 1.0}),
		R.ring(Vector3(0, 1.785, 0.01), 0.088, 0.098, {5: 1.0}),
		R.ring(Vector3(0, 1.81, 0.012), 0.052, 0.062, {5: 1.0}),
	], [3, 3], [["hair", 0.1], ["hair", 0.1]], false, true)
	if o["cap"]:
		bb.loft([
			R.ring(Vector3(0, 1.73, 0.0), 0.104, 0.114, {5: 1.0}),
			R.ring(Vector3(0, 1.79, 0.005), 0.09, 0.1, {5: 1.0}),
			R.ring(Vector3(0, 1.815, 0.008), 0.05, 0.06, {5: 1.0}),
		], [5, 5], [["cloth", 0.2], ["cloth", 0.2]], false, true)
		bb.box(5, Vector3(0, 1.735, -0.14), Vector3(0.17, 0.02, 0.09), 5, "cloth", 0.2)   # peak
	if o["bun"]:
		bb.loft([
			R.ring(Vector3(0, 1.66, 0.09), 0.05, 0.035, {5: 1.0}),
			R.ring(Vector3(0, 1.66, 0.14), 0.045, 0.035, {5: 1.0}),
		], [3], [["hair", 0.1]], true, true)
	if o["braid"]:
		bb.loft([
			R.ring(Vector3(0, 1.66, 0.1), 0.04, 0.035, {5: 1.0}),
			R.ring(Vector3(0, 1.48, 0.115), 0.032, 0.028, {4: 0.5, 3: 0.5}),
			R.ring(Vector3(0, 1.28, 0.125), 0.024, 0.022, {3: 1.0}),
			R.ring(Vector3(0, 1.22, 0.125), 0.012, 0.012, {3: 1.0}),
		], [3, 3, 3], [["hair", 0.1], ["hair", 0.1], ["hair", 0.1]], false, true)
	if o["backpack"]:
		for part in BACKPACK:
			bb.box(part[0], part[1], part[2], part[3], part[4], 0.2)
	if o["tote"]:
		for part in TOTE:
			bb.box(part[0], part[1], part[2], part[3], part[4], 0.2)
		bb.box(3, Vector3(-0.17, 1.3, -0.02), Vector3(0.03, 0.34, 0.03), 5, "", 0.2, false, Basis(Vector3.FORWARD, 0.5))


## Accessories for the modelled bodies, placed from that body's bone heads
## `hd`: bun, braid, cap peak, scarf, saree pallu, backpack, tote.
static func _build_extras(bb: BodyBuilder, o: Dictionary, hd: Array[Vector3]) -> void:
	var R := BodyBuilder
	var head := hd[5]
	var neck := hd[4]
	var chest := hd[3]
	if o["cap"]:
		bb.box(5, head + Vector3(0, 0.1, -0.13), Vector3(0.17, 0.018, 0.1), 5, "cloth", 0.2, false, Basis(Vector3.RIGHT, -0.12))
	if o["bun"]:
		bb.loft([
			R.ring(head + Vector3(0, 0.07, 0.08), 0.05, 0.035, {5: 1.0}),
			R.ring(head + Vector3(0, 0.07, 0.13), 0.045, 0.035, {5: 1.0}),
		], [3], [["hair", 0.1]], true, true)
	if o["braid"]:
		bb.loft([
			R.ring(head + Vector3(0, 0.05, 0.085), 0.035, 0.03, {5: 1.0}),
			R.ring(neck + Vector3(0, -0.04, 0.1), 0.03, 0.026, {4: 0.5, 3: 0.5}),
			R.ring(chest + Vector3(0, 0.02, 0.12), 0.024, 0.022, {3: 1.0}),
			R.ring(chest + Vector3(0, -0.04, 0.12), 0.012, 0.012, {3: 1.0}),
		], [3, 3, 3], [["hair", 0.1], ["hair", 0.1], ["hair", 0.1]], false, true)
	if o["scarf"]:
		bb.loft([
			R.ring(neck + Vector3(0, -0.06, 0.0), 0.1, 0.085, {3: 1.0}),
			R.ring(neck + Vector3(0, 0.0, 0.0), 0.065, 0.065, {4: 1.0}),
		], [5, 5], [["cloth", 0.2], ["cloth", 0.2]])
		for sd: float in [1.0, -1.0]:
			bb.box(3, chest + Vector3(0.07 * sd, 0.05, -0.12), Vector3(0.07, 0.3, 0.02), 5, "cloth", 0.2)
	if o["sash"]:
		# pallu: a soft band from the left shoulder across the chest
		bb.pillow(3, chest + Vector3(0.0, -0.08, -0.11), Vector3(0.13, 0.5, 0.035), 1, o["top_tile"], 0.22, 0.5, Basis(Vector3.FORWARD, 0.62))
	var lift := chest - Vector3(BONES[3][2])
	if o["backpack"]:
		# soft rucksack: a rounded body, front pocket and two straps
		bb.pillow(3, BACKPACK[0][1] + lift + Vector3(0, 0, 0.02), Vector3(0.3, 0.4, 0.17), 5, "cloth", 0.2, 0.4)
		bb.pillow(3, BACKPACK[1][1] + lift + Vector3(0, 0, 0.02), Vector3(0.22, 0.15, 0.07), 5, "cloth", 0.2, 0.5)
		for part in BACKPACK.slice(2):
			var c: Vector3 = part[1]
			bb.box(part[0], c + lift + Vector3(0, 0, -0.015), part[2], part[3], part[4], 0.2)
	if o.get("watch", false):
		# black strap watch on the left wrist
		var wr: Vector3 = hd[9]
		bb.pillow(8, wr + Vector3(0, 0.045, 0), Vector3(0.062, 0.03, 0.062), 3, "", 0.2, 0.6)
	if o["tote"]:
		# cloth bag on the right hip, strap over the right shoulder
		var hip := hd[1]
		bb.pillow(1, hip + Vector3(-0.215, -0.04, 0.02), Vector3(0.06, 0.32, 0.27), 5, "cloth", 0.2, 0.35)
		bb.box(3, chest + Vector3(-0.17, -0.02, -0.02), Vector3(0.03, 0.42, 0.03), 5, "", 0.2, false, Basis(Vector3.FORWARD, 0.18))


## Animation set for one body (hips rest height differs per body).
## Angle conventions (model faces -Z): +X on a leg or arm swings it forward,
## -X on a lower leg bends the knee, +X on a lower arm bends the elbow, -X on
## the spine leans forward, +Z on a left (+x) limb lifts it outward.
static func _build_library(heads: Array[Vector3], body := "male") -> AnimationLibrary:
	var hips: Vector3 = heads[1]
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _anim(4.0, hips, _idle))
	lib.add_animation("idle_phone", _anim(5.0, hips, _idle_phone))
	lib.add_animation("idle_hips", _anim(4.5, hips, _idle_hips))
	lib.add_animation("idle_cross", _anim(5.0, hips, _idle_cross))
	lib.add_animation("idle_back", _anim(5.5, hips, _idle_back))
	lib.add_animation("idle_shift", _anim(6.0, hips, _idle_shift))
	# each build walks its own way: old people slower and stooped, heavy
	# people with a wider sway, women with a narrower, quicker step
	var walk := [22.0, 50.0, 18.0, 14.0, -3.0, 0.025, 6.0]
	var period := 1.05
	match body:
		"male_old", "female_old":
			walk = [15.0, 34.0, 8.0, 20.0, -14.0, 0.012, 4.0]
			period = 1.3
		"male_heavy", "female_heavy":
			walk = [18.0, 40.0, 14.0, 18.0, 2.0, 0.03, 10.0]
			period = 1.15
		"female":
			walk = [20.0, 46.0, 14.0, 18.0, -2.0, 0.02, 9.0]
			period = 0.98
		"male_strong":
			walk = [24.0, 52.0, 22.0, 12.0, -6.0, 0.03, 5.0]
		"male_thin":
			walk = [24.0, 54.0, 20.0, 10.0, -5.0, 0.028, 5.0]
			period = 1.0
	lib.add_animation("walk", _anim(period, hips, _gait.bindv(walk)))
	lib.add_animation("run", _anim(0.66, hips, _gait.bind(40.0, 95.0, 42.0, 80.0, -12.0, 0.055, 9.0)))
	# angles solved for the modelled seats: scooter feet on the floorboard,
	# motorbike feet on the pegs, hands on the grips
	lib.add_animation("ride", _anim(2.0, hips, _ride.bind(86.0, -110.0, 80.0, 16.0, -20.0)))
	lib.add_animation("ride_bike", _anim(2.0, hips, _ride.bind(72.0, -104.0, 78.0, 14.0, -24.0)))
	lib.add_animation("drive", _anim(2.0, hips, _ride.bind(84.0, -28.0, 62.0, 24.0, -4.0)))
	lib.add_animation("sit", _anim(4.0, hips, _sit))
	lib.add_animation("wave", _anim(1.2, hips, _wave))
	lib.add_animation("talk", _anim(2.4, hips, _talk))
	# combat (research/weapons): aim layers, cowering, crouch (getting up), a swing
	lib.add_animation("aim", _anim(3.0, hips, _aim_one))
	lib.add_animation("aim_two", _anim(3.0, hips, _aim_both))
	lib.add_animation("cower", _anim(1.6, hips, _cower))
	lib.add_animation("crouch", _anim(2.0, hips, _crouch))
	lib.add_animation("strike", _anim(0.9, hips, _strike))
	return lib


const _ANIM_BONES := ["Hips", "Spine", "Chest", "Neck", "Head", "L_UpperArm", "R_UpperArm", "L_LowerArm", "R_LowerArm",
	"L_Hand", "R_Hand", "L_UpperLeg", "R_UpperLeg", "L_LowerLeg", "R_LowerLeg", "L_Foot", "R_Foot"]


static func _q(x: float, y := 0.0, z := 0.0) -> Quaternion:
	return Basis.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z))).get_rotation_quaternion()


## Samples `pose(phase) -> {bone: Quaternion, "_pos": hips offset}` into a
## looping animation with 16 keys.
static func _anim(period: float, hips: Vector3, pose: Callable) -> Animation:
	var a := Animation.new()
	a.length = period
	a.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	for bone in _ANIM_BONES:
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath("Skeleton3D:%s" % bone))
		tracks[bone] = t
	var pt := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pt, NodePath("Skeleton3D:Hips"))
	var keys := 16
	for k in keys + 1:
		var time := period * k / keys
		var ph := TAU * k / keys
		var p: Dictionary = pose.call(ph)
		for bone in _ANIM_BONES:
			a.rotation_track_insert_key(tracks[bone], time, p.get(bone, Quaternion.IDENTITY))
		a.position_track_insert_key(pt, time, hips + p.get("_pos", Vector3.ZERO))
	return a


static func _idle(ph: float) -> Dictionary:
	var s := sin(ph)
	var c := cos(ph)
	return {
		"_pos": Vector3(0.012 * s, -0.004 * absf(s), 0),
		"Hips": _q(0, 0, 1.6 * s),
		"Spine": _q(-1.0 + 0.6 * c, 0, -1.0 * s),
		"Chest": _q(-0.5 + 1.2 * sin(ph * 2.0), 0, -0.6 * s),
		"Head": _q(2.0 + 1.5 * sin(ph * 2.0), 9.0 * sin(ph + 0.6), 0),
		"L_UpperArm": _q(2.0, 0, 5.0 + 1.5 * c), "R_UpperArm": _q(2.0, 0, -5.0 - 1.5 * c),
		"L_LowerArm": _q(9.0 + 2.0 * s), "R_LowerArm": _q(9.0 - 2.0 * s),
		"L_UpperLeg": _q(1.0, 0, -1.6 * s), "R_UpperLeg": _q(-1.0, 0, -1.6 * s),
		"L_LowerLeg": _q(-2.0 - 2.0 * maxf(0.0, -s)), "R_LowerLeg": _q(-2.0 - 2.0 * maxf(0.0, s)),
	}


## Looking at a phone held in the right hand, thumb scrolling, weight on one leg.
static func _idle_phone(ph: float) -> Dictionary:
	var p := _idle(ph)
	var s := sin(ph * 3.0)
	p["R_UpperArm"] = _q(28.0, 0, -12.0)
	p["R_LowerArm"] = _q(95.0, 0, -20.0)
	p["R_Hand"] = _q(-20.0 + 4.0 * s, 0, 0)
	p["L_UpperArm"] = _q(6.0, 0, 6.0)
	p["Neck"] = _q(14.0, 0, 0)
	p["Head"] = _q(18.0 + 2.0 * sin(ph), 4.0 * sin(ph * 0.5), 0)
	p["Hips"] = _q(0, 0, 4.0)
	p["R_UpperLeg"] = _q(-2.0, 0, -3.0)
	p["L_LowerLeg"] = _q(-10.0)
	return p


## Hands on the hips, looking around.
static func _idle_hips(ph: float) -> Dictionary:
	var p := _idle(ph)
	p["L_UpperArm"] = _q(-12.0, 0, 38.0)
	p["R_UpperArm"] = _q(-12.0, 0, -38.0)
	p["L_LowerArm"] = _q(95.0, 0, 0)
	p["R_LowerArm"] = _q(95.0, 0, 0)
	p["Head"] = _q(0, 28.0 * sin(ph), 0)
	p["Chest"] = _q(2.0, 6.0 * sin(ph), 0)
	return p


## Arms folded across the chest, weight shifting.
static func _idle_cross(ph: float) -> Dictionary:
	var p := _idle(ph)
	p["L_UpperArm"] = _q(22.0, 0, 14.0)
	p["R_UpperArm"] = _q(22.0, 0, -14.0)
	p["L_LowerArm"] = _q(110.0, 0, 52.0)
	p["R_LowerArm"] = _q(110.0, 0, -52.0)
	p["Hips"] = _q(0, 0, 3.5 * sin(ph))
	p["Head"] = _q(-3.0, 12.0 * sin(ph * 0.5), 3.0 * sin(ph))
	return p


## Hands clasped behind the back (uncles at the sea wall).
static func _idle_back(ph: float) -> Dictionary:
	var p := _idle(ph)
	p["L_UpperArm"] = _q(-22.0, 0, 10.0)
	p["R_UpperArm"] = _q(-22.0, 0, -10.0)
	p["L_LowerArm"] = _q(40.0, 0, -40.0)
	p["R_LowerArm"] = _q(40.0, 0, 40.0)
	p["Spine"] = _q(-4.0, 0, 0)
	p["Head"] = _q(-4.0, 18.0 * sin(ph * 0.5), 0)
	return p


## Restless: weight from foot to foot, a hand rubbing the neck now and then.
static func _idle_shift(ph: float) -> Dictionary:
	var p := _idle(ph)
	var s := sin(ph)
	p["Hips"] = _q(0, 6.0 * s, 5.0 * s)
	p["L_LowerLeg"] = _q(-4.0 - 10.0 * maxf(0.0, s))
	p["R_LowerLeg"] = _q(-4.0 - 10.0 * maxf(0.0, -s))
	var lift := maxf(0.0, sin(ph * 0.5))
	p["R_UpperArm"] = _q(20.0 * lift, 0, -10.0 - 120.0 * lift)
	p["R_LowerArm"] = _q(10.0 + 120.0 * lift)
	p["Head"] = _q(8.0 * lift, -10.0 * s, 0)
	return p


## Walk and run: leg swing, knee flex in the swing phase, feet rolling,
## pelvis turn and sway, chest counter-turn, arms opposite the legs.
static func _gait(ph: float, hip: float, knee: float, arm: float, elbow: float, lean: float, bob: float, turn: float) -> Dictionary:
	var s := sin(ph)
	var c := cos(ph)
	var ul_l := hip * s + 4.0
	var ul_r := -hip * s + 4.0
	var kl := -(5.0 + knee * pow(maxf(0.0, c), 1.4))
	var kr := -(5.0 + knee * pow(maxf(0.0, -c), 1.4))
	return {
		"_pos": Vector3(0.016 * c, bob * (absf(c) - 0.6), 0),
		"Hips": _q(0, turn * s, 2.5 * c),
		"Spine": _q(lean * 0.4, -turn * 0.5 * s, -1.5 * c),
		"Chest": _q(lean * 0.6, -turn * 1.1 * s, 0),
		"Neck": _q(-lean * 0.3, turn * 0.6 * s, 0),
		"Head": _q(-lean * 0.4 + 1.5 * absf(s), turn * 0.4 * s, 0),
		"L_UpperLeg": _q(ul_l), "R_UpperLeg": _q(ul_r),
		"L_LowerLeg": _q(kl), "R_LowerLeg": _q(kr),
		"L_Foot": _q(-0.35 * (ul_l + kl) + 8.0 * maxf(0.0, -s)), "R_Foot": _q(-0.35 * (ul_r + kr) + 8.0 * maxf(0.0, s)),
		"L_UpperArm": _q(-arm * s + 2.0, 0, 5.0), "R_UpperArm": _q(arm * s + 2.0, 0, -5.0),
		"L_LowerArm": _q(elbow * (0.7 + 0.6 * maxf(0.0, -s))), "R_LowerArm": _q(elbow * (0.7 + 0.6 * maxf(0.0, s))),
		"L_Hand": _q(6.0), "R_Hand": _q(6.0),
	}


## Seated on a two-wheeler or in a car: thighs forward, shins down, hands
## forward on the bars or wheel, a small road bob.
static func _ride(ph: float, thigh: float, shin: float, arm_fwd: float, elbow: float, lean: float) -> Dictionary:
	var s := sin(ph)
	return {
		"_pos": Vector3(0, 0.006 * sin(ph * 3.0), 0),
		"Spine": _q(lean * 0.5 + 0.8 * s),
		"Chest": _q(lean * 0.5),
		"Neck": _q(-lean * 0.4),
		"Head": _q(-lean * 0.3, 6.0 * sin(ph + 1.0), 0),
		"L_UpperLeg": _q(thigh, 0, 9.0), "R_UpperLeg": _q(thigh, 0, -9.0),
		"L_LowerLeg": _q(shin), "R_LowerLeg": _q(shin),
		"L_Foot": _q(10.0), "R_Foot": _q(10.0),
		"L_UpperArm": _q(arm_fwd, 0, 6.0), "R_UpperArm": _q(arm_fwd, 0, -6.0),
		"L_LowerArm": _q(elbow), "R_LowerArm": _q(elbow),
		"L_Hand": _q(-10.0), "R_Hand": _q(-10.0),
	}


## Sitting on the sea wall, legs hanging, hands on the thighs.
static func _sit(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"Spine": _q(-5.0 + 0.6 * s),
		"Chest": _q(-3.0 + 1.0 * sin(ph * 2.0)),
		"Head": _q(3.0, 10.0 * sin(ph + 0.5), 0),
		"L_UpperLeg": _q(86.0, 0, 6.0), "R_UpperLeg": _q(86.0, 0, -6.0),
		"L_LowerLeg": _q(-78.0 + 4.0 * s), "R_LowerLeg": _q(-82.0 - 4.0 * s),
		"L_UpperArm": _q(28.0, 0, 8.0), "R_UpperArm": _q(28.0, 0, -8.0),
		"L_LowerArm": _q(42.0), "R_LowerArm": _q(42.0),
	}


## Waving with the right arm over the head, the other arm relaxed.
static func _wave(ph: float) -> Dictionary:
	var s := sin(ph)
	var p := _idle(ph * 0.3)
	p["R_UpperArm"] = _q(10.0, 0, -150.0)
	p["R_LowerArm"] = _q(20.0, 0, 28.0 * s)
	p["R_Hand"] = _q(0, 0, 10.0 * s)
	p["Chest"] = _q(0, 0, 3.0)
	p["Head"] = _q(-4.0, 0, 0)
	return p


## Talking with the hands: forearms lift and open in turn, small nods.
static func _talk(ph: float) -> Dictionary:
	var s := sin(ph)
	var s2 := sin(ph * 2.0)
	var p := _idle(ph * 0.5)
	p["L_UpperArm"] = _q(14.0 + 8.0 * maxf(0.0, s), 0, 8.0)
	p["R_UpperArm"] = _q(14.0 + 8.0 * maxf(0.0, -s), 0, -8.0)
	p["L_LowerArm"] = _q(55.0 + 25.0 * maxf(0.0, s), 0, -10.0 * s)
	p["R_LowerArm"] = _q(55.0 + 25.0 * maxf(0.0, -s), 0, -10.0 * s)
	p["Chest"] = _q(-1.0, 4.0 * s, 0)
	p["Head"] = _q(3.0 * s2, -5.0 * s, 0)
	return p


## One-handed gun up: right arm straight out at shoulder height, the left
## hand low, chest turned a little into the shot.
static func _aim_one(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"Spine": _q(-2.0, -6.0, 0), "Chest": _q(-1.0 + 0.6 * s, -10.0, 0),
		"Neck": _q(2.0, 8.0, 0), "Head": _q(3.0, 8.0, 0),
		"R_UpperArm": _q(84.0 + 0.8 * s, 0, 12.0), "R_LowerArm": _q(6.0), "R_Hand": _q(-6.0),
		"L_UpperArm": _q(18.0, 0, 6.0), "L_LowerArm": _q(30.0),
	}


## Two hands on a shotgun: stock at the right shoulder, left hand forward
## under the barrels.
static func _aim_both(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"Spine": _q(-3.0, -12.0, 0), "Chest": _q(-2.0 + 0.6 * s, -16.0, 0),
		"Neck": _q(4.0, 16.0, 0), "Head": _q(6.0, 12.0, 0),
		"R_UpperArm": _q(55.0, 0, -28.0), "R_LowerArm": _q(80.0, 0, 30.0), "R_Hand": _q(-10.0),
		"L_UpperArm": _q(72.0, 0, -22.0), "L_LowerArm": _q(28.0, 0, -10.0), "L_Hand": _q(-8.0),
	}


## Crouched low with the arms over the head (gunfire close by).
static func _cower(ph: float) -> Dictionary:
	var s := sin(ph * 2.0)
	return {
		"_pos": Vector3(0, -0.36, 0.05),
		"Spine": _q(-28.0 + 2.0 * s), "Chest": _q(-16.0 + 1.5 * s), "Head": _q(-20.0, 6.0 * sin(ph), 0),
		"L_UpperLeg": _q(78.0, 0, 8.0), "R_UpperLeg": _q(78.0, 0, -8.0),
		"L_LowerLeg": _q(-118.0), "R_LowerLeg": _q(-118.0),
		"L_Foot": _q(40.0), "R_Foot": _q(40.0),
		"L_UpperArm": _q(150.0, 0, -12.0), "R_UpperArm": _q(150.0, 0, 12.0),
		"L_LowerArm": _q(115.0 + 4.0 * s), "R_LowerArm": _q(115.0 - 4.0 * s),
	}


## One knee down, a hand on the other knee: the middle of getting up.
static func _crouch(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"_pos": Vector3(0, -0.4, 0.06),
		"Spine": _q(-22.0 + s), "Chest": _q(-10.0), "Head": _q(6.0),
		"L_UpperLeg": _q(88.0, 0, 6.0), "L_LowerLeg": _q(-96.0), "L_Foot": _q(8.0),
		"R_UpperLeg": _q(-8.0, 0, -6.0), "R_LowerLeg": _q(-118.0), "R_Foot": _q(60.0),
		"L_UpperArm": _q(40.0, 0, 6.0), "L_LowerArm": _q(36.0),
		"R_UpperArm": _q(22.0, 0, -10.0), "R_LowerArm": _q(30.0),
	}


## Overhead swing with the right arm (lathi, a slap, a punch).
static func _strike(ph: float) -> Dictionary:
	var t := fposmod(ph / TAU, 1.0)
	var swing := sin(clampf((t - 0.35) / 0.3, 0.0, 1.0) * PI * 0.5)   # wind-up, then down fast
	var p := _idle(ph)
	p["Spine"] = _q(-4.0 - 10.0 * swing, 14.0 - 28.0 * swing, 0)
	p["Chest"] = _q(-6.0 * swing, 10.0 - 20.0 * swing, 0)
	p["R_UpperArm"] = _q(150.0 - 110.0 * swing, 0, 10.0)
	p["R_LowerArm"] = _q(60.0 - 50.0 * swing)
	p["L_UpperArm"] = _q(30.0, 0, 10.0)
	p["L_LowerArm"] = _q(50.0)
	p["L_UpperLeg"] = _q(18.0, 0, 4.0)
	p["L_LowerLeg"] = _q(-16.0)
	return p
