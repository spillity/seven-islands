class_name AutoFootball
extends GroundMatch
## Football in autos with a ball as tall as they are, on Anda Maidan.
## Everybody drives a real auto; whoever's auto touches the ball works out where
## it goes (`strike`) and tells the umpire, as with a bat or a boot in the other
## games. The umpire drives the computer players, who only make three a side: a
## place above that is there for a friend and empty without one.
##
## Team 0 plays towards +z. Boards all round, so the ball is never out.

enum { HIT = 10 }
enum { KICKOFF = 1, PLAY, GOAL, RESULT }

const HALF := Vector2(18.0, 29.0)
const MOUTH := Vector2(5.0, 3.6)       ## half the width, and the height
const BALL_R := 1.05
const LENGTH := 180.0
const EXTRA := 60.0
const COUNT_IN := 3.0
const CREW := 6                        ## autos in all, if there are not more friends
const AUTO := Vector3(1.4, 1.75, 2.8)  ## what the ball bounces off
const SPRINGY := 0.55
const LIFT := 0.30                     ## of a knock, upwards
const HARDEST := 26.0
const COMPUTER_HITS := 17.0            ## m/s the ball goes at most off a computer player
const HOP := 3.9                       ## m/s up
const FASTER := 1.35                   ## on chai
const BURN := 0.45                     ## of the meter a second
const CUPS := [Vector3(-15, 0, -13), Vector3(15, 0, -13), Vector3(-15, 0, 13), Vector3(15, 0, 13), Vector3(0, 0, 0)]
const CUP_BACK := 9.0
const HOME := [Vector3(0, 0, -11), Vector3(-9, 0, -16), Vector3(6, 0, -25), Vector3(9, 0, -16)]

var goals := [0, 0]
var played := 0.0
var scorer := NOBODY
var own_goal := false
var winner := -1                       ## team, 2 for a draw
var _last := NOBODY                    ## who touched it last
## the umpire's
var _bump := {}                        ## place -> not to touch the ball again until
var _back := {}                        ## place -> reversing until
var _stuck := {}
var _nerve := {}                       ## place -> s they are late off the line
## mine
var _mine: Vehicle
var _was_top := 0.0
var _was_accel := 0.0
var chai := 0.5
var burning := false
var ball_cam := true
var _my_cool := 0.0
var _hop_t := -9.0
var _down_t := 0.0
var _wash_t := 0.0
var _cups := [0.0, 0.0, 0.0, 0.0, 0.0]
var _put_for := -1.0                   ## the kick-off I have lined up for
var _phase_seen := -1
var _kick_heard := 0
## what everybody sees
var _autos := {}                       ## place -> Vehicle of a computer player
var _roofs := {}                       ## vehicle -> [place, its team's roof]
var _set: Node3D
var _boards: StaticBody3D
var _cup_nodes: Array = []
var _paper: CPUParticles3D


func _ready() -> void:
	title = "Auto football"
	on_the_way = "On the way to the maidan"


func _ball_rules() -> Dictionary:
	return {"radius": BALL_R, "bounce": 0.62, "drag": 1.9, "grip": 0.94, "walls": HALF - Vector2(BALL_R, BALL_R), "goal": MOUTH}


static func attack(t: int) -> float:
	return 1.0 if t == 0 else -1.0


## Places 6 and 7 are empty until friends take them.
func plays(i: int) -> bool:
	return places[i].who > 0 or i < CREW


func _begin() -> void:
	goals = [0, 0]
	played = 0.0
	scorer = NOBODY
	own_goal = false
	winner = -1
	_last = NOBODY
	_bump = {}
	_back = {}
	_stuck = {}
	_phase_seen = -1
	_put_for = -1.0


func _home(i: int) -> Vector3:
	var p: Vector3 = HOME[i / 2]
	return p if team(i) == 0 else -p


func _home_yaw(i: int) -> float:
	return yaw_to(Vector3(0, 0, attack(team(i))))


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = _home(i)
		places[i].yaw = _home_yaw(i)
		places[i].speed = 0.0
	_ball_to_the_middle()


