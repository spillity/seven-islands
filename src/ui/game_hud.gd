class_name GameHud
extends Control
## In-game HUD: objective card, money and calendar, run timer, a compass
## arrow along the route, context prompt, toasts and a small minimap with the
## route on it. Teal is Adi's accent (art bible); text is warm cream,
## never pure white.

const TEAL := Color(0.1, 0.62, 0.6)
const CREAM := Color(0.86, 0.79, 0.7)
const INK := Color(0.07, 0.05, 0.04, 0.72)
const SEA := Color(0.16, 0.36, 0.42)
const LAND := Color(0.55, 0.45, 0.33)
const ROAD := Color(0.24, 0.21, 0.19)
const WAYPOINT := Color(0.86, 0.36, 0.86)  ## the player's own pin and route
const AMBER := Color(1.0, 0.72, 0.25)
const COP_BLUE := Color(0.3, 0.52, 1.0)
const MAP_R := 92.0
const MAP_SCALE := 0.45            ## pixels per metre

var objective_text := ""
var objective_pos := Vector3.ZERO
var has_objective := false
var has_waypoint := false
var waypoint_pos := Vector3.ZERO
var route := PackedVector2Array()           ## to the objective, world x z
var waypoint_route := PackedVector2Array()  ## to the waypoint
var compass_to := Vector3.ZERO     ## a little way down the route
var compass_dist := 0.0            ## metres left by road
var timer := -1.0
var money := 0
var day := 1
var prompt := ""
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var camera_yaw := 0.0
var givers: Array = []             ## [{pos, title}]
var month := 6
var debug_text := ""
var big_title := ""                ## month cards and the end title
var big_sub := ""
var big_t := 0.0
var meter_text := ""               ## running fare, while a meter is on
var gauge := {}                    ## {label, value 0..1, bad}: a bar under the objective
var heat := 0                      ## wanted level 0-5 (4 and 5 only from guns)
var heat_cool := 0.0               ## 0-1, how close the level is to dropping
var heat_mode := Heat.Mode.CLEAR   ## chased (they see him) or searched for
var heat_note := ""                ## one line under the lamps: what to do about it
var hold := 0.0                    ## 0-1, how nearly he is caught
var call_left := 0.0               ## seconds until a witness gets through
var search_at := Vector3.ZERO      ## the search circle on the map
var search_r := 0.0
var cops: Array = []               ## [{pos, fwd, reach}] everyone who could spot him
var booths: Array = []             ## [Vector3] chowkis that would take chai-paani
var online := false                ## friends instead of money and a calendar
var key_hints := false             ## desktop: show "M  Map" under the minimap
var result := {}                   ## mission over: {title, stars, notes, pay, t}
var combo := {}                    ## street score going on: {points, mult, left, last}
var count_in := 0.0                ## seconds to GO
var _go := 0.0
var _counting := false
var _toasts: Array = []            ## [{text, t}]
var _font: Font
var _flash := 0.0


func _ready() -> void:
	name = "GameHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func clear_toasts() -> void:
	_toasts.clear()


func toast(text: String, seconds := 3.0) -> void:
	_toasts.append({"text": text, "t": seconds})
	queue_redraw()


func flash() -> void:
	_flash = 0.35


func _process(delta: float) -> void:
	for t in _toasts:
		t.t -= delta
	_toasts = _toasts.filter(func(t): return t.t > 0.0)
	_flash = maxf(0.0, _flash - delta)
	big_t = maxf(0.0, big_t - delta)
	if not result.is_empty():
		result.t -= delta
		if result.t <= 0.0:
			result = {}
	if _counting and count_in <= 0.0:
		_go = 0.8
	_counting = count_in > 0.0
	_go = maxf(0.0, _go - delta)
	if Engine.get_process_frames() % 2 == 0:      # thirty times a second will do for text and the small map
		queue_redraw()


func _u() -> float:
	var s := get_viewport_rect().size
	return minf(s.x / 1280.0, s.y / 720.0)


