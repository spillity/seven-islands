class_name Victim
extends CharacterBody3D
## A person who can be hurt: a street walker or smart NPC "promoted" when
## shot (Combat hides the original and puts one of these in its place), or
## a mission goon or armed cop. Full Humanoid rig plus a Ragdoll.
##
## Life: ALIVE (walking, fleeing, cowering, or HOSTILE fighting), a
## stumble when hit but still standing, DOWNED under 25 HP (on the ground,
## writhing, then getting up and limping off, or bleeding out), DEAD (a
## ragdoll that keeps its momentum, then frozen in place). Combat owns the
## pool, caps and timing; this script only moves the one body.

enum Life { ALIVE, DOWNED, GETUP, DEAD }
enum Mind { WALK, FLEE, COWER, HOSTILE, RETURN }

const LAYER := 128
const RUN := 4.6
const LIMP := 1.2
const DOWNED_HP := 25.0

signal died(v: Victim)
signal downed(v: Victim)

var body: Humanoid
var ragdoll: Ragdoll
var _reeled := false
var _reel := Vector3.ZERO        ## m/s he is still stumbling along at
var life := Life.ALIVE
var mind := Mind.WALK
var hp := 100.0
var kind := "civilian"             ## civilian, goon_melee, goon_gun, constable, cop, encounter
var armed := ""                    ## gun id a hostile carries ("" = lathi or nothing)
var variant := 0
var in_use := false
var age := 0.0                     ## seconds since spawned or since it died
var limping := false
var threat := Vector3.ZERO         ## where the danger is (flee away from it)
var goal := Vector3.ZERO           ## hostile: Adi's position
var gun_cool := 0.0
var strike_cool := 0.0
var sees_target := false
var pace := 0.0                    ## constable: how fast he runs now (PoliceChase)
var wind := 0.0                    ## constable: seconds of sprint left; below 0 he gets it back
var goal_until := 0.0              ## constable: looks somewhere else after this age
var _stands_for: Humanoid          ## someone of the story, unseen until this body is back in his place
var _paused: Node                  ## his walk, waiting for him
var _downed_t := 0.0
var _writhe_t := 0.0
var _getup_t := 0.0
var _will_rise := false
var _flee_t := 0.0
var _rng := RandomNumberGenerator.new()
var _gun_mesh: Node3D
var _fall_vel := Vector3.ZERO
var _stuck_t := 0.0
var _detour_t := 0.0
var _detour_side := 1.0


func setup(v: int, outfit := {}) -> void:
	variant = v
	name = "Victim%d" % get_instance_id()
	_rng.seed = get_instance_id()
	collision_layer = LAYER
	collision_mask = 1
	var cs := CollisionShape3D.new()
	cs.name = "Capsule"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	add_child(cs)
	body = Humanoid.create(v, outfit) if not outfit.is_empty() else Humanoid.create(v)
	add_child(body)
	ragdoll = Ragdoll.build(body)


func is_hostile() -> bool:
	return kind != "civilian"


func is_police() -> bool:
	return kind in ["constable", "cop", "encounter"]


func is_alive() -> bool:
	return life == Life.ALIVE or life == Life.GETUP


## Out of the fight: down, dead, or a civilian.
func is_out() -> bool:
	return life == Life.DOWNED or life == Life.DEAD


## Puts this body in the world at `xf`, standing and fresh.
func spawn(xf: Transform3D, as_kind := "civilian", gun := "") -> void:
	in_use = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	kind = as_kind
	armed = gun
	hp = 100.0 if kind != "encounter" else 140.0
	life = Life.ALIVE
	mind = Mind.HOSTILE if is_hostile() else Mind.WALK
	limping = false
	_reel = Vector3.ZERO
	age = 0.0
	_flee_t = 0.0
	velocity = Vector3.ZERO
	collision_layer = LAYER
	global_transform = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin)
	body.anim_tree.active = true
	body.set_state("loco")
	body.set_aim("")
	body.set_speed(0.0)
	if ragdoll.mode != Ragdoll.Mode.OFF:
		ragdoll.recover(0.0)
		ragdoll._stop()
	_set_gun_mesh(gun)
	reset_physics_interpolation()


## Takes the fall for someone the story needs. No blow does lasting harm:
## this body gets up, walks back to him, and he carries on.
func stand_in_for(h: Humanoid) -> void:
	_stands_for = h
	h.skeleton.visible = false
	var p := h.get_parent()
	if p is ChaseRunner or p is TailTarget:
		_paused = p
		p.set_physics_process(false)


func is_stand_in() -> bool:
	return _stands_for != null


## He is back where he was: Combat retires this body.
func is_home() -> bool:
	if not is_instance_valid(_stands_for):
		return true
	if not _stands_for.is_visible_in_tree():
		return true
	return age > 1.5 and life == Life.ALIVE and _flat_to_home().length() < 0.35 or age > 25.0


func _flat_to_home() -> Vector3:
	var to := _stands_for.global_position - global_position
	to.y = 0.0
	return to


