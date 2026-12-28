class_name FootballMatch
extends GroundMatch
## Four a side on the ground behind the stadium. Boards all round, so the ball
## never goes out and nobody argues about a throw-in. Three minutes; level at
## the end means the next goal wins.
##
## Team 0 plays towards +z. Whoever has the ball has it at their own feet on
## their own computer; taking it (TOUCH) and kicking it (SHOOT) are shown there
## at once and settled by the umpire.

enum { TOUCH = 10, SHOOT, SLIDE, ASK_FOR_IT }
enum { KICKOFF = 1, PLAY, GOAL, RESULT }

const HALF := Vector2(15.0, 24.0)
const MOUTH := Vector2(2.1, 2.2)       ## half the width, and the height
const LENGTH := 180.0
const EXTRA := 60.0
const COUNT_IN := 3.0
const REACH := 0.95
const PULL_T := 0.7                    ## s of holding the key for a full shot or pass
const PACE := [4.6, 7.0]               ## m/s, a friend jogging and sprinting; a little less with the ball
const SLIDE_T := 0.5                   ## s along the ground
const SLIDE_FAR := 3.8                 ## m
const SLIDE_UP := 0.8                  ## s until he is on his feet again
const SLIDE_REACH := 1.4
const SLIDE_AGAIN := 1.8               ## s from one to the next: miss, and he is past you
const STAND_OFF := 3.0                 ## m a computer player keeps from whoever has the ball, until he goes in
const ROOM := 6.5                      ## m the rest of them leave around the ball
const HOME := [Vector3(0, 0, -5.5), Vector3(-7, 0, -8), Vector3(7, 0, -10), Vector3(0, 0, -22.8)]

var goals := [0, 0]
var first := 0                         ## the team that kicks off
var played := 0.0                      ## seconds of play before this phase
var scorer := NOBODY
var own_goal := false
var winner := -1                       ## team, 2 for a draw
## the umpire's own notes
var _last := NOBODY                    ## who touched it last
var _cool := {}                        ## place -> may not touch the ball until
var _tried := {}
var _down := {}                        ## place -> flat on his face until
var _think := {}                       ## place -> when they next make up their mind
var _go := {}                          ## place -> where a computer player means to go
var _save := {}                        ## what the keeper will do about this shot
var _save_for := -1
var _asking := NOBODY
var _ask_t := -9.0
var _vel: Array = []                   ## of friends, as the umpire sees them
var _was: Array = []
## on my screen
var _pull := -1.0                      ## how long I have held Q, or
var _roll := -1.0                      ## P
var _pass_was := false
var _slide_t := -9.0                   ## when I last went to ground
var _slide_from := Vector3.ZERO
var _slide_dir := Vector3.ZERO
var _slide_won := false
var _said := ""
var _said_t := -9.0
var _last_seen := NOBODY
var _to_mate := NOBODY                 ## who a pass would go to
var _trail: MeshInstance3D
var _paper: CPUParticles3D
var _my_cool := 0.0
var _asked_seq := -1
var _phase_seen := -1
var _kick_heard := 0