func _text(pos: Vector2, txt: String, size: int, col := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER and width <= 0.0:
		# draw_string only centres inside a width: centre on pos ourselves
		pos.x -= _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
		align = HORIZONTAL_ALIGNMENT_LEFT
		width = -1.0
	draw_string_outline(_font, pos, txt, align, width, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85 * col.a))
	draw_string(_font, pos, txt, align, width, size, col)


func _draw() -> void:
	var u := _u()
	var vs := get_viewport_rect().size
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 0.97, 0.9, _flash * 2.0))
	# objective card
	if objective_text != "":
		var w := 520.0 * u
		var lines := _wrap(objective_text, int(20 * u), w - 28 * u)
		var h := (22.0 + 26.0 * lines.size()) * u
		var r := Rect2(Vector2(16, 14) * u, Vector2(w, h))
		draw_rect(r, INK)
		draw_rect(Rect2(r.position, Vector2(5 * u, h)), TEAL)
		for i in lines.size():
			_text(r.position + Vector2(18 * u, (30 + 26 * i) * u), lines[i], int(20 * u))
		if not gauge.is_empty():
			var g := Rect2(r.position + Vector2(0, h + 8 * u), Vector2(w * 0.62, 34 * u))
			var val := clampf(float(gauge.value), 0.0, 1.0)
			draw_rect(g, INK)
			_text(g.position + Vector2(12 * u, 23 * u), gauge.label, int(16 * u))
			var track := Rect2(g.position + Vector2(130 * u, 12 * u), Vector2(g.size.x - 144 * u, 10 * u))
			draw_rect(track, Color(0, 0, 0, 0.5))
			draw_rect(Rect2(track.position, Vector2(track.size.x * val, track.size.y)),
				Color(0.95, 0.35, 0.2) if val > 0.65 else (Color(0.95, 0.68, 0.25) if gauge.get("bad", true) else TEAL))
	# money and calendar
	var cal := "Day %d  ·  %s" % [day, _date_label()]
	if not online:
		_draw_right(Vector2(vs.x - (2 * MAP_R + 40) * u, 34 * u), "₹ %d" % money, int(26 * u))
		_draw_right(Vector2(vs.x - (2 * MAP_R + 40) * u, 60 * u), cal, int(17 * u))
	# wanted level: siren lamps under the calendar (three, five after a shooting)
	if heat > 0:
		var blink := int(Time.get_ticks_msec() / 250) % 2 == 0
		var lamps := Heat.STREET_MAX if heat <= Heat.STREET_MAX else Heat.MAX
		for i in lamps:
			var c := Vector2(vs.x - (2 * MAP_R + 40) * u - (lamps - 1 - i) * 26 * u - 8 * u, 84 * u)
			var lit := i < heat
			var col := Color(0.25, 0.22, 0.2, 0.7)
			if lit and heat_mode == Heat.Mode.SEARCH:
				# lost him: amber, blinking slower the nearer they are to giving up
				var beat := fmod(Time.get_ticks_msec() / 1000.0, lerpf(0.5, 1.4, heat_cool)) / lerpf(0.5, 1.4, heat_cool)
				col = Color(AMBER, 1.0 if beat < 0.55 else 0.3)
			elif lit:
				col = Color(0.95, 0.15, 0.1) if (blink != (i % 2 == 0)) else Color(0.2, 0.4, 1.0)
			draw_circle(c, 9 * u, INK)
			draw_circle(c, 7 * u, col)
			if lit and heat_mode == Heat.Mode.SEARCH:
				draw_arc(c, 10.5 * u, -PI * 0.5, -PI * 0.5 + TAU * heat_cool, 20, CREAM, 2.5 * u)
		_draw_right(Vector2(vs.x - (2 * MAP_R + 40) * u, 116 * u), heat_note, int(16 * u),
			Color(1.0, 0.45, 0.35) if heat_mode == Heat.Mode.CHASE else AMBER)
	elif call_left > 0.0:
		_draw_right(Vector2(vs.x - (2 * MAP_R + 40) * u, 90 * u), "Calling the police  ·  %d s" % ceili(call_left), int(16 * u), AMBER)
	if hold > 0.02:
		var hb := Rect2(Vector2(vs.x * 0.5 - 130 * u, vs.y - 190 * u), Vector2(260, 34) * u)
		draw_rect(hb, INK)
		draw_rect(Rect2(hb.position, Vector2(hb.size.x * clampf(hold, 0.0, 1.0), hb.size.y)), Color(0.8, 0.14, 0.1, 0.85))
		_text(Vector2(vs.x * 0.5, vs.y - 166 * u), "GETTING CAUGHT  ·  MOVE!", int(18 * u), CREAM, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# meter
	if meter_text != "":
		var mfs := int(20 * u)
		var mw := _font.get_string_size(meter_text, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs).x + 30 * u
		var mr := Rect2(Vector2(vs.x * 0.5 - mw * 0.5, (150.0 if timer >= 0.0 else 96.0) * u), Vector2(mw, 34 * u))
		draw_rect(mr, INK)
		draw_rect(Rect2(mr.position, Vector2(mr.size.x, 3 * u)), Color(0.98, 0.78, 0.12))
		_text(mr.position + Vector2(15 * u, 25 * u), meter_text, mfs, Color(0.98, 0.85, 0.4))
	# timer
	if timer >= 0.0:
		var col := CREAM if timer > 15.0 else Color(0.95, 0.45, 0.25)
		var txt := "%d:%02d" % [int(timer) / 60, int(timer) % 60]
		_text(Vector2(vs.x * 0.5, 54 * u), txt, int(40 * u), col, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# compass arrow along the route (the waypoint's, when one is set)
	if has_objective or has_waypoint:
		_draw_compass(Vector2(vs.x * 0.5, (100.0 if timer >= 0.0 else 48.0) * u), u)
	# prompt
	if prompt != "":
		var fs := int(22 * u)
		var tw := _font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pr := Rect2(Vector2(vs.x * 0.5 - tw * 0.5 - 18 * u, vs.y - 128 * u), Vector2(tw + 36 * u, 40 * u))
		draw_rect(pr, INK)
		draw_rect(Rect2(pr.position + Vector2(0, pr.size.y - 3 * u), Vector2(pr.size.x, 3 * u)), TEAL)
		_text(pr.position + Vector2(18 * u, 28 * u), prompt, fs)
	# toasts
	var ty := vs.y * 0.3
	for t in _toasts:
		var a := clampf(t.t * 2.0, 0.0, 1.0)
		for ln in _wrap(t.text, int(26 * u), 860 * u):
			# a dark plate behind: the outline alone was lost against a sunset,
			# worst on Devanagari's thin strokes
			var half := _font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * u)).x * 0.5 + 14 * u
			draw_rect(Rect2(vs.x * 0.5 - half, ty - 27 * u, half * 2.0, 38 * u), Color(INK, INK.a * a))
			_text(Vector2(vs.x * 0.5, ty), ln, int(26 * u), Color(CREAM, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
			ty += 40 * u
	_draw_minimap(Vector2(vs.x - (MAP_R + 14) * u, (MAP_R + 14) * u), u)
	if not combo.is_empty():
		_draw_combo(Vector2(16 * u, vs.y * 0.58), u)
	if not result.is_empty():
		_draw_result(Vector2(vs.x * 0.5, vs.y * 0.24), u)
	if _counting or _go > 0.0:
		_text(Vector2(vs.x * 0.5, vs.y * 0.6), str(ceili(count_in)) if _counting else "GO!", int(110 * u), AMBER if _counting else TEAL, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if big_t > 0.0 and big_title != "":
		var a := clampf(big_t, 0.0, 1.0)
		draw_rect(Rect2(Vector2(0, vs.y * 0.36), Vector2(vs.x, vs.y * 0.22)), Color(0.05, 0.03, 0.03, 0.7 * a))
		_text(Vector2(vs.x * 0.5, vs.y * 0.47), big_title, int(64 * u), Color(0.98, 0.85, 0.45, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(Vector2(vs.x * 0.5, vs.y * 0.53), big_sub, int(24 * u), Color(CREAM, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if key_hints:
		_text(Vector2(vs.x - (MAP_R + 14) * u, (2 * MAP_R + 44) * u), "M  ·  Map", int(17 * u), CREAM, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if debug_text != "":
		_text(Vector2(16 * u, vs.y - 12 * u), debug_text, int(13 * u), Color(CREAM, 0.7))


## The street score, on the left where nothing else is while driving.
func _draw_combo(p: Vector2, u: float) -> void:
	var r := Rect2(p, Vector2(230, 74) * u)
	draw_rect(r, INK)
	draw_rect(Rect2(p, Vector2(5 * u, r.size.y)), AMBER)
	_text(p + Vector2(18, 36) * u, "%d" % combo.points, int(30 * u))
	if combo.mult > 1:
		_draw_right(p + Vector2(216, 36) * u, "x%d" % combo.mult, int(28 * u), AMBER)
	_text(p + Vector2(18, 60) * u, combo.last, int(16 * u), Color(CREAM, 0.85))
	draw_rect(Rect2(p + Vector2(5 * u, r.size.y - 4 * u), Vector2((r.size.x - 5 * u) * clampf(combo.left, 0.0, 1.0), 4 * u)), AMBER)


func _draw_result(top: Vector2, u: float) -> void:
	var a := clampf(float(result.t) * 2.0, 0.0, 1.0)
	var notes: Array = result.notes
	var h := (150.0 + 26.0 * notes.size()) * u
	var r := Rect2(top - Vector2(210 * u, 0), Vector2(420 * u, h))
	draw_rect(r, Color(INK, 0.9 * a))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), Color(TEAL, a))
	_text(top + Vector2(0, 38 * u), result.title, int(28 * u), Color(CREAM, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
	for i in 3:
		# they pop in one after the other
		var born := clampf((5.0 - float(result.t) - 0.25 - i * 0.3) * 5.0, 0.0, 1.0)
		var c := top + Vector2((i - 1) * 74.0, 80.0) * u
		draw_colored_polygon(star(c, 27 * u), Color(0.3, 0.26, 0.22, a))
		if i < int(result.stars) and born > 0.0:
			draw_colored_polygon(star(c, 27 * u * (1.0 + 0.5 * sin(born * PI)) * minf(born * 2.0, 1.0)), Color(0.99, 0.78, 0.25, a))
	var y := 132.0
	if int(result.pay) != 0:
		_text(top + Vector2(0, y * u), "+₹%d" % result.pay, int(22 * u), Color(0.6, 0.9, 0.7, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
	for n: String in notes:
		y += 26.0
		_text(top + Vector2(0, y * u), n, int(18 * u), Color(CREAM, 0.9 * a), HORIZONTAL_ALIGNMENT_CENTER, 0)


static func star(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		out.append(c + Vector2.UP.rotated(i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.42))
	return out


func _draw_right(pos: Vector2, txt: String, size: int, col := CREAM) -> void:
	var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(pos - Vector2(tw, 0), txt, size, col)


func _date_label() -> String:
	var names := ["June", "July", "August", "September"]
	var mi := clampi(int((day - 1) / 30), 0, 3)
	return "%d %s" % [(day - 1) % 30 + 1, names[mi]]


func _wrap(txt: String, size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in txt.split(" "):
		var trial := word if line == "" else line + " " + word
		if _font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = trial
	if line != "":
		out.append(line)
	return out


func _draw_compass(c: Vector2, u: float) -> void:
	var to := compass_to - player_pos
	# angle relative to where the camera looks (camera faces -Z rotated by yaw)
	var world_ang := atan2(to.x, -to.z)
	var cam_ang := -camera_yaw
	var rel := wrapf(world_ang - cam_ang, -PI, PI)
	var dir := Vector2(sin(rel), -cos(rel))
	var tip := c + dir * 22 * u
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip, c - dir * 8 * u + side * 12 * u, c - dir * 2 * u, c - dir * 8 * u - side * 12 * u]), WAYPOINT if has_waypoint else TEAL)
	_text(c + Vector2(0, 46 * u), "%d m" % int(compass_dist), int(18 * u), CREAM, HORIZONTAL_ALIGNMENT_CENTER, 0)


var _mini_tex: Texture2D


func _draw_minimap(c: Vector2, u: float) -> void:
	var r := MAP_R * u
	draw_circle(c, r + 4 * u, Color(0.05, 0.04, 0.03, 0.8))
	draw_circle(c, r, ROAD)
	var s := MAP_SCALE * u
	var rot := camera_yaw   # map turns with the camera so "up" is where you look
	var to_screen := func(wp: Vector2) -> Vector2:
		var d := (wp - Vector2(player_pos.x, player_pos.z)) * s
		return c + d.rotated(rot)
	# the real-street map, pre-drawn by tools/osm/build_map.py, turned with
	# the camera and clipped to the circle
	if _mini_tex == null:
		_mini_tex = load("res://data/map/minimap.png")
	var size := MapData.get_map().size
	var poly := _circle_poly(c, r)
	var uvs := PackedVector2Array()
	for sp in poly:
		var wp := Vector2(player_pos.x, player_pos.z) + (sp - c).rotated(-rot) / s
		uvs.append(wp / size)
	draw_polygon(poly, PackedColorArray([Color.WHITE]), uvs, _mini_tex)
	var map := MapData.get_map()
	if not map.district_open(player_pos, month):
		draw_circle(c, r, Color(0, 0, 0, 0.35))
	_mini_police(to_screen, c, r, s, rot, u)
	_mini_route(route, to_screen, c, r, TEAL, 4.0 * u)
	_mini_route(waypoint_route, to_screen, c, r, WAYPOINT, 3.0 * u)
	for g in givers:
		var gp: Vector2 = to_screen.call(Vector2(g.pos.x, g.pos.z))
		if gp.distance_to(c) >= r - 6 * u and online and g.get("kind", "") != "ground":
			gp = c + (gp - c).normalized() * (r - 6 * u)      # friends stay on the rim
		if gp.distance_to(c) < r - 5 * u:
			draw_circle(gp, 5 * u, g.get("colour", Color(0.95, 0.75, 0.3)))
	if has_objective:
		var op: Vector2 = to_screen.call(Vector2(objective_pos.x, objective_pos.z))
		if op.distance_to(c) > r - 8 * u:
			op = c + (op - c).normalized() * (r - 8 * u)
		draw_circle(op, 7 * u, TEAL)
		draw_arc(op, 7 * u, 0, TAU, 16, CREAM, 2 * u)
	if has_waypoint:
		var wp: Vector2 = to_screen.call(Vector2(waypoint_pos.x, waypoint_pos.z))
		if wp.distance_to(c) > r - 8 * u:
			wp = c + (wp - c).normalized() * (r - 8 * u)
		draw_pin(self, wp, 7 * u)
	# player arrow, pointing where Adi faces relative to the camera
	var pa := player_yaw - camera_yaw
	var f := Vector2(-sin(pa), -cos(pa))
	var sd := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([c + f * 9 * u, c - f * 6 * u + sd * 6 * u, c - f * 6 * u - sd * 6 * u]), CREAM)
	draw_arc(c, r, 0, TAU, 48, Color(CREAM, 0.6), 2 * u)


## While he is wanted: the search circle, every cop with the way they look,
## and the chowkis (the nearest one stays on the rim when it is further off).
func _mini_police(to_screen: Callable, c: Vector2, r: float, s: float, rot: float, u: float) -> void:
	if heat <= 0:
		return
	if heat_mode == Heat.Mode.SEARCH and search_r > 0.0:
		var ring := PackedVector2Array()
		var mid: Vector2 = to_screen.call(Vector2(search_at.x, search_at.z))
		for i in 40:
			ring.append(mid + Vector2.from_angle(TAU * i / 40.0) * search_r * s)
		for part in Geometry2D.intersect_polygons(ring, _circle_poly(c, r)):
			draw_colored_polygon(part, Color(0.9, 0.2, 0.1, 0.24))
			part.append(part[0])
			draw_polyline(part, Color(1.0, 0.35, 0.2, 0.9), 2.0 * u)
	for k in cops:
		var p: Vector2 = to_screen.call(Vector2(k.pos.x, k.pos.z))
		if p.distance_to(c) > r - 5 * u:
			continue
		var f := Vector2(k.fwd.x, k.fwd.z).normalized().rotated(rot)
		var reach := minf(float(k.reach) * s, (r - p.distance_to(c)) * 1.0 + 6 * u)
		draw_colored_polygon(PackedVector2Array([p, p + f.rotated(-0.7) * reach, p + f * reach * 1.1, p + f.rotated(0.7) * reach]), Color(COP_BLUE, 0.3))
		draw_circle(p, 5 * u, Color(0.05, 0.05, 0.1))
		draw_circle(p, 4 * u, Color(0.95, 0.2, 0.15) if int(Time.get_ticks_msec() / 200) % 2 == 0 else COP_BLUE)
	var best := Vector2.INF
	for b: Vector3 in booths:
		var p: Vector2 = to_screen.call(Vector2(b.x, b.z))
		if p.distance_to(c) < best.distance_to(c):
			best = p
		if p.distance_to(c) < r - 8 * u:
			draw_booth(self, p, 7 * u, _font)
	if best != Vector2.INF and best.distance_to(c) >= r - 8 * u:
		draw_booth(self, c + (best - c).normalized() * (r - 8 * u), 7 * u, _font)


## A chowki on a map: a blue square with a rupee sign.
static func draw_booth(on: CanvasItem, p: Vector2, r: float, font: Font) -> void:
	on.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), Color(0.13, 0.24, 0.5))
	on.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), CREAM, false, maxf(1.0, r * 0.2))
	var fs := int(r * 1.7)
	var w := font.get_string_size("₹", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	on.draw_string(font, p + Vector2(-w * 0.5, fs * 0.36), "₹", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)


## A route line, only the parts inside the round minimap.
func _mini_route(pts: PackedVector2Array, to_screen: Callable, c: Vector2, r: float, col: Color, width: float) -> void:
	for i in range(1, pts.size()):
		var seg := clip_segment(to_screen.call(pts[i - 1]), to_screen.call(pts[i]), c, r - width * 0.5)
		if seg.size() == 2:
			draw_line(seg[0], seg[1], col, width)
			draw_circle(seg[1], width * 0.5, col)


## The part of segment a-b inside the circle: two points, or none.
static func clip_segment(a: Vector2, b: Vector2, c: Vector2, r: float) -> PackedVector2Array:
	var d := b - a
	var f := a - c
	var qa := d.length_squared()
	if qa < 0.0001:
		return PackedVector2Array()
	var qb := 2.0 * f.dot(d)
	var disc := qb * qb - 4.0 * qa * (f.length_squared() - r * r)
	if disc <= 0.0:
		return PackedVector2Array()
	var t0 := maxf(0.0, (-qb - sqrt(disc)) / (2.0 * qa))
	var t1 := minf(1.0, (-qb + sqrt(disc)) / (2.0 * qa))
	if t0 >= t1:
		return PackedVector2Array()
	return PackedVector2Array([a + d * t0, a + d * t1])


static func draw_pin(on: CanvasItem, p: Vector2, r: float) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	on.draw_colored_polygon(pts, WAYPOINT)
	pts.append(pts[0])
	on.draw_polyline(pts, CREAM, maxf(2.0, r * 0.25))


## Cheap clip: pull points outside the circle onto its edge.
func _clip_circle(pts: PackedVector2Array, c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pnt in pts:
		var d := pnt - c
		out.append(c + d.limit_length(r))
	return out


func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p1 := pts[i]
		var p2 := pts[(i + 1) % pts.size()]
		a += p1.x * p2.y - p2.x * p1.y
	return a * 0.5


func _circle_poly(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out