func spot(i: int) -> Vector3:
	return _home(i)


func _ball_to_the_middle() -> void:
	send_ball(Vector3(0, BALL_R, 0), Vector3.ZERO, age())
	before = null


func time_left() -> float:
	return LENGTH - played - (age() - phase_t if phase == PLAY else 0.0)


## Where an auto is: a friend's own, or a computer player's.
func where(i: int) -> Vector3:
	if places[i].who == link.id and is_instance_valid(_mine):
		return to_ground(_mine.global_position)
	if places[i].who > 0:
		var f: NetPlayer = online.friends.get(places[i].who)
		if f != null and f.visible:
			return to_ground(f.here())
	return places[i].pos


# ------------------------------------------------------------------ auto on ball

## The ball's new way after an auto at `at` (the ground's metres), turned `yaw`
## and going `vel`, has run into it; INF if it has not. Heavy auto, light ball.
static func strike(at: Vector3, yaw: float, vel: Vector3, ball_p: Vector3, ball_v: Vector3) -> Vector3:
	var turn := Basis(Vector3.UP, yaw)
	var d := turn.inverse() * (ball_p - at)
	var half := AUTO * 0.5
	var near := Vector3(clampf(d.x, -half.x, half.x), clampf(d.y, 0.0, AUTO.y), clampf(d.z, -half.z, half.z))
	var off := d - near
	if off.length() > BALL_R:
		return Vector3.INF
	if off.length() < 0.05:              # right inside: out the way it goes
		off = Vector3(d.x, 0, d.z) if Vector2(d.x, d.z).length() > 0.05 else Vector3(0, 0, -1)
	var n := (turn * off).normalized()
	var flat := Vector3(n.x, 0, n.z)
	# a round ball climbs a flat bonnet, but a push sends it along, not over the boards
	n = (flat + Vector3(0, clampf(n.y, -0.2, 0.9), 0)).normalized() if flat.length() > 0.05 else Vector3.UP
	var closing := (vel - ball_v).dot(n)
	if closing <= 0.05:
		return Vector3.INF
	var out := ball_v + n * closing * (1.0 + SPRINGY)
	if n.y < 0.6:
		out.y = maxf(out.y, 0.0) + clampf(closing * LIFT - 0.8, 0.0, 4.6)
	return out.limit_length(HARDEST)


## Out of the boards, and up and over if it is squeezed against them.
func _from(p: Vector3, v: Vector3) -> Array:
	var w := HALF - Vector2(BALL_R, BALL_R)
	var at := Vector3(clampf(p.x, -w.x, w.x), maxf(p.y, BALL_R), clampf(p.z, -w.y, w.y))
	if (absf(at.x) > w.x - 0.4 and at.x * v.x > 0.0 or absf(at.z) > w.y - 0.4 and at.z * v.z > 0.0 and absf(at.x) > MOUTH.x) and at.y < 2.0:
		v.y = maxf(v.y, 5.5)
	return [at, v]


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(delta: float) -> void:
	var t := age()
	match phase:
		GATHER:
			if t - phase_t > gather_secs():
				_kick_off()
		KICKOFF:
			# nobody starts before the friends have a ground under them
			if t - phase_t > COUNT_IN:
				_to(PLAY)
		PLAY:
			if flight == null:
				_ball_to_the_middle()
			if t >= flight.t0 + flight.goal_at:
				_goal(flight.goal_end)
			elif time_left() <= 0.0 and (goals[0] != goals[1] or time_left() < -EXTRA):
				_full_time()
		GOAL:
			if t - phase_t > 3.8:
				if time_left() <= 0.0:
					_full_time()
				else:
					_kick_off()
		RESULT:
			if t - phase_t > 9.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()
				return
	_drive_computers(delta)


func _kick_off() -> void:
	_bump = {}
	_back = {}
	_stuck = {}
	_last = NOBODY
	for i in CREW:
		_nerve[i] = _rng.randf_range(0.1, 0.9)
	_line_up()
	_to(KICKOFF)