func _ready() -> void:
	title = "Football"
	_trail = flat_disc(0.1, Color(1, 1, 1, 0.55))
	_trail.mesh = ImmediateMesh.new()
	(_trail.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
	add_child(_trail)
	_paper = CPUParticles3D.new()
	_paper.emitting = false
	_paper.one_shot = true
	_paper.explosiveness = 0.9
	_paper.amount = 70
	_paper.lifetime = 2.6
	_paper.direction = Vector3.UP
	_paper.spread = 40.0
	_paper.initial_velocity_min = 5.0
	_paper.initial_velocity_max = 10.0
	_paper.gravity = Vector3(0, -6, 0)
	_paper.angular_velocity_min = -300.0
	_paper.angular_velocity_max = 300.0
	_paper.damping_min = 1.0
	_paper.damping_max = 2.0
	var bit := QuadMesh.new()
	bit.size = Vector2(0.16, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	bit.material = mat
	_paper.mesh = bit
	add_child(_paper)


func _ball_rules() -> Dictionary:
	return {"radius": 0.115, "bounce": 0.6, "drag": 2.4, "grip": 0.92, "walls": HALF, "goal": MOUTH}


static func attack(t: int) -> float:
	return 1.0 if t == 0 else -1.0


static func is_keeper(i: int) -> bool:
	return i >= 6


func _begin() -> void:
	goals = [0, 0]
	first = 0
	played = 0.0
	scorer = NOBODY
	own_goal = false
	winner = -1
	_last = NOBODY
	_cool = {}
	_tried = {}
	_think = {}
	_go = {}
	_save = {}
	_save_for = -1
	_asking = NOBODY
	_pull = -1.0
	_roll = -1.0
	_slide_t = -9.0
	_last_seen = NOBODY
	_down = {}
	_phase_seen = -1
	_vel = []
	_was = []
	for i in PLACES:
		_vel.append(Vector3.ZERO)
		_was.append(Vector3.ZERO)


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = _home(i)
		places[i].yaw = yaw_to(Vector3(0, 0, attack(team(i))))


func spot(i: int) -> Vector3:
	return _home(i)


func _home(i: int) -> Vector3:
	var p: Vector3 = HOME[i / 2]
	if i / 2 == 0 and team(i) == first:
		p = Vector3(0, 0, -0.75)
	return Vector3(p.x, 0, p.z) if team(i) == 0 else Vector3(-p.x, 0, -p.z)


func stand(i: int) -> Dictionary:
	if phase == KICKOFF or phase == GATHER:
		return {"pos": _home(i), "yaw": yaw_to(Vector3(0, 0, attack(team(i))))}
	if i == my_place() and _sliding() and phase == PLAY:
		var u := clampf((age() - _slide_t) / SLIDE_T, 0.0, 1.0)
		var p := _slide_from + _slide_dir * SLIDE_FAR * (1.0 - (1.0 - u) * (1.0 - u))
		return {"pos": p.clamp(Vector3(0.5 - HALF.x, 0, 0.5 - HALF.y), Vector3(HALF.x - 0.5, 0, HALF.y - 0.5)), "yaw": yaw_to(_slide_dir), "exact": true}
	return {}


func _sliding() -> bool:
	return age() - _slide_t < SLIDE_UP


func time_left() -> float:
	var t := played + (age() - phase_t if phase == PLAY else 0.0)
	return LENGTH - t


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(delta: float) -> void:
	var t := age()
	for i in PLACES:                       # how fast friends are going, for passes to them
		var w := where(i)
		_vel[i] = (_vel[i] as Vector3).lerp((w - _was[i]) / delta if w.distance_to(_was[i]) < 2.0 else Vector3.ZERO, 0.15)
		_was[i] = w
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				first = _rng.randi() % 2
				_kick_off()
		KICKOFF:
			if t - phase_t > COUNT_IN:
				_to(PLAY)
		PLAY:
			_rule_ball(t)
			if phase == PLAY and time_left() <= 0.0 and (goals[0] != goals[1] or time_left() < -EXTRA):
				winner = 2 if goals[0] == goals[1] else (0 if goals[0] > goals[1] else 1)
				played += t - phase_t
				for i in PLACES:
					do_act(i, SportPose.CHEER if winner == 2 or team(i) == winner else SportPose.SAD)
				_to(RESULT)
		GOAL:
			if t - phase_t > 3.8:
				if time_left() <= 0.0:         # that was the golden one
					winner = 0 if goals[0] > goals[1] else 1
					_to(RESULT)
				else:
					first = 1 - (team(scorer) if not own_goal else 1 - team(scorer))
					_kick_off()
		RESULT:
			if t - phase_t > 8.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()
				return
	_move_computers(delta)


func _kick_off() -> void:
	_cool = {}
	_tried = {}
	_think = {}
	_save = {}
	give_ball(first)
	_last = first
	for i in PLACES:
		do_act(i, SportPose.NONE)
	_to(KICKOFF)


func _busy_place(i: int) -> bool:
	return holder == i


func _free(i: int, t: float) -> bool:
	return t >= float(_cool.get(i, 0.0))


func _rule_ball(t: float) -> void:
	if holder != NOBODY:
		if is_keeper(holder) and places[holder].who > 0 and t - held_t > 7.0:
			_pass(holder, _best_mate(holder))      # no sitting on it
			return
		_challenge(t)
		return
	if flight == null:
		give_ball(first)
		return
	if t >= flight.t0 + flight.goal_at:
		_goal(flight.goal_end)
		return
	_keepers(t)
	if holder != NOBODY:
		return
	var p := ball_at(t)
	var sp := ball_vel(t).length()
	if t < flight.t0:
		return
	var best := NOBODY
	var bd := REACH if not _sliding() else SLIDE_REACH
	for i in PLACES:
		if places[i].who > 0 and places[i].who != link.id or not _free(i, t):
			continue                   # a friend says so when they have it
		if not _save.is_empty() and _save.k == i:
			continue                   # _keepers has made up his mind about this one
		var w := where(i)
		var d := Vector2(p.x - w.x, p.z - w.z).length()
		if d > bd or d > REACH and places[i].who == 0 or p.y > (2.1 if is_keeper(i) else 1.2):
			continue
		if sp > 11.0 and places[i].who == 0 and not is_keeper(i):
			if _tried.get(i, -1) == seq:
				continue
			_tried[i] = seq
			if _rng.randf() > 0.32:
				continue               # it goes past him
		best = i
		bd = d
	if best != NOBODY:
		_have(best)


func _have(i: int) -> void:
	give_ball(i)
	_last = i
	_think[i] = age() + _rng.randf_range(0.25, 0.6)
	if is_keeper(i):
		do_act(i, SportPose.CATCH)
		_think[i] = age() + 1.0


## Computer players stick a foot in.
func _challenge(t: float) -> void:
	var b := ball_at(t)
	for i in PLACES:
		if places[i].who > 0 or team(i) == team(holder) or is_keeper(i) or not _free(i, t):
			continue
		if Vector2(places[i].pos.x - b.x, places[i].pos.z - b.z).length() < 1.05:
			_cool[i] = t + _rng.randf_range(1.5, 2.6)      # and stands off again
			if t - held_t > 0.7 and not is_keeper(holder):
				_lunge(i, 0.55)
				return


func _lunge(i: int, chance: float) -> void:
	do_act(i, SportPose.TACKLE)
	if holder == NOBODY or team(holder) == team(i):
		return
	var from := holder
	if _rng.randf() > chance:
		return
	_cool[from] = age() + 0.9
	_last = i
	if _rng.randf() < 0.6:
		_have(i)
	else:                              # it squirts loose
		var way := facing(_yaw_of(i)).rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9))
		send_ball(ball_at(age()), way * 6.5 + Vector3(0, 1.4, 0), age())


