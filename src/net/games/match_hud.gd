class_name MatchHud
extends Control
## Score, keys and big words of a cricket or football match. The match paints
## itself with these (GroundMatch.paint); same look as GameHud.

var games: GroundGames
var touch := false
var _font: Font


func _ready() -> void:
	name = "MatchHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var w := games.world
	if games.arriving > 0.0:
		_card()
		return
	if w.map_screen.visible or w.pause_menu.visible:
		return
	touch = w.cfg.is_touch()
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	var m := games.mine()
	if m == null:
		m = games.watching()
		if m != null:
			m.paint(self, u)
		return
	if m.phase == GroundMatch.GATHER and not m is RoamMatch:
		var left := games.until_start(m)
		big(m.title.to_upper(), u, Color(0.98, 0.85, 0.45))
		var n := m.humans().size()
		small(Vector2(vs.x * 0.5, vs.y * 0.44), "%d of %d here. Computer players fill the rest. Starting in %d" % [n, m.seats(), ceili(left)], u)
		keys([["E", "Start now"]], u)
	m.paint(self, u)


## Over everything while the ground is being built.
func _card() -> void:
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.09, 0.06, 0.05))
	var m := games.mine()
	centred(vs * 0.5, m.title.to_upper() if m != null else "", int(60 * u), Color(0.98, 0.85, 0.45))
	centred(vs * 0.5 + Vector2(0, 40 * u), (m.on_the_way if m != null else "") + ".".repeat(1 + int(games.arriving * 3.0) % 3), int(20 * u), Color(GameHud.CREAM, 0.85))


func centred(p: Vector2, t: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(p - Vector2(w * 0.5, 0), t, fs, col)


func _text(p: Vector2, t: String, fs: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 5), Color(0.05, 0.03, 0.02, 0.85 * col.a))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _wide(t: String, fs: int) -> float:
	return _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Cricket's board: one line big, one small.
func board(u: float, line: String, under: String, col: Color) -> void:
	var c := get_viewport_rect().size.x * 0.5
	var w := maxf(_wide(line, int(26 * u)), _wide(under, int(17 * u))) + 44 * u
	var r := Rect2(c - w * 0.5, 12 * u, w, 60 * u)
	draw_rect(r, GameHud.INK)
	draw_rect(Rect2(r.position, Vector2(5 * u, r.size.y)), col)
	centred(Vector2(c, 38 * u), line, int(26 * u), GameHud.CREAM)
	centred(Vector2(c, 62 * u), under, int(17 * u), Color(GameHud.CREAM, 0.75))


func score_line(u: float, a: String, ga: int, ca: Color, b: String, gb: int, cb: Color, clock: String) -> void:
	var c := get_viewport_rect().size.x * 0.5
	var r := Rect2(c - 230 * u, 12 * u, 460 * u, 60 * u)
	draw_rect(r, GameHud.INK)
	draw_rect(Rect2(r.position, Vector2(6 * u, r.size.y)), ca)
	draw_rect(Rect2(r.end - Vector2(6 * u, r.size.y), Vector2(6 * u, r.size.y)), cb)
	centred(Vector2(c - 145 * u, 45 * u), a, int(22 * u), GameHud.CREAM)
	centred(Vector2(c + 145 * u, 45 * u), b, int(22 * u), GameHud.CREAM)
	centred(Vector2(c, 43 * u), "%d  -  %d" % [ga, gb], int(30 * u), Color(0.98, 0.85, 0.45))
	centred(Vector2(c, 65 * u), clock, int(16 * u), Color(GameHud.CREAM, 0.8))


## Everybody and their points, down the left: [[name, points, colour, is it me]].
func table(u: float, head: String, rows: Array) -> void:
	var r := Rect2(Vector2(16, 14) * u, Vector2(262, 36 + rows.size() * 25) * u)
	draw_rect(r, GameHud.INK)
	draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), GameHud.TEAL)
	_text(r.position + Vector2(14, 23) * u, head, int(16 * u), Color(GameHud.CREAM, 0.8))
	for i in rows.size():
		var y := (49 + i * 25) * u
		if rows[i][3]:
			draw_rect(Rect2(r.position + Vector2(6 * u, y - 19 * u), Vector2(r.size.x - 8 * u, 25 * u)), Color(GameHud.CREAM, 0.14))
		draw_rect(Rect2(r.position + Vector2(14 * u, y - 13 * u), Vector2(13, 13) * u), rows[i][2])
		_text(r.position + Vector2(36 * u, y), rows[i][0], int(18 * u), GameHud.CREAM)
		_text(r.position + Vector2(r.size.x - 14 * u - _wide(rows[i][1], int(18 * u)), y), rows[i][1], int(18 * u), Color(0.98, 0.85, 0.45))


