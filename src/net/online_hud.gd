class_name OnlineHud
extends Control
## What Online adds to the screen: names over friends, who got whom, and the
## score. Same look as GameHud.

const NAME_FAR := 220.0

var online: Online
var _lines: Array = []             ## [text, seconds left, colour]
var _font: Font


func _ready() -> void:
	name = "OnlineHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func say(t: String, col := GameHud.CREAM) -> void:
	_lines.append([t, 6.0, col])
	if _lines.size() > 6:
		_lines.pop_front()


func down(by: int, who: int, how: String) -> void:
	var a := online.link.name_of(by) if by > 0 else ""
	var b := online.link.name_of(who)
	if online.cheats.felled(who):
		return                        # the code that did it has said so
	if by <= 0:
		say("%s went down" % b, Online.colour(who))
	elif how == "":
		say("%s ran over %s" % [a, b], Online.colour(by))
	elif how == "fist":
		say("%s knocked out %s" % [a, b], Online.colour(by))
	else:
		say("%s shot %s with the %s" % [a, b, WeaponDefs.get_def(how).get("name", how)], Online.colour(by))


func _process(delta: float) -> void:
	for l: Array in _lines:
		l[1] -= delta
	_lines = _lines.filter(func(l: Array) -> bool: return l[1] > 0.0)
	queue_redraw()


func _draw() -> void:
	if online == null or online.world.map_screen.visible:
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	_names(u)
	if online.games.mine() == null:
		_score(u)
	for i in _lines.size():
		var l: Array = _lines[i]
		_text(Vector2(18, 0) * u + Vector2(0, vs.y * 0.5 + i * 28 * u), l[0], int(19 * u), Color(l[2], clampf(l[1], 0.0, 1.0)))


func _names(u: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for id: int in online.friends:
		var f: NetPlayer = online.friends[id]
		if not f.visible:
			continue
		var at := f.head()
		var d := cam.global_position.distance_to(at)
		if d > NAME_FAR or cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at)
		var fs := int(lerpf(20.0, 14.0, clampf(d / 60.0, 0.0, 1.0)) * u)
		var t := f.who if d < 40.0 else "%s  %d m" % [f.who, int(d)]
		if f.quiet > 1.5:                 # a browser that loads, or a tab nobody looks at
			t += "  (away)" if f.quiet > 8.0 else "  (loading)"
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(p - Vector2(w * 0.5, 0), t, fs, Color(Online.colour(id), 0.5 if f.safe() else 1.0))
		if f.hp < 100 and not f.is_down():
			var bar := Rect2(p + Vector2(-26 * u, 5 * u), Vector2(52, 5) * u)
			draw_rect(bar.grow(1.5 * u), GameHud.INK)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * f.hp / 100.0, bar.size.y)), Color(0.35, 0.72, 0.42) if f.hp > 40 else Color(0.9, 0.3, 0.2))


func _score(u: float) -> void:
	var rows: Array = [[online.link.my_name, online.kills, online.downs, online.link.id, online.chalo.points]]
	for id: int in online.friends:
		var f: NetPlayer = online.friends[id]
		rows.append([f.who, f.kills, f.downs, id, f.trips])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] if a[1] != b[1] else a[3] < b[3])
	var r := Rect2(Vector2(16, 14) * u, Vector2(338, 34 + rows.size() * 25) * u)
	draw_rect(r, GameHud.INK)
	draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), GameHud.TEAL)
	var head := "Room " + online.link.code if online.link.code != "" else "Online"
	_text(r.position + Vector2(14, 22) * u, head, int(16 * u), Color(GameHud.CREAM, 0.8))
	_text(r.position + Vector2(214, 22) * u, "Got", int(14 * u), Color(GameHud.CREAM, 0.6))
	_text(r.position + Vector2(252, 22) * u, "Fell", int(14 * u), Color(GameHud.CREAM, 0.6))
	_text(r.position + Vector2(292, 22) * u, "1st", int(14 * u), Color(GameHud.CREAM, 0.6))
	for i in rows.size():
		var y := (47 + i * 25) * u
		_text(r.position + Vector2(14 * u, y), rows[i][0], int(18 * u), Online.colour(rows[i][3]))
		_text(r.position + Vector2(220 * u, y), str(rows[i][1]), int(18 * u), GameHud.CREAM)
		_text(r.position + Vector2(258 * u, y), str(rows[i][2]), int(18 * u), GameHud.CREAM)
		_text(r.position + Vector2(296 * u, y), str(rows[i][4]), int(18 * u), Color(0.98, 0.85, 0.45))


func _text(p: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85 * col.a))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
