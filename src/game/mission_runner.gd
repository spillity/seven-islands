class_name MissionRunner
extends RefCounted
## Plays one mission's steps in order. Has no nodes of its own: the game
## world feeds it the player's position each tick and answers its requests
## (show dialogue, spawn the runner, open the rhythm game) through signals,
## then reports back with talk_done / snap_taken / rhythm_done. That keeps
## the whole mission flow unit-testable without a scene.

signal step_started(step: Dictionary)
signal objective(text: String, pos: Vector3, has_pos: bool)
signal timer_changed(seconds_left: float)
signal completed(mission: Dictionary)
signal failed(mission: Dictionary, reason: String)
signal pay_requested(amount: int)

enum State { IDLE, RUNNING, DONE, FAILED }

const SNAP_CONE := 18.0             ## degrees off-centre a photo target may be

var mission: Dictionary = {}
var step_index := -1
var state := State.IDLE
var time_left := 0.0
var gate_shut := false             ## a level crossing is down in front of Adi (set by the world)
var chase_pos := Vector3.ZERO      ## where the chased NPC is now (set by the world)
var chase_at_end := false          ## the world sets this when the runner reaches its path end
var rattle := 0.0                  ## car chase: seconds spent on his tail
var snapped := {}                  ## target id -> true
var flags := {}                    ## flags picked in this mission's dialogue
var reps: Array[String] = []
var global_flags := {}             ## flags from earlier missions (StoryState.flags), set by the world
var heat_level := 0                ## the world's wanted level, for escape steps
var shot := {}                     ## shoot step: target id -> true
var fight_left := 0                ## fight step: goons still standing (set by Combat)
var velocity := Vector3.ZERO       ## how Adi (or what he drives) moves, set by the world
var watched := false               ## tail step: the man in front is looking back
var spill := 0.0                   ## 0..1 of what he carries is lost (steps with "load")
var suspicion := 0.0               ## 0..1: tail, stall and timed talks. At 1 the game is up
var clock := 0.0                   ## stall step: minutes wasted so far
var spots_seen := {}               ## stall step: sights already shown
var _smooth_v := Vector3.ZERO
var _still := 0.0
var _trail: Array = []             ## stall step: [seconds, position] behind the bus
var _trail_t := 0.0
var _talk_from := -1               ## first of the timed talks in a row, to start again from
var _aside := {}                   ## a talk step played before the next one (a choice's "then")
var _escape_t := 0.0
var _fight_shown := -1

var score := MissionScore.new()
var tries := 0                     ## times the step going on now has been failed
var gate := 0                      ## race step: the next one to drive through
var count_in := 0.0                ## race and drift steps: seconds until GO
var points := 0.0                  ## drift step
var ahead := true                  ## race step: in front of the rival (set by the world)
var _leg_new := false

const TRY_SPARE := 0.15            ## more time for every failed go at a step
const TRY_SPARE_MAX := 0.45

signal said(line: Array)           ## a line spoken while playing goes on (stall sights)


func start(m: Dictionary) -> void:
	mission = m
	step_index = -1
	state = State.RUNNING
	snapped.clear()
	shot.clear()
	flags.clear()
	reps.clear()
	suspicion = 0.0
	_talk_from = -1
	_aside = {}
	score = MissionScore.new()
	tries = 0
	count_in = 0.0
	_next()


func is_running() -> bool:
	return state == State.RUNNING


func step() -> Dictionary:
	if not _aside.is_empty():
		return _aside
	if step_index < 0 or step_index >= mission.get("steps", []).size():
		return {}
	return mission.steps[step_index]


func step_type() -> String:
	return step().get("type", "")


func has_flag(f: String) -> bool:
	return flags.has(f) or global_flags.has(f)


## Steps gated with if_flag / unless_flag run only when that flag was (or
## was not) chosen, in this mission or any earlier one.
func _step_on(s: Dictionary) -> bool:
	if s.has("if_flag") and not has_flag(s.if_flag):
		return false
	if s.has("unless_flag") and has_flag(s.unless_flag):
		return false
	return true


