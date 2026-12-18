class_name Humanoid
extends Node3D
## Greybox humanoid with a real 20-bone skeleton, a skinned mesh and an
## AnimationTree blending idle, walk and run. Built in code so the benchmark
## needs no imported assets; the final characters will come from Blender
## (Rigify) with the same bone names.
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

## bone index, centre, size, slot, atlas tile ("" = plain), options.
## Slots: 0 skin, 1 top, 2 bottom, 3 hair, 4 shoes, 5 bag.
## The model faces -Z, so "back" parts sit at +Z.
const PARTS := [
	[1, Vector3(0, 0.99, 0), Vector3(0.33, 0.17, 0.2), 2, "bottom"],
	[2, Vector3(0, 1.13, 0), Vector3(0.31, 0.16, 0.19), 1, "top"],
	[3, Vector3(0, 1.33, 0), Vector3(0.39, 0.26, 0.22), 1, "top"],
	[3, Vector3(0, 1.45, -0.02), Vector3(0.2, 0.04, 0.16), 1, "top"],      # collar
	[4, Vector3(0, 1.52, 0), Vector3(0.09, 0.09, 0.09), 0, "skin"],
	[5, Vector3(0, 1.665, 0), Vector3(0.18, 0.22, 0.2), 0, "face"],
	[5, Vector3(0, 1.79, 0.012), Vector3(0.195, 0.06, 0.215), 3, "hair"],
	[5, Vector3(0, 1.71, 0.095), Vector3(0.19, 0.16, 0.04), 3, "hair"],
	[7, Vector3(0.225, 1.38, 0), Vector3(0.105, 0.14, 0.115), 1, "top"],   # sleeve
	[7, Vector3(0.225, 1.24, 0), Vector3(0.08, 0.16, 0.085), 0, "skin"],
	[8, Vector3(0.225, 1.05, 0), Vector3(0.07, 0.24, 0.075), 0, "skin"],
	[9, Vector3(0.225, 0.885, -0.005), Vector3(0.065, 0.1, 0.045), 0, "skin"],
	[11, Vector3(-0.225, 1.38, 0), Vector3(0.105, 0.14, 0.115), 1, "top"],
	[11, Vector3(-0.225, 1.24, 0), Vector3(0.08, 0.16, 0.085), 0, "skin"],
	[12, Vector3(-0.225, 1.05, 0), Vector3(0.07, 0.24, 0.075), 0, "skin"],
	[13, Vector3(-0.225, 0.885, -0.005), Vector3(0.065, 0.1, 0.045), 0, "skin"],
	[14, Vector3(0.095, 0.71, 0), Vector3(0.135, 0.42, 0.15), 2, "bottom"],
	[15, Vector3(0.095, 0.3, 0), Vector3(0.115, 0.42, 0.125), 2, "bottom"],
	[16, Vector3(0.095, 0.045, -0.04), Vector3(0.11, 0.09, 0.25), 4, "shoe"],
	[17, Vector3(-0.095, 0.71, 0), Vector3(0.135, 0.42, 0.15), 2, "bottom"],
	[18, Vector3(-0.095, 0.3, 0), Vector3(0.115, 0.42, 0.125), 2, "bottom"],
	[19, Vector3(-0.095, 0.045, -0.04), Vector3(0.11, 0.09, 0.25), 4, "shoe"],
]
const BACKPACK := [
	[3, Vector3(0, 1.28, 0.17), Vector3(0.3, 0.38, 0.14), 5, "cloth"],
	[3, Vector3(0, 1.18, 0.25), Vector3(0.24, 0.14, 0.04), 5, "cloth"],
	[3, Vector3(0.12, 1.36, -0.1), Vector3(0.04, 0.2, 0.03), 5, ""],
	[3, Vector3(-0.12, 1.36, -0.1), Vector3(0.04, 0.2, 0.03), 5, ""],
]
const KURTA := [
	[1, Vector3(0, 0.8, 0), Vector3(0.36, 0.36, 0.22), 1, "top"],
]
const BRAID := [
	[5, Vector3(0, 1.46, 0.12), Vector3(0.055, 0.42, 0.05), 3, "hair"],
]
const TOTE := [
	[3, Vector3(-0.27, 1.05, 0.02), Vector3(0.07, 0.34, 0.3), 5, "cloth"],
]

const SKINS := [Color(0.66, 0.50, 0.42), Color(0.56, 0.42, 0.35), Color(0.74, 0.58, 0.49), Color(0.48, 0.36, 0.30)]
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
	var parts: Array = PARTS.duplicate()
	if o["kurta"]: parts.append_array(KURTA)
	if o["braid"]: parts.append_array(BRAID)
	if o["backpack"]: parts.append_array(BACKPACK)
	if o["tote"]: parts.append_array(TOTE)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flip := Basis(Vector3.UP, PI)   # MeshBuilder paints +Z; the model faces -Z
	for pi in parts.size():
		var part: Array = parts[pi]
		var bone: int = part[0]
		var slot: int = part[3]
		var kind: String = part[4]
		if pi == 0 and o["kurta"]:
			slot = 1           # the kurta covers the hips
			kind = "top"
		var col: Color = cols[slot]
		var mb := MeshBuilder.new()
		match kind:
			"face":
				mb.tile(o["face"], Vector2.ONE, Vector2.ZERO, true, true, "skin")
			"top": mb.tile(o["top_tile"], Vector2(0.22, 0.22))
			"bottom": mb.tile(o["bottom_tile"], Vector2(0.3, 0.3))
			"hair": mb.tile("hair", Vector2(0.1, 0.1))
			"skin": mb.tile("skin", Vector2(0.2, 0.2))
			"shoe": mb.tile("shoe", Vector2.ONE, Vector2.ZERO, true)
			"cloth": mb.tile("cloth", Vector2(0.2, 0.2))
		mb.box(part[1], part[2], col, flip, false, false)
		for i in mb.indices:
			st.set_color(mb.colors[i])
			st.set_normal(mb.normals[i])
			st.set_uv(mb.uvs[i])
			st.set_uv2(mb.uv2s[i])
			st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			st.add_vertex(mb.verts[i])
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, WorldMaterials.actor())
	return mesh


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
