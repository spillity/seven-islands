class_name DialogueBox
extends Control
## Talk scenes: speaker name, one line at a time, tap or E to go on, then
## up to three choices (tap, or keys 1-3). Emits finished(choice).

signal finished(choice: int)

const TEAL := GameHud.TEAL
const CREAM := GameHud.CREAM

var lines: Array = []
var choices: Array = []
var index := 0
var showing_choices := false
var _font: Font
var _choice_rects: Array[Rect2] = []
var _reveal := 0.0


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
	_reveal = 0.0
	visible = true
	_voice_line()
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
	_reveal = 0.0
	if index < lines.size():
		_voice_line()
	if index >= lines.size():
		if choices.is_empty():
			_close(-1)
			return true
		index = lines.size() - 1
		showing_choices = true
		_reveal = 1.0
	queue_redraw()
	return false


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
	var box := Rect2(Vector2(vs.x * 0.5 - 520 * u, vs.y - 250 * u), Vector2(1040 * u, 150 * u))
	draw_rect(box, Color(0.07, 0.05, 0.04, 0.86))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 4 * u)), TEAL if who == "Adi" else Color(0.92, 0.55, 0.2))
	var fs := int(22 * u)
	draw_string(_font, box.position + Vector2(24 * u, 36 * u), who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * u), TEAL if who == "Adi" else Color(0.92, 0.6, 0.3))
	var shown := txt.substr(0, int(ceil(txt.length() * _reveal)))
	draw_multiline_string(_font, box.position + Vector2(24 * u, 70 * u), shown, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 48 * u, fs, -1, CREAM)
	_choice_rects.clear()
	if showing_choices:
		# as wide as the longest choice, stacked upward so four or more still fit
		var cw := 600.0 * u
		for i in choices.size():
			cw = maxf(cw, _font.get_string_size("%d  %s" % [i + 1, choices[i].text], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 44 * u)
		cw = minf(cw, vs.x - 40 * u)
		var top := vs.y - maxf(420.0, 262.0 + choices.size() * 58.0) * u
		for i in choices.size():
			var r := Rect2(Vector2((vs.x - cw) * 0.5, top + i * 58 * u), Vector2(cw, 50 * u))
			_choice_rects.append(r)
			draw_rect(r, Color(0.07, 0.05, 0.04, 0.9))
			draw_rect(Rect2(r.position, Vector2(5 * u, r.size.y)), TEAL)
			draw_string(_font, r.position + Vector2(20 * u, 33 * u), "%d  %s" % [i + 1, choices[i].text], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30 * u, fs, CREAM)
	elif _reveal >= 1.0:
		draw_string(_font, box.position + box.size - Vector2(120 * u, 16 * u), ("tap  ▸" if get_node("/root/Config").is_touch() else "E  ▸"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u), Color(CREAM, 0.6))