func _next() -> void:
	_aside = {}
	step_index += 1
	_leg_new = true
	if _retrying:
		_retrying = false
	else:
		tries = 0
	while step_index < mission.steps.size() and not _step_on(mission.steps[step_index]):
		step_index += 1
	if step_index >= mission.steps.size():
		state = State.DONE
		completed.emit(mission.duplicate())
		return
	var s := step()
	spill = 0.0
	_smooth_v = velocity
	if s.type == "talk" and s.has("timer"):
		if _talk_from < 0:
			_talk_from = step_index
			suspicion = 0.0
	else:
		_talk_from = -1
		if s.type in ["tail", "stall"]:
			suspicion = 0.0
	match s.type:
		"tail":
			chase_at_end = false
			chase_pos = s.path[0]
			_still = 0.0
		"stall":
			clock = 0.0
			spots_seen.clear()
			_trail.clear()
			_trail_t = 0.0
			_still = 0.0
		"run":
			time_left = s.time * spare()
			timer_changed.emit(time_left)
		"race":
			gate = 0
			count_in = 3.0
			time_left = 0.0
		"drift":
			points = 0.0
			count_in = 3.0
			time_left = s.time
		"chase":
			chase_at_end = false
			chase_pos = s.path[0]
			rattle = 0.0
		"escape":
			_escape_t = 0.0
		"pay":
			pay_requested.emit(int(s.amount))
			step_started.emit(s)
			_next()
			return
		"give":
			# a gun handed over: the world gives it, nothing to wait for
			step_started.emit(s)
			_next()
			return
		"shoot":
			shot.clear()
		"fight":
			fight_left = s.get("enemies", []).size()
	step_started.emit(s)
	_emit_objective()


## A step that keeps going wrong gets easier: more seconds on the clock.
func spare() -> float:
	return 1.0 + minf(tries * TRY_SPARE, TRY_SPARE_MAX)


func _emit_objective() -> void:
	var s := step()
	match s.type:
		"race":
			objective.emit("%s  %d/%d" % [s.text, gate, s.gates.size()], s.gates[gate], true)
		"drift":
			objective.emit(_drift_text(), s.pos, false)
		"goto", "run":
			objective.emit(s.text, s.pos, true)
		"chase", "tail":
			objective.emit(s.text, chase_pos, true)
		"stall":
			var sp := next_spot(Vector3.INF)
			objective.emit(s.text, sp.get("pos", Vector3.ZERO), not sp.is_empty())
		"shoot":
			objective.emit("%s (%d/%d)" % [s.text, shot.size(), s.targets.size()], _next_shoot_pos(), true)
		"fight":
			objective.emit("%s (%d left)" % [s.text, fight_left], s.get("pos", Vector3.ZERO), s.has("pos"))
		"snap":
			var left: Array[String] = []
			for t in s.targets:
				if not snapped.has(t.id):
					left.append(t.name)
			objective.emit("%s (%d/%d): %s" % [s.text, s.targets.size() - left.size(), s.targets.size(), ", ".join(left)], _next_snap_pos(), true)
		_:
			objective.emit(s.get("text", ""), Vector3.ZERO, false)


func _next_shoot_pos() -> Vector3:
	for t in step().targets:
		if not shot.has(t.id):
			return t.pos
	return Vector3.ZERO


## Shoot step: a target was hit.
func target_shot(id: String) -> void:
	if state != State.RUNNING or step_type() != "shoot" or shot.has(id):
		return
	shot[id] = true
	if shot.size() >= step().targets.size():
		_next()
	else:
		_emit_objective()


## Fight step: the last goon is down.
func fight_done() -> void:
	if state == State.RUNNING and step_type() == "fight":
		_next()


## Adi was taken to hospital (or the thana) mid-mission.
func fail_now(reason: String) -> void:
	if state == State.RUNNING:
		_fail(reason)


func _next_snap_pos() -> Vector3:
	for t in step().targets:
		if not snapped.has(t.id):
			return t.pos
	return Vector3.ZERO


