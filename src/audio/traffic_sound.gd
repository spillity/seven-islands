class_name TrafficSound
extends Node3D
## The nearest few vehicles in the traffic can be heard: their engine, louder
## and higher as they come past. A handful of players moves from car to car.

const VOICES := 4
const HEARD := 34.0              ## m
const PICK_EVERY := 0.2
const SOUND := 340.0             ## m/s, for the drop in pitch as one goes by

var world: Node
var _on: Array = []              ## [AudioStreamPlayer3D, RoadTraffic.Car or null, gen, gain]
var _pick_t := 0.0


func _ready() -> void:
	name = "TrafficSound"
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 5.0
		p.max_distance = HEARD * 1.5
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		add_child(p)
		_on.append([p, null, 0, 0.0])


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or world.traffic == null:
		return
	var ear := cam.global_position
	_pick_t -= delta
	if _pick_t <= 0.0:
		_pick_t = PICK_EVERY
		_pick(ear)
	for v in _on:
		var p: AudioStreamPlayer3D = v[0]
		var c: RoadTraffic.Car = v[1]
		var gone: bool = c == null or c.parked or c.gen != v[2] or c.at.distance_to(ear) > HEARD
		v[3] = move_toward(v[3], 0.0 if gone else 1.0, delta * 4.0)
		if gone and v[3] <= 0.0:
			v[1] = null
			if p.playing:
				p.stop()
			continue
		if c == null or c.parked:
			continue
		p.global_position = c.at + Vector3(0, 0.7, 0)
		var to := (ear - c.at).normalized()
		var closing := (c.fwd * c.speed).dot(to)
		p.pitch_scale = clampf((0.5 + 0.045 * c.speed) * SOUND / (SOUND - clampf(closing, -30.0, 30.0) * 1.6), 0.4, 1.6)
		p.volume_db = linear_to_db(maxf(0.001, v[3] * clampf(0.25 + c.speed * 0.05, 0.0, 0.8)))


func _pick(ear: Vector3) -> void:
	var near: Array = []
	for c: RoadTraffic.Car in world.traffic.cars:
		if c.parked or c.walker:
			continue
		var d := c.at.distance_to(ear)
		if d < HEARD:
			near.append([d, c])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near = near.slice(0, VOICES)
	for n in near:
		var free = null
		var has := false
		for v in _on:
			has = has or v[1] == n[1]
			if v[1] == null and free == null:
				free = v
		if has or free == null:
			continue
		var c: RoadTraffic.Car = n[1]
		var set_of := VehicleAudio.engine_set(VehicleRoster.drive_kind(c.kind))
		if set_of == "":
			continue
		var s := VehicleAudio.stream("engine_%s_drive" % VehicleAudio.ENGINES[set_of][0])
		if s == null:
			continue
		free[1] = c
		free[2] = c.gen
		free[3] = 0.0
		free[0].stream = s
		free[0].play(randf() * 0.8)
