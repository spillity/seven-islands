class_name DialogueBox
extends Control
## Talk scenes: speaker name, one line at a time, tap or E to go on, then
## up to three choices (tap, or keys 1-3). Emits finished(choice).

signal finished(choice: int)
signal line_started(index: int)     ## a new line is up (its voice has just begun)

const TEAL := GameHud.TEAL
const CREAM := GameHud.CREAM

var lines: Array = []
var choices: Array = []
var index := 0
var showing_choices := false
var _font: Font
var _choice_rects: Array[Rect2] = []
var _reveal := 0.0
var cinema := false                 ## a directed scene: subtitles in the picture, no box
var timer := 0.0                    ## a timed talk: seconds to answer, 0 = no hurry
var slow := -1                      ## the answer that is given for him when time runs out
var nerve := 0.0                    ## how close the other person is to not believing him
var _time_left := 0.0
var skip_part := 0.0                ## 0..1 how long E has been held to skip


func _ready() -> void:
	name = "DialogueBox"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()


func open(step: Dictionary) -> void:
	lines = step.get("lines", [])
	choices = step.get("choices", [])
	index = 0
	showing_choices = false
	timer = float(step.get("timer", 0.0))
	slow = int(step.get("slow", choices.size() - 1))
	_reveal = 1.0 if cinema else 0.0
	visible = true
	_voice_line()
	line_started.emit(0)
	queue_redraw()


func is_open() -> bool:
	return visible


## Advance one line, or pick a choice. Returns true if the dialogue ended.
func advance(choice := -1) -> bool:
	if not visible:
		return false
	if showing_choices:
		if choice < 0 or choice >= choices.size():
			return false
		_close(choice)
		return true
	if _reveal < 1.0:
		_reveal = 1.0
		return false
	index += 1
	_reveal = 1.0 if cinema else 0.0
	if index < lines.size():
		_voice_line()
		line_started.emit(index)
	if index >= lines.size():
		if choices.is_empty():
			_close(-1)
			return true
		index = lines.size() - 1
		showing_choices = true
		_time_left = timer
		_reveal = 1.0
	queue_redraw()
	return false


## On to the next line now, whatever is still being typed out.
func next_line() -> void:
	_reveal = 1.0
	advance()


## Past every line: to the choices, or closed.
func skip_lines() -> void:
	if not visible or showing_choices:
		return
	index = lines.size() - 1
	next_line()


## One line on its own, already being acted out (Adi saying what was picked).
func show_line(who: String, text: String) -> void:
	lines = [[who, text]]
	choices = []
	index = 0
	showing_choices = false
	_reveal = 1.0
	visible = true
	queue_redraw()


## Close without telling anyone.
func hush() -> void:
	visible = false


## Plays the current line's recorded voice (Audio autoload, VoiceBank keys).
func _voice_line() -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio and index < lines.size() and (lines[index] as Array).size() >= 2:
		audio.say(String(lines[index][0]), String(lines[index][1]))


func _close(choice: int) -> void:
	visible = false
	var audio := get_node_or_null("/root/Audio")
	if audio:
		if choice >= 0 and choice < choices.size():
			audio.ui("select")
			var said := String(choices[choice].get("text", ""))
			if said.begins_with("\""):
				audio.say("Adi", said.strip_edges().trim_prefix("\"").trim_suffix("\""))
			else:
				audio.stop_voice()
		else:
			audio.stop_voice()
	finished.emit(choice)


func _process(delta: float) -> void:
	if visible and _reveal < 1.0:
		_reveal = minf(1.0, _reveal + delta * 2.5)
		queue_redraw()
	if visible and showing_choices and timer > 0.0:
		_time_left -= delta
		queue_redraw()
		if _time_left <= 0.0:
			_close(clampi(slow, 0, choices.size() - 1))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if showing_choices and k >= KEY_1 and k <= KEY_9:
			advance(k - KEY_1)
			get_viewport().set_input_as_handled()
		elif k == KEY_E or k == KEY_F or k == KEY_SPACE or k == KEY_ENTER:
			advance()
			get_viewport().set_input_as_handled()
	elif (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
		var pos: Vector2 = event.position
		if showing_choices:
			for i in _choice_rects.size():
				if _choice_rects[i].has_point(pos):
					advance(i)
		else:
			advance()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if lines.is_empty():
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	var line: Array = lines[index]
	var who: String = line[0]
	var txt: String = line[1]
	if cinema:
		_draw_subtitle(vs, u, who, txt)
		return
	var box := Rect2(Vector2(vs.x * 0.5 - 520 * u, vs.y - 250 * u), Vector2(1040 * u, 150 * u))
	draw_rect(box, Color(0.07, 0.05, 0.04, 0.86))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 4 * u)), TEAL if who == "Adi" else Color(0.92, 0.55, 0.2))
	var fs := int(22 * u)
	draw_string(_font, box.position + Vector2(24 * u, 36 * u), who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * u), TEAL if who == "Adi" else Color(0.92, 0.6, 0.3))
	var shown := txt.substr(0, int(ceil(txt.length() * _reveal)))
	draw_multiline_string(_font, box.position + Vector2(24 * u, 70 * u), shown, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 48 * u, fs, -1, CREAM)
	_draw_choices(vs, u, fs)
	if not showing_choices and _reveal >= 1.0:
		draw_string(_font, box.position + box.size - Vector2(120 * u, 16 * u), ("tap  ▸" if get_node("/root/Config").is_touch() else "E  ▸"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u), Color(CREAM, 0.6))


