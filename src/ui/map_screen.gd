class_name MapScreen
extends Control
## Full-screen map of the city (M on a keyboard, the MAP button on touch).
## Draws the real-street map texture, the story districts (closed ones
## dimmed with the month they open), a pin for everything that can be done or
## found, Adi and the routes to the objective and to his own waypoint. The
## legend down the right side lists those pins, with one list for the story
## and another Online: a click on a row jumps to it and sets the waypoint
## there. Click or tap on the map sets a waypoint (again on it, or
## right-click, removes it). Drag or arrow keys pan, wheel / + - zoom, M or
## Esc closes.

signal close_pressed
signal waypoint_changed(pos: Variant)   ## Vector3, or null when removed

const TEAL := GameHud.TEAL
const CREAM := GameHud.CREAM
const GOLD := Color(0.95, 0.75, 0.3)
const HEADER_H := 110.0
const TAP_PX := 8.0             ## a press that moves less than this is a click
const SNAP_PX := 16.0           ## a click this close to a pin lands on it
const LEGEND_W := 330.0
const ROW_H := 44.0
const HEAD_H := 34.0
const FOOT_H := 40.0
const ZOOM_MIN := 0.08
const ZOOM_MAX := 2.0
const JUMP_ZOOM := 0.5          ## a jump from the legend zooms in at least this far
## How each kind of pin looks: its colour and the letter on it.
const KINDS := {
	"mission": [Color(0.95, 0.75, 0.3), "!"],
	"job_race": [Color(0.96, 0.36, 0.22), "R"],
	"job_drift": [Color(0.96, 0.36, 0.22), "D"],
	"delivery": [Color(0.25, 0.8, 0.76), "Z"],
	"moment": [Color(0.95, 0.42, 0.55), "?"],
	"friend": [Color(0.4, 0.68, 1.0), ""],
	"ground": [Color(0.55, 0.85, 0.35), "G"],
}
const NAMES := {"mill": "Mill District", "girgaon": "Girgaon & Marine Drive", "fort": "Market & Fort", "colaba": "Colaba"}
const MONTHS := {6: "June", 7: "July", 8: "August", 9: "September"}

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var objective_pos := Vector3.ZERO
var has_objective := false
var objective_text := ""
var givers: Array = []          ## [{pos, title, kind?, colour?}], friends Online
var online := false             ## which legend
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
var _touch_from := Vector2.INF
var _places: Array = []         ## legend rows that never move, made on opening
var _cycle := {}                ## row key -> which of its pins was shown last
var _picked := ""               ## the legend row last clicked
var _hover := Vector2.INF       ## the mouse, for names and row highlights
var _scroll := 0.0              ## the legend, when it is longer than the screen


func _ready() -> void:
	name = "MapScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # offsets too, or it has no size and the mouse misses it
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_tex = load("res://data/map/minimap.png")
	_font = UiFonts.main()


func open() -> void:
	center = Vector2(player_pos.x, player_pos.z)
	_press = Vector2.INF
	_hover = Vector2.INF
	_picked = ""
	_scroll = 0.0
	_cycle.clear()
	_places = _find_places()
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
		var at: Vector2 = event.position
		if event.button_index == MOUSE_BUTTON_LEFT and _close_rect().has_point(at):
			close_pressed.emit()
			accept_event()
			return
		var on_legend := _legend_rect().has_point(at)
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press = at
		elif event.button_index == MOUSE_BUTTON_RIGHT and has_waypoint:
			_set_waypoint(null)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
			# a trackpad sends many small steps
			var step: float = clampf(event.factor, 0.05, 1.0) if event.factor > 0.0 else 1.0
			if on_legend:
				_scroll_legend((-1.0 if up else 1.0) * ROW_H * _u() * step)
			else:
				_zoom_at(at, pow(1.2 if up else 1.0 / 1.2, step))
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# released where it was pressed: a click, not a drag
		if _press != Vector2.INF and event.position.distance_to(_press) < TAP_PX:
			_click(event.position)
		_press = Vector2.INF
	elif event is InputEventScreenTouch:
		if event.pressed and _close_rect().has_point(event.position):
			close_pressed.emit()
			accept_event()
			return
		if event.pressed:
			_drag = event.index
			_drag_last = event.position
			_touch_from = event.position
		elif event.index == _drag:
			_drag = -1
			if event.position.distance_to(_touch_from) < TAP_PX:
				_click(event.position)
	elif event is InputEventScreenDrag and event.index == _drag:
		if _legend_rect().has_point(_touch_from):
			_scroll_legend(_drag_last.y - event.position.y)
		else:
			_pan(event.position - _drag_last)
		_drag_last = event.position
	elif event is InputEventMouseMotion:
		_hover = event.position
		if event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE):
			if not _legend_rect().has_point(_press):
				_pan(event.relative)
		queue_redraw()


