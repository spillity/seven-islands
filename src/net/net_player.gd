class_name NetPlayer
extends AnimatableBody3D
## A friend: their body here, moved by what their own computer says.

const AIMING := 1
const AIRBORNE := 2
const DOWN := 4
const DRIVING := 8
const PASSENGER := 16
const SAFE := 32                   ## just back on their feet: nothing hurts them yet
const PUNCHING := 64

var online: Node
var id := 0
var who := ""
var body: Humanoid
var track := NetTrack.new()
var clock := NetTrack.Clock.new()
var flags := 0
var hp := 100
var kills := 0
var downs := 0
var seat := 0                      ## as a passenger: which one
var trips := 0                     ## points for being first there (Chalo)
var ride: Vehicle                  ## what they sit in, as it stands here
var heard_t := 0.0                 ## before the street takes fright at their gun again
var quiet := 0.0                   ## seconds since the last word
var big := 1.0                     ## Cheats: a giant
var dancing := false               ## and everybody dancing
var _gun := ""
var _gun_node: Node3D
var _doll: Ragdoll
var _shape: CollisionShape3D


func setup(world_online: Node, number: int, called: String, outfit: Dictionary) -> void:
	online = world_online
	id = number
	who = called
	name = "Friend%d" % number
	process_physics_priority = 11    # after the vehicles are in place
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	_shape.shape = cap
	_shape.position.y = 0.875
	add_child(_shape)
	body = Humanoid.create(0, outfit)
	body.set_shadows(true)
	add_child(body)
	visible = false                   # until we know where


func is_down() -> bool:
	return flags & DOWN != 0


func safe() -> bool:
	return flags & SAFE != 0


## By the latest word, not the smoothed picture.
func at_wheel_of(owner_id: int, number: int) -> bool:
	var s := track.newest()
	return not s.is_empty() and s.flags & DRIVING != 0 and s.ride_of == owner_id and s.ride == number


func here() -> Vector3:
	return ride.global_position if ride != null and is_instance_valid(ride) else global_position


func heard(s: Dictionary, now: float) -> void:
	clock.got(now, s.t)
	track.add(s)
	quiet = 0.0
	hp = s.hp
	kills = s.kills
	downs = s.downs


func then() -> float:
	return clock.there(Time.get_ticks_msec() / 1000.0)


func _physics_process(delta: float) -> void:
	quiet += delta
	heard_t -= delta
	var a := track.at(then())
	if a.is_empty():
		return
	var s: Dictionary = a.s
	if not visible:
		visible = true
		global_position = a.pos
		reset_physics_interpolation()
	flags = s.flags
	if is_down():
		if _doll == null or not _doll.is_simulating() and _doll.mode != Ragdoll.Mode.FROZEN:
			fall(a.vel)
		return
	if _doll != null and _doll.mode != Ragdoll.Mode.OFF:
		_get_up(a.pos)
	_hold(s.gun if flags & (DRIVING | PASSENGER) == 0 or flags & PASSENGER and flags & AIMING else "")
	ride = online.vehicle_of(s.ride_of, s.ride) if flags & (DRIVING | PASSENGER) else null
	if ride != null:
		_sit(ride, flags & PASSENGER != 0)
		if flags & PASSENGER and flags & AIMING and s.gun != "":
			body.set_aim(GunMesh.hold(s.gun))
			body.sit_and_aim(Basis(a.rot).get_euler().y - ride.global_basis.get_euler().y, s.pitch, true)
		return
	collision_layer = 4
	if not dancing and (body.get_state() != "strike" or flags & PUNCHING == 0):
		body.set_state("strike" if flags & PUNCHING else "loco")
	var far := global_position.distance_to(a.pos) > NetTrack.JUMP
	global_transform = Transform3D(Basis.IDENTITY, a.pos)
	body.basis = Basis(a.rot)
	if far:
		reset_physics_interpolation()
	var flat := Vector3(a.vel.x, 0, a.vel.z)
	var aiming := flags & AIMING != 0
	body.set_aim(GunMesh.hold(s.gun) if aiming and s.gun != "" else "")
	if aiming:
		body.aim_along(Basis(a.rot).get_euler().y, s.pitch, flat, delta)
	else:
		body.aim_done()
		body.set_speed(flat.length())
	var j := body.jumper()
	if flags & AIRBORNE:
		if not j.airborne:
			j.take_off(clampf((flat.length() - 1.0) / 3.5, 0.0, 1.0))
		j.rise = a.vel.y / Player.JUMP
	elif j.airborne:
		j.touch_down(4.0)


func _sit(v: Vehicle, beside: bool) -> void:
	var at := v.seat_transform()
	if beside:
		at.origin += at.basis * Companion.friend_seat(v, seat)
	global_transform = Transform3D(at.basis.orthonormalized(), at.origin - at.basis.y * body.seat_height())
	body.basis = Basis.IDENTITY
	body.aim_done()
	body.set_speed(0.0)
	if not beside or flags & AIMING == 0:
		body.set_aim("")
	if body.jumper().airborne:
		body.jumper().touch_down(0.0)
	var pose := v.profile.pose if v.profile.pose != "" else "drive"
	match v.kind:
		"motorbike": pose = "ride_bike"
		"scooter", "auto": pose = "ride"
	body.set_state(Player.passenger_pose(v) if beside else pose)
	# out in the open on two wheels; behind glass the car takes the bullet
	collision_layer = 4 if v.is_two_wheeler() else 0


func _hold(gun: String) -> void:
	if gun == _gun:
		return
	_gun = gun
	if _gun_node:
		_gun_node.queue_free()
		_gun_node = null
	if gun != "":
		_gun_node = GunMesh.attach(body, gun)


func grow(k: float) -> void:
	big = k
	body.skeleton.scale = Vector3.ONE * k


func fall(push: Vector3) -> void:
	flags |= DOWN
	grow(1.0)
	_hold("")
	if _doll == null:
		body.anim_tree.active = false
		body.skeleton.reset_bone_poses()
		_doll = Ragdoll.build(body)
	if _doll.is_simulating():
		return
	ride = null
	collision_layer = 0
	body.set_aim("")
	body.anim_tree.active = false
	_doll.fall(push, Vector3.UP * 20.0, "Chest")


func _get_up(at: Vector3) -> void:
	_doll._stop()
	body.anim_tree.active = true
	body.set_state("loco")
	global_position = at
	reset_physics_interpolation()


## Where their gun fires from, as it is drawn here.
func muzzle(gun: String) -> Vector3:
	if _gun_node == null or _gun != gun:
		return Vector3.INF
	body.aimer().jolt(float(WeaponDefs.get_def(gun).recoil))
	return (_gun_node.get_child(0) as Node3D).global_transform * GunMesh.muzzle(gun)


## Over the head, for the name.
func head() -> Vector3:
	if _doll != null and _doll.is_simulating():
		return _doll.hips_position() + Vector3.UP * 0.9
	return get_global_transform_interpolated().origin + Vector3.UP * (2.0 * big if ride == null else 1.5)
