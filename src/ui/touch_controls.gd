class_name TouchControls
extends Control
## On-screen controls for phones. Left thumb: move stick on foot, steer
## buttons in the taxi. Right thumb: drag to look, sprint / gas / brake.
## Writes into a PlayerInput; never touches the player directly.
##
## Layout is in a 1280x720 reference frame and scales with the window.

signal interact_pressed
signal snap_pressed
signal map_pressed
signal guns_pressed            ## open the gun wheel

var mode := "foot"          ## "foot" or "car"
var can_enter := false
var can_talk := false       ## a driver to have a word with
var enter_label := "RIDE"   ## RIDE near a vehicle, START near a mission giver
var snap_mode := false      ## photo step: shows the camera shutter button
var look_sensitivity := 0.006
var armed := false          ## combat: Adi has a gun (shows ZOOM, FIRE, GUN)
var aim_on := false         ## ZOOM is a toggle on touch
var _fire_was := false

var _jump_edge := false
var _talk_edge := false

var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_touch := -1
var _look_last := Vector2.ZERO
var _look_accum := Vector2.ZERO
var _buttons := {}           ## name -> {rect: Rect2, touch: int, label: String, mode: String}
var _font: Font

const STICK_R := 90.0


func _ready() -> void:
	name = "TouchControls"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var s := get_viewport_rect().size
	var u := minf(s.x / 1280.0, s.y / 720.0)
	var r := func(x: float, y: float, w: float, h: float) -> Rect2:
		return Rect2(Vector2(x, y) * u, Vector2(w, h) * u)
	var right := s.x / u
	var bottom := s.y / u
	_buttons = {
		"sprint": {"rect": r.call(right - 170, bottom - 190, 130, 130), "label": "RUN", "mode": "foot"},
		"enter": {"rect": r.call(right - 300, bottom - 140, 110, 110), "label": "RIDE", "mode": "foot_enter"},
		"jump": {"rect": r.call(right - 430, bottom - 140, 110, 110), "label": "JUMP", "mode": "foot"},
		"talk": {"rect": r.call(right - 300, bottom - 260, 110, 80), "label": "TALK", "mode": "foot_talk"},
		"drift": {"rect": r.call(right - 320, bottom - 300, 130, 110), "label": "DRIFT", "mode": "car"},
		"snap": {"rect": r.call(right - 300, bottom - 300, 110, 110), "label": "SNAP", "mode": "snap"},
		"gas": {"rect": r.call(right - 170, bottom - 250, 130, 200), "label": "GAS", "mode": "car"},
		"brake": {"rect": r.call(right - 320, bottom - 170, 130, 120), "label": "BRAKE", "mode": "car"},
		"left": {"rect": r.call(40, bottom - 190, 140, 140), "label": "<", "mode": "car"},
		"right": {"rect": r.call(200, bottom - 190, 140, 140), "label": ">", "mode": "car"},
		"exit": {"rect": r.call(right - 140, 215, 110, 80), "label": "EXIT", "mode": "car"},
		"horn": {"rect": r.call(right - 270, 215, 110, 80), "label": "HORN", "mode": "car"},
		"map": {"rect": r.call(right - 140, 305, 110, 70), "label": "MAP", "mode": "always"},
		# combat: fire under the right thumb, zoom toggle left of it, gun swap by the map
		"fire": {"rect": r.call(right - 330, bottom - 330, 130, 130), "label": "FIRE", "mode": "armed"},
		"aim": {"rect": r.call(right - 460, bottom - 300, 110, 100), "label": "ZOOM", "mode": "armed"},
		"gun": {"rect": r.call(right - 270, 305, 110, 70), "label": "GUN", "mode": "has_gun"},
	}
	for k in _buttons:
		_buttons[k]["touch"] = -1
	_stick_origin = Vector2(190, bottom - 190) * u
	queue_redraw()


