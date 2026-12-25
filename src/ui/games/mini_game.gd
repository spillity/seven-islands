class_name MiniGame
extends Control
## Base of the hands-on steps (sneak, serve, haul): one screen, two or three
## keys, under a minute. Opens on a PlaySet, reports a score from 0 to 1.
## On a phone the same keys are zones of the screen.

signal finished(score: float)

const CREAM := GameHud.CREAM
const TEAL := GameHud.TEAL
const ORANGE := Color(0.95, 0.62, 0.24)
const RED := Color(0.93, 0.30, 0.20)

var active := false
var autoplay := false
var step := {}
var t := 0.0
var stage: PlaySet
var city: Node3D                 ## the game world it is played in
var held := {}                 ## key -> true while down
var _font: Font
var _done_t := -1.0
var _score := 0.0
var _note := ""                ## big word in the middle
var _note_t := 0.0
var _note_col := CREAM
var _was_cam: Camera3D


static func make(type: String) -> MiniGame:
	match type:
		"sneak": return SneakGame.new()
		"serve": return ServeGame.new()
		"haul": return HaulGame.new()
	return null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()


## `home` is open ground, its -Z towards where the camera can stand.
func open(s: Dictionary, world: Node3D, home: Transform3D) -> void:
	city = world
	step = s
	t = 0.0
	_done_t = -1.0
	_note_t = 0.0
	held.clear()
	_was_cam = get_viewport().get_camera_3d() if is_inside_tree() else null
	stage = PlaySet.new()
	world.add_child(stage)
	stage.global_transform = home
	_begin()
	stage.camera.current = true
	active = true
	visible = true


func close() -> void:
	active = false
	visible = false
	if stage:
		stage.queue_free()
		stage = null
	if _was_cam and is_instance_valid(_was_cam):
		_was_cam.current = true


## Ends the game after a beat, so the last thing that happened can be seen.
func end(score: float, word := "", col := CREAM) -> void:
	if _done_t >= 0.0:
		return
	_score = clampf(score, 0.0, 1.0)
	_done_t = 1.3
	if word != "":
		shout(word, col, 1.3)


func shout(word: String, col := CREAM, secs := 0.7) -> void:
	_note = word
	_note_col = col
	_note_t = secs


func sound(id: String, db := 0.0) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.sfx(id, null, db)


func say(who: String, line: String) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.say(who, line)


func _process(delta: float) -> void:
	if not active:
		return
	_note_t = maxf(0.0, _note_t - delta)
	if _done_t >= 0.0:
		_done_t -= delta
		if _done_t < 0.0:
			close()
			finished.emit(_score)
			return
	else:
		t += delta
		if autoplay:
			_auto(delta)
		_tick(delta)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not active or autoplay:
		return
	if event is InputEventKey and not event.echo:
		var k: int = event.physical_keycode
		var alias := {KEY_LEFT: KEY_A, KEY_RIGHT: KEY_D, KEY_UP: KEY_W, KEY_DOWN: KEY_S, KEY_E: KEY_SPACE, KEY_J: KEY_A, KEY_K: KEY_D}
		k = alias.get(k, k)
		if k in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE]:
			_press(k, event.pressed)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		_press(_touch_key(event.position), event.pressed)
		get_viewport().set_input_as_handled()


func _press(k: int, down: bool) -> void:
	if down:
		held[k] = true
	else:
		held.erase(k)
	if _done_t < 0.0:
		_key(k, down)


## Phones: halves for A and D unless a game says otherwise.
func _touch_key(p: Vector2) -> int:
	return KEY_A if p.x < get_viewport_rect().size.x * 0.5 else KEY_D


func _begin() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _key(_k: int, _down: bool) -> void:
	pass


func _auto(_delta: float) -> void:
	pass


# ------------------------------------------------------------------ drawing

func _u() -> float:
	var s := get_viewport_rect().size
	return minf(s.x / 1280.0, s.y / 720.0)


func put(pos: Vector2, txt: String, size: float, col := CREAM) -> void:
	var fs := int(size * _u())
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	pos.x -= w * 0.5
	draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 5), Color(0.05, 0.03, 0.02, 0.9 * col.a))
	draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func bar(c: Vector2, size: Vector2, value: float, col: Color, label := "") -> void:
	var u := _u()
	var r := Rect2(c - size * 0.5, size)
	draw_rect(r.grow(3 * u), Color(0.06, 0.04, 0.03, 0.8))
	draw_rect(Rect2(r.position, Vector2(size.x * clampf(value, 0.0, 1.0), size.y)), col)
	if label != "":
		put(c + Vector2(0, -size.y * 0.5 - 9 * u), label, 17.0)


## A key cap; bright when it is the one to press.
func cap(c: Vector2, txt: String, hot: bool, wide := 46.0) -> void:
	var u := _u()
	var size := Vector2(maxf(wide, 24.0 + txt.length() * 13.0), 46.0) * u
	var r := Rect2(c - size * 0.5, size)
	draw_rect(Rect2(r.position + Vector2(0, 4 * u), size), Color(0.04, 0.03, 0.02, 0.8))
	draw_rect(r, (ORANGE if hot else Color(0.20, 0.17, 0.15, 0.92)))
	draw_rect(r, CREAM if hot else Color(CREAM, 0.4), false, 2 * u)
	if hot:
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u)).x
		draw_string(_font, c + Vector2(-tw * 0.5, 8 * u), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u), Color(0.12, 0.07, 0.03))
	else:
		put(c + Vector2(0, 8 * u), txt, 22.0)


func _draw() -> void:
	if not active:
		return
	var vs := get_viewport_rect().size
	var u := _u()
	# soft dark band at the bottom for the controls
	for i in 6:
		draw_rect(Rect2(0, vs.y - (170 - i * 26) * u, vs.x, 26 * u + 1), Color(0.04, 0.03, 0.02, 0.10 + i * 0.09))
	put(Vector2(vs.x * 0.5, 52 * u), str(step.get("text", "")), 24.0)
	_paint(vs, u)
	if _note_t > 0.0:
		put(Vector2(vs.x * 0.5, vs.y * 0.40), _note, 54.0, Color(_note_col, minf(1.0, _note_t * 3.0)))


func _paint(_vs: Vector2, _u2: float) -> void:
	pass