## Called every frame while running. focus = player or vehicle position;
## vehicle_kind = "" on foot.
func tick(delta: float, focus: Vector3, vehicle_kind: String) -> void:
	if state != State.RUNNING:
		return
	var s := step()
	if MissionScore.timed(s.type):
		if _leg_new and tries == 0:
			score.leg(s, focus)
		if count_in <= 0.0:
			score.clock += delta
	_leg_new = false
	match s.type:
		"race":
			_tick_race(delta, focus, vehicle_kind)
		"drift":
			_tick_drift(delta, focus, vehicle_kind)
		"goto", "run":
			if s.type == "run":
				if not (gate_shut and s.get("gate_holds_clock", false)):
					time_left -= delta
				timer_changed.emit(time_left)
				if time_left <= 0.0:
					_fail(s.get("late", "Too late. Again!"))
					return
			if s.has("load"):
				_tick_load(delta, s)
				if state != State.RUNNING:
					return
			if _need_ok(s, vehicle_kind) and _flat_dist(focus, s.pos) <= s.radius:
				_next()
		"chase":
			var d := _flat_dist(focus, chase_pos)
			if s.has("car"):
				_tick_car(delta, d, s)
			elif d <= s.catch:
				_next()
			elif d > s.lose:
				_fail("You lost him in the lanes.")
			elif chase_at_end:
				_fail("He got away.")
			else:
				objective.emit(s.text, chase_pos, true)
		"tail":
			_tick_tail(delta, _flat_dist(focus, chase_pos), s)
		"stall":
			_tick_stall(delta, focus, s)
		"escape":
			_escape_t += delta
			if _escape_t > 1.0 and heat_level == 0:
				_next()
		"fight":
			var was := fight_left
			if was != _fight_shown:
				_fight_shown = was
				_emit_objective()


const BACK_ON := 12.0               ## seconds to get back on after a fall

## Thrown off or got out: there is a moment to pick the bike up again.
func _walked_off(delta: float, vehicle_kind: String, reason: String) -> bool:
	_on_foot = _on_foot + delta if vehicle_kind == "" else 0.0
	if _on_foot > BACK_ON:
		_on_foot = 0.0
		_fail(reason)
		return true
	return false


## From one gate to the next, against the rival and the clock.
func _tick_race(delta: float, focus: Vector3, vehicle_kind: String) -> void:
	var s := step()
	if count_in > 0.0:
		count_in -= delta
		return
	if _walked_off(delta, vehicle_kind, "You got out. The race goes on without you."):
		return
	time_left += delta
	timer_changed.emit(time_left)
	if time_left > float(s.times[2]):
		_fail("Everybody has gone home.")
	elif _flat_dist(focus, s.gates[gate]) < float(s.get("radius", 13.0)):
		gate += 1
		if gate < s.gates.size():
			_emit_objective()
			return
		score.fixed = 3 if time_left <= float(s.times[0]) else (2 if ahead or time_left <= float(s.times[1]) else 1)
		_next()


## Points for sliding, inside a circle and before the time is up.
func _tick_drift(delta: float, focus: Vector3, vehicle_kind: String) -> void:
	var s := step()
	if count_in > 0.0:
		count_in -= delta
		return
	if _walked_off(delta, vehicle_kind, "No wheels, no drift."):
		return
	time_left -= delta
	timer_changed.emit(maxf(time_left, 0.0))
	var out := _flat_dist(focus, s.pos) > float(s.radius)
	objective.emit("Too far away. Points only count near the marker." if out else _drift_text(), s.pos, out)
	if time_left > 0.0:
		return
	var n := drift_stars()
	if n == 0:
		_fail("%d points. You need %d." % [int(points), s.points[0]])
		return
	score.fixed = n
	_next()


func drift_stars() -> int:
	return step().points.filter(func(p: int) -> bool: return points >= p).size()


func _drift_text() -> String:
	var s := step()
	var n := drift_stars()
	return "%s  %d points%s" % [s.text, int(points), ", %d for %s" % [s.points[n], ["one star", "two stars", "three stars"][n]] if n < 3 else ", three stars!"]


## A car can't be grabbed: stay on his tail until his nerve goes.
func _tick_car(delta: float, d: float, s: Dictionary) -> void:
	rattle = clampf(rattle + (delta if d <= s.catch else -delta * 0.4), 0.0, s.hold)
	if rattle >= s.hold:
		_next()
	elif d > s.lose:
		_fail("The car is gone. Get back on his tail.")
	else:
		var bars := int(round(rattle / s.hold * 10.0))
		var tip := "H to honk" if d <= s.catch else "get closer"
		objective.emit("%s  [%s%s]  %s" % [s.text, "|".repeat(bars), ".".repeat(10 - bars), tip], chase_pos, true)