func _hand_back() -> void:
	if is_instance_valid(_stands_for):
		_stands_for.skeleton.visible = true
	if is_instance_valid(_paused):
		_paused.set_physics_process(true)
	_stands_for = null
	_paused = null


## Back to the pool: hidden, no processing, no physics.
func retire() -> void:
	_hand_back()
	in_use = false
	visible = false
	if ragdoll.mode != Ragdoll.Mode.OFF:
		ragdoll._stop()
	body.anim_tree.active = false
	collision_layer = 0
	global_position = Vector3(0, -200, 0)
	process_mode = Node.PROCESS_MODE_DISABLED


func flee_from(p: Vector3, seconds := 8.0) -> void:
	if not is_alive() or is_hostile() or is_stand_in():
		return
	threat = p
	_flee_t = seconds
	mind = Mind.COWER if global_position.distance_to(p) < 6.0 and _rng.randf() < 0.4 else Mind.FLEE


## A hit: `dmg` HP, shove `impulse` (kg·m/s) on `bone`. Returns "hurt",
## "downed", "dead" or "" (already dead and frozen).
func hit(dmg: float, impulse: Vector3, bone := "Chest", from := Vector3.ZERO) -> String:
	if life == Life.DEAD and ragdoll.mode == Ragdoll.Mode.FROZEN:
		return ""
	hp -= dmg
	if is_stand_in():
		mind = Mind.RETURN
		if hp <= DOWNED_HP + 5.0:
			knock_down(0.0, impulse, from)
			return "downed"
	threat = from
	if life == Life.DEAD:
		if ragdoll.bone(bone):
			ragdoll.bone(bone).apply_central_impulse(impulse)
		return "dead"
	if hp <= 0.0:
		_die(impulse, bone)
		return "dead"
	if life == Life.DOWNED:
		if ragdoll.bone(bone):
			ragdoll.bone(bone).apply_central_impulse(impulse * 0.6)
		return "downed"
	if hp <= DOWNED_HP:
		_go_down(impulse, bone)
		return "downed"
	# still standing: the upper body takes the shot, then runs (or fights on)
	ragdoll.stumble(impulse * 0.5, bone)
	if bone.contains("Leg"):
		limping = true
	if not is_hostile():
		flee_from(from, 12.0)
	return "hurt"


## Bumped, not run over: he is thrown a few steps and keeps his feet.
func reel(push: Vector3) -> void:
	_reel = Vector3(push.x, 0.0, push.z)
	body.acting().act("recoil")
	if not is_hostile():
		mind = Mind.FLEE
		_flee_t = 5.0


func is_reeling() -> bool:
	return _reel.length() > 0.4


## Hit by a vehicle at any speed: always off their feet. A light knock gets up again, a
## fast one may not.
func knock_down(dmg: float, impulse: Vector3, from: Vector3) -> String:
	if life == Life.DEAD:
		return ""
	threat = from
	hp -= dmg
	if is_stand_in():
		hp = maxf(hp, DOWNED_HP + 6.0)
	if hp <= 0.0:
		_die(impulse, "Hips" if ragdoll.bone("Hips") else "Chest")
		return "dead"
	if life == Life.DOWNED:
		return ""
	_go_down(impulse, "Chest")
	if hp > DOWNED_HP:
		_will_rise = true
		_downed_t = _rng.randf_range(1.8, 4.0)
	return "downed"


func _go_down(impulse: Vector3, bone: String) -> void:
	life = Life.DOWNED
	_fall_vel = velocity
	body.anim_tree.active = false
	body.set_aim("")
	ragdoll.fall(velocity, impulse, bone)
	collision_layer = 0
	_downed_t = _rng.randf_range(6.0, 15.0)
	_will_rise = _rng.randf() < 0.5 and not is_hostile()
	_writhe_t = 0.4
	_set_gun_mesh("")
	downed.emit(self)


func _die(impulse: Vector3, bone: String) -> void:
	var was_down := life == Life.DOWNED
	life = Life.DEAD
	age = 0.0
	collision_layer = 0
	_set_gun_mesh("")
	if not was_down:
		body.anim_tree.active = false
		body.set_aim("")
		ragdoll.fall(velocity, impulse, bone)
	elif ragdoll.bone(bone):
		ragdoll.bone(bone).apply_central_impulse(impulse)
	died.emit(self)


## Hostile only: aim at `at` (Adi) this frame.
func face(at: Vector3) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length() > 0.1:
		basis = basis.slerp(Basis.looking_at(to.normalized(), Vector3.UP), 0.3).orthonormalized()


