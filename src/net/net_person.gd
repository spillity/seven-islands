class_name NetPerson
extends AnimatableBody3D
## Somebody in the street who belongs to a friend's computer.

var owner_id := 0
var slot := 0
var gen := 0
var body: Humanoid
var track := NetTrack.new()
var quiet := 0.0
var gone := 0.0                    ## > 0: hit; seconds until this body is cleared away
var _doll: Ragdoll
var _run := Vector3.ZERO


func setup(from: int, number: int, generation: int, variant: int, look: int) -> void:
	owner_id = from
	slot = number
	gen = generation
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	body = Npc.somebody(variant % Humanoid.VARIANTS, look)
	add_child(body)


func is_kid() -> bool:
	return StreetFolk.is_kid(body.outfit_worn.get("job", ""))


func follow(t: float, delta: float) -> void:
	quiet += delta
	if gone > 0.0:
		gone -= delta
		if _run != Vector3.ZERO:
			global_position += _run * delta
			body.set_speed(_run.length())
		return
	var a := track.at(t)
	if a.is_empty():
		return
	global_transform = Transform3D(Basis(a.rot), a.pos)
	body.set_speed(Vector2(a.vel.x, a.vel.z).length())


## Their computer says they were hit: down they go, or away they run.
func hit(how: int, push: Vector3) -> void:
	if gone > 0.0:
		return
	collision_layer = 0
	if how == 0:
		_run = Vector3(push.x, 0, push.z).normalized() * Victim.RUN
		if _run != Vector3.ZERO:
			global_basis = Basis.looking_at(_run, Vector3.UP)
		gone = 5.0
		return
	gone = 14.0
	body.anim_tree.active = false
	body.skeleton.reset_bone_poses()
	_doll = Ragdoll.build(body)
	_doll.fall(push, Vector3.UP * 20.0, "Chest")