const LOAD_EASY := 3.2              ## m/s2 a careful rider stays under

## Something that spills or breaks: every hard brake, launch and corner costs
## a little, a knock costs a lot. `load` is {name, fragile, lost}.
func _tick_load(delta: float, s: Dictionary) -> void:
	var was := _smooth_v
	_smooth_v = _smooth_v.lerp(velocity, clampf(delta * 6.0, 0.0, 1.0))
	var a := Vector2(_smooth_v.x - was.x, _smooth_v.z - was.z).length() / maxf(delta, 0.001)
	if a > LOAD_EASY:
		spill += minf(a - LOAD_EASY, 6.0) * 0.045 * float(s.load.get("fragile", 1.0)) * delta
	if spill >= 1.0:
		_fail(s.load.get("lost", "It's all over the road."))


## A crash, felt by whatever is being carried and by passengers.
func jolt(strength: float) -> void:
	if state != State.RUNNING:
		return
	var s := step()
	if s.has("load") and strength > 2.0:
		spill += clampf(strength * 0.05, 0.08, 0.45) * float(s.load.get("fragile", 1.0))
	elif s.type == "stall":
		suspicion += clampf(strength * 0.02, 0.05, 0.2)


## Following someone who must not notice: too close is suspicious, moving while
## he looks back is worse, too far loses him. Done where his walk ends.
func _tick_tail(delta: float, d: float, s: Dictionary) -> void:
	var near: float = s.get("near", 7.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	var up := 0.0
	if watched and speed > 0.6 and d < 34.0:
		up = 0.75
	elif d < near:
		up = 0.55
	elif watched and d < near * 1.6:
		up = 0.3
	suspicion = clampf(suspicion + (up if up > 0.0 else -0.12) * delta, 0.0, 1.0)
	if suspicion >= 1.0:
		_fail(s.get("spotted", "He saw you."))
	elif d > float(s.get("far", 55.0)):
		_fail("You lost him in the crowd.")
	elif chase_at_end:
		_next()
	else:
		objective.emit("STAND STILL. He's looking." if watched else s.text, chase_pos, true)


const MIN_PER_S := 0.32             ## stall step: minutes lost per second of driving about

## Wasting the passengers' time without them noticing: the clock runs while the
## bus moves, sights buy goodwill, standing still or passing the same corner
## twice makes them look up.
func _tick_stall(delta: float, focus: Vector3, s: Dictionary) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_trail_t += delta
	_still = _still + delta if speed < 1.5 else 0.0
	var up := -0.012
	var why := ""
	if speed > 3.0:
		clock += MIN_PER_S * delta
	if _still > 4.0:
		up = 0.07
		why = "They're looking at their watches. Move!"
	else:
		for k in _trail:
			if _trail_t - k[0] > 25.0 and _flat_dist(focus, k[1]) < 14.0:
				up = 0.06
				why = "\"Didn't we pass this already?\" Turn off!"
				break
	if _trail.is_empty() or _flat_dist(focus, _trail[-1][1]) > 12.0:
		_trail.append([_trail_t, focus])
	suspicion = clampf(suspicion + up * delta, 0.0, 1.0)
	for sp in s.get("spots", []):
		if not spots_seen.has(sp.name) and _flat_dist(focus, sp.pos) < 26.0:
			spots_seen[sp.name] = true
			clock += float(sp.get("minutes", 6.0))
			suspicion = maxf(0.0, suspicion - 0.4)
			for l in sp.get("lines", []):
				said.emit(l)
	if suspicion >= 1.0:
		_fail(s.get("spotted", "They've called another bus."))
		return
	if clock >= float(s.minutes):
		_next()
		return
	var to := next_spot(focus)
	var label := why if why != "" else "%s  Next sight: %s" % [s.text, to.get("name", "anywhere, just keep moving")]
	objective.emit(label, to.get("pos", Vector3.ZERO), not to.is_empty())


## The nearest sight not shown yet, or {}.
func next_spot(from: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for sp in step().get("spots", []):
		if spots_seen.has(sp.name):
			continue
		var d := _flat_dist(from, sp.pos) if from != Vector3.INF else 0.0
		if d < best_d:
			best_d = d
			best = sp
	return best


## A hands-on step (sneak, serve, haul) ended with this score, 0..1.
func game_done(score: float) -> void:
	if state != State.RUNNING or not step_type() in ["sneak", "serve", "haul"]:
		return
	if score >= step().get("pass", 0.6):
		_next()
	else:
		_fail(step().get("fail", "Not quite. Again."))


## A horn blast right behind him shakes him more.
func honked_at(distance: float) -> void:
	if state == State.RUNNING and step_type() == "chase" and step().has("car") and distance <= step().catch:
		rattle = minf(rattle + 0.6, step().hold)


## A reel take finished: how well Adi kept her in frame (0..1). A bad take is
## just shot again.
func reel_done(score: float) -> void:
	if state != State.RUNNING or step_type() != "reel":
		return
	if score >= step().get("pass", 0.68):
		_next()
	else:
		step_started.emit(step())


func _need_ok(s: Dictionary, vehicle_kind: String) -> bool:
	match s.get("need", "any"):
		"foot":
			return vehicle_kind == ""
		"vehicle":
			if s.has("vehicle"):
				return vehicle_kind == s.vehicle
			return vehicle_kind != ""
	return true


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The world finished playing a cutscene step.
func cutscene_done() -> void:
	if state == State.RUNNING and step_type() == "cutscene":
		_next()


## Dialogue finished. choice = index into the step's choices, or -1.
func talk_done(choice := -1) -> void:
	if state != State.RUNNING or step_type() != "talk":
		return
	var s := step()
	if not _aside.is_empty():
		_next()
		return
	var choices: Array = s.get("choices", [])
	if choice >= 0 and choice < choices.size():
		var c: Dictionary = choices[choice]
		if c.has("flag"):
			flags[c.flag] = true
		if c.has("rep"):
			reps.append(c.rep)
		suspicion = clampf(suspicion + float(c.get("sus", 0.0)), 0.0, 1.0)
		if s.has("timer") and suspicion >= 1.0:
			_fail(s.get("spotted", "Your story fell apart. Start it again."))
			return
		if c.has("then"):
			# somebody answers what was picked before the mission moves on
			_aside = {"type": "talk", "speaker": s.get("speaker", ""), "lines": c.then}
			step_started.emit(_aside)
			return
	_next()


## The step to go back to after a failure: a timed talk starts over from its
## first question, everything else from the step itself.
func retry() -> void:
	state = State.RUNNING
	_retrying = true
	_aside = {}
	if _talk_from >= 0 and mission.steps[step_index].type == "talk":
		step_index = _talk_from
		_talk_from = -1
	step_index -= 1
	_next()


## A photo was taken from cam_pos looking along cam_fwd. `visible_fn` (pos)
## -> bool answers line of sight. Returns the ids captured by this shot.
func snap_taken(cam_pos: Vector3, cam_fwd: Vector3, visible_fn: Callable = Callable()) -> Array[String]:
	var got: Array[String] = []
	if state != State.RUNNING or step_type() != "snap":
		return got
	for t in step().targets:
		if snapped.has(t.id):
			continue
		var to: Vector3 = t.pos - cam_pos
		var d := to.length()
		if d > t.range or d < 1.0:
			continue
		if cam_fwd.normalized().dot(to / d) < cos(deg_to_rad(SNAP_CONE)):
			continue
		if visible_fn.is_valid() and not visible_fn.call(t.pos):
			continue
		snapped[t.id] = true
		got.append(t.id)
	if snapped.size() >= step().targets.size():
		_next()
	elif not got.is_empty():
		_emit_objective()
	return got


## Rhythm game finished with this share of notes hit (0..1).
func rhythm_done(score: float) -> void:
	if state != State.RUNNING or step_type() != "rhythm":
		return
	if score >= step().get("pass", 0.6):
		_next()
	else:
		_fail(step().get("fail", "The troupe lost the beat. Bhau sighs."))


var _retrying := false
var _on_foot := 0.0


func _fail(reason: String) -> void:
	state = State.FAILED
	tries += 1
	score.fails += 1
	failed.emit(mission.duplicate(), reason)


func abort() -> void:
	state = State.IDLE
	mission = {}
	_aside = {}
	step_index = -1
