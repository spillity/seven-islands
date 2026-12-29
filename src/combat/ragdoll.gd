class_name Ragdoll
extends PhysicalBoneSimulator3D
## Physical bones for a Humanoid's 20-bone skeleton: 12 capsule bodies
## (hips, spine, chest, head, upper and lower arms and legs) joined with
## cone-twist joints and hinge knees and elbows. Hands, feet, neck and
## shoulders ride along with their parents.
##
## How a fall reads as "GTA 6", cheaply (research/weapons section 2):
## - stumble(): only the spine, chest, head and arms go loose for a moment
##   over the walking legs, at part influence, then blend back;
## - fall(): everything goes loose, keeps the body's momentum, takes the
##   bullet's shove, and the forearms are pushed out ahead to brace;
## - writhe(): while downed, small clamped twitches in the limbs;
## - freeze(): a settled body is copied into a static pose and the physics
##   bodies switch off, so only a few ragdolls ever simulate at once.
##
## The simulator is inactive (no CPU) until one of these is called.

const LAYER := 256                 ## physics layer of ragdoll bones (shots hit them)
const MASK := 1 | 2 | 8            ## world, traffic, player vehicles

## bone, child bone the capsule reaches to (or a length), radius, mass kg, joint
const PARTS := [
	["Hips", "Spine", 0.14, 10.0, "cone"],
	["Spine", "Chest", 0.13, 8.0, "cone"],
	["Chest", "Neck", 0.15, 12.0, "cone"],
	["Head", 0.24, 0.105, 5.0, "cone"],
	["L_UpperArm", "L_LowerArm", 0.05, 2.2, "cone"],
	["L_LowerArm", "L_Hand", 0.045, 1.4, "hinge_arm"],
	["R_UpperArm", "R_LowerArm", 0.05, 2.2, "cone"],
	["R_LowerArm", "R_Hand", 0.045, 1.4, "hinge_arm"],
	["L_UpperLeg", "L_LowerLeg", 0.07, 7.5, "cone_leg"],
	["L_LowerLeg", "L_Foot", 0.055, 3.8, "hinge_leg"],
	["R_UpperLeg", "R_LowerLeg", 0.07, 7.5, "cone_leg"],
	["R_LowerLeg", "R_Foot", 0.055, 3.8, "hinge_leg"],
]
const UPPER := ["Spine", "Chest", "Head", "L_UpperArm", "L_LowerArm", "R_UpperArm", "R_LowerArm"]

enum Mode { OFF, STUMBLE, LIMP, FROZEN }

var mode := Mode.OFF
var bones: Array[PhysicalBone3D] = []
var _by_name := {}
var _skel: Skeleton3D
var _infl_from := 0.0
var _infl_to := 0.0
var _infl_t := 0.0
var _infl_len := 0.0
var _stumble_t := 0.0
var _pending_vel := Vector3.ZERO
var _pending_imp := Vector3.ZERO
var _pending_at := Vector3.ZERO
var _pending_bone := ""
var _pending := 0                  ## physics frames until the momentum is applied
var _still_t := 0.0
var _rng := RandomNumberGenerator.new()
var limp_t := 0.0                  ## seconds since fall()


