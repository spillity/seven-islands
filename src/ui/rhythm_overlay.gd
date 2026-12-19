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


func _ready() -> void:
	name = "RhythmOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()


func open(step: Dictionary) -> void:
	chart = RhythmChart.make(step.get("bpm", 100.0), step.get("bars", 8))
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
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.sfx(["dhol_dha", "dhol_tin"][lane] if ok else "dhol_tin")
	_last_result = (["DHA!", "TIN!"][lane]) if ok else "off beat"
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
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.03, 0.02, 0.45))
	var hit_y := vs.y - 170 * u
	var speed := 260.0 * u
	var lane_x := [vs.x * 0.5 - 110 * u, vs.x * 0.5 + 110 * u]
	var cols := [Color(0.92, 0.55, 0.2), GameHud.TEAL]
	for lane in 2:
		draw_rect(Rect2(Vector2(lane_x[lane] - 70 * u, 0), Vector2(140 * u, vs.y)), Color(0, 0, 0, 0.25))
		draw_circle(Vector2(lane_x[lane], hit_y), (46 + 10 * _pulse[lane]) * u, Color(cols[lane], 0.35 + 0.4 * _pulse[lane]))
		draw_arc(Vector2(lane_x[lane], hit_y), 46 * u, 0, TAU, 32, GameHud.CREAM, 3 * u)
		draw_string(_font, Vector2(lane_x[lane] - 30 * u, hit_y + 90 * u), ["DHA", "TIN"][lane], HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * u), GameHud.CREAM)
	for n in chart.notes:
		if n.judged:
			continue
		var y: float = hit_y - (n.t - chart.t) * speed
		if y < -40 or y > vs.y + 40:
			continue
		draw_circle(Vector2(lane_x[n.lane], y), 34 * u, cols[n.lane])
		draw_arc(Vector2(lane_x[n.lane], y), 34 * u, 0, TAU, 24, Color(0.1, 0.06, 0.04), 3 * u)
	if _result_t > 0.0:
		draw_string(_font, Vector2(vs.x * 0.5 - 60 * u, hit_y - 120 * u), _last_result, HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * u), Color(GameHud.CREAM, _result_t * 2.5))
	draw_string(_font, Vector2(vs.x * 0.5 - 200 * u, 150 * u), "Keep the beat   %d hit  ·  %d missed" % [chart.hits, chart.misses], HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * u), GameHud.CREAM)