## Move the map with the hand, never so far that the city is gone.
func _pan(by: Vector2) -> void:
	center = (center - by / (zoom * _u())).clamp(Vector2.ZERO, MapData.get_map().size)
	queue_redraw()


## Zoom keeping what is under the mouse under the mouse.
func _zoom_at(at: Vector2, by: float) -> void:
	var off := at - get_viewport_rect().size * 0.5
	var was := center + off / (zoom * _u())
	zoom = clampf(zoom * by, ZOOM_MIN, ZOOM_MAX)
	center = (was - off / (zoom * _u())).clamp(Vector2.ZERO, MapData.get_map().size)


func _click(at: Vector2) -> void:
	var u := _u()
	if _legend_rect().has_point(at):
		for row in _layout():
			if row.has("key") and row.rect.has_point(at):
				_pick(row)
		return
	if at.y < HEADER_H * u or at.y > get_viewport_rect().size.y - FOOT_H * u:
		return
	if has_waypoint and at.distance_to(_to_screen(Vector2(waypoint_pos.x, waypoint_pos.z))) < SNAP_PX * u:
		_set_waypoint(null)
		return
	var w := center + (at - get_viewport_rect().size * 0.5) / (zoom * u)
	var pin := _pin_at(at)
	if not pin.is_empty():
		w = Vector2(pin.pos.x, pin.pos.z)
	var size := MapData.get_map().size
	if w.x < 0.0 or w.y < 0.0 or w.x > size.x or w.y > size.y:
		return
	_set_waypoint(Vector3(w.x, 0, w.y))


## A legend row was clicked: show its next pin and point the GPS at it.
func _pick(row: Dictionary) -> void:
	var pins: Array = row.pins
	var i: int = (_cycle.get(row.key, -1) + 1) % pins.size()
	_cycle[row.key] = i
	_picked = row.key
	var p: Vector3 = pins[i].pos
	var w := Vector2(p.x, p.z)
	zoom = maxf(zoom, JUMP_ZOOM)
	# into the middle of the part of the screen the legend leaves free
	var s := get_viewport_rect().size
	var free := Vector2(_legend_rect().position.x * 0.5, (HEADER_H * _u() + s.y - FOOT_H * _u()) * 0.5)
	center = w - (free - s * 0.5) / (zoom * _u())
	# not where he already stands: that pin would be "reached" at once
	var near := Vector2(player_pos.x, player_pos.z).distance_to(w) < SNAP_PX
	if row.key != "you" and row.key != "waypoint" and not near:
		_set_waypoint(Vector3(p.x, 0, p.z))
	queue_redraw()


# ------------------------------------------------------------------ legend

## Stations and landmarks: they stay put while the map is open.
func _find_places() -> Array:
	var stations: Array = TransitNet.get_net().all_stations().map(
		func(st): return {"title": String(st.name), "pos": st.pos})
	var sights: Array = []
	for l in Landmarks.open_by(month):
		if l.placement != "skyline" and String(l.name) != "":
			sights.append({"title": String(l.name), "pos": Vector3(l.x, 0, l.z)})
	var out: Array = []
	if not stations.is_empty():
		out.append({"key": "stations", "title": "Train stations", "icon": "station", "pins": stations})
	if not sights.is_empty():
		out.append({"key": "sights", "title": "Landmarks", "icon": "sight", "pins": sights})
	return out


## The legend as it stands: [{head}] and [{key, title, icon, colour?, pins}],
## each pin {title, pos}.
func legend() -> Array:
	var out: Array = [{"head": "YOU"}, _row("you", "Adi" if not online else "You", "you", player_pos)]
	if _own_objective():
		out.append(_row("objective", "Current objective", "objective", objective_pos))
	if online:
		out.append({"head": "FRIENDS"})
		var mates: Array = givers.filter(func(g): return g.get("kind", "") != "ground")
		if mates.is_empty():
			out.append({"note": "Nobody else here yet"})
		for i in mates.size():
			var g: Dictionary = mates[i]
			var row := _row("friend:%s:%d" % [g.title, i], str(g.title), "friend", g.pos)
			row.colour = g.get("colour", KINDS.friend[0])
			out.append(row)
		out.append({"head": "PLAY"})
		for g in givers.filter(func(g): return g.get("kind", "") == "ground"):
			out.append(_row("ground:" + str(g.title), str(g.title), "ground", g.pos))
	else:
		for group in [["MISSIONS", ["mission"]], ["RACES AND DRIFTS", ["job_race", "job_drift"]], ["ON THE SIDE", ["delivery", "moment"]]]:
			var rows: Array = givers.filter(func(g): return g.get("kind", "mission") in group[1])
			if rows.is_empty():
				continue
			out.append({"head": group[0]})
			for g in rows:
				out.append(_row("pin:" + str(g.title), str(g.title).strip_edges(), str(g.get("kind", "mission")), g.pos))
		if hud != null and hud.heat > 0 and not hud.booths.is_empty():
			var booths: Array = hud.booths.map(func(b): return {"title": "Police chowki", "pos": b})
			booths.sort_custom(func(a, b): return player_pos.distance_squared_to(a.pos) < player_pos.distance_squared_to(b.pos))
			out.append({"head": "POLICE"})
			out.append({"key": "booths", "title": "Police chowki", "icon": "booth", "pins": booths})
	if not _places.is_empty():
		out.append({"head": "PLACES"})
		out.append_array(_places)
	# last, so that setting one moves no row from under the mouse
	if has_waypoint:
		out.append({"head": "YOUR PIN"})
		out.append(_row("waypoint", "Waypoint", "waypoint", waypoint_pos))
	return out


