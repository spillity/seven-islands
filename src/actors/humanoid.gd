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

## bone index, centre, size, colour slot (0 skin, 1 top, 2 bottom, 3 hair, 4 shoes)
const PARTS := [
	[1, Vector3(0, 0.98, 0), Vector3(0.34, 0.2, 0.2), 2],
	[2, Vector3(0, 1.15, 0), Vector3(0.33, 0.2, 0.19), 1],
	[3, Vector3(0, 1.34, 0), Vector3(0.38, 0.24, 0.21), 1],
	[4, Vector3(0, 1.52, 0), Vector3(0.1, 0.08, 0.1), 0],
	[5, Vector3(0, 1.67, 0), Vector3(0.19, 0.23, 0.21), 0],
	[5, Vector3(0, 1.785, 0.01), Vector3(0.21, 0.06, 0.23), 3],
	[7, Vector3(0.22, 1.31, 0), Vector3(0.1, 0.28, 0.1), 1],
	[8, Vector3(0.22, 1.05, 0), Vector3(0.08, 0.24, 0.08), 0],
	[9, Vector3(0.22, 0.88, 0), Vector3(0.07, 0.1, 0.07), 0],
	[11, Vector3(-0.22, 1.31, 0), Vector3(0.1, 0.28, 0.1), 1],
	[12, Vector3(-0.22, 1.05, 0), Vector3(0.08, 0.24, 0.08), 0],
	[13, Vector3(-0.22, 0.88, 0), Vector3(0.07, 0.1, 0.07), 0],
	[14, Vector3(0.1, 0.72, 0), Vector3(0.14, 0.4, 0.15), 2],
	[15, Vector3(0.1, 0.3, 0), Vector3(0.12, 0.42, 0.13), 2],
	[16, Vector3(0.1, 0.04, -0.04), Vector3(0.11, 0.08, 0.24), 4],
	[17, Vector3(-0.1, 0.72, 0), Vector3(0.14, 0.4, 0.15), 2],
	[18, Vector3(-0.1, 0.3, 0), Vector3(0.12, 0.42, 0.13), 2],
	[19, Vector3(-0.1, 0.04, -0.04), Vector3(0.11, 0.08, 0.24), 4],
]

const SKINS := [Color(0.55, 0.38, 0.27), Color(0.45, 0.30, 0.22), Color(0.66, 0.48, 0.35), Color(0.38, 0.26, 0.19)]
const TOPS := [Color(0.95, 0.95, 0.92), Color(0.85, 0.25, 0.25), Color(0.2, 0.45, 0.8), Color(0.95, 0.7, 0.2),
	Color(0.3, 0.6, 0.4), Color(0.85, 0.45, 0.65), Color(0.55, 0.75, 0.9), Color(0.9, 0.55, 0.25)]
const BOTTOMS := [Color(0.2, 0.22, 0.3), Color(0.35, 0.3, 0.25), Color(0.9, 0.9, 0.85), Color(0.15, 0.15, 0.15), Color(0.5, 0.42, 0.32)]
const VARIANTS := 8

static var _skin: Skin
static var _meshes: Array[ArrayMesh] = []
static var _library: AnimationLibrary
static var _rest_global: Array[Transform3D] = []

var skeleton: Skeleton3D
var anim_tree: AnimationTree
var _blend := 0.0


static func create(variant: int, colors_override: Array = []) -> Humanoid:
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
	mi.mesh = _meshes[variant % VARIANTS] if colors_override.is_empty() else _build_mesh(colors_override)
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
		var cols := [SKINS[rng.randi() % SKINS.size()], TOPS[rng.randi() % TOPS.size()], BOTTOMS[rng.randi() % BOTTOMS.size()],
			Color(0.06, 0.05, 0.05), Color(0.25, 0.18, 0.12)]
		_meshes.append(_build_mesh(cols))
	_library = _build_library()


static func _build_mesh(cols: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in PARTS:
		var bone: int = part[0]
		var c: Vector3 = part[1]
		var s: Vector3 = part[2]
		var col: Color = cols[part[3]]
		var mb := MeshBuilder.new()
		mb.box(c, s, col, Basis.IDENTITY, false, false)
		for i in mb.indices:
			st.set_color(mb.colors[i])
			st.set_normal(mb.normals[i])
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
