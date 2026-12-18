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
const VARIANTS := 8

## Outfit: skin, top, bottom, hair, shoes, bag colours plus style flags.
## `top_tile` "plaid" or "cloth", `bottom_tile` "denim" or "cloth", `face` an
## atlas face tile.
static func outfit(skin: Color, top: Color, bottom: Color, opts := {}) -> Dictionary:
	var o := {
		"cols": [skin, top, bottom, Color(0.1, 0.08, 0.08), Color(0.25, 0.18, 0.12), Color(0.12, 0.12, 0.14)],
		"top_tile": "cloth", "bottom_tile": "cloth", "face": "face_m",
		"backpack": false, "kurta": false, "braid": false, "tote": false,
		"hem": 0.6, "sash": false, "scarf": false, "cap": false, "bun": false,
	}
	o.merge(opts, true)
	return o


## Adi: teal checked shirt, rolled denim, white sneakers, black backpack.
static func adi_outfit() -> Dictionary:
	var o := outfit(Color(0.62, 0.47, 0.39), Color(0.30, 0.62, 0.62), Color(0.42, 0.50, 0.70),
		{"top_tile": "plaid", "bottom_tile": "denim", "backpack": true})
	o["cols"][4] = Color(0.95, 0.95, 0.93)
	return o


## Adi's best friend: orange kurta, white pants, braid, tote bag.
static func friend_outfit() -> Dictionary:
	var o := outfit(Color(0.60, 0.45, 0.37), Color(0.84, 0.40, 0.26), Color(0.93, 0.91, 0.85),
		{"face": "face_f", "kurta": true, "braid": true, "tote": true})
	o["cols"][4] = Color(0.40, 0.26, 0.16)
	o["cols"][5] = Color(0.88, 0.80, 0.62)
	return o


## Mission givers. Colours: skin, top, bottom, hair, shoes, accent (slot 5).
static func giver_outfit(giver: String) -> Dictionary:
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


static func create_adi() -> Humanoid:
	return create(0, adi_outfit())


static var _skin: Skin
static var _meshes: Array[ArrayMesh] = []
static var _library: AnimationLibrary
static var _rest_global: Array[Transform3D] = []

var skeleton: Skeleton3D
var anim_tree: AnimationTree
var _blend := 0.0


static func create(variant: int, colors_override: Variant = []) -> Humanoid:
	_ensure_shared()
	var h := Humanoid.new()
	h.name = "Humanoid"
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for i in BONES.size():
		sk.add_bone(BONES[i][0])
	for i in BONES.size():
		var parent: int = BONES[i][1]
		sk.set_bone_parent(i, parent)
		var local: Vector3 = BONES[i][2] - (BONES[parent][2] if parent >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	sk.reset_bone_poses()
	h.add_child(sk)
	h.skeleton = sk
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	var custom: bool = (colors_override is Dictionary) or (colors_override is Array and not colors_override.is_empty())
	mi.mesh = _build_mesh(colors_override) if custom else _meshes[variant % VARIANTS]
	mi.skin = _skin
	mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.add_child(mi)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	ap.add_animation_library("", _library)
	h.add_child(ap)
	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	var bs := AnimationNodeBlendSpace1D.new()
	for pair in [["idle", 0.0], ["walk", 1.4], ["run", 4.5]]:
		var an := AnimationNodeAnimation.new()
		an.animation = pair[0]
		bs.add_blend_point(an, pair[1], -1, StringName(pair[0]))
	bs.min_space = 0.0
	bs.max_space = 6.0
	tree.tree_root = bs
	tree.anim_player = NodePath("../AnimationPlayer")
	tree.active = true
	h.add_child(tree)
	h.anim_tree = tree
	return h


## Ground speed in m/s; picks the idle/walk/run blend.
func set_speed(v: float) -> void:
	_blend = lerpf(_blend, v, 0.25)
	anim_tree.set("parameters/blend_position", _blend)


func set_shadows(on: bool) -> void:
	var body: MeshInstance3D = skeleton.get_node("Body")
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ensure_shared() -> void:
	if _skin != null:
		return
	_rest_global.clear()
	for i in BONES.size():
		_rest_global.append(Transform3D(Basis.IDENTITY, BONES[i][2]))
	_skin = Skin.new()
	for i in BONES.size():
		_skin.add_named_bind(BONES[i][0], _rest_global[i].affine_inverse())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for v in VARIANTS:
		var female := v % 4 == 3
		var opts := {
			"top_tile": "plaid" if rng.randf() < 0.4 else "cloth",
			"bottom_tile": "denim" if rng.randf() < 0.3 else "cloth",
			"face": "face_f" if female else ("face_mo" if rng.randf() < 0.45 else "face_m"),
			"kurta": female or rng.randf() < 0.12, "braid": female, "backpack": not female and rng.randf() < 0.25,
		}
		_meshes.append(_build_mesh(outfit(SKINS[rng.randi() % SKINS.size()], TOPS[rng.randi() % TOPS.size()],
			BOTTOMS[rng.randi() % BOTTOMS.size()], opts)))
	_library = _build_library()


static func _build_mesh(spec: Variant) -> ArrayMesh:
	var o: Dictionary = spec if spec is Dictionary else outfit(spec[0], spec[1], spec[2])
	if spec is Array and spec.size() >= 5:
		o["cols"][3] = spec[3]
		o["cols"][4] = spec[4]
	var cols: Array = o["cols"]
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_body(BodyBuilder.new(st, cols), o)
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


static func _build_library() -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _cycle(2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.01))
	lib.add_animation("walk", _cycle(1.0, 28.0, 30.0, 22.0, 15.0, 3.0, 0.03))
	lib.add_animation("run", _cycle(0.62, 45.0, 75.0, 50.0, 75.0, 12.0, 0.06))
	return lib


