class_name MomentDirector
extends Node
## Offers a Mumbai Moment (StoryMoments) every couple of minutes while Adi has
## nothing else on: somebody a little way ahead waves, with a pink marker, and
## walks off if he does not come. Also lets the street greet him by name.

const FIRST := 70.0                ## seconds of free roaming before the first
const EVERY := Vector2(110.0, 190.0)
const WAIT := 75.0                 ## how long they stand and wave
const LEAVE_R := 130.0
const PINK := Color(0.95, 0.42, 0.55)
const ECHO_EVERY := Vector2(35.0, 75.0)

var world: Node3D
var offer := {}                    ## the moment on offer
var enabled := true
var _t := FIRST
var _echo_t := 25.0
var _waited := 0.0
var _person: Humanoid
var _last := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "Moments"
	_rng.randomize()


func _free() -> bool:
	return enabled and not world.runner.is_running() and world.heat.level == 0 and not world.cutscene.active and world.ride == null \
		and not world.transit.riding() and not world.meter.carrying() and not world.deliveries.active and world.state.is_done("rider_1") \
		and world.hud.big_t <= 0.0


func tick(delta: float, focus: Vector3) -> void:
	if not _free():
		if not offer.is_empty():
			withdraw()
		return
	_echo_t -= delta
	if _echo_t <= 0.0:
		_echo_t = _rng.randf_range(ECHO_EVERY.x, ECHO_EVERY.y)
		_echo()
	if offer.is_empty():
		_t -= delta
		if _t <= 0.0:
			_t = 12.0              # no good spot: look again soon
			_make(focus)
		return
	_waited += delta
	if _waited > WAIT or focus.distance_to(offer.start) > LEAVE_R:
		withdraw()


## Which moments can come up now; the last one never repeats.
func choices() -> Array:
	var out := StoryMoments.KINDS.filter(func(k: String) -> bool:
		return k != _last and (k != "selfie" or world.state.is_done("a3_rhea")))
	# new ones first
	var fresh := out.filter(func(k: String) -> bool: return not world.state.flags.has("moment_" + k))
	return fresh if not fresh.is_empty() else out


func _make(focus: Vector3) -> void:
	var list := choices()
	var kind: String = list[_rng.randi() % list.size()]
	var at := Places.random_drop(focus, 30.0, 70.0, world.state.month(), _rng.randi())
	if at.distance_to(focus) < 20.0:
		return
	for id in world.giver_markers:
		if world.giver_markers[id].global_position.distance_to(at) < 18.0:
			return
	place(StoryMoments.make(kind, at, world.state.month(), _rng.randi()))


func place(m: Dictionary) -> void:
	if m.is_empty():
		return
	withdraw()
	offer = m
	_waited = 0.0
	_person = SceneCast.create(m.who)
	_person.set_shadows(true)
	world.add_child(_person)
	_person.global_position = m.start + world._giver_offset(m.start)
	_person.set_state("wave")
	mark()
	world.hud.toast("Somebody is waving at you. (pink marker)", 3.5)


## The giver markers were rebuilt: put this one back.
func mark() -> void:
	if offer.is_empty() or world.giver_markers.has("moment"):
		return
	world._add_giver_marker("moment", offer.start, PINK)


func withdraw() -> void:
	offer = {}
	_t = _rng.randf_range(EVERY.x, EVERY.y)
	if _person:
		_person.queue_free()
		_person = null
	if world.giver_markers.has("moment"):
		world.giver_markers["moment"].queue_free()
		world.giver_markers.erase("moment")


## Adi said yes: hands the moment over to run.
func take() -> Dictionary:
	var m := offer
	_last = m.get("moment", "")
	withdraw()
	return m


## Somebody he passes knows him from what he has done.
func _echo() -> void:
	if world.extras.banter.speaking():
		return
	var open := []
	for i in StoryMoments.ECHOES.size():
		if world.state.is_done(StoryMoments.ECHOES[i][0]) and not world.state.flags.has("echo_%d" % i):
			open.append(i)
	if open.is_empty():
		return
	var pick: int = open[-1]       # the latest thing he did is what they talk about
	world.state.flags["echo_%d" % pick] = true
	world.extras.banter.play([[StoryMoments.ECHOES[pick][1], StoryMoments.ECHOES[pick][2]]], 0.2)


func _process(_delta: float) -> void:
	if _person and world.player:
		var to: Vector3 = world.adi_spot() - _person.global_position
		to.y = 0.0
		if to.length() > 0.5:
			_person.basis = _person.basis.slerp(Basis.looking_at(to.normalized(), Vector3.UP), 0.1).orthonormalized()
