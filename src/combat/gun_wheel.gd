class_name GunWheel
extends Control
## All the guns he carries in a ring. On a computer: hold Q, push the mouse
## towards one, let go. On touch: GUN opens it, a tap takes the gun, a tap in
## the middle puts it away. The city does not stop meanwhile.

const DEAD := 34.0                 ## the mouse has to go this far from the middle
const HIGH := Color(0.96, 0.78, 0.25)

var combat: Combat
var _open := false
var _by_touch := false
var _guns: Array[String] = []
var _push := Vector2.ZERO
var _sel := -1
var _font: Font


func _ready() -> void:
	name = "GunWheel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = UiFonts.main()


func is_open() -> bool:
	return _open


## Every frame: `hold` while Q is down; `look` is what the mouse did.
func held(hold: bool, look: Vector2) -> void:
	if _by_touch:
		if combat.arsenal.owned.is_empty() or combat.world.player.in_vehicle != null:
			close(false)
		return
	if hold and not _open:
		open()
	elif not hold and _open:
		close(true)
	if _open and look != Vector2.ZERO:
		_push = (_push + look / 0.004).limit_length(120.0)
		_sel = _at(_push, DEAD)


func open(by_touch := false) -> void:
	_guns = combat.arsenal.carried()
	if _guns.is_empty():
		return
	_open = true
	_by_touch = by_touch
	_push = Vector2.ZERO
	_sel = _guns.find(combat.arsenal.current)
	visible = true


func close(take: bool) -> void:
	if take and _open and _sel >= 0 and _sel < _guns.size():
		combat.arsenal.draw(_guns[_sel])
	_open = false
	_by_touch = false
	visible = false


func _at(p: Vector2, dead: float) -> int:
	if p.length() < dead:
		return _sel
	return posmod(roundi((p.angle() + PI * 0.5) / TAU * _guns.size()), _guns.size())


func _input(event: InputEvent) -> void:
	if not _open or not _by_touch or not event is InputEventScreenTouch or not event.pressed:
		return
	var u := _unit()
	var p: Vector2 = event.position - _screen() * 0.5
	if p.length() < 75.0 * u:
		combat.arsenal.holster()
		close(false)
	elif p.length() < 330.0 * u:
		_sel = _at(p, 0.0)
		close(true)
	else:
		close(false)
	get_viewport().set_input_as_handled()


func _unit() -> float:
	return minf(_screen().x / 1280.0, _screen().y / 720.0)


func _screen() -> Vector2:
	return get_viewport_rect().size


func _process(_delta: float) -> void:
	if _open:
		queue_redraw()


func _draw() -> void:
	if not _open or _guns.is_empty():
		return
	var u := _unit()
	var c := _screen() * 0.5
	draw_rect(Rect2(Vector2.ZERO, _screen()), Color(0.04, 0.02, 0.02, 0.35))
	var n := _guns.size()
	draw_arc(c, 205 * u, 0, TAU, 96, Color(0.07, 0.05, 0.04, 0.78), 190 * u)
	for i in n:
		var a := TAU * i / n - PI * 0.5
		var dir := Vector2.from_angle(a)
		if i == _sel:
			var w := PI / n - 0.015
			draw_arc(c, 205 * u, a - w, a + w, 24, Color(HIGH, 0.9), 186 * u)
		var box := Rect2(c + dir * 212 * u - Vector2(56, 26) * u, Vector2(112, 52) * u)
		GunMesh.paint(self, _guns[i], box)
		var key := str(int(WeaponDefs.get_def(_guns[i]).slot))
		if not _by_touch:
			_centre(c + dir * 128 * u, key, int(15 * u), GameHud.CREAM if i != _sel else Color(0.1, 0.06, 0.04))
	draw_circle(c, 100 * u, Color(0.07, 0.05, 0.04, 0.85))
	if _sel >= 0:
		var g := WeaponDefs.get_def(_guns[_sel])
		_centre(c + Vector2(0, -12) * u, str(g.name), int(20 * u), HIGH)
		_centre(c + Vector2(0, 14) * u, "%d in the clip" % int(combat.arsenal.clip.get(_guns[_sel], 0)), int(14 * u), GameHud.CREAM)
	if _by_touch:
		_centre(c + Vector2(0, 44) * u, "tap: put away", int(14 * u), Color(GameHud.CREAM, 0.7))


func _centre(at: Vector2, txt: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(_font, at + Vector2(-w * 0.5, fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
