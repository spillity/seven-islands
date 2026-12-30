class_name VehicleAudio
extends Node3D
## A vehicle's sounds: horn (per profile), siren loop on siren vehicles, and
## on a Vehicle parent an engine (idle and drive loops crossfaded and
## pitched by a simulated rpm), tyre skid, crash hits, start and stop.
## The vehicle Adi drives has two more layers, high revs and off the gas, and
## with speed come wind and tyres on tar.
## Horns and siren: tools/audio/gen_horns.py. Engines and hits:
## tools/audio/sfx/ (base rpm per loop in ENGINES, from art/audio/sfx/README.md).

## kind -> [engine set, idle rpm the loop was rendered at, drive rpm, redline]
const ENGINES := {
	"scooter": ["scooter", 1500.0, 5400.0, 7500.0],
	"motorbike": ["bike", 1250.0, 4800.0, 8500.0],
	"heavy": ["heavy", 780.0, 2600.0, 5000.0],
	"auto": ["auto", 1150.0, 3300.0, 5000.0],
	"taxi": ["taxi", 760.0, 2900.0, 5000.0],
	"hatch": ["car", 850.0, 3300.0, 6200.0],
	"car": ["car", 850.0, 3300.0, 6200.0],
	"police_jeep": ["suv", 800.0, 2500.0, 4200.0],
	"suv": ["suv", 800.0, 2500.0, 4200.0],
	"tempo": ["tempo", 950.0, 2700.0, 4000.0],
	"bus": ["bus", 650.0, 1900.0, 2800.0],
}
const HIGH := 1.55               ## the high loop was rendered at this many times the drive rpm
const ACTIVE_R := 45.0           ## engines further than this from the camera stay off

static var _streams := {}

var _horn: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var _idle: AudioStreamPlayer3D
var _drive: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _high: AudioStreamPlayer3D    ## these four only while Adi drives it
var _over: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _gas := 0.0                  ## the foot, smoothed: engines do not switch between sounds
var _vehicle: Vehicle
var _eng: Array = []
var _rpm := 0.0
var _running := false
var siren_on := false


## The siren loops by its import settings (art/audio/siren.wav.import).
static func stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var path := "res://art/audio/%s.wav" % id
		if not ResourceLoader.exists(path):
			path = "res://art/audio/real/%s.ogg" % id      # field recordings win
		if not ResourceLoader.exists(path):
			path = "res://art/audio/sfx/%s.ogg" % id
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis and (id.begins_with("engine_") and not id.contains("_st") or id in ["tyre_skid", "wind_rush", "tyre_roll"]):
			(s as AudioStreamOggVorbis).loop = true
		_streams[id] = s
	return _streams[id]


func _p3(s: AudioStream, unit: float, maxd: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.unit_size = unit
	p.max_distance = maxd
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(p)
	return p


## ENGINES key for a vehicle kind: its own row, else by its roster class and
## weight; "" for pedal vehicles.
static func engine_set(kind: String) -> String:
	if ENGINES.has(kind):
		return kind
	var e := VehicleRoster.entry(kind)
	match str(e.get("class", "")):
		"cycle", "trike", "handcart", "thela": return ""
		"scooter", "moped": return "scooter"
		"bike": return "motorbike"
		"goods3w", "auto": return "auto"
		"bus": return "bus"
		"truck":
			return "tempo" if float(e.dims.L) < 6.0 else "heavy"
		"van": return "tempo"
	match str(e.get("role", "")):
		"taxi": return "taxi"
	return "suv" if float(e.get("dims", {}).get("H", 1.5)) > 1.75 else "car"


func setup(horn_id: String, has_siren: bool) -> void:
	name = "Audio"
	_horn = _p3(stream(horn_id), 8.0, 120.0)
	if has_siren:
		_siren = _p3(stream("siren"), 14.0, 220.0)


func _ready() -> void:
	_vehicle = get_parent() as Vehicle
	if _vehicle == null:
		return
	if engine_set(_vehicle.kind) == "":
		_skid = _p3(stream("tyre_skid"), 6.0, 60.0)     # pedal power: no engine
		_vehicle.tipped.connect(func() -> void: _one_shot("bike_fall"))
		return
	_eng = ENGINES.get(engine_set(_vehicle.kind), ENGINES.hatch)
	_idle = _p3(stream("engine_%s_idle" % _eng[0]), 5.0, 60.0)
	_drive = _p3(stream("engine_%s_drive" % _eng[0]), 6.0, 80.0)
	_skid = _p3(stream("tyre_skid"), 6.0, 60.0)
	_rpm = _eng[1]
	_vehicle.crashed.connect(_on_crash)
	_vehicle.tipped.connect(func() -> void: _one_shot("bike_fall" if _vehicle.is_two_wheeler() else "crash_heavy"))


func honk() -> void:
	if _horn and _horn.stream and not _horn.playing:
		_horn.play()


func set_siren(on: bool) -> void:
	siren_on = on and _siren != null
	if _siren == null or not is_inside_tree():
		return
	if siren_on and not _siren.playing:
		_siren.play()
	elif not siren_on and _siren.playing:
		_siren.stop()


func _one_shot(id: String, db := 0.0) -> void:
	var s := stream(id)
	if s == null:
		return
	var p := _p3(s, 7.0, 90.0)
	p.volume_db = db
	p.pitch_scale = randf_range(0.93, 1.07)
	p.finished.connect(p.queue_free)
	p.play()


func _on_crash(strength: float, _other: Node) -> void:
	if strength > 9.0:
		_one_shot("crash_heavy")
	else:
		_one_shot("crash_light", -2.0)
	if _vehicle.is_two_wheeler() and strength > 7.5:
		_one_shot("bike_fall")


func _physics_process(delta: float) -> void:
	if _vehicle == null or _idle == null:
		return
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_position) < ACTIVE_R
	var on := (_vehicle.occupied or absf(_vehicle.speed()) > 1.0) and near and (not _vehicle.freeze or _vehicle.puppet)
	if on != _running:
		_running = on
		if on:
			if _vehicle.occupied:
				_one_shot("engine_start_bike" if _vehicle.is_two_wheeler() else "engine_start_car", -4.0)
			_idle.play()
			_drive.play(randf() * 0.5)
		else:
			_idle.stop()
			_drive.stop()
			_skid.stop()
			_layers_off()
			if _vehicle.occupied == false and near:
				_one_shot("engine_stop", -6.0)
		return
	if not _running:
		return
	var spec := _vehicle.spec
	var v_fwd := _vehicle.speed()
	var speed_t := clampf(absf(v_fwd) / float(spec.top_speed), 0.0, 1.0)
	var throttle := _vehicle.input.throttle if _vehicle.occupied else 0.3
	var gears := int(_vehicle.profile.gears)
	var within := speed_t
	if gears > 0:
		within = clampf(speed_t * gears - (_vehicle.gear - 1), 0.0, 1.0)
	var idle_rpm: float = _eng[1]
	var red: float = _eng[3]
	var target := lerpf(idle_rpm, red, 0.18 + 0.72 * within) if speed_t > 0.03 or throttle > 0.05 else idle_rpm
	if gears <= 0:   # CVT scooter: rpm rises with throttle then holds
		target = lerpf(idle_rpm, red * 0.85, clampf(throttle * 0.6 + speed_t * 0.5, 0.0, 1.0))
	target += throttle * (red - idle_rpm) * 0.08
	_rpm = lerpf(_rpm, target, 1.0 - exp(-8.0 * delta))
	var eng_load := clampf(throttle * 0.8 + speed_t * 0.4, 0.0, 1.0)
	_idle.pitch_scale = clampf(_rpm / idle_rpm, 0.6, 2.5)
	_drive.pitch_scale = clampf(_rpm / float(_eng[2]), 0.45, 2.0)
	if _vehicle.occupied and not _vehicle.puppet:
		_blend(delta, throttle, v_fwd)
	else:
		_layers_off()
		_idle.volume_db = linear_to_db(maxf(0.02, 1.0 - eng_load * 0.9))
		_drive.volume_db = linear_to_db(maxf(0.02, 0.25 + eng_load * 0.75)) + (0.0 if _vehicle.occupied else -6.0)
	# skid: tyres past their grip, or a locked back wheel
	var loud := _vehicle.tyres.skid
	var skid := loud > (0.12 if _skid.playing else 0.3)
	if skid and not _skid.playing:
		_skid.play()
	elif not skid and _skid.playing:
		_skid.stop()
	if skid:
		_skid.volume_db = linear_to_db(clampf(loud, 0.1, 1.0))