## Is the objective somewhere no other pin already is? A mission waiting to be
## started is both, and is listed once.
func _own_objective() -> bool:
	return has_objective and (online or not givers.any(
		func(g): return Vector2(g.pos.x - objective_pos.x, g.pos.z - objective_pos.z).length() < 5.0))


func _row(key: String, title: String, icon: String, pos: Vector3) -> Dictionary:
	return {"key": key, "title": title, "icon": icon, "pins": [{"title": title, "pos": pos}]}


func _legend_rect() -> Rect2:
	var u := _u()
	var s := get_viewport_rect().size
	return Rect2(s.x - LEGEND_W * u, HEADER_H * u, LEGEND_W * u, s.y - (HEADER_H + FOOT_H) * u)


## The legend's rows with where each is on screen (rows scrolled away have none).
func _layout() -> Array:
	var u := _u()
	var r := _legend_rect()
	var y := r.position.y + 6 * u - _scroll
	var out: Array = []
	for row: Dictionary in legend():
		var h := (ROW_H if row.has("key") else HEAD_H) * u
		if y >= r.position.y and y + h <= r.end.y:
			var shown := row.duplicate()
			shown.rect = Rect2(r.position.x, y, r.size.x, h)
			out.append(shown)
		y += h
	return out


func _scroll_legend(by: float) -> void:
	var u := _u()
	var all := 12.0 * u
	for row: Dictionary in legend():
		all += (ROW_H if row.has("key") else HEAD_H) * u
	_scroll = clampf(_scroll + by, 0.0, maxf(0.0, all - _legend_rect().size.y))
	queue_redraw()


