class_name CheatBox
extends Control
## Where cheat codes are typed, and what the crows leave on the screen.
## Enter or / opens it, letters spell the word, Enter casts, Esc closes. With
## more than one friend, a number then picks who gets it.

var cheats: Cheats
var open := false
var typed := ""
var picking := -1                  ## the code waiting for a friend, or -1
var splats: Array = []             ## [where 0..1, size 0..1, drips 0..1]
var _font: Font


func _ready() -> void:
	name = "CheatBox"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func show_box() -> void:
	open = true
	typed = ""
	picking = -1


func close() -> void:
	open = false


func splat() -> void:
	splats.append([Vector2(randf_range(0.12, 0.88), randf_range(0.1, 0.8)), randf_range(0.45, 1.0), randf()])


## Friends in the order the numbers name them.
func targets() -> Array:
	var ids: Array = cheats.online.friends.keys()
	ids.sort()
	return ids


func _can_open() -> bool:
	var w: Node = cheats.world
	return not cheats.playing(cheats.online.link.id) and not w.pause_menu.visible and not w.map_screen.visible and not get_tree().paused


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var enter := key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER
	if not open:
		if (enter or key.physical_keycode == KEY_SLASH) and not (key.alt_pressed or key.ctrl_pressed or key.meta_pressed) and _can_open():
			show_box()
			get_viewport().set_input_as_handled()
		return
	press(key)
	get_viewport().set_input_as_handled()


func press(key: InputEventKey) -> void:
	var code := key.physical_keycode
	if code == KEY_ESCAPE:
		close()
	elif picking >= 0:
		var n := code - KEY_1
		if n >= 0 and n < targets().size():
			if cheats.cast(picking, targets()[n]):
				close()
		elif code == KEY_BACKSPACE:
			picking = -1
			typed = ""
	elif code == KEY_BACKSPACE:
		typed = typed.left(-1)
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		_enter()
	else:
		var ch := OS.get_keycode_string(key.keycode if key.keycode != 0 else code)
		if ch.length() == 1 and ch >= "A" and ch <= "Z" and typed.length() < 12:
			typed += ch


## The code that `typed` spells, or -1.
func spelled() -> int:
	for i in Cheats.CODES.size():
		if Cheats.CODES[i].word == typed:
			return i
	return -1


func _enter() -> void:
	if typed == "":
		close()
		return
	var code := spelled()
	if code < 0:
		cheats.online.hud.say("No such code: %s" % typed)
		typed = ""
		return
	if not Cheats.CODES[code].aimed:
		if cheats.cast(code):
			close()
		return
	var why := cheats.why_not(code)
	if why != "":
		cheats.online.hud.say(why)
		close()
	elif targets().size() == 1:
		cheats.cast(code, targets()[0])
		close()
	else:
		picking = code


func _process(_delta: float) -> void:
	if open and not _can_open():
		close()
	queue_redraw()


func _draw() -> void:
	if cheats == null or cheats.world.map_screen.visible:
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	_droppings(vs, u)
	if not open:
		if not cheats.playing(cheats.online.link.id):
			_text(Vector2(18 * u, vs.y - 16 * u), "Enter  ·  cheat codes", int(15 * u), Color(GameHud.CREAM, 0.55))
		return
	var rows := targets().size() if picking >= 0 else Cheats.CODES.size()
	var r := Rect2(Vector2(vs.x * 0.5 - 300 * u, vs.y * 0.22), Vector2(600, 104 + rows * 32) * u)
	draw_rect(r, Color(GameHud.INK, 0.92))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), GameHud.TEAL)
	var head := "%s: on who?" % Cheats.CODES[picking].word if picking >= 0 else "> " + typed + "_"
	_text(r.position + Vector2(24, 46) * u, head, int(28 * u), GameHud.CREAM)
	for i in rows:
		var y := (86 + i * 32) * u
		if picking >= 0:
			var id: int = targets()[i]
			var why := cheats.why_not(picking, id)
			_text(r.position + Vector2(24 * u, y), "%d   %s" % [i + 1, cheats.online.link.name_of(id)], int(21 * u),
				Color(Online.colour(id), 1.0 if why == "" else 0.4))
		else:
			var c: Dictionary = Cheats.CODES[i]
			var left: float = cheats.wait[i]
			var on: bool = typed == "" or c.word.begins_with(typed)
			var a := 1.0 if on and left <= 0.0 else 0.35
			_text(r.position + Vector2(24 * u, y), c.word, int(21 * u), Color(GameHud.TEAL.lightened(0.35), a))
			_text(r.position + Vector2(166 * u, y), c.what, int(17 * u), Color(GameHud.CREAM, a))
			if left > 0.0:
				_text(r.position + Vector2(540 * u, y), "%d s" % ceili(left), int(17 * u), Color(GameHud.CREAM, 0.7))
	_text(r.position + Vector2(24 * u, r.size.y - 12 * u), "Number picks  ·  Esc closes" if picking >= 0 else "Type a word, then Enter  ·  Esc closes",
		int(14 * u), Color(GameHud.CREAM, 0.6))


func _droppings(vs: Vector2, u: float) -> void:
	if cheats.crows_t <= 0.0:
		splats.clear()
		return
	var a := clampf(cheats.crows_t / 2.0, 0.0, 1.0) * 0.93
	for s: Array in splats:
		var at: Vector2 = s[0] * vs
		var size: float = s[1] * 62.0 * u
		var white := Color(0.93, 0.94, 0.88, a)
		draw_colored_polygon(_blob(at, size * 0.75, s[2]), white)
		# runs down the glass, and a few drops flung off
		for k in 2:
			var x := size * (-0.25 + k * 0.45)
			var long := size * (0.5 + fmod(s[2] * (k + 2) * 2.3, 1.1))
			draw_line(at + Vector2(x, 0), at + Vector2(x, long), white, size * 0.14)
			draw_circle(at + Vector2(x, long), size * 0.1, white)
		for k in 5:
			var way := Vector2.from_angle(k * 1.3 + s[2] * 6.0)
			draw_circle(at + way * size * (0.85 + fmod(k * s[2] * 3.7, 0.6)), size * (0.04 + fmod(k * s[2] * 1.9, 0.07)), white)
		draw_colored_polygon(_blob(at + Vector2(size * 0.12, -size * 0.05), size * 0.3, 1.0 - s[2]), Color(0.36, 0.39, 0.24, a))


## A splash with a ragged edge.
func _blob(at: Vector2, r: float, seed_: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 17:
		var k := 0.62 + 0.55 * fmod(absf(sin(i * 12.9898 + seed_ * 78.233)) * 43758.5453, 1.0)
		out.append(at + Vector2.from_angle(i * TAU / 17.0) * r * k)
	return out


func _text(p: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85 * col.a))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
