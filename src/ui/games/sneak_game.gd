class_name SneakGame
extends MiniGame
## Take something from under somebody's nose: hold SPACE to move the hand
## while they look away, let go before they turn round. They twitch first.
## Step: {who, item: "velvet"|"bag"|"ledger"|"ball", seconds, nerve, lines}.
## `nerve` 0..1 shortens the time they look away.

enum Eye { AWAY, TURNING, LOOKING }

const REACH := 0.30             ## seconds of moving in plain sight that is forgiven

var eye := Eye.AWAY
var progress := 0.0
var alarm := 0.0
var looks := 0
var _eye_t := 0.0
var _seen := 0.0
var _watcher: Humanoid
var _arm: Node3D
var _item: Node3D
var _item_at := Vector3.ZERO
var _yaw := PI
var _rng := RandomNumberGenerator.new()
var _bot_wait := 0.0


func _begin() -> void:
	progress = 0.0
	alarm = 0.0
	looks = 0
	_yaw = PI
	_rng.seed = str(step.get("who", "")).hash()
	_watcher = stage.person(step.get("who", "Watchman"), Vector3(-0.35, 0, 0.75), PI)
	if step.get("asleep", false):
		stage.box(Vector3(-0.35, 0.22, 0.95), Vector3(0.6, 0.44, 0.5), Color(0.42, 0.28, 0.17))
	stage.box(Vector3(0, 0.45, 0.0), Vector3(2.6, 0.9, 0.62), Color(0.36, 0.21, 0.13))
	stage.box(Vector3(0, 0.915, 0.0), Vector3(2.7, 0.03, 0.70), Color(0.55, 0.36, 0.21), null, 0.4)
	if step.has("shop"):
		_shopfront(str(step.shop))
	_item = Node3D.new()
	stage.add_child(_item)
	_item_at = Vector3(0.22, 0.93, 0.10)
	match str(step.get("item", "velvet")):
		"velvet":
			stage.box(Vector3(0, 0.035, 0), Vector3(0.24, 0.07, 0.17), Color(0.42, 0.05, 0.14), _item, 0.9)
			for i in 7:
				var a := PI * i / 6.0
				stage.ball(Vector3(cos(a) * 0.075, 0.082, sin(a) * 0.055 - 0.02), Vector3.ONE * 0.022, Color(1.0, 0.78, 0.22), _item, 0.2)
			for x: float in [-0.75, -0.5, 0.65, 0.9]:
				stage.box(Vector3(x, 0.96, 0.08), Vector3(0.18, 0.06, 0.14), Color(0.13, 0.16, 0.34), null, 0.9)
		"bag":
			stage.box(Vector3(0, 0.16, 0), Vector3(0.62, 0.32, 0.32), Color(0.09, 0.34, 0.24), _item, 0.8)
			stage.box(Vector3(0, 0.16, -0.165), Vector3(0.40, 0.10, 0.01), Color(0.92, 0.90, 0.82), _item)
			stage.box(Vector3(0, 0.345, 0), Vector3(0.24, 0.04, 0.05), Color(0.08, 0.08, 0.08), _item)
			for x: float in [-0.85, 0.95]:
				stage.box(Vector3(x, 1.06, 0.05), Vector3(0.45, 0.26, 0.4), Color(0.90, 0.88, 0.82))
		"ledger":
			stage.box(Vector3(0, 0.03, 0), Vector3(0.24, 0.06, 0.32), Color(0.66, 0.07, 0.09), _item, 0.6)
			stage.box(Vector3(0.005, 0.03, 0), Vector3(0.235, 0.045, 0.31), Color(0.93, 0.89, 0.78), _item)
			for x: float in [-0.7, 0.75]:
				stage.box(Vector3(x, 0.97, 0.05), Vector3(0.24, 0.08, 0.32), Color(0.30, 0.26, 0.20))
		_:
			stage.ball(Vector3(0, 0.036, 0), Vector3.ONE * 0.072, Color(0.80, 0.90, 0.25), _item)
	_item.position = _item_at
	_arm = stage.arm()
	stage.look(Vector3(0.12, 1.58, -1.25), Vector3(-0.02, 1.12, 0.35), 56.0)
	_eye(Eye.AWAY)
	_pose()


## The back wall of the shop he is standing in: the board, and shelves of
## gold on red cloth. Without it the counter stands in the open street.
func _shopfront(sign_text: String) -> void:
	var wood := Color(0.30, 0.17, 0.10)
	stage.box(Vector3(0, 1.5, 1.06), Vector3(4.4, 3.0, 0.1), Color(0.52, 0.10, 0.12), null, 0.9)
	for x: float in [-2.25, 2.25]:
		stage.box(Vector3(x, 1.5, 0.66), Vector3(0.12, 3.0, 0.7), wood)
	stage.box(Vector3(-1.1, 1.72, 0.99), Vector3(1.4, 0.46, 0.08), Color(0.12, 0.06, 0.04))
	var l := Label3D.new()
	l.font = UiFonts.main()
	l.text = sign_text.replace(" · ", "\n")
	l.font_size = 64
	l.pixel_size = 0.0022
	l.modulate = Color(1.0, 0.80, 0.30)
	l.position = Vector3(-1.1, 1.72, 0.94)
	l.rotation.y = PI
	stage.add_child(l)
	for row in 3:
		var y := 0.74 + row * 0.3
		stage.box(Vector3(0, y, 0.96), Vector3(4.0, 0.04, 0.12), wood)
		for i in 15:
			var x := -1.75 + i * 0.25
			stage.ball(Vector3(x, y + 0.09, 0.96), Vector3(0.11, 0.13 if (i + row) % 3 == 0 else 0.08, 0.04), Color(1.0, 0.76, 0.24), null, 0.25)


