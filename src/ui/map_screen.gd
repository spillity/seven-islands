class_name MapScreen
extends Control
## Full-screen map of the city (M on a keyboard, the MAP button on touch).
## Draws the real-street map texture, the story districts (closed ones
## dimmed with the month they open), mission givers, the objective, Adi and
## the routes to the objective and to his own waypoint. Click or tap sets a
## waypoint (again on it, or right-click, removes it). Drag or arrow keys pan,
## wheel / + - zoom, M or Esc closes.

signal close_pressed
signal waypoint_changed(pos: Variant)   ## Vector3, or null when removed

const TEAL := GameHud.TEAL
const CREAM := GameHud.CREAM
const GOLD := Color(0.95, 0.75, 0.3)
const HEADER_H := 110.0
const TAP_PX := 8.0             ## a press that moves less than this is a click
const SNAP_PX := 16.0           ## a click this close to a pin lands on it
const NAMES := {"mill": "Mill District", "girgaon": "Girgaon & Marine Drive", "fort": "Market & Fort", "colaba": "Colaba"}
const MONTHS := {6: "June", 7: "July", 8: "August", 9: "September"}

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var objective_pos := Vector3.ZERO
var has_objective := false
var objective_text := ""
var givers: Array = []
var month := 6
var has_waypoint := false
var waypoint_pos := Vector3.ZERO
var route := PackedVector2Array()           ## to the objective, world x z
var waypoint_route := PackedVector2Array()  ## to the player's waypoint
var _press := Vector2.INF
var hud: GameHud                ## for what the police know
var zoom := 0.3                 ## screen pixels per metre (at 720 p)
var center := Vector2.ZERO      ## world x, z at the screen centre
var _tex: Texture2D
var _font: Font
var _drag := -1
var _drag_last := Vector2.ZERO


func _ready() -> void:
	name = "MapScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_tex = load("res://data/map/minimap.png")
	_font = UiFonts.main()


func open() -> void:
	center = Vector2(player_pos.x, player_pos.z)
	_press = Vector2.INF
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func _u() -> float:
	var s := get_viewport_rect().size
	return minf(s.x / 1280.0, s.y / 720.0)


func _to_screen(w: Vector2) -> Vector2:
	return get_viewport_rect().size * 0.5 + (w - center) * zoom * _u()


func _close_rect() -> Rect2:
	var u := _u()
	var s := get_viewport_rect().size
	return Rect2(Vector2(s.x - 170 * u, 24 * u), Vector2(140 * u, 70 * u))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and _close_rect().has_point(event.position):
			close_pressed.emit()
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press = event.position
		elif event.button_index == MOUSE_BUTTON_RIGHT and has_waypoint:
			_set_waypoint(null)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = minf(zoom * 1.2, 2.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = maxf(zoom / 1.2, 0.08)
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# released where it was pressed: a click, not a drag (touch taps
		# arrive here too, as emulated mouse buttons)
		if _press != Vector2.INF and event.position.distance_to(_press) < TAP_PX:
			_click(event.position)
		_press = Vector2.INF
	elif event is InputEventScreenTouch:
		if event.pressed and _close_rect().has_point(event.position):
			close_pressed.emit()
			accept_event()
			return
		_drag = event.index if event.pressed else -1
		_drag_last = event.position
	elif event is InputEventScreenDrag and event.index == _drag:
		center -= (event.position - _drag_last) / (zoom * _u())
		_drag_last = event.position
		queue_redraw()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		center -= event.relative / (zoom * _u())
		queue_redraw()


func _click(at: Vector2) -> void:
	var u := _u()
	if at.y < HEADER_H * u or at.y > get_viewport_rect().size.y - 40 * u:
		return
	if has_waypoint and at.distance_to(_to_screen(Vector2(waypoint_pos.x, waypoint_pos.z))) < SNAP_PX * u:
		_set_waypoint(null)
		return
	var w := center + (at - get_viewport_rect().size * 0.5) / (zoom * u)
	var pins: Array = givers.map(func(g): return g.pos)
	if has_objective:
		pins.append(objective_pos)
	for p: Vector3 in pins:
		if at.distance_to(_to_screen(Vector2(p.x, p.z))) < SNAP_PX * u:
			w = Vector2(p.x, p.z)
	var size := MapData.get_map().size
	if w.x < 0.0 or w.y < 0.0 or w.x > size.x or w.y > size.y:
		return
	_set_waypoint(Vector3(w.x, 0, w.y))


func _set_waypoint(p: Variant) -> void:
	has_waypoint = p != null
	if has_waypoint:
		waypoint_pos = p
	else:
		waypoint_route = PackedVector2Array()
	waypoint_changed.emit(p)
	queue_redraw()


## Keyboard panning and zoom while open (called by the game every frame).
func tick(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A): pan.x -= 1
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D): pan.x += 1
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W): pan.y -= 1
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S): pan.y += 1
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		zoom = minf(zoom * (1.0 + delta * 2.0), 2.0)
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		zoom = maxf(zoom / (1.0 + delta * 2.0), 0.08)
	if pan != Vector2.ZERO:
		center += pan * 600.0 * delta / maxf(zoom, 0.1)
	queue_redraw()


