class_name PaintedPerson
extends Node3D
## A person of the painted cast (tools/art/reel/cast.py) on Humanoid's
## 20-bone skeleton. Poses are set in code: joint angles as in Humanoid
## (degrees, model faces -Z), plus arms that reach for a point.

const CAST := "cast/"
const FAR_M := 8.5       ## metres from the camera where the one-surface body takes over

const CROWD_MID_M := 10.0 ## where the crowd behind the stall goes to a lighter body
const CROWD_FAR_M := 30.0 ## where the crowd behind the stall goes to its simplest body

static var _skins := {}

var skeleton: Skeleton3D
var heads: Array[Vector3] = []
var _leg := false      ## knees point forward, elbows back


static func mesh_of(who: String) -> ArrayMesh:
	return PaintedMesh.build(CAST + who)


static func heads_of(who: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.assign(mesh_of(who).get_meta("heads"))
	return out


static func create(who: String) -> PaintedPerson:
	var p := PaintedPerson.new()
	p.name = who.capitalize()
	p.heads = heads_of(who)
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for i in Humanoid.BONES.size():
		sk.add_bone(Humanoid.BONES[i][0])
	var skin := Skin.new()
	for i in Humanoid.BONES.size():
		var parent: int = Humanoid.BONES[i][1]
		sk.set_bone_parent(i, parent)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, p.heads[i] - (p.heads[parent] if parent >= 0 else Vector3.ZERO)))
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -p.heads[i]))
	sk.reset_bone_poses()
	p.add_child(sk)
	p.skeleton = sk
	var dress := func(mi: MeshInstance3D) -> void:
		mi.skin = skin
		mi.skeleton = NodePath("..")
	if who.begins_with("crowd"):         # stands far off on a contact patch, casts no shadow
		var one := PaintedMesh.instance(CAST + who, "Body")
		sk.add_child(one)
		dress.call(one)
		one.visibility_range_end = CROWD_MID_M
		for lv: Array in [["_mid", CROWD_MID_M, CROWD_FAR_M], ["_far", CROWD_FAR_M, 0.0]]:
			var small := PaintedMesh.instance(CAST + who + lv[0], "Body" + lv[0])
			sk.add_child(small)
			dress.call(small)
			small.visibility_range_begin = lv[1]
			small.visibility_range_end = lv[2]
		return p
	var body := PaintedMesh.place(sk, CAST + who, "Body", dress)
	body.visibility_range_end = FAR_M
	var far := PaintedMesh.instance(CAST + who + "_far", "Far")
	sk.add_child(far)
	dress.call(far)
	far.visibility_range_begin = FAR_M
	return p


## Joint angles in degrees: {"Spine": Vector3(x, y, z), ...}; "_pos" moves the hips.
func pose(p: Dictionary) -> void:
	for b: String in p:
		if b == "_pos":
			skeleton.set_bone_pose_position(1, heads[1] - heads[0] + p[b])
			continue
		var e: Vector3 = p[b]
		skeleton.set_bone_pose_rotation(skeleton.find_bone(b), Basis.from_euler(e * (PI / 180.0)).get_rotation_quaternion())


## Two-bone reach: side "L" or "R", `to` and `pole` in model space (the pole
## is where the elbow points). `fingers` and `palm` are model-space directions
## for the hand; left out, the hand follows the forearm.
func reach(side: String, to: Vector3, pole: Vector3, fingers := Vector3.ZERO, palm := Vector3.ZERO) -> void:
	_two_bone(side + "_UpperArm", side + "_LowerArm", side + "_Hand", to, pole, Vector3.ZERO)
	if fingers == Vector3.ZERO:
		return
	var inward := Vector3(-1, 0, 0) if side == "L" else Vector3(1, 0, 0)
	var y1 := -fingers.normalized()
	var z1 := (palm - y1 * palm.dot(y1)).normalized()
	var g := Basis(y1.cross(z1), y1, z1) * Basis(Vector3.UP.cross(inward), Vector3.UP, inward).transposed()
	var arm := skeleton.get_bone_global_pose(skeleton.find_bone(side + "_LowerArm")).basis
	skeleton.set_bone_pose_rotation(skeleton.find_bone(side + "_Hand"), (arm.inverse() * g).get_rotation_quaternion())


## Same for a leg: foot at `to`, knee toward `pole`.
func step(side: String, to: Vector3, pole := Vector3(0, 0.5, -2.0), foot := Vector3.ZERO) -> void:
	_two_bone(side + "_UpperLeg", side + "_LowerLeg", side + "_Foot", to, pole, foot, true)


func _two_bone(a: String, b: String, c: String, to: Vector3, pole: Vector3, end: Vector3, level := false) -> void:
	_leg = level
	var ia := skeleton.find_bone(a)
	var ib := skeleton.find_bone(b)
	var ic := skeleton.find_bone(c)
	var par := skeleton.get_bone_global_pose(skeleton.get_bone_parent(ia))
	var root := par * skeleton.get_bone_rest(ia).origin
	var ra := heads[ib] - heads[ia]
	var rb := heads[ic] - heads[ib]
	var la := ra.length()
	var lb := rb.length()
	var d := to - root
	var dl := clampf(d.length(), absf(la - lb) + 0.01, (la + lb) * 0.998)
	var dir := d.normalized()
	var side_v := pole - root
	side_v = (side_v - dir * side_v.dot(dir)).normalized()
	var ca := clampf((la * la + dl * dl - lb * lb) / (2.0 * la * dl), -1.0, 1.0)
	var elbow := root + dir * (la * ca) + side_v * (la * sqrt(1.0 - ca * ca))
	var tip := root + dir * dl
	# the elbow hinge: keep the limb's rest plane turned toward the pole
	var ga := _aim(ra, elbow - root, side_v)
	var gb := _aim(rb, tip - elbow, side_v)
	skeleton.set_bone_pose_rotation(ia, (par.basis.inverse() * ga).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(ib, (ga.inverse() * gb).get_rotation_quaternion())
	var e := Basis.from_euler(end * (PI / 180.0))
	skeleton.set_bone_pose_rotation(ic, ((gb.inverse() * e) if level else e).get_rotation_quaternion())


## Rotation taking the rest direction to `dir`, rolled so the rest "back"
## (+Z, where an elbow points) or front (a knee) follows the pole.
func _aim(rest: Vector3, dir: Vector3, side_v: Vector3) -> Basis:
	var y0 := rest.normalized()
	var z0 := (Vector3(0, 0, 1) - y0 * y0.z).normalized()
	var y1 := dir.normalized()
	var zt := -side_v if _leg else side_v
	var z1 := zt - y1 * zt.dot(y1)
	if z1.length() < 0.05:
		z1 = Vector3(0, 0, 1) - y1 * y1.z
	z1 = z1.normalized()
	var b0 := Basis(y0.cross(z0), y0, z0)
	var b1 := Basis(y1.cross(z1), y1, z1)
	return b1 * b0.transposed()