func _yaw_of(i: int) -> float:
	var b := body_of(i)
	return places[i].yaw if places[i].who == 0 or b == null else b.global_rotation.y - global_rotation.y


func _goal(end: int) -> void:
	var by := 0 if end > 0 else 1
	goals[by] += 1
	scorer = _last if _last != NOBODY else by
	own_goal = team(scorer) != by
	played += age() - phase_t
	for i in PLACES:
		if team(i) == by:
			do_act(i, SportPose.CHEER)
		elif is_keeper(i):
			do_act(i, SportPose.SAD)
	_to(GOAL)


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	if phase != PLAY:
		return
	var now := age()
	match op:
		TOUCH:
			if holder == NOBODY and flight != null and now < flight.t0 + flight.goal_at and _free(i, now) \
					and ball_at(now).distance_to(where(i)) < 3.5:
				_have(i)
		SHOOT:
			if holder == i or holder == NOBODY and _last == i:
				_kick(i, a.clamp(Vector3(-15, 0.1, -24), Vector3(15, 2, 24)), b.limit_length(27.0), clampf(t, now - 0.4, now + 0.1))
		SLIDE:
			if n == 0:
				do_act(i, SportPose.TACKLE)
			elif holder != NOBODY and team(holder) != team(i) and not is_keeper(holder) and ball_at(now).distance_to(where(i)) < 3.0:
				_cool[holder] = now + 1.3
				if places[holder].who == 0:            # over he goes
					_down[holder] = now + 1.15
					do_act(holder, SportPose.DIVE_R if _rng.randf() < 0.5 else SportPose.DIVE_L)
				give_ball(i)
				_last = i
		ASK_FOR_IT:
			_asking = i
			_ask_t = now


func _kick(i: int, p: Vector3, v: Vector3, t: float) -> void:
	do_act(i, SportPose.KICK, t)
	send_ball(p, v, t)
	before = null
	_last = i
	_cool[i] = age() + 0.45


# ------------------------------------------------------------------ keepers

## Decides once for every shot whether it is saved, then acts it out.
func _keepers(t: float) -> void:
	if _save_for != seq:
		_save_for = seq
		_save = {}
		var v := flight.vel(flight.t0 + 0.01)
		var end := signf(v.z)
		var k := 7 if end > 0.0 else 6     # team 1 keeps the +z goal
		var line := end * (HALF.y - 0.7)
		var at := flight.passes_z(line)
		if at < INF and at > t and v.length() > 7.0 and places[k].who == 0 and (_last == NOBODY or team(_last) != team(k)):
			var p := flight.at(at)
			if absf(p.x) < MOUTH.x + 0.4 and p.y < MOUTH.y + 0.3:
				var gap := p.x - places[k].pos.x
				var time := at - t
				var reach := 0.75 + clampf(time - 0.2, 0.0, 0.5) * 3.2
				var chance := 1.02 - maxf(v.length() - 15.0, 0.0) * 0.035 - absf(gap) * 0.16
				_save = {"k": k, "at": at, "x": p.x, "y": p.y, "line": line, "gap": gap,
					"stops": absf(gap) < reach and _rng.randf() < chance, "went": false}
	if _save.is_empty():
		return
	var kp: int = _save.k
	if not _save.went and t > _save.at - 0.42:
		_save.went = true
		if absf(_save.gap) > 0.7:
			# his own left or right: he faces the other goal
			var to_right: bool = _save.gap * facing(places[kp].yaw).z < 0.0
			do_act(kp, SportPose.DIVE_R if to_right else SportPose.DIVE_L)
		else:
			do_act(kp, SportPose.CATCH)
	if _save.went:
		places[kp].pos.x = move_toward(places[kp].pos.x, _save.x - signf(_save.gap) * 0.5, get_physics_process_delta_time() * 4.0)
	if t >= _save.at and _save.stops:
		var hard := ball_vel(t).length() > 20.0 or absf(_save.gap) > 1.3
		var x: float = _save.x
		var line: float = _save.line
		_save = {}
		_last = kp
		if hard:                           # round the post, more or less
			send_ball(Vector3(x, 0.8, line), Vector3(signf(x) * 10.0, 2.5, -signf(line) * 3.5), t)
			before = null
			_cool[kp] = t + 0.6
		else:
			give_ball(kp)
			_think[kp] = t + 1.2


