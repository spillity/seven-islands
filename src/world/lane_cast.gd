class_name LaneCast
extends Node3D
## The people and vehicles of the reel's stall shot. Every spot is a reel
## pixel plus a depth (see ReelLane.at), so a pose can be checked by laying the
## render over the frame. Hands reach for reel pixels too.

const DEG := PI / 180.0

## who, reel column, metres from the camera, ground height, yaw
const PLACES := {
	"adi": [354, 4.34, 0.15, -58.0],
	"friend": [714, 4.70, 0.15, 134.0],
	"cook": [205, 6.40, 0.40, -156.0],
	"chai": [526, 6.62, 0.30, -156.0],
	"auntie": [-22, 4.75, 0.15, -78.0],
	"clerk_a": [826, 10.4, 0.0, -60.0],
	"clerk_b": [958, 8.85, 0.0, -64.0],
	"yellow": [1196, 5.0, 0.0, -92.0],
}

## Far walkers: crowd mesh, column, depth, yaw, stride phase
const FAR := [
	[0, 78, 20.0, 20.0, 0.2], [1, 268, 21.0, 25.0, 0.5], [0, 375, 19.0, 40.0, 0.8], [2, 425, 21.5, 150.0, 0.1],
	[0, 340, 24.0, 25.0, 0.4], [1, 470, 25.0, -75.0, 0.7], [0, 612, 22.0, 150.0, 0.3], [0, 682, 21.0, 15.0, 0.9],
	[3, 728, 20.5, 15.0, 0.6], [2, 200, 26.0, -30.0, 0.3], [1, 120, 25.0, 20.0, 0.6], [5, 545, 27.0, -20.0, 0.2],
]

## Under the dog: reel column and offset toward the camera.
const DOG_PAWS := [Vector2(92, -0.08), Vector2(133, -0.01), Vector2(-60, 0.04), Vector2(-90, -0.04)]


var _idle: Array = []      ## [skeleton, head bone, head rotation, chest bone, chest rotation]
var _t := 0.0


func _ready() -> void:
	name = "LaneCast"
	for who: String in PLACES:
		var d: Array = PLACES[who]
		var p := PaintedPerson.create(who)
		add_child(p)
		p.position = Vector3((d[0] - 590.0) / 2000.0 * d[1], d[2], -d[1])
		p.rotation.y = d[3] * DEG
		call("_" + who, p)
		var sk := p.skeleton
		var h := sk.find_bone("Head")
		var n := sk.find_bone("Neck")
		_idle.append([sk, h, sk.get_bone_pose_rotation(h), n, sk.get_bone_pose_rotation(n)])
	for f: Array in FAR:
		_walker("crowd%d" % f[0], f)
	_bridge_crowd()
	_vehicles()
	_contact()


## Small head movements, so nobody stands like a statue. Hands stay put.
func _process(dt: float) -> void:
	_t += dt
	for i in _idle.size():
		var d: Array = _idle[i]
		var a := _t * (0.7 + 0.13 * i) + i * 1.9
		var turn := Vector3(sin(a * 1.3) * 0.035, sin(a) * sin(a * 0.31) * 0.09, sin(a * 0.7) * 0.025)
		d[0].set_bone_pose_rotation(d[1], d[2] * Quaternion.from_euler(turn))
		d[0].set_bone_pose_rotation(d[3], d[4] * Quaternion.from_euler(turn * 0.4))


## Model-space point behind a reel pixel at depth d.
func _px(p: Node3D, x: float, y: float, d: float) -> Vector3:
	return p.transform.affine_inverse() * ReelLane.at(x, y, d)


# Humanoid's L bones sit at +X, the right-hand side of a body that faces -Z.
## Lane direction (x right, y up, z to the camera) in model space.
func _dir(p: Node3D, x: float, y: float, z: float) -> Vector3:
	return p.basis.inverse() * Vector3(x, y, z)


func _adi(p: PaintedPerson) -> void:
	p.pose({"_pos": Vector3(0, -0.012, 0), "Spine": Vector3(-3, 0, 1), "Chest": Vector3(-3, -6, 0), "Neck": Vector3(-6, 4, 0), "Head": Vector3(-3, -20, 0),
		"L_UpperLeg": Vector3(8, 0, 2), "L_LowerLeg": Vector3(-13, 0, 0), "R_UpperLeg": Vector3(-1, 0, -2), "R_LowerLeg": Vector3(-4, 0, 0), "R_Foot": Vector3(6, 0, 0)})
	p.reach("L", _px(p, 448, 1402, 4.02), _px(p, 380, 1560, 4.0), _dir(p, 0.75, 0.6, -0.1), _dir(p, -0.1, 0.2, -0.9))
	p.reach("R", _px(p, 452, 1350, 4.42), _px(p, 440, 1560, 4.6), _dir(p, 0.45, 0.85, 0), _dir(p, -0.7, 0.2, 0.6))


