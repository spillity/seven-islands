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
var _escape_t := 0.0
var _fight_shown := -1


func start(m: Dictionary) -> void:
	mission = m
	step_index = -1
	state = State.RUNNING
	snapped.clear()
	shot.clear()
	flags.clear()
	reps.clear()
	_next()


func is_running() -> bool:
	return state == State.RUNNING


func step() -> Dictionary:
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
	step_index += 1
	while step_index < mission.steps.size() and not _step_on(mission.steps[step_index]):
		step_index += 1
	if step_index >= mission.steps.size():
		state = State.DONE
		completed.emit(mission.duplicate())
		return
	var s := step()
	match s.type:
		"run":
			time_left = s.time
			timer_changed.emit(time_left)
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


func _emit_objective() -> void:
	var s := step()
	match s.type:
		"goto", "run":
			objective.emit(s.text, s.pos, true)
		"chase":
			objective.emit(s.text, chase_pos, true)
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
	match s.type:
		"goto", "run":
			if s.type == "run":
				time_left -= delta
				timer_changed.emit(time_left)
				if time_left <= 0.0:
					_fail("Too late. The customer cancelled.")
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
		"escape":
			_escape_t += delta
			if _escape_t > 1.0 and heat_level == 0:
				_next()
		"fight":
			var was := fight_left
			if was != _fight_shown:
				_fight_shown = was
				_emit_objective()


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
	var choices: Array = s.get("choices", [])
	if choice >= 0 and choice < choices.size():
		var c: Dictionary = choices[choice]
		if c.has("flag"):
			flags[c.flag] = true
		if c.has("rep"):
			reps.append(c.rep)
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
		_fail("The troupe lost the beat. Bhau sighs.")


func _fail(reason: String) -> void:
	state = State.FAILED
	failed.emit(mission.duplicate(), reason)


func abort() -> void:
	state = State.IDLE
	mission = {}
	step_index = -1