# ------------------------------------------------------------------ computer players

func _move_computers(delta: float) -> void:
	var t := age()
	if phase == KICKOFF or phase == GATHER:
		for i in PLACES:
			if places[i].who > 0:
				places[i].pos = Vector3(where(i).x, 0, where(i).z)
				continue
			var s := stand(i)
			steer(places[i], s.pos, 7.0, delta, s.pos + facing(s.yaw))
		return
	var b := ball_at(t)
	var side := team(holder) if holder != NOBODY else -1
	var chasers := [_chaser(0, t), _chaser(1, t)]
	for i in PLACES:
		var p := places[i]
		if p.who > 0:
			p.pos = Vector3(where(i).x, 0, where(i).z)
			continue
		if phase != PLAY:
			var to := p.pos
			if phase == GOAL and scorer != NOBODY and team(i) == (team(scorer) if not own_goal else 1 - team(scorer)) and i != scorer:
				to = p.pos.lerp(where(scorer), 0.8)
				if to.distance_to(where(scorer)) < 1.2:
					to = p.pos
			steer(p, to, 4.0, delta, b)
			continue
		if t < float(_down.get(i, 0.0)):
			p.speed = move_toward(p.speed, 0.0, 12.0 * delta)
			continue
		if i == holder:
			_with_ball(i, p, t, delta)
		elif is_keeper(i):
			var z := -attack(team(i)) * HALF.y
			var out := clampf(12.0 / maxf(absf(b.z - z), 1.0), 0.8, 1.6)
			var x := clampf(b.x * 0.16 * clampf(18.0 / maxf(absf(b.z - z), 1.0), 0.7, 2.2), -1.5, 1.5)
			if _save.is_empty() or _save.k != i:
				var loose := holder == NOBODY and Vector2(b.x - p.pos.x, b.z - p.pos.z).length() < 3.5 and ball_vel(t).length() < 6.0
				steer(p, Vector3(b.x, 0, b.z) if loose else Vector3(x, 0, z + attack(team(i)) * out), 4.6, delta, b)
		elif i == chasers[team(i)] and side != team(i):
			_chase(i, p, t, delta)
		else:
			steer(p, _off_ball(i, b, side), 5.6, delta, b)
		p.pos.x = clampf(p.pos.x, -HALF.x + 0.3, HALF.x - 0.3)
		p.pos.z = clampf(p.pos.z, -HALF.y + 0.3, HALF.y - 0.3)


## Who of this team goes for the ball: a computer player, unless a friend is on it.
func _chaser(which: int, t: float) -> int:
	var b := ball_at(t)
	var best := NOBODY
	var bd := INF
	for i in PLACES:
		if team(i) != which or is_keeper(i):
			continue
		var d := where(i).distance_to(b)
		if places[i].who > 0:
			# it is theirs: nobody runs at their elbow. But a friend who has been
			# passed by whoever has the ball needs somebody behind him.
			if d < 7.5 and (holder == NOBODY or (where(i).z - b.z) * attack(which) < 0.5):
				return NOBODY
			continue
		if not _free(i, t):
			d += 3.0
		if d < bd:
			bd = d
			best = i
	return best


func _chase(i: int, p: Place, t: float, delta: float) -> void:
	var to := ball_at(t)
	if holder == NOBODY and flight != null:
		var u := t
		while u < t + 3.0 and Vector2(flight.at(u).x - p.pos.x, flight.at(u).z - p.pos.z).length() > (u - t) * 5.7 + 0.3:
			u += 0.1
		to = flight.at(u)
	elif holder != NOBODY:                 # get between him and the goal
		var back := Vector3(-to.x * 0.4, 0, -attack(team(i)) * HALF.y - to.z).normalized()
		# he waits for his moment, then goes in once
		to += back * (0.3 if _free(i, t) and t - held_t > 0.6 else (STAND_OFF if ball_at(t).distance_to(Vector3(0, 0, -attack(team(i)) * HALF.y)) > 13.0 else 1.7))
	to.y = 0.0
	steer(p, to, 6.1, delta, ball_at(t))