func _visible_button(k: String) -> bool:
	var m: String = _buttons[k].mode
	if m == "foot_enter":
		return mode == "foot" and can_enter
	if m == "foot_talk":
		return mode == "foot" and can_talk
	if m == "snap":
		return snap_mode
	if m == "always":
		return true
	if m == "armed":
		return mode == "foot" and armed
	if m == "has_gun":
		return mode == "foot" and armed
	return m == mode


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if event.pressed:
			for k in _buttons:
				if _visible_button(k) and _buttons[k].rect.has_point(pos):
					_buttons[k].touch = event.index
					if k == "enter" or k == "exit":
						interact_pressed.emit()
					elif k == "snap":
						snap_pressed.emit()
					elif k == "map":
						map_pressed.emit()
					elif k == "aim":
						aim_on = not aim_on
					elif k == "jump":
						_jump_edge = true
					elif k == "talk":
						_talk_edge = true
					elif k == "gun":
						guns_pressed.emit()
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
			var half := get_viewport_rect().size.x * 0.5
			if mode == "foot" and pos.x < half and _stick_touch < 0:
				_stick_touch = event.index
				_stick_origin = pos
				_stick_vec = Vector2.ZERO
			elif pos.x >= half * 0.6 and _look_touch < 0:
				_look_touch = event.index
				_look_last = pos
		else:
			for k in _buttons:
				if _buttons[k].touch == event.index:
					_buttons[k].touch = -1
			if event.index == _stick_touch:
				_stick_touch = -1
				_stick_vec = Vector2.ZERO
				_layout()
			if event.index == _look_touch:
				_look_touch = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch:
			var d: Vector2 = event.position - _stick_origin
			_stick_vec = d.limit_length(STICK_R) / STICK_R
			queue_redraw()
		elif event.index == _look_touch:
			_look_accum += (event.position - _look_last) * look_sensitivity
			_look_last = event.position


func _held(k: String) -> bool:
	return _buttons.has(k) and _buttons[k].touch >= 0 and _visible_button(k)


## Adds touch intent on top of what is already in `out` (keyboard).
func apply(out: PlayerInput) -> void:
	if _stick_vec.length() > 0.08:
		out.move = Vector2(_stick_vec.x, -_stick_vec.y)
	out.sprint = out.sprint or _held("sprint")
	if _held("gas"):
		out.throttle = 1.0
	if _held("brake"):
		out.brake = 1.0
	var st := (1.0 if _held("right") else 0.0) - (1.0 if _held("left") else 0.0)
	if st != 0.0:
		out.steer = st
	out.horn = out.horn or _held("horn")
	if not armed:
		aim_on = false
	out.aim = out.aim or (aim_on and mode == "foot")
	var f := _held("fire")
	out.fire = out.fire or f
	out.fire_pressed = out.fire_pressed or (f and not _fire_was)
	_fire_was = f
	out.jump = out.jump or _jump_edge
	out.jump_held = out.jump_held or _held("jump")
	out.shoot = out.shoot or _held("fire")
	out.pass_ball = out.pass_ball or _held("aim")
	out.talk = out.talk or _talk_edge
	_talk_edge = false
	out.handbrake = out.handbrake or _held("drift")
	_jump_edge = false
	out.look += _look_accum
	_look_accum = Vector2.ZERO


func _draw() -> void:
	var u := minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
	if mode == "foot":
		draw_circle(_stick_origin, STICK_R * u, Color(1, 1, 1, 0.12))
		draw_arc(_stick_origin, STICK_R * u, 0, TAU, 48, Color(1, 1, 1, 0.45), 3.0 * u)
		draw_circle(_stick_origin + _stick_vec * STICK_R * u, 38.0 * u, Color(1, 1, 1, 0.5))
	for k in _buttons:
		if not _visible_button(k):
			continue
		var b: Dictionary = _buttons[k]
		var rect: Rect2 = b.rect
		var held: bool = b.touch >= 0
		var bg := Color(0.96, 0.78, 0.05, 0.55) if held or (k == "aim" and aim_on) else Color(0.05, 0.05, 0.05, 0.45)
		draw_style_box(_box(bg, u), rect)
		var fs := int(26 * u)
		var lbl: String = enter_label if k == "enter" else b.label
		var tw := _font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(_font, rect.get_center() + Vector2(-tw * 0.5, fs * 0.35), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))


func _box(c: Color, u: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(22 * u))
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(int(max(1.0, 2.0 * u)))
	return sb