func _full_time() -> void:
	winner = 2 if goals[0] == goals[1] else (0 if goals[0] > goals[1] else 1)
	if phase == PLAY:
		played += age() - phase_t
	_to(RESULT)


func _goal(end: int) -> void:
	var by := 0 if end > 0 else 1
	goals[by] += 1
	scorer = _last if _last != NOBODY else by
	own_goal = team(scorer) != by
	played += age() - phase_t
	_to(GOAL)


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, _n: int) -> void:
	if op != HIT or phase != PLAY or not a.is_finite() or not b.is_finite() or flight == null:
		return
	var now := age()
	if now >= flight.t0 + flight.goal_at or ball_at(now).distance_to(a) > 9.0:
		return
	_sent(i, a, b, clampf(t, now - 0.4, now + 0.1))


func _sent(i: int, a: Vector3, b: Vector3, t: float) -> void:
	var s := _from(a, b.limit_length(HARDEST))
	send_ball(s[0], s[1], t)
	before = null
	_last = i


## The nearest of a team goes for the ball, the last one minds the goal, and
## anybody between waits for it to come out.
func _drive_computers(delta: float) -> void:
	for i in PLACES:
		if places[i].who > 0:              # for whoever is told where they are
			var w := where(i)
			places[i].pos = Vector3(w.x, 0, w.z)
			places[i].speed = 0.0
	if phase == KICKOFF or phase == GATHER:
		for i in CREW:
			if places[i].who == 0:
				places[i].pos = _home(i)
				places[i].yaw = _home_yaw(i)
				places[i].speed = 0.0
		return
	var t := age()
	for i in CREW:
		if places[i].who > 0:
			continue
		if phase != PLAY:
			_drive_to(i, places[i].pos, 0.0, delta)
			continue
		if t < phase_t + float(_nerve.get(i, 0.0)):       # not all off the line at once
			continue
		var go := _plan(i, t)
		if go.size() > 2:
			_mind_goal(i, go[0], delta)
		else:
			_drive_to(i, go[0], go[1], delta)
		if t > float(_bump.get(i, 0.0)):
			var p := places[i]
			var v := strike(p.pos, p.yaw, facing(p.yaw) * p.speed, ball_at(t), ball_vel(t))
			if v != Vector3.INF:
				_bump[i] = t + 0.12
				p.speed *= 0.8
				v = v.rotated(Vector3.UP, _rng.randfn(0.0, 0.16)).limit_length(COMPUTER_HITS)
				_sent(i, ball_at(t), v, t)


## [where to, how fast] for a computer player.
func _plan(i: int, t: float) -> Array:
	var tm := team(i)
	var way := attack(tm)
	var p := places[i].pos
	var ahead := clampf(p.distance_to(ball_at(t)) / 14.0, 0.1, 0.9)
	var b := ball_at(t + ahead)
	var mates := range(PLACES).filter(func(k: int) -> bool: return plays(k) and team(k) == tm)
	mates.sort_custom(func(x: int, y: int) -> bool: return _eager(x, b, way) < _eager(y, b, way))
	var turn := mates.find(i)
	if turn > 0 and turn == mates.size() - 1:           # minds the goal
		var mine := Vector3(clampf(b.x * 0.8, -4.2, 4.2), 0, -way * (HALF.y - 2.6))
		if b.distance_to(mine) > 9.0 or ball_vel(t).length() > 9.0:
			return [mine, 9.0, true]
	elif turn > 0:
		return [Vector3(clampf(-b.x * 0.5, -13.0, 13.0), 0, clampf(b.z - way * 11.0, 6.0 - HALF.y, HALF.y - 6.0)), 10.0]
	# at the ball from the side away from their goal
	var goal := Vector3(0, 0, way * HALF.y)
	var line := (goal - b) * Vector3(1, 0, 1)
	line = line.normalized()
	var to_ball := (b - p) * Vector3(1, 0, 1)
	if to_ball.normalized().dot(line) > 0.55:
		return [b + line * 1.5, 12.6]        # as fast as fits on the line
	# round behind it first
	var side := signf(line.cross(to_ball).y)
	var behind := b - line * 5.5 + Vector3(line.z, 0, -line.x) * side * 2.5
	return [behind, 12.0]


