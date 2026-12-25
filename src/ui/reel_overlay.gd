class_name ReelOverlay
extends Control
## Adi filming Tanvi's reel: a tall phone frame, a live dancer to keep inside
## it, and two beat drops to zoom on. Mouse, A/D/W/S, arrows or a thumb drag
## pans; SPACE or a tap zooms on the drop.

signal finished(score: float)

const DIST := 4.2
const FOV := 58.0
const ZOOM_FOV := 40.0
const DROPS := [0.42, 0.78]     ## share of the take where the beat drops
const DROP_WINDOW := 1.2
const PAN := 1.1                ## rad/s on keys

var autoplay := false
var active := false
var t := 0.0
var seconds := 10.0
var framed := 0.0               ## seconds she was well inside the frame
var zooms := 0
var title := ""
var camera: Camera3D
var dancer: Humanoid
var _home := Transform3D.IDENTITY
var _yaw := 0.0
var _pitch := 0.0
var _zoom_t := 0.0
var _drop_hit := [false, false]
var _in := false
var _beat := -1
var _font: Font


func _ready() -> void:
	name = "ReelOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()
	camera = Camera3D.new()
	camera.name = "PhoneCamera"
	camera.fov = FOV
	camera.near = 0.15
	camera.far = 250.0
	add_child(camera)


## `home` is her mark, facing the phone.
func open(step: Dictionary, who: Humanoid, home: Transform3D) -> void:
	dancer = who
	_home = home
	title = step.get("name", "")
	seconds = step.get("seconds", 10.0)
	t = 0.0
	framed = 0.0
	zooms = 0
	_zoom_t = 0.0
	_drop_hit = [false, false]
	_beat = -1
	active = true
	visible = true
	var front := -home.basis.z
	camera.global_position = home.origin + front * DIST + Vector3(0, 1.35, 0)
	_yaw = atan2(front.x, front.z)
	_pitch = -0.08
	camera.fov = FOV
	_aim()
	ReelDance.pose(dancer, _home, 0.0)
	camera.current = true


func close() -> void:
	active = false
	visible = false
	camera.current = false
	if dancer:
		ReelDance.rest(dancer)


func score() -> float:
	return clampf(framed / maxf(seconds, 0.1) * 0.8 + zooms * 0.1, 0.0, 1.0)


func pan(dx: float, dy: float) -> void:
	_yaw -= dx
	_pitch = clampf(_pitch - dy, -0.6, 0.45)


## The drop we are inside the window of, or -1.
func drop_now() -> int:
	for i in DROPS.size():
		var at: float = DROPS[i] * seconds
		if t >= at - 0.2 and t <= at + DROP_WINDOW and not _drop_hit[i]:
			return i
	return -1


func zoom() -> void:
	var i := drop_now()
	_zoom_t = 1.0
	if i >= 0:
		_drop_hit[i] = true
		zooms += 1


func _aim() -> void:
	camera.basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)


func _frame_rect() -> Rect2:
	var vs := get_viewport_rect().size
	var h := vs.y * 0.92
	var w := h * 9.0 / 16.0
	return Rect2((vs.x - w) * 0.5, (vs.y - h) * 0.5, w, h)


func _process(delta: float) -> void:
	if not active or dancer == null:
		return
	t += delta
	ReelDance.pose(dancer, _home, t)
	var chest := dancer.global_position + Vector3(0, 1.0, 0)
	if autoplay:
		var to := chest - camera.global_position
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * delta))
		if drop_now() >= 0:
			zoom()
	else:
		var x := float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		var y := float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
		pan(x * PAN * delta, y * PAN * delta)
	_zoom_t = maxf(0.0, _zoom_t - delta)
	camera.fov = lerpf(camera.fov, ZOOM_FOV if _zoom_t > 0.0 else FOV, 1.0 - exp(-10.0 * delta))
	_aim()
	# well framed: her middle in the centre part of the phone frame
	var r := _frame_rect()
	var zone := r.grow_individual(-r.size.x * 0.22, -r.size.y * 0.25, -r.size.x * 0.22, -r.size.y * 0.25)
	_in = not camera.is_position_behind(chest) and zone.has_point(camera.unproject_position(chest))
	if _in:
		framed += delta
	var beat := int(t * ReelDance.BPM / 60.0)
	if beat != _beat:
		_beat = beat
		var audio := get_node_or_null("/root/Audio")
		if audio:
			audio.sfx("dhol_dha" if beat % 2 == 0 else "dhol_tin")
	queue_redraw()
	if t >= seconds:
		var s := score()
		close()
		finished.emit(s)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion:
		pan(event.relative.x * 0.0025, event.relative.y * 0.0025)
	elif event is InputEventScreenDrag:
		pan(-event.relative.x * 0.003, -event.relative.y * 0.003)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		zoom()
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		zoom()
	else:
		return
	get_viewport().set_input_as_handled()


func _draw() -> void:
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	var r := _frame_rect()
	var dim := Color(0.03, 0.02, 0.02, 0.82)
	draw_rect(Rect2(0, 0, r.position.x, vs.y), dim)
	draw_rect(Rect2(r.end.x, 0, vs.x - r.end.x, vs.y), dim)
	draw_rect(r, GameHud.TEAL if _in else Color(0.95, 0.45, 0.25), false, 4.0 * u)
	if fmod(t, 1.0) < 0.6:
		draw_circle(r.position + Vector2(26, 30) * u, 8 * u, Color(0.95, 0.15, 0.1))
	_line(r.position + Vector2(42, 37) * u, "REC  0:%02d" % int(ceil(seconds - t)), int(20 * u))
	draw_rect(Rect2(r.position.x + 16 * u, r.end.y - 30 * u, r.size.x - 32 * u, 12 * u), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position.x + 16 * u, r.end.y - 30 * u, (r.size.x - 32 * u) * score(), 12 * u), GameHud.TEAL)
	if drop_now() >= 0:
		_line(Vector2(r.position.x + r.size.x * 0.5 - 90 * u, r.end.y - 60 * u), "DROP!  ZOOM  (SPACE)", int(22 * u))
	var side := r.position.x * 0.5
	_line(Vector2(side - 130 * u, vs.y * 0.42), title, int(28 * u))
	_line(Vector2(side - 130 * u, vs.y * 0.42 + 44 * u), "Keep Tanvi in the middle", int(19 * u))
	_line(Vector2(side - 130 * u, vs.y * 0.42 + 72 * u), "Mouse or A D W S to pan", int(19 * u))
	_line(Vector2(side - 130 * u, vs.y * 0.42 + 100 * u), "SPACE to zoom on the drop", int(19 * u))


func _line(pos: Vector2, txt: String, size: int) -> void:
	draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85))
	draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, GameHud.CREAM)