## A looping gait. Angles in degrees: hip swing, knee bend, arm swing,
## elbow bend, forward lean; bob in metres.
static func _cycle(period: float, hip: float, knee: float, arm: float, elbow: float, lean: float, bob: float) -> Animation:
	var a := Animation.new()
	a.length = period
	a.loop_mode = Animation.LOOP_LINEAR
	var keys := 8
	var tracks := {}
	for bone in ["L_UpperLeg", "R_UpperLeg", "L_LowerLeg", "R_LowerLeg", "L_UpperArm", "R_UpperArm", "L_LowerArm", "R_LowerArm", "Chest", "Head"]:
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath("Skeleton3D:%s" % bone))
		tracks[bone] = t
	var hips_t := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(hips_t, NodePath("Skeleton3D:Hips"))
	var hips_rest: Vector3 = BONES[1][2]
	for k in keys + 1:
		var time := period * k / keys
		var ph := TAU * k / keys
		var s := sin(ph)
		var rot := func(deg: float) -> Quaternion: return Quaternion(Vector3.RIGHT, deg_to_rad(deg))
		a.rotation_track_insert_key(tracks["L_UpperLeg"], time, rot.call(hip * s))
		a.rotation_track_insert_key(tracks["R_UpperLeg"], time, rot.call(-hip * s))
		a.rotation_track_insert_key(tracks["L_LowerLeg"], time, rot.call(-knee * maxf(0.0, -cos(ph))))
		a.rotation_track_insert_key(tracks["R_LowerLeg"], time, rot.call(-knee * maxf(0.0, cos(ph))))
		a.rotation_track_insert_key(tracks["L_UpperArm"], time, rot.call(-arm * s))
		a.rotation_track_insert_key(tracks["R_UpperArm"], time, rot.call(arm * s))
		a.rotation_track_insert_key(tracks["L_LowerArm"], time, rot.call(elbow * (0.6 + 0.4 * maxf(0.0, -s))))
		a.rotation_track_insert_key(tracks["R_LowerArm"], time, rot.call(elbow * (0.6 + 0.4 * maxf(0.0, s))))
		var breathe := 2.0 * sin(ph) if hip == 0.0 else 0.0
		a.rotation_track_insert_key(tracks["Chest"], time, rot.call(lean + breathe))
		a.rotation_track_insert_key(tracks["Head"], time, rot.call(-lean * 0.5))
		a.position_track_insert_key(hips_t, time, hips_rest - Vector3(0, BONES[0][2].y, 0) + Vector3(0, bob * absf(cos(ph)), 0))
	return a