func _draw() -> void:
	var map := MapData.get_map()
	var u := _u()
	var s := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.09, 0.16, 0.2))
	var a := _to_screen(Vector2.ZERO)
	var b := _to_screen(map.size)
	draw_texture_rect(_tex, Rect2(a, b - a), false)
	# districts: closed ones dimmed, every one named
	for d in map.districts:
		var y0 := _to_screen(Vector2(0, d.z0)).y
		var y1 := _to_screen(Vector2(0, d.z1)).y
		var open := int(d.month) <= month
		if not open:
			draw_rect(Rect2(Vector2(a.x, y0), Vector2(b.x - a.x, y1 - y0)), Color(0.04, 0.03, 0.03, 0.55))
		draw_line(Vector2(a.x, y0), Vector2(b.x, y0), Color(CREAM, 0.35), 2.0 * u)
		var label: String = NAMES.get(d.id, d.id)
		if not open:
			label += "  ·  opens in " + MONTHS.get(int(d.month), "")
		# label in the middle of the band's visible part, if enough shows
		var vy0 := maxf(y0, 110 * u)
		var vy1 := minf(y1, s.y - 40 * u)
		if vy1 - vy0 > 50 * u:
			_text(Vector2(s.x * 0.5, (vy0 + vy1) * 0.5), label, int(26 * u), Color(CREAM, 0.9 if open else 0.6))
	TransitMap.draw(self, _to_screen, u, zoom, _font)   # transit: lines, stations, bus routes
	_draw_landmarks(u)
	_draw_route(route, TEAL, 7.0 * u)
	_draw_route(waypoint_route, GameHud.WAYPOINT, 5.0 * u)
	if hud != null and hud.heat > 0:
		if hud.heat_mode == Heat.Mode.SEARCH:
			var sc := _to_screen(Vector2(hud.search_at.x, hud.search_at.z))
			draw_circle(sc, hud.search_r * zoom * u, Color(0.9, 0.2, 0.1, 0.22))
			draw_arc(sc, hud.search_r * zoom * u, 0, TAU, 48, Color(1.0, 0.35, 0.2), 2.5 * u)
		for bp: Vector3 in hud.booths:
			GameHud.draw_booth(self, _to_screen(Vector2(bp.x, bp.z)), 10 * u, _font)
	for g in givers:
		var gp := _to_screen(Vector2(g.pos.x, g.pos.z))
		draw_circle(gp, 8 * u, g.get("colour", GOLD))
		draw_arc(gp, 8 * u, 0, TAU, 16, Color(0.1, 0.08, 0.06), 2 * u)
		_text(gp + Vector2(0, -16 * u), str(g.get("title", "")), int(16 * u), CREAM)
	if has_objective:
		var op := _to_screen(Vector2(objective_pos.x, objective_pos.z))
		draw_circle(op, 11 * u, TEAL)
		draw_arc(op, 11 * u, 0, TAU, 20, CREAM, 3 * u)
	if has_waypoint:
		GameHud.draw_pin(self, _to_screen(Vector2(waypoint_pos.x, waypoint_pos.z)), 11 * u)
	var pp := _to_screen(Vector2(player_pos.x, player_pos.z))
	var f := Vector2(-sin(player_yaw), -cos(player_yaw))
	var sd := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([pp + f * 16 * u, pp - f * 10 * u + sd * 10 * u, pp - f * 10 * u - sd * 10 * u]), CREAM)
	draw_arc(pp, 18 * u, 0, TAU, 24, TEAL, 3 * u)
	# header, close button, credit
	draw_rect(Rect2(Vector2.ZERO, Vector2(s.x, HEADER_H * u)), Color(0.05, 0.04, 0.03, 0.75))
	_text(Vector2(40 * u, 50 * u), "Map", int(34 * u), CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	if has_objective and objective_text != "":
		_text(Vector2(40 * u, 88 * u), objective_text, int(20 * u), Color(0.55, 0.85, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	var cr := _close_rect()
	draw_rect(cr, Color(0.05, 0.05, 0.05, 0.7))
	_text(cr.get_center() + Vector2(0, 9 * u), "CLOSE", int(24 * u), CREAM)
	_text(Vector2(s.x * 0.5, s.y - 18 * u), "Click to set a waypoint, click it again to remove  ·  M / Esc close  ·  drag to move  ·  wheel to zoom  ·  Map data © OpenStreetMap contributors", int(15 * u), Color(CREAM, 0.7))


func _draw_route(pts: PackedVector2Array, col: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var line := PackedVector2Array()
	for q in pts:
		line.append(_to_screen(q))
	draw_polyline(line, Color(0.05, 0.04, 0.03, 0.85), width + 3.0 * _u())
	draw_polyline(line, col, width)


## Landmarks of the open districts: a small diamond and the invented name
## (names show once zoomed in a little; the hero ones always).
func _draw_landmarks(u: float) -> void:
	for s in Landmarks.open_by(month):
		if s.placement == "skyline" or String(s.name) == "":
			continue
		var p := _to_screen(Vector2(s.x, s.z))
		var r := (7.0 if s.tier == "A" else 5.0) * u
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), Color(0.98, 0.86, 0.6))
		draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)]), Color(0.1, 0.07, 0.05), 1.5 * u)
		if s.tier == "A" or zoom >= 0.45:
			_text(p + Vector2(0, -r - 6 * u), String(s.name), int((15 if s.tier == "A" else 13) * u), Color(0.98, 0.9, 0.75))


func _text(p: Vector2, t: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := p.x - w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else p.x
	draw_string_outline(_font, Vector2(x, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(size * 0.18), Color(0.05, 0.04, 0.03, 0.9))
	draw_string(_font, Vector2(x, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