## Where somebody without the ball is useful, and never on top of it.
func _off_ball(i: int, b: Vector3, side: int) -> Vector3:
	var to := _place_for(i, b, side)
	var d := Vector3(to.x - b.x, 0, to.z - b.z)
	var goal := Vector3(0, 0, -attack(team(i)) * HALF.y)
	var room := ROOM if side == team(i) or b.distance_to(goal) > 14.0 else 2.6      # near his own goal he closes in
	if d.length() < room:
		if d.length() < 0.5:
			d = Vector3(1 if i % 4 < 2 else -1, 0, 0)
		to = Vector3(b.x, 0, b.z) + d.normalized() * room
		if absf(to.x) > HALF.x - 1.0:      # no room that way: round the other side
			to.x = b.x - signf(to.x) * room * 0.8
	for j in PLACES:                       # nor on top of a mate
		var gap := to - where(j)
		gap.y = 0.0
		if j != i and team(j) == team(i) and gap.length() < 5.0:
			to += (gap.normalized() if gap.length() > 0.3 else Vector3(0, 0, -attack(team(i)))) * (5.0 - gap.length())
	return to.clamp(Vector3(1 - HALF.x, 0, 1 - HALF.y), Vector3(HALF.x - 1, 0, HALF.y - 1))


func _place_for(i: int, b: Vector3, side: int) -> Vector3:
	var way := attack(team(i))
	var lane: float = [0.0, -8.0, 8.0, 0.0][i / 2] * way
	if side == team(i):
		var ahead := [8.0, 6.5, -3.0, 0.0][i / 2] as float
		var to := Vector3(lane if absf(b.x - lane) > 3.0 else -signf(b.x + 0.01) * 8.0, 0, clampf(b.z + way * ahead, -20.0, 20.0))
		for j in PLACES:                   # not behind an opponent
			if team(j) != team(i) and where(j).distance_to(to) < 2.0:
				to.x += 2.5 * signf(to.x - where(j).x + 0.01)
		return to.clamp(Vector3(-13, 0, -21), Vector3(13, 0, 21))
	# goal side of an opponent who might get it
	var goal := Vector3(0, 0, -way * HALF.y)
	var mark := (i / 2) * 2 + (1 - team(i))
	var m := where(mark if not is_keeper(mark) else 1 - team(i))
	return m.lerp(goal, 0.22).lerp(b.lerp(goal, 0.45), 0.35)


func _with_ball(i: int, p: Place, t: float, delta: float) -> void:
	var way := attack(team(i))
	var goal := Vector3(0, 0, way * HALF.y)
	var far := p.pos.distance_to(goal)
	var near := _nearest_foe(i)
	if t >= float(_think.get(i, 0.0)):
		_think[i] = t + _rng.randf_range(0.25, 0.5)
		if _asking != NOBODY and team(_asking) == team(i) and t - _ask_t < 2.0 and _asking != i:
			_pass(i, _asking)
			_asking = NOBODY
			return
		if is_keeper(i):
			_pass(i, _best_mate(i))
			return
		if far < 18.0 and _rng.randf() < 0.25 + (18.0 - far) * 0.08:
			var aim := Vector3(_rng.randf_range(-2.3, 2.3), _rng.randf_range(0.2, 2.0), goal.z)
			_shoot(i, aim, _rng.randf_range(15.0, 20.0))
			return
		if near[1] < 2.4 and _rng.randf() < 0.4 or t - held_t > 4.0:
			var mate := _best_mate(i)
			if mate != NOBODY:
				_pass(i, mate)
				return
		var dodge: Vector3 = Vector3.ZERO
		if near[1] < 5.0 and near[0] != NOBODY:
			var off: Vector3 = p.pos - where(near[0])
			dodge = Vector3(signf(off.x + 0.01) * 3.5, 0, 0)
		_go[i] = p.pos + (goal - p.pos).normalized() * 5.0 + dodge
	var go: Vector3 = _go.get(i, goal)
	if not is_keeper(i):
		steer(p, go, 5.1, delta)
	else:
		p.speed = 0.0


func _nearest_foe(i: int) -> Array:
	var best := [NOBODY, INF]
	for j in PLACES:
		if team(j) != team(i) and where(j).distance_to(where(i)) < best[1]:
			best = [j, where(j).distance_to(where(i))]
	return best


## The mate a pass would do the most good.
func _best_mate(i: int) -> int:
	var from := where(i)
	var best := NOBODY
	var good := -INF
	for j in PLACES:
		if j == i or team(j) != team(i) or is_keeper(j):
			continue
		var to := where(j)
		var d := to.distance_to(from)
		if d < 3.0:
			continue
		var s := (to.z - from.z) * attack(team(i)) * 0.25 - absf(d - 9.0) * 0.12 + minf(_nearest_foe(j)[1], 5.0) * 0.7 + _rng.randf()
		if places[j].who > 0:
			s += 1.6                       # friends came to play
		for k in PLACES:                   # somebody in the way
			if team(k) != team(i) and Geometry3D.get_closest_point_to_segment(where(k), from, to).distance_to(where(k)) < 1.1:
				s -= 2.0
		if s > good:
			good = s
			best = j
	return best


