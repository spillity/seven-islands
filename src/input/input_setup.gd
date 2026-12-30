extends Node
## Registers the input map in code (keeps project.godot readable) and turns
## keyboard and mouse into a PlayerInput each frame (autoload "InputSetup").

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"interact": [KEY_F, KEY_E],
	"talk": [KEY_T],
	"horn": [KEY_H],
	"handbrake": [KEY_SPACE],
	"jump": [KEY_SPACE],
	"reload": [KEY_R],
	"cycle_gun": [KEY_Q],
	"shoot": [KEY_Q],
	"pass_ball": [KEY_P],
	"swap_shoulder": [KEY_X],
}

var desktop := PlayerInput.new()
var _mouse_look := Vector2.ZERO
var _fire_was := false
var _slot := 0
var _notches := 0
var _q_since := -1                 ## ms when Q went down, -1 when it is up
const HOLD_MS := 180               ## Q held longer than this opens the gun wheel


func _ready() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_look += event.relative * 0.004
	# here and not from the keyboard's state: a number that answers a question
	# in a dialogue never gets this far
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
		_slot = event.physical_keycode - KEY_0
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_notches = -1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_notches = 1


## Fills `out` from keyboard and mouse. Touch UI adds on top of this.
func read_desktop(out: PlayerInput) -> void:
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	out.move = v
	out.sprint = Input.is_action_pressed("sprint")
	out.interact = Input.is_action_just_pressed("interact")
	out.talk = Input.is_action_just_pressed("talk")
	out.horn = Input.is_action_pressed("horn")
	out.jump = Input.is_action_just_pressed("jump")
	out.jump_held = Input.is_action_pressed("jump")
	out.shoot = Input.is_action_pressed("shoot")
	out.pass_ball = Input.is_action_pressed("pass_ball")
	# at the wheel each hand and foot is its own: get_vector would take a third
	# off the gas and the steering whenever both keys are down
	var pedals := Input.get_axis("move_back", "move_forward")
	out.throttle = maxf(0.0, pedals)
	out.brake = maxf(0.0, -pedals)
	out.handbrake = Input.is_action_pressed("handbrake")
	out.steer = Input.get_axis("move_left", "move_right")
	out.look = _mouse_look
	_mouse_look = Vector2.ZERO
	# combat: right mouse aims, left mouse fires (or punches with no gun out)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	out.aim = captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var f := captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	out.fire_pressed = f and not _fire_was
	out.fire = f
	_fire_was = f
	out.reload = Input.is_action_just_pressed("reload")
	out.gun_slot = _slot
	out.gun_step = _notches
	_slot = 0
	_notches = 0
	# Q: a tap puts the gun away or takes it out, held it opens the wheel
	var q := Input.is_action_pressed("cycle_gun")
	var held := Time.get_ticks_msec() - _q_since if _q_since >= 0 else 0
	out.cycle_gun = not q and _q_since >= 0 and held <= HOLD_MS
	out.gun_wheel = q and _q_since >= 0 and held > HOLD_MS
	if not q:
		_q_since = -1
	elif _q_since < 0:
		_q_since = Time.get_ticks_msec()
	out.swap_shoulder = Input.is_action_just_pressed("swap_shoulder")