## Stands across the goal and rolls to and fro along the line.
func _mind_goal(i: int, to: Vector3, delta: float) -> void:
	var p := places[i]
	if absf(p.pos.z - to.z) > 2.2:
		_drive_to(i, to, 9.0, delta)
		return
	var across := PI * 0.5 if absf(wrapf(p.yaw - PI * 0.5, -PI, PI)) < PI * 0.5 else -PI * 0.5
	p.yaw = rotate_toward(p.yaw, across, 2.2 * delta)
	var ahead := facing(across).x * (to.x - p.pos.x)
	p.speed = move_toward(p.speed, clampf(ahead * 3.0, -6.0, 7.5), 8.0 * delta)
	p.pos += facing(p.yaw) * p.speed * delta
	p.pos.z = move_toward(p.pos.z, to.z, 0.8 * delta)
	p.pos.x = clampf(p.pos.x, 1.6 - HALF.x, HALF.x - 1.6)


func _eager(i: int, b: Vector3, way: float) -> float:
	var w := where(i)
	return w.distance_to(b) + (6.0 if (b.z - w.z) * way < 0.0 else 0.0)     # past it already: a worse place to be


## An auto driven by the umpire: it turns only as it rolls.
func _drive_to(i: int, to: Vector3, top: float, delta: float) -> void:
	var p := places[i]
	var t := age()
	to = to.clamp(Vector3(1.6 - HALF.x, 0, 2.0 - HALF.y), Vector3(HALF.x - 1.6, 0, HALF.y - 2.0))
	var d := (to - p.pos) * Vector3(1, 0, 1)
	var off := wrapf(yaw_to(d) - p.yaw, -PI, PI) if d.length() > 0.5 else 0.0
	var back: bool = t < float(_back.get(i, 0.0))
	var want := minf(top, d.length() * 2.0) * (0.45 if absf(off) > 1.2 else 1.0)
	if back:
		want = -4.0
		off = -off
	p.speed = move_toward(p.speed, want, (5.2 if absf(want) > absf(p.speed) else 9.0) * delta)
	p.yaw += clampf(off * 4.0, -1.0, 1.0) * minf(absf(p.speed) / 3.6, 2.4) * delta
	var was := p.pos
	p.pos += facing(p.yaw) * p.speed * delta
	for k in PLACES:                   # nobody drives through anybody
		if k == i or not plays(k):
			continue
		var gap := (p.pos - where(k)) * Vector3(1, 0, 1)
		if gap.length() < 2.3 and gap.length() > 0.01:
			p.pos += gap.normalized() * minf(2.3 - gap.length(), 6.0 * delta)
	p.pos = p.pos.clamp(Vector3(1.0 - HALF.x, 0, 1.6 - HALF.y), Vector3(HALF.x - 1.0, 0, HALF.y - 1.6))
	# nose against something: back off and try again
	var slow := top > 4.0 and d.length() > 3.0 and p.pos.distance_to(was) < 1.2 * delta
	_stuck[i] = float(_stuck.get(i, 0.0)) + delta if slow and not back else 0.0
	if _stuck[i] > 0.6:
		_stuck[i] = 0.0
		_back[i] = t + 1.0


# ------------------------------------------------------------------ me

func _came_in(i: int) -> void:
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	world.combat.arsenal.holster()
	world.hud.clear_toasts()
	var to := global_transform * (_home(i) + Vector3(0, 0.05, 0))
	games.arriving = 0.001 if world._focus().distance_to(to) > 50.0 else 0.0
	world._teleport(to, false)
	settle_height()
	chai = 0.5
	burning = false
	ball_cam = true
	_down_t = 0.0
	_put_for = -1.0
	_give_auto(i)
	online.cheats.off = "Not during a match."