func _friend(p: PaintedPerson) -> void:
	p.pose({"Spine": Vector3(5, 0, 0), "Chest": Vector3(4, 0, 0), "Neck": Vector3(3, 0, 0), "Head": Vector3(9, -6, 4),
		"L_UpperLeg": Vector3(-3, 0, 3), "R_UpperLeg": Vector3(6, 0, -2), "R_LowerLeg": Vector3(-5, 0, 0)})
	p.reach("L", _px(p, 690, 1432, 4.32), _px(p, 470, 1530, 4.55), _dir(p, -0.35, 0.80, 0.1), _dir(p, 0.25, 0.1, -0.95))
	p.reach("R", _px(p, 756, 1436, 4.24), _px(p, 850, 1580, 4.5), _dir(p, -0.85, 0.3, 0.3), _dir(p, -0.3, 0.1, -0.9))


func _cook(p: PaintedPerson) -> void:
	p.pose({"Spine": Vector3(-7, 4, 0), "Chest": Vector3(-5, 4, 0), "Neck": Vector3(-6, 0, 0), "Head": Vector3(-10, 26, 0)})
	p.reach("L", _px(p, 96, 1172, 5.83), _px(p, -40, 1230, 6.1), _dir(p, 0.35, -0.35, 0.85), _dir(p, 0.2, -0.95, -0.25))
	p.reach("R", _px(p, 300, 1300, 6.45), _px(p, 340, 1250, 6.6), _dir(p, 0.1, -0.6, 0.7), _dir(p, 0, -0.7, -0.7))


func _chai(p: PaintedPerson) -> void:
	p.pose({"Spine": Vector3(-3, 0, -3), "Chest": Vector3(-3, 0, -4), "Neck": Vector3(-6, 0, 0), "Head": Vector3(-12, 4, -6)})
	p.reach("L", _px(p, 520, 1030, 6.36), _px(p, 380, 1090, 6.5), _dir(p, 0.97, 0.15, 0.1), _dir(p, 0.3, -0.5, 0.8))
	p.reach("R", _px(p, 590, 1290, 6.0), _px(p, 640, 1230, 6.4), _dir(p, 0.3, -0.6, 0.7), _dir(p, -0.8, -0.2, 0))


func _auntie(p: PaintedPerson) -> void:
	p.pose({"Chest": Vector3(-3, 0, 0), "Neck": Vector3(-5, 0, 0), "Head": Vector3(-5, 0, 0), "R_UpperLeg": Vector3(5, 0, 0)})
	p.reach("L", _px(p, 40, 1332, 4.5), _px(p, 20, 1560, 4.4), _dir(p, 0.5, 0.8, 0), _dir(p, 0.5, 0, 0.8))


func _clerk_a(p: PaintedPerson) -> void:
	_stride(p, 17.0, 1.0)
	p.pose({"Chest": Vector3(-3, 6, 0)})


func _clerk_b(p: PaintedPerson) -> void:
	_stride(p, 16.0, -1.0)
	p.reach("L", _px(p, 1020, 1352, 8.5), _px(p, 960, 1330, 8.3), _dir(p, 0.15, -1, 0), _dir(p, -0.1, 0, -1))


func _yellow(p: PaintedPerson) -> void:
	p.pose({"L_UpperLeg": Vector3(2, 0, 1), "L_LowerLeg": Vector3(-6, 0, 0), "R_UpperLeg": Vector3(14, 0, 0), "R_LowerLeg": Vector3(-6, 0, 0)})
	p.reach("L", _px(p, 1140, 1640, 4.7), _px(p, 1080, 1500, 5.0), _dir(p, 0.1, -1, 0), _dir(p, 0.3, 0, -1))