## Adds a ragdoll under `h`'s skeleton. Bodies are built from the rest
## pose, so call it before any animation plays (or with the tree reset).
static func build(h: Humanoid) -> Ragdoll:
	var r := Ragdoll.new()
	r.name = "Ragdoll"
	r._skel = h.skeleton
	r.active = false
	r.influence = 0.0
	h.skeleton.add_child(r)
	var heads := Humanoid.rest_heads(h.body_type)
	var idx := {}
	for i in Humanoid.BONES.size():
		idx[Humanoid.BONES[i][0]] = i
	for p in PARTS:
		var bi: int = idx[p[0]]
		var head: Vector3 = heads[bi]
		var dir: Vector3
		if p[1] is String:
			dir = heads[idx[p[1]]] - head
			if p[0].ends_with("LowerArm"):
				dir *= 1.35            # past the wrist, to cover the hand
		else:
			dir = Vector3(0, float(p[1]), 0)
		var length := dir.length()
		var radius: float = p[2]
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + p[0]
		pb.bone_name = p[0]
		var q := Quaternion(Vector3.UP, dir / length)
		var body_basis := Basis(q)
		pb.body_offset = Transform3D(body_basis, dir * 0.5)
		pb.mass = p[3]
		pb.friction = 0.8
		pb.bounce = 0.0
		pb.linear_damp = 0.15
		pb.angular_damp = 1.2
		pb.collision_layer = LAYER
		pb.collision_mask = MASK
		pb.set_meta("bone", p[0])
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length + radius * 0.6, radius * 2.05)
		cs.shape = cap
		pb.add_child(cs)
		# the joint sits at the bone's head, in body space
		var inv := pb.body_offset.affine_inverse()
		var jb: Basis
		match p[4]:
			"hinge_arm", "hinge_leg":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
				jb = Basis(Vector3.UP, PI * 0.5)        # hinge (joint Z) on the bone's X
			_:
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				jb = Basis(Vector3(0, 0, 1), PI * 0.5)  # twist (joint X) along the bone
		var jbody := inv.basis * jb
		pb.joint_offset = Transform3D(Basis.IDENTITY, inv.origin)
		pb.joint_rotation = jbody.get_euler()
		match p[4]:
			"cone":
				pb.set("joint_constraints/swing_span", 40.0 if p[0] in ["Spine", "Chest"] else 55.0)
				pb.set("joint_constraints/twist_span", 25.0)
			"cone_leg":
				pb.set("joint_constraints/swing_span", 50.0)
				pb.set("joint_constraints/twist_span", 15.0)
			"hinge_arm":
				pb.set("joint_constraints/angular_limit_enabled", true)
				pb.set("joint_constraints/angular_limit_lower", -5.0)
				pb.set("joint_constraints/angular_limit_upper", 135.0)
			"hinge_leg":
				pb.set("joint_constraints/angular_limit_enabled", true)
				pb.set("joint_constraints/angular_limit_lower", -140.0)
				pb.set("joint_constraints/angular_limit_upper", 3.0)
		r.add_child(pb)
		# a fast limb went half through the road and stayed there
		PhysicsServer3D.body_set_enable_continuous_collision_detection(pb.get_rid(), true)
		r.bones.append(pb)
		r._by_name[p[0]] = pb
	# parts of one body never collide with each other
	for a in r.bones:
		for b in r.bones:
			if a != b:
				a.add_collision_exception_with(b)
	return r


func _ready() -> void:
	_rng.seed = get_instance_id()


func bone(name_: String) -> PhysicalBone3D:
	return _by_name.get(name_)


func is_simulating() -> bool:
	return mode == Mode.STUMBLE or mode == Mode.LIMP


## Upper body goes loose for `time` seconds over the animated legs.
func stumble(impulse: Vector3, at_bone := "Chest", time := 0.55) -> void:
	if mode == Mode.LIMP or mode == Mode.FROZEN:
		return
	_wake()
	var names: Array[StringName] = []
	for b in UPPER:
		names.append(StringName(b))
	physical_bones_start_simulation(names)
	mode = Mode.STUMBLE
	_stumble_t = time
	_ramp(influence, 0.75, 0.08)
	_queue_push(Vector3.ZERO, impulse, at_bone)


## Everything goes loose: keeps `vel` (the body's momentum), takes
## `impulse` on `at_bone`, braces the forearms ahead of the fall.
func fall(vel: Vector3, impulse: Vector3, at_bone := "Chest") -> void:
	_wake()
	physical_bones_start_simulation()
	mode = Mode.LIMP
	limp_t = 0.0
	_still_t = 0.0
	_ramp(influence, 1.0, 0.12)
	_queue_push(vel, impulse, at_bone)


## Called while downed: small twitches, a hand reaching, a knee drawn up.
func writhe(strength := 1.0) -> void:
	if mode != Mode.LIMP or bones.is_empty():
		return
	var limbs := ["L_LowerArm", "R_LowerArm", "L_LowerLeg", "R_LowerLeg", "Head"]
	var b := bone(limbs[_rng.randi() % limbs.size()])
	var kick := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.6, 1.4), _rng.randf_range(-1, 1)).normalized()
	b.apply_central_impulse(kick * b.mass * 0.9 * strength)
	bone("Chest").apply_central_impulse(Vector3.UP * 2.2 * strength)


## Blend back toward the animation (getting up), then switch off.
func recover(time := 0.45) -> void:
	if mode == Mode.OFF:
		return
	if mode == Mode.FROZEN:
		_stop()
		return
	_ramp(influence, 0.0, time)