func _give_auto(i: int) -> void:
	if is_instance_valid(_mine) and world.vehicles.has(_mine):
		world._drop_vehicle(_mine)
	_mine = world._add_borrowed("auto", i % 4, Transform3D(Basis(Vector3.UP, global_rotation.y + _home_yaw(i)), global_transform * (_home(i) + Vector3(0, 0.3, 0))))
	_was_top = _mine.spec.top_speed
	_was_accel = _mine.spec.accel
	world.player.enter(_mine)


func _left() -> void:
	if _was_in < 0:
		return
	_was_in = -1
	online.cheats.off = ""
	games.drop_camera()
	if is_instance_valid(_mine):
		_mine.freeze = false
		_mine.spec.top_speed = _was_top
		_mine.spec.accel = _was_accel
		# the boards are in the way out: over them, facing the road
		_mine.place(global_transform * Vector3(-HALF.x - 5.0, 0.4, 0), global_basis * Vector3(-1, 0, 0))
	_mine = null


func _keep_me_up() -> void:
	if is_instance_valid(_mine) and _mine.global_position.y < global_position.y - 0.6:
		_mine.global_position.y = global_position.y + 0.3
		_mine.linear_velocity.y = 0.0


func _put_me(i: int, delta: float) -> void:
	if world.player.in_vehicle == null or not is_instance_valid(_mine):
		_down_t += delta
		if _down_t > (2.0 if world.crashes.is_adi_down() else 0.3):
			_down_t = 0.0
			if world.crashes.is_adi_down():
				world.crashes.lift_adi()
			_give_auto(i)
		return
	var waits: bool = phase in [GATHER, KICKOFF] or games.arriving > 0.0
	if waits and _put_for != phase_t and games.arriving <= 0.0:
		_put_for = phase_t
		_mine.freeze = false
		_mine.place(global_transform * (_home(i) + Vector3(0, 0.2, 0)), global_basis * facing(_home_yaw(i)))
		VehicleDamage.clean(_mine.body_mesh)
		if phase == KICKOFF:
			chai = maxf(chai, 0.5)
	_mine.freeze = games.arriving > 0.0
	if _mine.tipped_over:                 # friends set it on its wheels at once
		_down_t += delta
		if _down_t > 0.9:
			_mine._set_upright()
			_down_t = 0.0
	else:
		_down_t = 0.0
		_mine._tip_t = 0.0                # it leans, but it takes a knock to put it over
	if age() > _wash_t:                    # bumping is the game: no smoke, no harm
		_wash_t = age() + 1.0
		VehicleDamage.clean(_mine.body_mesh)
		world.combat.hp = maxf(world.combat.hp, 100.0)
	if phase != PLAY:
		return
	for k in CUPS.size():
		if age() > _cups[k] and where(i).distance_to(CUPS[k]) < 2.0 and chai < 0.95:
			_cups[k] = age() + CUP_BACK
			chai = minf(chai + 0.5, 1.0)
			_ui("coins")
	_touch()


func _touch() -> void:
	var t := age()
	var b := ball_now()
	if t < _my_cool or b[1] == null or t < (b[1] as BallFlight).t0 or t >= (b[1] as BallFlight).t0 + (b[1] as BallFlight).goal_at:
		return
	var to_me := global_basis.inverse()
	var vel := to_me * _mine.linear_velocity
	var at := to_ground(_mine.global_position)
	at.y -= _mine.ride_height()
	var v := strike(at, _mine.global_rotation.y - global_rotation.y, vel, ball_at(t), ball_vel(t))
	if v == Vector3.INF:
		return
	_my_cool = t + 0.1
	var s := _from(ball_at(t), v)
	var knock := (v - ball_vel(t)).length()
	_mine_first({"holder": NOBODY, "flight": BallFlight.make(t, s[0], s[1], _ball_rules())})
	ask(HIT, s[0], s[1], t)
	_mine.linear_velocity *= 1.0 - clampf(knock * 0.008, 0.0, 0.16)
	world.cam.bump(clampf(knock * 0.25, 0.0, 4.0))