## The pin under a point of the map, nearest first: {title, pos} or {}.
func _pin_at(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := SNAP_PX * _u()
	for row: Dictionary in legend():
		if not row.has("key") or row.key == "you" or row.key == "waypoint":
			continue
		for pin: Dictionary in row.pins:
			var d := at.distance_to(_to_screen(Vector2(pin.pos.x, pin.pos.z)))
			if d < best_d:
				best = pin
				best_d = d
	return best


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
		zoom = minf(zoom * (1.0 + delta * 2.0), ZOOM_MAX)
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		zoom = maxf(zoom / (1.0 + delta * 2.0), ZOOM_MIN)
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
		if vy1 - vy0 > 50 * u and zoom < 0.55:
			# down the left, clear of the legend and of most of the pins
			_text(Vector2(40 * u, (vy0 + vy1) * 0.5), label, int(26 * u), Color(CREAM, 0.9 if open else 0.6), HORIZONTAL_ALIGNMENT_LEFT)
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
		var kind := str(g.get("kind", "friend" if online else "mission"))
		_draw_icon(gp, kind, 11 * u, g.get("colour", KINDS.get(kind, KINDS.mission)[0]))
		if online:
			_text(gp + Vector2(0, -18 * u), str(g.get("title", "")), int(16 * u), CREAM)
	if _own_objective():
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
	_draw_pointed(u)
	# header, close button, credit
	draw_rect(Rect2(Vector2.ZERO, Vector2(s.x, HEADER_H * u)), Color(0.05, 0.04, 0.03, 0.75))
	_text(Vector2(40 * u, 50 * u), "Online map" if online else "Story map", int(34 * u), CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	if has_objective and objective_text != "":
		_text(Vector2(40 * u, 88 * u), objective_text, int(20 * u), Color(0.55, 0.85, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	var cr := _close_rect()
	draw_rect(cr, Color(0.05, 0.05, 0.05, 0.7))
	_text(cr.get_center() + Vector2(0, 9 * u), "CLOSE", int(24 * u), CREAM)
	_draw_legend(u)
	draw_rect(Rect2(0, s.y - FOOT_H * u, s.x, FOOT_H * u), Color(0.05, 0.04, 0.03, 0.75))
	_text(Vector2(s.x * 0.5, s.y - 14 * u), "Drag to move  ·  Wheel to zoom  ·  Click to set a waypoint, right-click to remove  ·  M / Esc close  ·  Map data © OpenStreetMap contributors", int(15 * u), Color(CREAM, 0.7))


## A ring and a name on the pin under the mouse, or on the one picked in the
## legend.
func _draw_pointed(u: float) -> void:
	var pin := {}
	var on_legend := _legend_rect().has_point(_hover)
	var want := _picked
	if on_legend:
		for row in _layout():
			if row.has("key") and row.rect.has_point(_hover):
				want = row.key
	elif _hover != Vector2.INF:
		pin = _pin_at(_hover)
	if pin.is_empty():
		for row: Dictionary in legend():
			if row.has("key") and row.key == want:
				pin = row.pins[_cycle.get(want, 0) % row.pins.size()]
	if pin.is_empty():
		return
	var p := _to_screen(Vector2(pin.pos.x, pin.pos.z))
	draw_arc(p, 17 * u, 0, TAU, 28, Color.WHITE, 3 * u)
	# a friend's pin has its name on it already
	if not (online and givers.any(func(g): return g.pos == pin.pos)):
		_text(p + Vector2(0, -24 * u), String(pin.title), int(18 * u), Color.WHITE)


func _draw_icon(p: Vector2, icon: String, r: float, col: Color) -> void:
	var u := _u()
	var dark := Color(0.1, 0.08, 0.06)
	match icon:
		"you":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.8, r * 0.8), p + Vector2(-r * 0.8, r * 0.8)]), CREAM)
		"waypoint":
			GameHud.draw_pin(self, p, r)
		"objective":
			draw_circle(p, r, TEAL)
			draw_arc(p, r, 0, TAU, 20, CREAM, 3 * u)
		"station":
			draw_circle(p, r * 0.75, Color(0.98, 0.96, 0.9))
			draw_arc(p, r * 0.75, 0, TAU, 16, dark, 2.5 * u)
		"sight":
			var d := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			draw_colored_polygon(d, Color(0.98, 0.86, 0.6))
		"booth":
			GameHud.draw_booth(self, p, r * 0.85, _font)
		_:
			draw_circle(p, r, col)
			draw_arc(p, r, 0, TAU, 18, dark, 2 * u)
			var letter: String = KINDS.get(icon, KINDS.mission)[1]
			if letter != "":
				var size := int(r * 1.5)
				var w := _font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				draw_string(_font, p + Vector2(-w * 0.5, size * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, dark)


func _draw_legend(u: float) -> void:
	var r := _legend_rect()
	draw_rect(r, Color(0.05, 0.04, 0.03, 0.95))
	for row in _layout():
		var at: Rect2 = row.rect
		var mid := at.position.y + at.size.y * 0.5
		if row.has("head"):
			_text(Vector2(at.position.x + 16 * u, at.end.y - 8 * u), row.head, int(15 * u), GOLD, HORIZONTAL_ALIGNMENT_LEFT)
			continue
		if row.has("note"):
			_text(Vector2(at.position.x + 52 * u, mid + 6 * u), row.note, int(16 * u), Color(CREAM, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
			continue
		if at.has_point(_hover):
			draw_rect(at, Color(CREAM, 0.16))
		elif row.key == _picked:
			draw_rect(at, Color(CREAM, 0.09))
		_draw_icon(Vector2(at.position.x + 28 * u, mid), row.icon, 11 * u, row.get("colour", KINDS.get(row.icon, KINDS.mission)[0]))
		var pins: Array = row.pins
		var right := ""
		if pins.size() > 1:
			right = "%d / %d" % [_cycle[row.key] + 1, pins.size()] if _cycle.has(row.key) else str(pins.size())
		elif row.key != "you":
			var d := Vector2(player_pos.x, player_pos.z).distance_to(Vector2(pins[0].pos.x, pins[0].pos.z))
			right = "%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0)
		var rw := _font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x
		_text(Vector2(at.end.x - 14 * u - rw, mid + 6 * u), right, int(15 * u), Color(CREAM, 0.65), HORIZONTAL_ALIGNMENT_LEFT)
		# long titles are cut to leave room for the distance
		draw_string(_font, Vector2(at.position.x + 52 * u, mid + 6 * u), row.title, HORIZONTAL_ALIGNMENT_LEFT, at.size.x - 74 * u - rw, int(17 * u), CREAM)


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