func _eye(to: Eye) -> void:
	eye = to
	var nerve: float = step.get("nerve", 0.4)
	match to:
		Eye.AWAY:
			_eye_t = _rng.randf_range(1.5, 3.2) * lerpf(1.15, 0.62, nerve)
			if _rng.randf() < 0.25 * nerve and looks > 1:
				_eye_t = 0.55                 # a second look, straight after
			_watcher.acting().act(["scratch", "look_down", "shrug", "wipe"][_rng.randi() % 4])
		Eye.TURNING:
			_eye_t = lerpf(0.62, 0.42, nerve)
			sound("whoosh", -14.0)
		Eye.LOOKING:
			_eye_t = _rng.randf_range(0.9, 1.9)
			_seen = 0.0
			looks += 1
			_watcher.acting().act("tilt")


func _tick(delta: float) -> void:
	_eye_t -= delta
	if _eye_t <= 0.0:
		_eye([Eye.TURNING, Eye.LOOKING, Eye.AWAY][eye])
	var moving := held.has(KEY_SPACE)
	if moving:
		progress = minf(1.0, progress + delta / float(step.get("seconds", 6.0)))
		if eye == Eye.LOOKING:
			_seen += delta
			if _seen > REACH:
				alarm += 0.55
				_seen = -1.2               # says something before getting angrier
				stage.shake(1.0)
				sound("ui_back", 2.0)
				if alarm >= 1.0:
					end(0.0, "CAUGHT!", RED)
				else:
					shout("\"Hm?\"", ORANGE, 0.9)
	else:
		progress = maxf(0.0, progress - delta * 0.015)
	var want := {Eye.AWAY: PI, Eye.TURNING: PI * 0.66, Eye.LOOKING: 0.0}[eye] as float
	_yaw = lerp_angle(_yaw, want, clampf(delta * (11.0 if eye == Eye.LOOKING else 6.0), 0.0, 1.0))
	_watcher.rotation.y = _yaw
	_watcher.look(0.0, -0.12 if eye == Eye.LOOKING else 0.0)
	_pose()
	if progress >= 1.0:
		sound("coins")
		end(1.0 - alarm * 0.3, "GOT IT", TEAL)


## The hand goes out over the first two thirds and comes back with the thing.
func _pose() -> void:
	var out := smoothstep(0.0, 0.62, progress) if progress < 0.62 else 1.0 - smoothstep(0.62, 1.0, progress)
	var sway := Vector3(sin(t * 5.0), cos(t * 6.3), 0) * 0.004 * (2.0 if eye == Eye.LOOKING else 1.0)
	var grip := _item_at + Vector3(0, 0.09, -0.10)
	_arm.position = Vector3(0.42, 0.86, -0.82).lerp(grip, out) + sway
	_arm.look_at_from_position(stage.to_global(_arm.position), stage.to_global(_arm.position + (grip - Vector3(0.50, 0.60, -1.35)).normalized()), Vector3.UP, true)
	if progress >= 0.62:
		_item.position = _arm.position + Vector3(0, -0.09, 0.10)


func _auto(_delta: float) -> void:
	if eye == Eye.AWAY and _eye_t > 0.05:
		held[KEY_SPACE] = true
	else:
		held.erase(KEY_SPACE)


func _touch_key(_p: Vector2) -> int:
	return KEY_SPACE


func _paint(vs: Vector2, u: float) -> void:
	var c := Vector2(vs.x * 0.5, vs.y - 60 * u)
	bar(c + Vector2(60 * u, 0), Vector2(460, 16) * u, progress, TEAL, "")
	cap(c - Vector2(290 * u, 0), "HOLD" if get_node_or_null("/root/Config") and get_node("/root/Config").is_touch() else "SPACE", eye == Eye.AWAY, 110.0)
	var head := stage.on_screen(_watcher.position + Vector3(0, 1.95, 0))
	head.y = maxf(head.y, 124.0 * u)
	match eye:
		Eye.AWAY: put(head, "move", 20.0, Color(TEAL.lightened(0.4), 0.9))
		Eye.TURNING: put(head, "?", 52.0, ORANGE)
		Eye.LOOKING: put(head, "!  FREEZE", 38.0, RED)
	if alarm > 0.0:
		put(Vector2(vs.x * 0.5, vs.y - 112 * u), "One more slip and it's over", 18.0, ORANGE)