func _play(delta: float, inp: PlayerInput) -> void:
	if not is_instance_valid(_mine):
		return
	if inp.talk:
		ball_cam = not ball_cam
	if phase in [KICKOFF, GATHER] or phase == RESULT:
		inp.throttle = 0.0
		inp.brake = 0.0
		inp.steer = 0.0
		inp.handbrake = true
		burning = false
	else:
		burning = inp.sprint and chai > (0.0 if burning else 0.06)
		if inp.interact and age() - _hop_t > 1.1 and _mine._grounded >= 2 and not _mine.tipped_over:
			_hop_t = age()
			_mine.linear_velocity.y = HOP
			_ui("whoosh")
	if burning:
		chai = maxf(chai - BURN * delta, 0.0)
	else:
		chai = minf(chai + 0.035 * delta, 1.0)
	_mine.spec.top_speed = _was_top * (FASTER if burning else 1.05)
	_mine.spec.accel = _was_accel * 2.0 + (4.0 if burning else 0.0)      # stiffer than on the street: it has to turn round all the time


## Behind my auto, looking past it at the ball.
func eye(_delta: float) -> Dictionary:
	if my_place() < 0 or not is_instance_valid(_mine) or not (ball_cam or phase == GOAL):
		return {}
	var xf := _mine.get_global_transform_interpolated()
	var w := to_ground(xf.origin)
	var b := ball_at(age())
	var d := (b - w) * Vector3(1, 0, 1)
	var nose := (global_basis.inverse() * -xf.basis.z) * Vector3(1, 0, 1)
	# right on top of it the way to the ball swings about: the nose steadies it
	var way := (d.normalized() * clampf(d.length() / 5.0, 0.0, 1.0) + nose.normalized() * 0.35).normalized()
	return {"at": w - way * 7.4 + Vector3(0, 3.6, 0), "to": w + way * clampf(d.length() * 0.5, 2.0, 12.0) + Vector3(0, 0.9 + clampf(b.y - BALL_R, 0.0, 3.0) * 0.5, 0), "fov": 62.0}


func _ui(id: String) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").ui(id)


# ------------------------------------------------------------------ on everybody's screen

func dressed() -> bool:
	return _set != null and range(CREW).all(func(i: int) -> bool: return places[i].who > 0 or _autos.has(i))


func _auto_of(i: int) -> Vehicle:
	if places[i].who == 0:
		return _autos.get(i)
	if places[i].who == link.id:
		return _mine if is_instance_valid(_mine) else null
	var f: NetPlayer = online.friends.get(places[i].who)
	return f.ride if f != null and f.visible and is_instance_valid(f.ride) else null


func _bodies() -> void:
	var near: bool = world._focus().distance_to(global_position) < SEEN
	if near:
		settle_height()
	if _boards != null:                    # only a wall for whoever plays
		_boards.collision_layer = 1 if my_place() >= 0 else 0
	var delta := get_physics_process_delta_time()
	for i in PLACES:
		var p := places[i]
		if not near or p.who > 0 or i >= CREW:
			_scrap(i)
		if not near:
			if p.ring != null:
				p.ring.queue_free()
				p.ring = null
			continue
		if p.who == 0 and i < CREW:
			_computer_auto(i, p, delta)
		if p.ring == null:
			p.ring = flat_disc(2.0, Color(TEAM_COLOURS[team(i)], 0.8), 0.86)
			add_child(p.ring)
		var v := _auto_of(i)
		p.ring.visible = v != null
		if v != null:
			_roof(v, i)
	for v: Variant in _roofs.keys():
		if not is_instance_valid(v):
			_roofs.erase(v)
		elif _auto_of(_roofs[v][0]) != v:
			(_roofs[v][1] as Node).queue_free()
			_roofs.erase(v)


