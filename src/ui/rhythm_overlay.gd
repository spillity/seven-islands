class_name RhythmOverlay
extends Control
## Dhol practice screen: two lanes of falling notes, a hit line, and the
## score. Left half of the screen or J = dha, right half or K = tin.

signal finished(score: float)

var chart: RhythmChart
var autoplay := false
var _font: Font
var _pulse := [0.0, 0.0]
var _last_result := ""
var _result_t := 0.0
var labels := ["DHA", "TIN"]
var sounds := ["dhol_dha", "dhol_tin"]
var title := "Keep the beat"
var veil := 0.45                 ## how dark the picture behind gets
var centre := 0.5                ## where the lanes stand, as a share of the width
var touch := false               ## no keys to name on a phone
var wrong := 0                   ## taps with no note there (dahi handi counts them)


func _ready() -> void:
	name = "RhythmOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()


func open(step: Dictionary) -> void:
	labels = step.get("labels", ["DHA", "TIN"])
	sounds = step.get("sounds", ["dhol_dha", "dhol_tin"])
	title = step.get("title", "Keep the beat")
	var parade: bool = step.has("parade")
	veil = 0.0 if parade else 0.45
	centre = 0.84 if parade else 0.5
	_last_result = ""
	_result_t = 0.0
	chart = RhythmChart.make(step.get("bpm", 100.0), step.get("bars", 8))
	wrong = 0
	visible = true


func _process(delta: float) -> void:
	if not visible or chart == null:
		return
	chart.advance(delta)
	if autoplay:
		for lane in 2:
			if chart.due(lane):
				_tap(lane)
	_pulse[0] = maxf(0.0, _pulse[0] - delta * 4.0)
	_pulse[1] = maxf(0.0, _pulse[1] - delta * 4.0)
	_result_t = maxf(0.0, _result_t - delta)
	if chart.finished():
		visible = false
		finished.emit(chart.score())
	queue_redraw()


func _tap(lane: int) -> void:
	_pulse[lane] = 1.0
	var ok := chart.tap(lane)
	wrong += 0 if ok else 1
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.sfx(sounds[lane] if ok else "ui_back")
	_last_result = (labels[lane] + "!") if ok else "off beat"
	_result_t = 0.4


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_J or event.physical_keycode == KEY_LEFT:
			_tap(0)
		elif event.physical_keycode == KEY_K or event.physical_keycode == KEY_RIGHT:
			_tap(1)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and event.pressed:
		_tap(0 if event.position.x < get_viewport_rect().size.x * 0.5 else 1)
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if chart == null:
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.03, 0.02, veil))
	var hit_y := vs.y - 170 * u
	var speed := 260.0 * u
	var lane_x := [vs.x * centre - 84 * u, vs.x * centre + 84 * u]
	var cols := [Color(0.92, 0.55, 0.2), GameHud.TEAL]
	for lane in 2:
		var tw := _font.get_string_size(labels[lane], HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * u)).x
		draw_rect(Rect2(Vector2(lane_x[lane] - 70 * u, 60 * u), Vector2(140 * u, vs.y)), Color(0, 0, 0, 0.25))
		draw_circle(Vector2(lane_x[lane], hit_y), (46 + 10 * _pulse[lane]) * u, Color(cols[lane], 0.35 + 0.4 * _pulse[lane]))
		draw_arc(Vector2(lane_x[lane], hit_y), 46 * u, 0, TAU, 32, GameHud.CREAM, 3 * u)
		draw_string(_font, Vector2(lane_x[lane] - tw * 0.5, hit_y + 90 * u), labels[lane], HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * u), GameHud.CREAM)
		if not touch:
			var keys: String = ["J  or  ←", "K  or  →"][lane]
			var kw := _font.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u)).x
			draw_string(_font, Vector2(lane_x[lane] - kw * 0.5, hit_y + 122 * u), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u), Color(GameHud.CREAM, 0.75))
	for n in chart.notes:
		if n.judged:
			continue
		var y: float = hit_y - (n.t - chart.t) * speed
		if y < 78 * u or y > vs.y + 40:
			continue
		draw_circle(Vector2(lane_x[n.lane], y), 34 * u, cols[n.lane])
		draw_arc(Vector2(lane_x[n.lane], y), 34 * u, 0, TAU, 24, Color(0.1, 0.06, 0.04), 3 * u)
	if _result_t > 0.0:
		draw_string(_font, Vector2(vs.x * centre - 50 * u, hit_y - 120 * u), _last_result, HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * u), Color(GameHud.CREAM, _result_t * 2.5))
	if title == "":
		return                   # somebody else's scoreboard is up there
	var tally := "%s   %d hit  ·  %d missed" % [title, chart.hits, chart.misses]
	draw_string(_font, Vector2(vs.x * centre - _font.get_string_size(tally, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u)).x * 0.5, 40 * u), tally, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u), GameHud.CREAM)
