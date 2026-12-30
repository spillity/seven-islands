class_name Companion
extends Node
## Someone who comes along on a mission: sits pillion or in the next seat
## while Adi drives, and walks beside him on foot.

var body: Humanoid
var player: Player
var busy := false              ## someone else is posing her (a reel take)


func setup(who: String, p: Player, at: Vector3) -> void:
	player = p
	process_physics_priority = 11     # after the player has been seated
	var outfit = Humanoid.giver_outfit(who)
	body = Humanoid.create(0, outfit)
	body.name = "Companion_" + who
	add_child(body)
	body.global_position = at


## Where she sits on a vehicle, relative to Adi's seat.
static func seat_offset(v: Vehicle) -> Vector3:
	if v.is_two_wheeler():
		return Vector3(0, 0.06, 0.42)
	if v.is_three_wheeler():
		return Vector3(0, 0.02, 0.85)
	return Vector3(-2.0 * absf(v.profile.seat.x), 0, 0.0)


## Friends riding along, Online: how many fit besides the driver, and where
## number `i` sits. Three on a scooter, as it should be.
static func seats(v: Vehicle) -> int:
	return 2 if v.is_two_wheeler() else maxi(v.profile.passengers, 1)


static func friend_seat(v: Vehicle, i: int) -> Vector3:
	if v.is_two_wheeler():
		return Vector3(0, 0.06, [0.40, 0.72][mini(i, 1)])
	if v.is_three_wheeler():
		return Vector3([-0.33, 0.33, 0.0][mini(i, 2)], 0.02, 0.85)
	var over := -2.0 * absf(v.profile.seat.x)
	return [Vector3(over, 0, 0), Vector3(over, 0, 0.82), Vector3(0, 0, 0.82)][mini(i, 2)]


func _physics_process(delta: float) -> void:
	if busy or player == null:
		return
	var v := player.in_vehicle
	if v:
		var seat := v.seat_transform()
		var at := seat * seat_offset(v)
		body.global_transform = Transform3D(seat.basis, at - seat.basis.y * body.seat_height())
		body.set_state("ride" if v.is_two_wheeler() else "drive")
		return
	if body.get_state() != "loco":
		body.set_state("loco")
		body.rotation = Vector3(0, body.rotation.y, 0)
	var goal := player.global_position + player.body.global_basis.x * 1.1 + player.body.global_basis.z * 0.5
	var to := goal - body.global_position
	to.y = 0.0
	var d := to.length()
	if d > 12.0:
		body.global_position = goal
		d = 0.0
	var speed := 0.0
	if d > 0.5:
		speed = clampf(d * 2.0, 0.0, 6.0)
		body.global_position += to.normalized() * minf(speed * delta, d)
		body.global_basis = body.global_basis.slerp(Basis.looking_at(to.normalized(), Vector3.UP), 0.2).orthonormalized()
	body.global_position.y = player.global_position.y
	body.set_speed(speed)