func _undress(p: Place) -> void:
	super(p)
	_scrap(places.find(p))


func _scrap(i: int) -> void:
	if _autos.has(i):
		_roofs.erase(_autos[i])
		_autos[i].queue_free()
		_autos.erase(i)


func close() -> void:
	super()
	for v: Variant in _roofs.keys():
		if is_instance_valid(v):
			(_roofs[v][1] as Node).queue_free()
	_roofs = {}
	if _boards != null:
		_boards.collision_layer = 0


func _computer_auto(i: int, p: Place, delta: float) -> void:
	if not ruling():
		var f: NetPlayer = online.friends.get(umpire)
		var a := p.track.at(f.then()) if f != null else {}
		if not a.is_empty():
			p.pos = a.pos
			p.yaw = (a.rot as Quaternion).get_euler().y
			p.speed = (a.vel as Vector3).length()
	if not _autos.has(i):
		if _dressed_f == Engine.get_physics_frames():
			return
		_dressed_f = Engine.get_physics_frames()
		var n := Vehicle.create("auto", i % 4)
		n.puppet = true
		n.transform = global_transform * Transform3D(Basis(Vector3.UP, p.yaw), p.pos + Vector3(0, 0.2, 0))
		world.add_child(n)
		n.name = "Auto_%d" % i
		n.occupied = true
		var h := Humanoid.create(0, outfit(i, TEAM_COLOURS[team(i)]))
		h.set_state(RoadTraffic.driver_pose("auto"))
		n._shell.add_child(h)
		h.position = (n.spec.seat as Vector3) - Vector3(0, h.seat_height(), 0)
		n.reset_physics_interpolation()
		_autos[i] = n
	var v: Vehicle = _autos[i]
	var far := v.global_position.distance_to(global_transform * p.pos) > 5.0
	v.follow(global_transform * Transform3D(Basis(Vector3.UP, p.yaw), p.pos + Vector3(0, v.ride_height(), 0)), global_basis * facing(p.yaw) * p.speed, 0.0, 0.0, delta)
	v.input.throttle = clampf(absf(p.speed) / 8.0, 0.0, 0.8)
	if far:
		v.reset_physics_interpolation()


## Which side an auto is on, from above and from behind.
func _roof(v: Vehicle, i: int) -> void:
	if _roofs.has(v):
		if _roofs[v][0] == i:
			return
		(_roofs[v][1] as Node).queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = AutoGround.roof(team(i))
	mi.position.y = -v.ride_height()
	v._shell.add_child(mi)
	_roofs[v] = [i, mi]


func frame(delta: float) -> void:
	var near: bool = world._focus().distance_to(global_position) < 260.0
	if near and _set == null:
		_build()
	if _set != null:
		_set.visible = near
	super(delta)
	if not on() or not near:
		return
	for i in PLACES:                       # under the autos, not under whoever sits in them
		var v := _auto_of(i)
		if places[i].ring != null and v != null:
			var p := to_ground(v.get_global_transform_interpolated().origin)
			places[i].ring.position = Vector3(p.x, paint_y, p.z)


func _build() -> void:
	_set = Node3D.new()
	add_child(_set)
	_boards = AutoGround.build(_set)
	_boards.collision_layer = 1 if my_place() >= 0 else 0
	for k in CUPS.size():
		var c := RaceProps.cup()
		c.position = CUPS[k]
		c.scale = Vector3.ONE * 1.9
		_set.add_child(c)
		_cup_nodes.append(c)
	_paper = AutoGround.confetti()
	_set.add_child(_paper)