func _foot(i: int) -> Vector3:
	var p := _held_at(i, age())
	return Vector3(clampf(p.x, -14.8, 14.8), maxf(p.y, 0.12), clampf(p.z, -23.8, 23.8))


## The kick that rolls to a mate, a little ahead of them.
func _pass_to(from: Vector3, j: int) -> Vector3:
	var to := where(j)
	var d := to.distance_to(from)
	var speed := clampf(6.5 + d * 0.62, 8.0, 17.0)
	to += (_vel[j] as Vector3).limit_length(5.5) * (d / speed) * 0.8
	var way := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	return way * speed + Vector3(0, 0.0 if d < 14.0 else 3.2, 0)


func _pass(i: int, j: int) -> void:
	if j == NOBODY:
		return
	var from := _foot(i)
	var v := _pass_to(from, j)
	places[i].yaw = yaw_to(v)
	_kick(i, from, v, age())
	if is_keeper(i):                       # nobody waits at his toes for it
		for k in PLACES:
			if team(k) != team(i) and where(k).distance_to(where(i)) < 5.0:
				_cool[k] = age() + 0.9


func _shoot(i: int, aim: Vector3, speed: float) -> void:
	var from := _foot(i)
	places[i].yaw = yaw_to(aim - from)
	_kick(i, from, BallFlight.lob(from, aim, speed), age())


# ------------------------------------------------------------------ on everybody's screen

## At their feet, tapped on ahead as they run; a keeper has it in his hands.
func _held_at(i: int, t: float) -> Vector3:
	if is_keeper(i) and phase == PLAY and places[i].who == 0:
		return hand_of(i)
	var b := body_of(i)
	var at := where(i)
	var fwd := facing(places[i].yaw)
	var sp := places[i].speed
	if b != null and b.is_inside_tree():
		var xf := b.get_global_transform_interpolated()
		at = to_ground(xf.origin)
		fwd = global_basis.inverse() * -xf.basis.z
		if places[i].who == link.id:
			sp = (world.player as Player).velocity.length()
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var tap := absf(sin(t * 5.0)) * clampf(sp / 6.0, 0.0, 1.0)
	return Vector3(at.x, 0.115, at.z) + fwd * (0.42 + tap * 0.42)


## A hard ball leaves a line in the air behind it.
func _streak(t: float) -> void:
	var im: ImmediateMesh = _trail.mesh
	im.clear_surfaces()
	var b := ball_now()
	var cam := get_viewport().get_camera_3d()
	_trail.visible = b[0] == NOBODY and b[1] != null and ball_vel(t).length() > 11.0 and cam != null
	if not _trail.visible:
		return
	var f: BallFlight = b[1]
	var eye_at := to_ground(cam.global_position)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 9:
		var s := maxf(t - k * 0.022, f.t0)
		var p := f.at(s)
		var side := f.vel(s + 0.001).cross(eye_at - p).normalized() * 0.1 * (1.0 - k / 9.0)
		for q: Vector3 in [p - side, p + side]:
			im.surface_set_color(Color(1, 1, 1, 0.5 * (1.0 - k / 8.0)))
			im.surface_add_vertex(q)
	im.surface_end()


func _show(_delta: float) -> void:
	var t := age()
	var b := ball_now()
	var f: BallFlight = b[1]
	if f != null and b[0] == NOBODY and f.v0.length() > 4.0 and t >= f.t0 and _kick_heard != BallFlight.ms(f.t0):
		_kick_heard = BallFlight.ms(f.t0)
		sfx("football_kick", f.p0, clampf(f.v0.length() * 0.4 - 8.0, -8.0, 2.0))
	_streak(t)
	if _last != _last_seen:
		if _last_seen != NOBODY and _last != NOBODY and is_keeper(_last) and team(_last) != team(_last_seen) and phase == PLAY:
			_say_it("SAVED!")
		_last_seen = _last
	if phase != _phase_seen:
		var was := _phase_seen
		_phase_seen = phase
		match phase:
			KICKOFF:
				var me := my_place()
				if me >= 0:
					world.cam.yaw = global_rotation.y + yaw_to(Vector3(0, 0, attack(team(me))))
					world.cam.pitch = -0.14
			PLAY:
				if was == KICKOFF:
					sfx("whistle_police", Vector3(0, 1.5, 0), -4.0)
			GOAL:
				var by := team(scorer) if not own_goal else 1 - team(scorer)
				sfx("gang_cheer", Vector3(0, 2, attack(by) * 14.0), 5.0)
				_paper.position = Vector3(0, 1.0, attack(by) * (HALF.y - 1.0))
				_paper.color = TEAM_COLOURS[by]
				_paper.restart()
				games.ground_set(kind).cheer()
				sfx("whistle_police", Vector3(0, 1.5, 0), -4.0)
			RESULT:
				sfx("whistle_police", Vector3(0, 1.5, 0), -2.0)
				sfx("gang_cheer", Vector3(0, 2, 0), 3.0)