func tick(delta: float) -> void:
	age += delta
	match life:
		Life.DOWNED:
			_downed_t -= delta
			_writhe_t -= delta
			if _writhe_t <= 0.0 and ragdoll.mode == Ragdoll.Mode.LIMP and ragdoll.still_time() > 0.4:
				ragdoll.writhe(0.7)
				_writhe_t = _rng.randf_range(0.6, 1.8)
			if _downed_t <= 0.0:
				if _will_rise:
					_get_up()
				else:
					hp = 0.0
					_die(Vector3.ZERO, "Chest")
			return
		Life.DEAD:
			return
		Life.GETUP:
			_getup_t -= delta
			if _getup_t <= 0.0:
				life = Life.ALIVE
				body.set_state("loco")
				limping = not is_stand_in()
				if is_stand_in():
					mind = Mind.RETURN
				flee_from(threat, 20.0)
			return
	var want := Vector3.ZERO
	match mind:
		Mind.WALK:
			pass
		Mind.FLEE:
			var away := global_position - threat
			away.y = 0.0
			if away.length() < 0.1:
				away = -basis.z
			want = away.normalized() * (LIMP * 1.6 if limping else RUN)
			_flee_t -= delta
			if _flee_t <= 0.0:
				mind = Mind.WALK
		Mind.COWER:
			body.set_state("cower")
			_flee_t -= delta
			if _flee_t <= 0.0 or global_position.distance_to(threat) > 12.0:
				body.set_state("loco")
				mind = Mind.FLEE
				_flee_t = 6.0
		Mind.RETURN:
			var to := _flat_to_home() if is_instance_valid(_stands_for) else Vector3.ZERO
			want = to.limit_length(1.0) * (RUN if to.length() > 4.0 else 1.7)
		Mind.HOSTILE:
			want = _hostile_move()
			# no pathfinding: blocked by a parked car or a corner, go round it
			if _detour_t > 0.0:
				_detour_t -= delta
				want = want.rotated(Vector3.UP, _detour_side * PI * 0.45)
	strike_cool = maxf(0.0, strike_cool - delta)
	gun_cool = maxf(0.0, gun_cool - delta)
	_reel = _reel.move_toward(Vector3.ZERO, 7.0 * delta)
	if is_reeling():
		want = _reel
		# bent over the way he is thrown, catching himself step by step
		var way := (basis.inverse() * _reel) * 0.1
		body.lean(clampf(way.z, -0.4, 0.4), clampf(-way.x, -0.4, 0.4))
	elif _reeled:
		body.lean(0.0, 0.0)
	_reeled = is_reeling()
	velocity.x = want.x
	velocity.z = want.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - 18.0 * delta
	var before := global_position
	move_and_slide()
	if mind == Mind.HOSTILE and want.length() > 0.5:
		var got := Vector2(global_position.x - before.x, global_position.z - before.z).length()
		_stuck_t = _stuck_t + delta if got < want.length() * delta * 0.35 else 0.0
		if _stuck_t > 0.5:
			_stuck_t = 0.0
			_detour_t = 1.3
			_detour_side = -_detour_side
	var flat := Vector3(velocity.x, 0, velocity.z)
	if mind == Mind.HOSTILE:
		face(goal)
	elif flat.length() > 0.3 and not is_reeling():
		basis = basis.slerp(Basis.looking_at(flat.normalized(), Vector3.UP), 0.25).orthonormalized()
	if limping:
		body.set_walk("limp")
	body.set_speed(flat.length())


## Gunmen keep 8-16 m and shoot; lathi goons close in to swing.
func _hostile_move() -> Vector3:
	var to := goal - global_position
	to.y = 0.0
	var d := to.length()
	if d < 0.1:
		return Vector3.ZERO
	if kind == "constable":
		body.set_state("loco")
		return to / d * (pace if not limping else LIMP) if d > 1.0 else Vector3.ZERO
	if d > 60.0 and kind.begins_with("goon"):
		return Vector3.ZERO        # they hold the place, not hunt across the city
	var dir := to / d
	var spd := (RUN * 0.8) if not limping else LIMP
	if armed != "":
		body.set_aim("aim_two" if armed == "donali" else "aim")
		if d > 16.0 or not sees_target:
			return dir * spd
		if d < 7.0:
			return -dir * 1.4
		# strafe a little so he isn't a statue
		return dir.cross(Vector3.UP) * sin(age * 0.9 + float(variant)) * 1.2
	body.set_state("strike" if d < 2.2 else "loco")
	return dir * spd if d > 1.3 else Vector3.ZERO


func _get_up() -> void:
	life = Life.GETUP
	var hp_pos := ragdoll.hips_position()
	global_position = Vector3(hp_pos.x, global_position.y, hp_pos.z)
	body.anim_tree.active = true
	body.set_state("crouch")
	ragdoll.recover(0.6)
	collision_layer = LAYER
	_getup_t = 1.1
	hp = maxf(hp, DOWNED_HP + 5.0)


## Seconds the dead body has lain still.
func still_time() -> float:
	return ragdoll.still_time()


func _set_gun_mesh(gun: String) -> void:
	if _gun_mesh:
		_gun_mesh.queue_free()
		_gun_mesh = null
	if gun != "":
		_gun_mesh = GunMesh.attach(body, gun)