func _show(_delta: float) -> void:
	var t := age()
	var b := ball_now()
	var f: BallFlight = b[1]
	if f != null and f.v0.length() > 3.0 and t >= f.t0 and _kick_heard != BallFlight.ms(f.t0):
		_kick_heard = BallFlight.ms(f.t0)
		sfx("football_kick", f.p0, clampf(f.v0.length() * 0.4 - 6.0, -8.0, 3.0))
	for k in _cup_nodes.size():
		var c: Node3D = _cup_nodes[k]
		c.visible = phase == PLAY and my_place() >= 0 and t > _cups[k]
		c.rotation.y = t * 1.5
	if phase == _phase_seen:
		return
	var was := _phase_seen
	_phase_seen = phase
	match phase:
		PLAY:
			if was == KICKOFF:
				sfx("whistle_police", Vector3(0, 1.5, 0), -4.0)
				if my_place() >= 0:
					_ui("dhol_dha")
		GOAL:
			var by := team(scorer) if not own_goal else 1 - team(scorer)
			sfx("gang_cheer", Vector3(0, 2, attack(by) * 18.0), 6.0)
			sfx("whistle_police", Vector3(0, 1.5, 0), -4.0)
			_paper.position = Vector3(0, 1.0, attack(by) * (HALF.y - 1.0))
			_paper.color = TEAM_COLOURS[by]
			_paper.restart()
		RESULT:
			sfx("whistle_police", Vector3(0, 1.5, 0), -2.0)
			sfx("gang_cheer", Vector3(0, 2, 0), 4.0)


func paint(h: Control, u: float) -> void:
	if phase == GATHER:
		return
	var hud := h as MatchHud
	var me := my_place()
	var vs := hud.get_viewport_rect().size
	var left := time_left()
	var clock := "%d:%02d" % [int(maxf(left, 0.0)) / 60, int(maxf(left, 0.0)) % 60] if left > 0.0 else "NEXT GOAL WINS"
	hud.score_line(u, TEAMS[0], goals[0], TEAM_COLOURS[0], TEAMS[1], goals[1], TEAM_COLOURS[1], clock)
	match phase:
		KICKOFF:
			hud.big(str(clampi(ceili(COUNT_IN - (age() - phase_t)), 1, 3)), u, GameHud.CREAM)
			if me >= 0:
				hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "You drive for %s. Push the ball in at the far end." % TEAMS[team(me)], u)
		GOAL:
			hud.big("OWN GOAL!" if own_goal else "GOAL!", u, Color(0.98, 0.85, 0.45))
			hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), called(scorer) + (", oh no" if own_goal else ""), u)
		RESULT:
			hud.big("A DRAW!" if winner == 2 else TEAMS[winner] + " WIN!", u, Color(0.98, 0.85, 0.45) if winner == 2 else TEAM_COLOURS[winner])
	if phase != PLAY or me < 0:
		return
	var r := Rect2(vs.x * 0.5 - 170 * u, vs.y - 92 * u, 340 * u, 16 * u)
	hud.draw_rect(r.grow(3 * u), GameHud.INK)
	hud.draw_rect(Rect2(r.position, Vector2(r.size.x * chai, r.size.y)), Color(1.0, 0.55, 0.2) if burning else Color(0.80, 0.52, 0.28))
	hud.centred(Vector2(vs.x * 0.5, r.position.y - 9 * u), "Chai", int(16 * u), GameHud.CREAM)
	hud.keys([["Shift", "Chai boost"], ["E", "Hop"], ["Space", "Handbrake"], ["T", "Follow the ball" if not ball_cam else "Free view"]], u)
	hud.arrow(ball_at(age()), self, u)


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(goals[0])
	w.u8(goals[1])
	w.u32(BallFlight.ms(played))
	w.u8(scorer)
	w.u8(1 if own_goal else 0)
	w.u8(winner + 1)
	w.u8(_last)


func _hear(r: NetPack.Reader) -> void:
	var g := [r.u8(), r.u8()]
	var pl := r.u32() / 1000.0
	var s := r.u8()
	var own := r.u8() == 1
	var win := mini(r.u8(), 3) - 1
	var l := r.u8()
	if r.bad:
		return
	goals = g
	played = pl
	scorer = s if s < PLACES else NOBODY
	own_goal = own
	winner = win
	_last = l if l < PLACES else NOBODY
