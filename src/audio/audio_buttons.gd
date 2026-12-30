class_name AudioButtons
extends Control
## Touch buttons for audio, drawn in the same style and grid as
## TouchControls: RADIO (in a vehicle with a radio) next to MAP, and the
## street-language filter (Clean / Mild / Full) under MAP.

var audio: Node
var radio_visible := false
var _rects := {}
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()
	get_viewport().size_changed.connect(queue_redraw)


func _layout() -> void:
	var s := get_viewport_rect().size
	var u := minf(s.x / 1280.0, s.y / 720.0)
	var right := s.x / u
	_rects = {
		"radio": Rect2(Vector2(right - 270, 305) * u, Vector2(110, 70) * u),
		"lang": Rect2(Vector2(right - 140, 385) * u, Vector2(110, 56) * u),
	}


func _input(event: InputEvent) -> void:
	if not visible or audio == null:
		return
	if event is InputEventScreenTouch and event.pressed:
		_layout()
		if radio_visible and _rects.radio.has_point(event.position):
			audio.radio_button()
			get_viewport().set_input_as_handled()
		elif _rects.lang.has_point(event.position):
			audio.lang_button()
			get_viewport().set_input_as_handled()
		queue_redraw()


func _draw() -> void:
	if audio == null:
		return
	_layout()
	var u := minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
	var items := [["lang", "LANG: " + String(audio.SWEAR_NAMES[audio.swear_level]).to_upper()]]
	if radio_visible:
		items.append(["radio", "RADIO"])
	for it in items:
		var r: Rect2 = _rects[it[0]]
		draw_rect(r, Color(0.07, 0.05, 0.04, 0.45))
		draw_rect(r, Color(1, 1, 1, 0.35), false, 2.0)
		draw_string(_font, r.position + Vector2(0, r.size.y * 0.5 + 7 * u), it[1],
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(16 * u), Color(1, 0.95, 0.85, 0.9))