# ------------------------------------------------------------------ me

## The way I am heading: the keys if I hold any, else the way my body faces.
func _my_way() -> Vector3:
	var move: Vector2 = world.input.move
	var d: Vector3 = -(world.player as Player).body.global_basis.z
	if move.length() > 0.3:
		d = Basis(Vector3.UP, world.cam.yaw) * Vector3(move.x, 0, -move.y)
	d = global_basis.inverse() * d
	d.y = 0.0
	return d.normalized()


## From above and behind, up the pitch, so that W is always towards their goal
## and nobody has to steer the view. Round the scorer when there is a goal.
func eye(_delta: float) -> Dictionary:
	var me := my_place()
	if me < 0 or not phase in [KICKOFF, PLAY, GOAL]:
		return {}
	if phase == GOAL and scorer != NOBODY and age() - phase_t > 0.9:
		var s := where(scorer)
		# from the middle's side of him, never through the net
		var dir := Vector3(-s.x, 0, -s.z + 0.01).normalized().rotated(Vector3.UP, (age() - phase_t) * 0.35 - 1.5)
		var from := s + dir * 4.8 + Vector3(0, 1.9, 0)
		from.z = clampf(from.z, -21.0, 21.0)
		return {"at": from, "to": s + Vector3(0, 1.15, 0), "fov": 46.0}
	var way := attack(team(me))
	var w := where(me)
	var b := ball_at(age())
	var f := w + (b - w).limit_length(14.0) * 0.38
	f.x = clampf(f.x, -9.0, 9.0)
	return {"at": Vector3(f.x, 8.0, f.z - way * 11.0), "to": Vector3(f.x, 0.4, f.z + way * 2.5), "fov": 52.0}


