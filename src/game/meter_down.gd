class_name MeterDown
extends Node3D
## Meter Down: driving the Rikku auto or the Pankhudi taxi outside missions,
## Adi gets waved down. Stop by the passenger to pick them up, drive them to
## their drop, and the meter pays: the real Mumbai fare for the distance
## driven, plus a tip that shrinks with every bump. Get out halfway and they
## leave without paying.

const SEEK_EVERY := 6.0          ## seconds after a drop before the next wave
const PICKUP_R := 7.0
const DROP_R := 11.0
const STOP_SPEED := 1.6
const CHAT_EVERY := 22.0
const CHAT := [
	"भैया, थोड़ा जल्दी। ऑफिस में बॉस खड़ा है।",
	"Meter chalu hai na? Pichhli baar wale ne loot liya tha.",
	"अरे, यहाँ से लेफ्ट ले लो, शॉर्टकट है।",
	"Baarish aane wali hai, dekh lena.",
	"गाना बदलो ना भैया, ये बहुत पुराना है।",
	"Bas yahin kahin hai, aage wala signal.",
]
const BOARD := ["चलो भैया, सीधा चलो।", "Meter down kar do.", "जल्दी चलो, ट्रेन पकड़नी है।"]

signal paid(fare: int, tip: int)
signal left_angry

enum State { OFF, SEEK, PICKUP, RIDE }

var state := State.OFF
var target := Vector3.ZERO
var dest := Vector3.ZERO
var kind := "auto"
var meter_m := 0.0
var bumps := 0
var month := 6
var passenger: Humanoid
var _t := 0.0
var _chat_t := 0.0
var _seed := 1
var _rng := RandomNumberGenerator.new()
var toast_fn: Callable = Callable()   ## (text, seconds)


func _ready() -> void:
	name = "MeterDown"
	_rng.seed = 4242


func is_on() -> bool:
	return state != State.OFF


func carrying() -> bool:
	return state == State.RIDE


func objective_text() -> String:
	match state:
		State.PICKUP: return "Meter Down: someone is waving. Stop next to them."
		State.RIDE: return "Meter Down: drop your passenger"
	return ""


func meter_text() -> String:
	if state != State.RIDE:
		return ""
	var km := Fares.real_km(meter_m)
	return "METER  ₹%d  ·  %.1f km" % [Fares.meter(kind, km), km]


## Every frame. `v` is what Adi drives (null on foot); `allowed` is false in
## missions or while wanted.
func update(delta: float, v: Vehicle, allowed: bool) -> void:
	var driving_fare := v != null and VehicleRoster.role(v.kind) in ["auto", "taxi"]
	if state == State.RIDE and not driving_fare:
		_say("Abe, beech raste mein?! Paisa nahi milega.")
		_end_passenger(false)
		left_angry.emit()
	if not driving_fare or not allowed:
		if state != State.RIDE:
			_stop()
		return
	kind = VehicleRoster.role(v.kind)
	var p := v.global_position
	var slow := absf(v.speed()) < STOP_SPEED
	match state:
		State.OFF:
			state = State.SEEK
			_t = 2.0
		State.SEEK:
			_t -= delta
			if _t <= 0.0:
				_spawn_passenger(p)
		State.PICKUP:
			if passenger and _flat(p, passenger.global_position) > 0.5:
				passenger.look_at(Vector3(p.x, passenger.global_position.y, p.z), Vector3.UP)
			var d := _flat(p, target)
			if d > 300.0:
				_end_passenger(false)
				state = State.SEEK
				_t = 1.0
			elif d < PICKUP_R and slow:
				_board(p)
		State.RIDE:
			meter_m += absf(v.speed()) * delta
			_chat_t -= delta
			if _chat_t <= 0.0:
				_chat_t = CHAT_EVERY
				_say(CHAT[_rng.randi() % CHAT.size()])
			if _flat(p, dest) < DROP_R and slow:
				_drop()


func on_bump() -> void:
	if state == State.RIDE:
		bumps += 1
		_say(["अरे आराम से!", "Bhaiya, gaadi chala rahe ho ya tank?", "मेरी कमर!"][_rng.randi() % 3])


func _spawn_passenger(from: Vector3) -> void:
	_seed += 1
	target = Places.random_drop(from, 60.0, 150.0, month, _seed * 31 + 7)
	if target == from:
		_t = 3.0
		return
	if passenger == null:
		# one of the street people already built: a new body stops the game for 0.1 s
		passenger = Humanoid.create(_seed % Humanoid.VARIANTS)
		passenger.name = "Passenger"
		add_child(passenger)
	passenger.visible = true
	passenger.global_position = target
	passenger.set_speed(0.0)
	passenger.set_state("wave")
	state = State.PICKUP


func _board(_p: Vector3) -> void:
	_seed += 1
	dest = Places.random_drop(target, 350.0, 1100.0, month, _seed * 17 + 3)
	if passenger:
		passenger.visible = false
		passenger.set_state("loco")
	meter_m = 0.0
	bumps = 0
	_chat_t = CHAT_EVERY * 0.6
	state = State.RIDE
	_say(BOARD[_rng.randi() % BOARD.size()])


func _drop() -> void:
	var fare := Fares.for_game_m(kind, meter_m)
	var tip := maxi(0, int(roundf(fare * 0.15)) - bumps * 5)
	paid.emit(fare, tip)
	if passenger:
		passenger.global_position = dest
		passenger.visible = true
	_end_passenger(true)


func _end_passenger(keep_visible: bool) -> void:
	if passenger and not keep_visible:
		passenger.visible = false
	state = State.SEEK
	_t = SEEK_EVERY
	meter_m = 0.0


func _stop() -> void:
	if passenger:
		passenger.visible = false
	state = State.OFF


func _say(t: String) -> void:
	if toast_fn.is_valid():
		toast_fn.call(t, 3.0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