func _layers_on() -> void:
	if _high == null:
		_high = _p3(stream("engine_%s_high" % _eng[0]), 6.0, 80.0)
		_over = _p3(stream("engine_%s_over" % _eng[0]), 6.0, 60.0)
		_wind = _p3(stream("wind_rush"), 6.0, 40.0)
		_roll = _p3(stream("tyre_roll"), 6.0, 40.0)
	for p: AudioStreamPlayer3D in [_high, _over, _wind, _roll]:
		p.volume_db = -60.0
		p.play(randf() * 0.5)


func _layers_off() -> void:
	if _high == null or not _high.playing:
		return
	for p: AudioStreamPlayer3D in [_high, _over, _wind, _roll]:
		p.stop()


## Four engine loops, each at the revs it was made for, handed over with equal
## power as the revs climb, and the gas chooses between pulling and rolling.
func _blend(delta: float, throttle: float, v_fwd: float) -> void:
	if _high == null or not _high.playing:
		_layers_on()
	_gas = lerpf(_gas, throttle, 1.0 - exp(-(12.0 if throttle > _gas else 7.0) * delta))
	var idle_rpm: float = _eng[1]
	var mid: float = _eng[2]
	_high.pitch_scale = clampf(_rpm / (mid * HIGH), 0.5, 1.6)
	_over.pitch_scale = _drive.pitch_scale
	var up := smoothstep(idle_rpm * 1.15, lerpf(idle_rpm, mid, 0.55), _rpm)     # idle -> drive
	var top := smoothstep(mid * 1.0, mid * HIGH, _rpm)                          # drive -> high
	# the gas is off for a moment at every gear change
	var gas := _gas * (0.25 if _vehicle.changing_gear() else 1.0)
	var pull := sqrt(clampf(0.12 + 0.88 * gas, 0.0, 1.0))
	_idle.volume_db = _db(sqrt(1.0 - up) * 0.95)
	_drive.volume_db = _db(sqrt(up * (1.0 - top)) * pull * 0.95)
	_high.volume_db = _db(sqrt(up * top) * pull * 0.9)
	_over.volume_db = _db(sqrt(up) * sqrt(1.0 - clampf(gas, 0.0, 1.0)) * 0.9)
	var fast := clampf(absf(v_fwd) / 24.0, 0.0, 1.3)
	_wind.pitch_scale = 0.75 + 0.5 * fast
	_wind.volume_db = _db(pow(fast, 1.8) * (1.0 if _vehicle.is_two_wheeler() else 0.7))
	_roll.pitch_scale = 0.7 + 0.55 * fast
	_roll.volume_db = _db(fast * 0.75 if _vehicle.is_grounded() or _vehicle.is_two_wheeler() else 0.0)


static func _db(x: float) -> float:
	return linear_to_db(maxf(0.001, x))