## Film subtitles: the name in the speaker's colour, the line under it, with
## a soft edge so it reads over anything.
func _draw_subtitle(vs: Vector2, u: float, who: String, txt: String) -> void:
	var fs := int(24 * u)
	if not showing_choices:
		var w := 900.0 * u
		var size := _font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs)
		var top := vs.y * (1.0 - CutscenePlayer.Letterbox.PART) - size.y - 12.0 * u
		var x := (vs.x - w) * 0.5
		var name_y := top - 6.0 * u
		var col := TEAL if who == "Adi" else Color(0.98, 0.68, 0.34)
		var edge := int(6 * u)
		var shade := Color(0.04, 0.03, 0.02, 0.85)
		draw_string_outline(_font, Vector2(x, name_y), who, HORIZONTAL_ALIGNMENT_CENTER, w, int(16 * u), edge, shade)
		draw_string(_font, Vector2(x, name_y), who, HORIZONTAL_ALIGNMENT_CENTER, w, int(16 * u), col)
		var at := Vector2(x, top + _font.get_ascent(fs))
		draw_multiline_string_outline(_font, at, txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, edge, shade)
		draw_multiline_string(_font, at, txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, CREAM)
		var hint := "tap: next   hold: skip" if get_node("/root/Config").is_touch() else "E  next    hold E  skip"
		var hy := vs.y - 24.0 * u
		draw_string(_font, Vector2(vs.x - 260 * u, hy), hint, HORIZONTAL_ALIGNMENT_RIGHT, 230 * u, int(14 * u), Color(CREAM, 0.45))
		if skip_part > 0.0:
			draw_rect(Rect2(vs.x - 260 * u, hy + 7 * u, 230 * u * skip_part, 3 * u), TEAL)
	_draw_choices(vs, u, int(22 * u))


func _draw_choices(vs: Vector2, u: float, fs: int) -> void:
	_choice_rects.clear()
	if showing_choices:
		# as wide as the longest choice, stacked upward so four or more still fit
		var cw := 600.0 * u
		for i in choices.size():
			cw = maxf(cw, _font.get_string_size("%d  %s" % [i + 1, choices[i].text], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 44 * u)
		cw = minf(cw, vs.x - 40 * u)
		var top := vs.y - (maxf(420.0, 262.0 + choices.size() * 58.0) if not cinema else 96.0 + choices.size() * 58.0) * u
		if timer > 0.0:
			var share := clampf(_time_left / timer, 0.0, 1.0)
			draw_rect(Rect2((vs.x - cw) * 0.5, top - 16 * u, cw, 7 * u), Color(0.07, 0.05, 0.04, 0.8))
			draw_rect(Rect2((vs.x - cw) * 0.5, top - 16 * u, cw * share, 7 * u), TEAL if share > 0.4 else Color(0.93, 0.3, 0.2))
			var label := "suspicion"
			draw_string(_font, Vector2((vs.x - cw) * 0.5, top - 28 * u), label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u), CREAM)
			draw_rect(Rect2((vs.x - cw) * 0.5 + 90 * u, top - 38 * u, 170 * u, 9 * u), Color(0.07, 0.05, 0.04, 0.8))
			draw_rect(Rect2((vs.x - cw) * 0.5 + 90 * u, top - 38 * u, 170 * u * clampf(nerve, 0.0, 1.0), 9 * u), Color(0.95, 0.55, 0.2))
		for i in choices.size():
			var r := Rect2(Vector2((vs.x - cw) * 0.5, top + i * 58 * u), Vector2(cw, 50 * u))
			_choice_rects.append(r)
			draw_rect(r, Color(0.07, 0.05, 0.04, 0.9))
			draw_rect(Rect2(r.position, Vector2(5 * u, r.size.y)), TEAL)
			draw_string(_font, r.position + Vector2(20 * u, 33 * u), "%d  %s" % [i + 1, choices[i].text], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30 * u, fs, CREAM)