## Copy the current physics pose into the skeleton and stop simulating.
## The body stays exactly where it lies at no cost. Needs the animation
## tree off (the caller does that), or the next frame would overwrite it.
func freeze() -> void:
	if mode != Mode.LIMP:
		return
	var n := Humanoid.BONES.size()
	var g: Array[Transform3D] = []
	g.resize(n)
	var inv_sk := _skel.global_transform.affine_inverse()
	for i in n:
		var bn: String = Humanoid.BONES[i][0]
		var parent: int = Humanoid.BONES[i][1]
		var pb: PhysicalBone3D = _by_name.get(bn)
		var local := Transform3D(Basis(_skel.get_bone_pose_rotation(i)), _skel.get_bone_pose_position(i))
		if pb != null:
			g[i] = inv_sk * pb.global_transform * pb.body_offset.affine_inverse()
		elif parent >= 0:
			g[i] = g[parent] * local
		else:
			g[i] = local
	for i in n:
		var parent: int = Humanoid.BONES[i][1]
		var l := g[i] if parent < 0 else g[parent].affine_inverse() * g[i]
		_skel.set_bone_pose_position(i, l.origin)
		_skel.set_bone_pose_rotation(i, l.basis.orthonormalized().get_rotation_quaternion())
	physical_bones_stop_simulation()
	influence = 0.0
	active = false
	mode = Mode.FROZEN


## Speed of the hips body (0 when not simulating).
func hips_speed() -> float:
	var h := bone("Hips")
	return h.linear_velocity.length() if h and mode == Mode.LIMP else 0.0


## Where the hips are now, in world space.
func hips_position() -> Vector3:
	var h := bone("Hips")
	if h and mode == Mode.LIMP:
		return h.global_position
	return _skel.to_global(_skel.get_bone_global_pose(1).origin)


## True when lying face up (chest's forward points at the sky).
func face_up() -> bool:
	var c := bone("Chest")
	if c == null:
		return true
	var fwd := -(c.global_transform.basis * c.body_offset.basis.inverse()).z
	return fwd.y > 0.0


## Seconds the body has lain still (LIMP only).
func still_time() -> float:
	return _still_t


func _wake() -> void:
	# The bodies only follow the skeleton once it has drawn a frame. A man
	# taken from the pool and hit at once still has them where he last lay,
	# and joints strung between there and here stretch him across the sky.
	if mode == Mode.OFF or mode == Mode.FROZEN:
		_to_pose()
	active = true
	if mode == Mode.FROZEN or mode == Mode.OFF:
		influence = 0.0


## Stands every body on its bone, at rest.
func _to_pose() -> void:
	var xf := _skel.global_transform
	for b in bones:
		var at := xf * _skel.get_bone_global_pose(_skel.find_bone(b.bone_name)) * b.body_offset
		b.global_transform = at
		PhysicsServer3D.body_set_state(b.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO


func _ramp(from: float, to: float, time: float) -> void:
	_infl_from = from
	_infl_to = to
	_infl_t = 0.0
	_infl_len = maxf(time, 0.001)


func _queue_push(vel: Vector3, imp: Vector3, at_bone: String) -> void:
	_pending_vel = vel
	_pending_imp = imp
	_pending_bone = at_bone
	_pending = 2                   # let the bodies take the animated pose first


func _physics_process(delta: float) -> void:
	if mode == Mode.OFF or mode == Mode.FROZEN:
		return
	if _pending > 0:
		_pending -= 1
		if _pending == 0:
			for b in bones:
				if mode == Mode.LIMP or UPPER.has(b.bone_name):
					b.linear_velocity = _pending_vel
			var hb := bone(_pending_bone)
			if hb == null:
				hb = bone("Chest")
			hb.apply_central_impulse(_pending_imp)
			if mode == Mode.LIMP:
				# brace: forearms thrown ahead of the fall, a little up
				var ahead := (_pending_vel + _pending_imp * 0.3)
				ahead.y = 0.0
				if ahead.length() > 0.1:
					ahead = ahead.normalized()
					for a in ["L_LowerArm", "R_LowerArm"]:
						bone(a).apply_central_impulse((ahead * 2.2 + Vector3.UP * 0.8) * bone(a).mass)
	if mode == Mode.LIMP:
		limp_t += delta
		if hips_speed() < 0.25 and limp_t > 0.6:
			_still_t += delta
		else:
			_still_t = 0.0


func _process(delta: float) -> void:
	if _infl_len > 0.0:
		_infl_t += delta
		var t := clampf(_infl_t / _infl_len, 0.0, 1.0)
		influence = lerpf(_infl_from, _infl_to, t * t * (3.0 - 2.0 * t))
		if t >= 1.0:
			_infl_len = 0.0
			if _infl_to <= 0.0:
				_stop()
	if mode == Mode.STUMBLE:
		_stumble_t -= delta
		if _stumble_t <= 0.0 and _infl_len == 0.0 and _infl_to > 0.0:
			_ramp(influence, 0.0, 0.35)


func _stop() -> void:
	physical_bones_stop_simulation()
	influence = 0.0
	active = false
	mode = Mode.OFF
	_infl_len = 0.0
	_infl_to = 0.0
