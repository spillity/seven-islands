class_name SceneActor
extends Node3D
## One person in a scene: a Humanoid on a mark, with acting, eyelines, a walk
## to somewhere else when the scene asks, and things in their hands.
## `borrow` wraps somebody who is already in the world (Adi on his scooter, a
## friend on the back seat) and leaves where they sit alone.

var who := ""
var body: Humanoid
var act: Acting
var borrowed := false
var gone := false               ## walked off: not part of the scene any more
var face_to = null              ## what they turn their body to: Vector3 or SceneActor
var look_at_what = null         ## what their eyes follow: Vector3 or SceneActor
var rest := ""                  ## pose they go back to
var speaking := false
var mount: Node3D = null        ## the parked vehicle they are sitting on
var _seat := Vector3.ZERO
var _path_to := Vector3.INF
var _run := false
var _then_gone := false
var _props := {}
var _nod_t := 1.5
var _rng := RandomNumberGenerator.new()
var _was_state := ""


static func make(name_: String) -> SceneActor:
	var a := SceneActor.new()
	a.who = name_
	a.name = "Mark_" + name_.validate_node_name()
	a.body = SceneCast.create(name_)
	a.add_child(a.body)
	a.body.set_shadows(true)
	a._setup()
	a.rest = SceneCast.rest_pose(name_)
	a.act.pose = a.rest
	return a


static func borrow(name_: String, h: Humanoid) -> SceneActor:
	var a := SceneActor.new()
	a.who = name_
	a.name = "Seat_" + name_.validate_node_name()
	a.body = h
	a.borrowed = true
	a._setup()
	return a


func _setup() -> void:
	act = body.acting()
	act.energy = SceneCast.energy(who)
	_rng.seed = who.hash()
	_nod_t = _rng.randf_range(0.8, 2.6)


## Hands back a borrowed body exactly as it was.
func release() -> void:
	if borrowed and is_instance_valid(body):
		act.pose = ""
		act.talking = 0.0
		body.look(0.0)


## Between the eyes, in the world.
func head() -> Vector3:
	var sk := body.skeleton
	return sk.global_transform * (sk.get_bone_global_pose(5) * Vector3(0.0, 0.055, -0.06))


func chest() -> Vector3:
	var sk := body.skeleton
	return sk.global_transform * sk.get_bone_global_pose(3).origin


func forward() -> Vector3:
	var f := -body.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


func spot() -> Vector3:
	return body.global_position


func walking() -> bool:
	return _path_to != Vector3.INF


## Walk (or run) to a point; with `leave` they are gone once they get there.
func go(p: Vector3, run := false, leave := false) -> void:
	if borrowed or mount:
		return
	_path_to = p
	_run = run
	_then_gone = leave


## Sit on a vehicle of the set (SceneStage.park); null gets them off.
func sit_on(v: Node3D, seat := Vector3.ZERO, pose := "ride_bike") -> void:
	mount = v
	_path_to = Vector3.INF
	_seat = seat - Vector3(0, body.seat_height(), 0)
	body.set_state(pose if v else "loco")
	act.pose = "" if v else rest
	_follow_mount()


func _follow_mount() -> void:
	if mount:
		global_transform = Transform3D(mount.global_basis, mount.global_transform * _seat)


## Arrive at once, for a scene that is being skipped.
func finish_walk() -> void:
	if not walking():
		return
	global_position = _path_to
	_path_to = Vector3.INF
	if _then_gone:
		gone = true
		visible = false


static func _point(what: Variant) -> Variant:
	if what is SceneActor:
		return (what as SceneActor).head() if is_instance_valid(what) and not (what as SceneActor).gone else null
	return what


func tick(delta: float) -> void:
	if not is_instance_valid(body) or gone:
		return
	if mount:
		_follow_mount()
	if _props.has("r"):
		# at the ear the lit screen is against the face, not shining at us
		var screen: Node = _props.r.find_child("Screen", true, false)
		if screen:
			screen.visible = act.pose != "call"
	var turn_to = _point(face_to)
	var speed := 0.0
	if walking():
		var to := _path_to - global_position
		var left := Vector2(to.x, to.z).length()
		var top := 4.2 if _run else maxf(body.walk_pace(), 1.25)
		speed = minf(top, left * 3.0 + 0.35)
		if left < 0.06:
			global_position = _path_to
			_path_to = Vector3.INF
			speed = 0.0
			if _then_gone:
				gone = true
				visible = false
				return
		else:
			var step := to / left * minf(speed * delta, left)
			global_position += Vector3(step.x, to.y * minf(1.0, delta * 6.0), step.z)
			turn_to = global_position + Vector3(to.x, 0, to.z) / left * 3.0
	if not borrowed and mount == null:
		body.set_speed(speed)
		if turn_to != null:
			var d: Vector3 = turn_to - global_position
			d.y = 0.0
			if d.length() > 0.2:
				var off := angle_difference(rotation.y, atan2(-d.x, -d.z))
				# a small difference is for the neck, not the feet
				if speed > 0.1 or absf(off) > 0.2:
					rotation.y += clampf(off * minf(1.0, 5.0 * delta), -3.2 * delta, 3.2 * delta)
	# eyes
	var eye = _point(look_at_what)
	if eye == null:
		body.look(0.0)
	else:
		var d2: Vector3 = body.global_basis.orthonormalized().inverse() * (eye - head())
		var yaw := atan2(-d2.x, -d2.z)
		var pitch := atan2(d2.y, Vector2(d2.x, d2.z).length())
		body.look(clampf(yaw, -1.0, 1.0), clampf(pitch, -0.45, 0.4))
	# good listeners nod now and then
	if not speaking and eye != null:
		_nod_t -= delta
		if _nod_t <= 0.0:
			_nod_t = _rng.randf_range(2.6, 6.0)
			if not act.busy():
				act.act("nod" if _rng.randf() < 0.75 else "tilt")


## Put something in a hand ("" takes it away). Side "r" or "l".
func hold(what: String, side := "r") -> void:
	if _props.has(side):
		_props[side].queue_free()
		_props.erase(side)
	if what == "":
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "L_Hand" if side == "r" else "R_Hand"   # the rig's L is the person's right
	body.skeleton.add_child(at)
	at.add_child(SceneProps.make(what))
	_props[side] = at
