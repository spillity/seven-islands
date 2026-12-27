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
	"swap_shoulder": [KEY_X],
}

var desktop := PlayerInput.new()
var _mouse_look := Vector2.ZERO
var _fire_was := false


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


## Fills `out` from keyboard and mouse. Touch UI adds on top of this.
func read_desktop(out: PlayerInput) -> void:
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	out.move = v
	out.sprint = Input.is_action_pressed("sprint")
	out.interact = Input.is_action_just_pressed("interact")
	out.talk = Input.is_action_just_pressed("talk")
	out.horn = Input.is_action_pressed("horn")
	out.jump = Input.is_action_just_pressed("jump")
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
	out.cycle_gun = Input.is_action_just_pressed("cycle_gun")
	out.swap_shoulder = Input.is_action_just_pressed("swap_shoulder")