## Where a point of the world is on the screen, INF if it is behind.
func see(p: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	return Vector2.INF if cam == null or cam.is_position_behind(p) else cam.unproject_position(p)


func big(t: String, u: float, col: Color) -> void:
	var vs := get_viewport_rect().size
	centred(Vector2(vs.x * 0.5, vs.y * 0.37), t, int(60 * u), col)


## About my own timing: above the keys, out of the ball's way.
func mid(t: String, u: float, col: Color) -> void:
	var vs := get_viewport_rect().size
	centred(Vector2(vs.x * 0.5, vs.y * 0.27), t, int(30 * u), col)


func small(p: Vector2, t: String, u: float) -> void:
	var w := _wide(t, int(19 * u)) + 24 * u
	draw_rect(Rect2(p.x - w * 0.5, p.y - 20 * u, w, 28 * u), Color(GameHud.INK, 0.6))
	centred(p, t, int(19 * u), Color(GameHud.CREAM, 0.92))


## [[key, what it does]] along the bottom.
func keys(rows: Array, u: float) -> void:
	var vs := get_viewport_rect().size
	var fs := int(18 * u)
	var total := 0.0
	for r: Array in rows:
		total += (_wide(r[0], fs) + 26 * u if r[0] != "" else 0.0) + _wide(r[1], fs) + 30 * u
	var x := vs.x * 0.5 - total * 0.5
	var y := vs.y - 34 * u
	draw_rect(Rect2(x - 4 * u, y - 24 * u, total, 36 * u), Color(GameHud.INK, 0.6))
	for r: Array in rows:
		if r[0] != "":
			var w := _wide(r[0], fs) + 14 * u
			draw_rect(Rect2(x + 6 * u, y - 18 * u, w, 25 * u), Color(GameHud.CREAM, 0.92))
			draw_string(_font, Vector2(x + 13 * u, y), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.07, 0.05))
			x += w + 12 * u
		draw_string(_font, Vector2(x + 6 * u, y), r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GameHud.CREAM)
		x += _wide(r[1], fs) + 30 * u


## One key drawn where it means something, lit if it is the one chosen.
func cap(p: Vector2, t: String, u: float, lit: bool) -> void:
	var s := (30.0 if lit else 24.0) * u
	var fs := int(s * 0.72)
	draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.98, 0.85, 0.45) if lit else Color(GameHud.CREAM, 0.8))
	draw_string(_font, p + Vector2(-_wide(t, fs) * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.07, 0.05))


## The bar of a shot or a ball being bowled: `lo` to `hi` is the good part.
func power(v: float, u: float, lo: float, hi: float) -> void:
	var vs := get_viewport_rect().size
	var r := Rect2(vs.x * 0.5 - 130 * u, vs.y - 92 * u, 260 * u, 16 * u)
	draw_rect(r.grow(3 * u), GameHud.INK)
	draw_rect(Rect2(r.position + Vector2(r.size.x * lo, 0), Vector2(r.size.x * (hi - lo), r.size.y)), Color(0.35, 0.72, 0.42, 0.45))
	draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), Color(0.98, 0.85, 0.45) if v <= hi else Color(0.95, 0.35, 0.2))


## Which way the ball is when it is not on the screen.
func arrow(p: Vector3, m: Node3D, u: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var at := m.global_transform * p
	var vs := get_viewport_rect().size
	if not cam.is_position_behind(at) and Rect2(Vector2.ZERO, vs).grow(-20 * u).has_point(cam.unproject_position(at)):
		return
	var d := cam.global_transform.affine_inverse() * at
	var way := Vector2(d.x, d.z).normalized()
	var c := vs * 0.5 + way * Vector2(vs.x * 0.42, vs.y * 0.34)
	var side := Vector2(-way.y, way.x)
	draw_colored_polygon(PackedVector2Array([c + way * 18 * u, c - way * 8 * u + side * 12 * u, c - way * 8 * u - side * 12 * u]), Color(0.98, 0.85, 0.45))
