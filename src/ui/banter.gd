class_name Banter
extends Control
## People talking while the game goes on: lines of a goto, run or chase step
## ("banter"), voiced, as subtitles low in the picture. Nothing waits for them.

var queue: Array = []
var _line: Array = []
var _left := 0.0
var _gap := 0.0
var lift := 0.0                 ## pixels (at 720p) to stay clear of the prompt
var centre := 0.5
var _font: Font


func _ready() -> void:
	name = "Banter"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func play(lines: Array, wait := 1.6) -> void:
	queue = lines.duplicate()
	_gap = wait
	_line = []
	queue_redraw()


## One line now, ahead of anything else still to be said.
func cut_in(line: Array) -> void:
	queue.push_front(line)
	_line = []
	_gap = 0.15


func stop() -> void:
	if not _line.is_empty():
		var audio := get_node_or_null("/root/Audio")
		if audio:
			audio.stop_voice()
	queue.clear()
	_line = []
	queue_redraw()


func speaking() -> bool:
	return not _line.is_empty()


func _process(delta: float) -> void:
	if not _line.is_empty():
		_left -= delta
		if _left <= 0.0:
			_line = []
			_gap = 0.55
			queue_redraw()
	elif not queue.is_empty():
		_gap -= delta
		if _gap <= 0.0:
			_line = queue.pop_front()
			_left = 1.4 + String(_line[1]).length() * 0.055
			var audio := get_node_or_null("/root/Audio")
			if audio and audio.say(String(_line[0]), String(_line[1])):
				_left = audio.voice_length() + 0.25
			queue_redraw()


func _draw() -> void:
	if _line.is_empty():
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	var fs := int(22 * u)
	var w := (820.0 if centre == 0.5 else 640.0) * u
	var txt := String(_line[1])
	var size := _font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs)
	var top := vs.y - (40.0 + lift) * u - size.y
	var x := vs.x * centre - w * 0.5
	var shade := Color(0.04, 0.03, 0.02, 0.85)
	var col := GameHud.TEAL if _line[0] == "Adi" else Color(0.98, 0.68, 0.34)
	draw_string_outline(_font, Vector2(x, top - 5 * u), _line[0], HORIZONTAL_ALIGNMENT_CENTER, w, int(15 * u), int(6 * u), shade)
	draw_string(_font, Vector2(x, top - 5 * u), _line[0], HORIZONTAL_ALIGNMENT_CENTER, w, int(15 * u), col)
	var at := Vector2(x, top + _font.get_ascent(fs))
	draw_multiline_string_outline(_font, at, txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, int(6 * u), shade)
	draw_multiline_string(_font, at, txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, GameHud.CREAM)