## A walking pose: `a` degrees of hip swing, `s` which leg leads.
static func _stride(p: PaintedPerson, a: float, s: float) -> void:
	p.pose({"_pos": Vector3(0, -0.035, 0), "Spine": Vector3(-3, 0, 0),
		"L_UpperLeg": Vector3(a * s, 0, 0), "L_LowerLeg": Vector3(-8.0 if s > 0 else -26.0, 0, 0), "L_Foot": Vector3(8.0 if s > 0 else -14.0, 0, 0),
		"R_UpperLeg": Vector3(-a * s * 0.8, 0, 0), "R_LowerLeg": Vector3(-26.0 if s > 0 else -8.0, 0, 0), "R_Foot": Vector3(-14.0 if s > 0 else 8.0, 0, 0),
		"L_UpperArm": Vector3(-a * s * 0.7, 0, 4), "L_LowerArm": Vector3(14, 0, 0),
		"R_UpperArm": Vector3(a * s * 0.7, 0, -4), "R_LowerArm": Vector3(14, 0, 0)})


func _walker(who: String, f: Array) -> void:
	var p := PaintedPerson.create(who)
	add_child(p)
	p.position = Vector3((f[1] - 590.0) / 2000.0 * f[2] * 0.8, 0.0, -f[2] * 0.8)
	p.rotation.y = f[3] * DEG
	_stride(p, 20.0 * sin(f[4] * TAU) + 6.0, 1.0 if f[4] > 0.4 else -1.0)


## Soft dark patches under the feet, so nobody floats. One draw for all.
func _contact() -> void:
	var spots: Array[Transform3D] = []
	for p in get_children():
		if not p is PaintedPerson:
			continue
		for side: String in ["L", "R"]:
			var sk: Skeleton3D = p.skeleton
			var f: Vector3 = p.transform * (sk.get_bone_global_pose(sk.find_bone(side + "_Foot")).origin)
			if f.y - p.position.y > 0.2:
				continue
			var b := Basis(Vector3.UP, p.rotation.y) * Basis.from_scale(Vector3(0.24, 1, 0.42))
			spots.append(Transform3D(b, Vector3(f.x, p.position.y + 0.008, f.z) - b.z * 0.12))
	for q: Vector2 in DOG_PAWS:
		var g := ReelLane.at(q.x, 2040, 3.95)
		spots.append(Transform3D(Basis.from_scale(Vector3(0.17, 1, 0.13)), Vector3(g.x, 0.158, -3.95 + q.y)))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/art/contact.gdshader")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = mat
	add_child(_many(plane, spots, "Contact"))


## One draw for many copies of a mesh, without shadows.
static func _many(mesh: Mesh, spots: Array[Transform3D], node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _bridge_crowd() -> void:
	var spots: Array = JSON.parse_string(FileAccess.get_file_as_string(PaintedMesh.DIR + "crowd.json")).bridge_crowd
	for k in 6:
		var mine: Array[Transform3D] = []
		for i in spots.size():
			if (i * 5 + i / 6) % 6 == k:
				var s: Array = spots[i]
				mine.append(Transform3D(Basis(Vector3.UP, s[3]), Vector3(s[0], s[1], s[2])))
		add_child(_many(PaintedPerson.mesh_of("crowd%d_far" % k), mine, "Bridge%d" % k))


func _vehicles() -> void:
	# the red double-decker crossing behind, and the taxi after it
	var bus := _vehicle("bus", Vector3(4.05, 0, -31.4), 43.0)
	bus.scale = Vector3.ONE * 1.06
	# the cabin's dark inside, behind the passengers
	var dark := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.1, 3.5, 8.4)
	bm.material = PaintedMesh.material("cabin")
	dark.mesh = bm
	dark.position = Vector3(0.1, 2.3, 0)
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bus.add_child(dark)
	for k in 3:                                   # passengers, three draws for all
		var seats: Array[Transform3D] = []
		for i in 16:
			if i % 3 == k:
				var at := Vector3(-0.8, (0.10 if i < 8 else 1.85) + 0.34, -3.6 + (i % 8) * 1.02 + 0.3 * sin(i * 5.0))
				seats.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.84), at))
		bus.add_child(_many(PaintedPerson.mesh_of("crowd%d_far" % (k * 2)), seats, "Seats%d" % k))
	_vehicle("taxi", Vector3(6.0, 0, -17.6), -122.0)


func _vehicle(kind: String, at: Vector3, yaw: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = kind.capitalize()
	mi.mesh = VehicleMeshes.get_mesh(kind)
	# the game's own vehicle finish, with its paint lifted for the lane's light
	var m: ShaderMaterial = mi.mesh.surface_get_material(0).duplicate()
	m.set_shader_parameter("lift", 0.85)
	m.set_shader_parameter("coat", 0.35)
	mi.set_surface_override_material(0, m)
	mi.position = at
	mi.rotation.y = yaw * DEG
	add_child(mi)
	return mi
