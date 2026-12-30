class_name StreetJobs
extends Node3D
## Races and drift trials on the street, for anyone who turns up on wheels.
## They run through MissionRunner ("race" and "drift" steps) like any other
## mission; this holds the list, the rival's car and the marks for the gates.
## They can be done as often as he likes: more stars pay more.

const COLOR := Color(0.96, 0.36, 0.22)
const AFTER := "rider_1"           ## the mission that gives Adi his wheels
const GATE_EVERY := 110.0          ## m
const PACE := 0.5                  ## three-star average, share of the ride's top speed
const PACE_MIN := 6.5              ## m/s
const PACE_MAX := 11.5
const AGAIN_PAY := 20

const JOBS := [
	{"id": "job_race_sea", "kind": "race", "title": "Sea face sprint", "at": "sea_curve", "length": 900.0, "seed": 2, "reward": 80, "car": "hatch", "who": "Raju"},
	{"id": "job_race_market", "kind": "race", "title": "Backstreet dash", "at": "grant_road", "length": 900.0, "seed": 6, "reward": 100, "car": "taxi", "who": ""},
	{"id": "job_race_fort", "kind": "race", "title": "Fort run", "at": "fort_fountain", "length": 1000.0, "seed": 36, "reward": 120, "car": "bada_sahab", "who": ""},
	{"id": "job_drift_sea", "kind": "drift", "title": "Sideways by the sea", "at": "sea_flat", "radius": 140.0, "secs": 60.0, "points": [300, 900, 2000], "reward": 80},
	{"id": "job_drift_point", "kind": "drift", "title": "Slide at the point", "at": "nariman_point", "radius": 130.0, "secs": 60.0, "points": [400, 1100, 2400], "reward": 100},
	{"id": "job_drift_maidan", "kind": "drift", "title": "Round the maidan", "at": "azad_maidan", "radius": 140.0, "secs": 75.0, "points": [500, 1400, 3000], "reward": 120},
]

var world: Node3D
var rival: CarChase
var _gates: Array[WorldMarker] = []
var _slides := 0.0                 ## Chaos.drift_total when the trial began


func _ready() -> void:
	name = "StreetJobs"


static func entry(id: String) -> Dictionary:
	for j: Dictionary in JOBS:
		if j.id == id:
			return j
	return {}


## Those whose streets are open by now.
static func open_now(state: StoryState) -> Array:
	if not state.is_done(AFTER):
		return []
	return JOBS.filter(func(j: Dictionary) -> bool: return MapData.get_map().district_open(Places.pos(j.at), state.month()))


## Why he can't start on what he came on; "" = off he goes. Bikes fall over
## long before they drift like a car.
static func refuses(id: String, v: Vehicle) -> String:
	if v == null:
		return "come back on wheels"
	if entry(id).kind == "drift" and v.is_two_wheeler():
		return "bring a car or an auto"
	return ""


## The mission to run. `top` is the top speed of what he came on: a race is
## as hard on a scooter as in a sports car.
static func mission(id: String, top := 22.0, month := 12) -> Dictionary:
	var j := entry(id)
	if j.is_empty():
		return {}
	var m := {"id": id, "title": j.title, "strand": "Street", "type": "Race" if j.kind == "race" else "Drift",
		"giver": "", "job": true, "reward": j.reward, "start": Places.pos(j.at)}
	if j.kind == "drift":
		m["steps"] = [{"type": "drift", "text": "Turn and hold Space to slide!", "pos": Places.pos(j.at), "radius": j.radius, "time": j.secs, "points": j.points}]
		return m
	var path := Places.street_route(Places.pos(j.at), j.length, j.seed, month)
	var gates: Array[Vector3] = []
	var so_far := 0.0
	var since := 0.0
	for i in range(1, path.size()):
		var d := path[i - 1].distance_to(path[i])
		so_far += d
		since += d
		if since >= GATE_EVERY or i == path.size() - 1:
			gates.append(path[i])
			since = 0.0
	var pace := pace_for(top)
	m["steps"] = [{"type": "race", "text": "Race to the marker", "path": path, "gates": gates, "length": so_far, "pace": pace,
		"times": [so_far / pace, so_far / (pace * 0.8), so_far / (pace * 0.4)]}]
	return m


static func pace_for(top: float) -> float:
	return clampf(top * PACE, PACE_MIN, PACE_MAX)


## A race or trial is about to start: on the line, facing the right way.
func line_up(m: Dictionary) -> void:
	var v: Vehicle = world.player.in_vehicle
	var s: Dictionary = m.steps[0]
	if v == null or s.type != "race":
		return
	world.traffic.clear_around(s.path[0], 14.0)
	var way: Vector3 = s.path[1] - s.path[0]
	way.y = 0.0
	for o: Vehicle in world.vehicles:
		if o != v and o.global_position.distance_to(s.path[0]) < 9.0:      # one he left on the line
			o.place(s.path[0] - way.normalized() * 14.0 + Vector3(0, 0.2, 0), way.normalized())
	v.place(s.path[0] + Vector3(0, 0.2, 0), way.normalized())
	BlockStreamer.update_focus(s.path[0])


func on_step(s: Dictionary) -> void:
	clear()
	if s.type == "drift":
		_slides = world.chaos.drift_total
	if s.type != "race":
		return
	var j := entry(world.runner.mission.id)
	rival = CarChase.new()
	rival.car = j.car
	rival.who = j.who
	rival.pace = float(s.pace) * 0.92
	rival.setup(s.path, null)
	rival.begin_at(2.0, 3.0)
	add_child(rival)
	_show_gates()


func clear() -> void:
	if rival:
		rival.queue_free()
		rival = null
	for g in _gates:
		g.queue_free()
	_gates.clear()


## The gate after the next one shows too, so the way ahead can be read.
func _show_gates() -> void:
	for g in _gates:
		g.queue_free()
	_gates.clear()
	var s: Dictionary = world.runner.step()
	var n: int = world.runner.gate + 1
	if n < s.gates.size():
		var mk := WorldMarker.make(COLOR, true, 3.0)
		add_child(mk)
		mk.global_position = s.gates[n]
		_gates.append(mk)


## How far round he is, in metres along the route.
func progress(at: Vector3) -> float:
	var s: Dictionary = world.runner.step()
	var gate: Vector3 = s.gates[world.runner.gate]
	return minf((world.runner.gate + 1) * GATE_EVERY, s.length) - Vector2(gate.x - at.x, gate.z - at.z).length()


var _gate_shown := -1


func tick(at: Vector3) -> void:
	var runner: MissionRunner = world.runner
	match runner.step_type():
		"race":
			if rival == null:
				return
			rival.player_ready = runner.count_in <= 0.0
			runner.ahead = not rival.finished and progress(at) > rival.along()
			rival.lead = rival.along() - progress(at)
			if _gate_shown != runner.gate:
				_gate_shown = runner.gate
				_show_gates()
		"drift":
			if Vector2(at.x - runner.step().pos.x, at.z - runner.step().pos.z).length() > float(runner.step().radius):
				world.chaos.drift.lose()
			elif runner.count_in <= 0.0:
				runner.points = world.chaos.drift_total - _slides + world.chaos.drift.points
			else:
				_slides = world.chaos.drift_total
				world.chaos.drift.bank()


## What it pays: the full sum for every star he did not have yet.
static func pay(m: Dictionary, before: int, stars: int) -> int:
	return int(m.reward) * maxi(stars - before, 0) + (AGAIN_PAY if stars <= before else 0)