func _play(delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	var t := age()
	var slide := inp.jump
	inp.jump = false                       # Space is a tackle here
	var tap := inp.pass_ball and not _pass_was
	_pass_was = inp.pass_ball
	if phase != PLAY:
		_pull = -1.0
		_roll = -1.0
		return
	var b := ball_now()
	var mine: bool = b[0] == me
	(world.player as Player).foot_pace = PACE[1 if inp.sprint else 0] * (0.85 if mine else 1.0)
	# Q may be down before the ball gets here: let go as it does, first time
	var shot := -1.0
	if inp.shoot:
		_pull = maxf(_pull, 0.0) + delta
	else:
		shot = _pull
		_pull = -1.0
	_to_mate = _mate_that_way(me) if mine else NOBODY
	if mine:
		if shot >= 0.0:
			_i_shoot(clampf(shot / PULL_T, 0.0, 1.0))
		elif tap:
			_roll = 0.0
		elif _roll >= 0.0 and inp.pass_ball:
			_roll += delta
		elif _roll >= 0.0:
			_i_pass(clampf(_roll / PULL_T, 0.0, 1.0))
			_roll = -1.0
		return
	_roll = -1.0
	var p := ball_at(t)
	var w := where(me)
	var d := Vector2(p.x - w.x, p.z - w.z).length()
	if _sliding():
		if not _slide_won and t - _slide_t < SLIDE_T + 0.1 and b[0] != NOBODY and team(b[0]) != team(me) and not is_keeper(b[0]) and d < SLIDE_REACH:
			_slide_won = true
			_say_it("GOT IT!")
			_mine_first({"holder": me})
			ask(SLIDE, Vector3.ZERO, Vector3.ZERO, t, 1)
			return
	elif slide and t >= _my_cool and t - _slide_t > SLIDE_AGAIN:
		_slide_t = t
		_slide_from = Vector3(w.x, 0, w.z)
		_slide_dir = _my_way()
		_slide_won = false
		_my_cool = t
		_i_do(SportPose.TACKLE)
		ask(SLIDE)
		return
	if b[0] == NOBODY and b[1] != null and t >= _my_cool and t >= (b[1] as BallFlight).t0 and _asked_seq != seq:
		if d < (SLIDE_REACH if _sliding() else REACH) and p.y < (2.1 if is_keeper(me) else 1.2) and not ruling():
			_asked_seq = seq
			_mine_first({"holder": me})
			ask(TOUCH)
			return
	if tap:
		ask(ASK_FOR_IT)


func _say_it(what: String) -> void:
	_said = what
	_said_t = age()


## The way I head, helped into the goal if that is roughly where it is.
func _i_shoot(power: float) -> void:
	var me := my_place()
	var from := _foot(me)
	var way := _my_way()
	var line := attack(team(me)) * HALF.y
	var speed := lerpf(13.0, 25.0, power)
	var v := way * speed + Vector3(0, 0.8 + power * 4.2, 0)
	if way.z * line > 0.0:
		var x := from.x + way.x / way.z * (line - from.z)
		if absf(x) < 7.0:
			x = signf(x) * minf(absf(x) * 0.62, 2.6)
			v = BallFlight.lob(from, Vector3(x, 0.25 + power * power * 1.95, line), speed)
	_i_kick(from, v)


## The mate I face, or nobody.
func _mate_that_way(me: int) -> int:
	var from := where(me)
	var way := _my_way()
	var best := NOBODY
	var good := cos(deg_to_rad(38.0))
	for j in PLACES:
		if j == me or team(j) != team(me):
			continue
		var d := where(j) - from
		d.y = 0.0
		var s := way.dot(d.normalized()) - d.length() * 0.004
		if s > good:
			good = s
			best = j
	return best


## To the mate I face, else out into the open that way. Longer is harder.
func _i_pass(power: float) -> void:
	var me := my_place()
	var from := _foot(me)
	var j := _mate_that_way(me)
	if j == NOBODY:
		_i_kick(from, _my_way() * lerpf(8.0, 20.0, power))
		return
	var v := _pass_to(from, j)
	_i_kick(from, Vector3(v.x, 0, v.z) * lerpf(1.0, 1.4, power) + Vector3(0, v.y, 0))


func _i_kick(from: Vector3, v: Vector3) -> void:
	var t := age()
	_my_cool = t + 0.45
	_i_do(SportPose.KICK)
	_mine_first({"holder": NOBODY, "flight": BallFlight.make(t, from, v, _ball_rules())})
	ask(SHOOT, from, v, t)


func paint(h: Control, u: float) -> void:
	if phase == GATHER:
		return
	var me := my_place()
	var vs: Vector2 = h.get_viewport_rect().size
	var left := time_left()
	var clock := "%d:%02d" % [int(maxf(left, 0.0)) / 60, int(maxf(left, 0.0)) % 60] if left > 0.0 else "NEXT GOAL WINS"
	h.score_line(u, TEAMS[0], goals[0], TEAM_COLOURS[0], TEAMS[1], goals[1], TEAM_COLOURS[1], clock)
	match phase:
		KICKOFF:
			h.big(str(clampi(ceili(COUNT_IN - (age() - phase_t)), 1, 3)), u, GameHud.CREAM)
			if me >= 0:
				h.small(Vector2(vs.x * 0.5, vs.y * 0.44), "You play for %s%s. Score at the far end." % [TEAMS[team(me)], ", in goal" if is_keeper(me) else ""], u)
		GOAL:
			h.big("OWN GOAL!" if own_goal else "GOAL!", u, Color(0.98, 0.85, 0.45))
			h.small(Vector2(vs.x * 0.5, vs.y * 0.44), called(scorer) + (", oh no" if own_goal else ""), u)
		RESULT:
			h.big("A DRAW!" if winner == 2 else TEAMS[winner] + " WIN!", u, Color(0.98, 0.85, 0.45) if winner == 2 else TEAM_COLOURS[winner])
	if phase != PLAY or me < 0:
		return
	var t: bool = h.touch
	if ball_now()[0] == me:
		h.keys([["FIRE" if t else "Hold Q", "Shoot"], ["ZOOM" if t else "Hold P", "Pass the way you face"], ["RUN" if t else "Shift", "Sprint"]], u)
		if _pull >= 0.0 or _roll >= 0.0:
			h.power(clampf(maxf(_pull, _roll) / PULL_T, 0.0, 1.0), u, 0.55, 0.9)
	else:
		h.keys([["JUMP" if t else "Space", "Slide tackle"], ["ZOOM" if t else "P", "Call for the ball"], ["RUN" if t else "Shift", "Sprint"]], u)
	h.arrow(ball_at(age()), self, u)
	if age() - _said_t < 1.2:
		h.mid(_said, u, Color(0.6, 0.95, 0.6))
	if ball_now()[0] == me and _to_mate != NOBODY:
		var over: Vector2 = h.see(global_transform * (where(_to_mate) + Vector3(0, 2.15, 0)))
		if over != Vector2.INF:
			h.centred(over, "P", int(22 * u), Color(0.98, 0.85, 0.45))


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(goals[0])
	w.u8(goals[1])
	w.u8(first)
	w.u32(BallFlight.ms(played))
	w.u8(scorer)
	w.u8(1 if own_goal else 0)
	w.u8(winner + 1)
	w.u8(_last)


func _hear(r: NetPack.Reader) -> void:
	goals = [r.u8(), r.u8()]
	first = mini(r.u8(), 1)
	played = r.u32() / 1000.0
	var s := r.u8()
	scorer = s if s < PLACES else NOBODY
	own_goal = r.u8() == 1
	winner = mini(r.u8(), 3) - 1
	var l := r.u8()
	_last = l if l < PLACES else NOBODY
