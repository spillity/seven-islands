class_name CutscenePlayer
extends Node3D
## Plays a mission's cutscene step: letterboxed shots from a camera point
## looking at a target, each slowly pushing in, with the shot's lines as
## subtitles in the dialogue box (tap to go on). A shot without lines holds
## for its `time`. A camera point inside a wall is pulled forward along the
## view until it has a clear line to the target.

signal finished

var active := false
var dialogue: DialogueBox
var _cam: Camera3D
var _bars: Control
var _shots: Array = []
var _i := -1
var _t := 0.0
var _hold := 0.0
var _from := Vector3.ZERO
var _look := Vector3.ZERO
var _waiting_lines := false
var _prev_cam: Camera3D


func _ready() -> void:
	name = "Cutscene"
	_cam = Camera3D.new()
	_cam.name = "CutsceneCamera"
	_cam.fov = 48.0
	_cam.far = 400.0
	add_child(_cam)
	_bars = Letterbox.new()
	_bars.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 5
	layer.add_child(_bars)
	add_child(layer)


func play(shots: Array, box: DialogueBox) -> void:
	dialogue = box
	_shots = shots
	_i = -1
	active = true
	_prev_cam = get_viewport().get_camera_3d()
	_bars.visible = true
	if not dialogue.finished.is_connected(_on_lines_done):
		dialogue.finished.connect(_on_lines_done)
	_next_shot()


func _next_shot() -> void:
	_i += 1
	if _i >= _shots.size():
		_end()
		return
	var sh: Dictionary = _shots[_i]
	_look = sh.look
	_from = _clear_point(sh.cam, _look)
	_t = 0.0
	BlockStreamer.update_focus(_look)
	_place()
	_cam.current = true
	var lines: Array = sh.get("lines", [])
	_hold = float(sh.get("time", 2.5 if lines.is_empty() else 0.0))
	_waiting_lines = not lines.is_empty()
	if _waiting_lines:
		dialogue.open({"lines": lines})


func _clear_point(cam_p: Vector3, look: Vector3) -> Vector3:
	if not is_inside_tree():
		return cam_p
	var q := PhysicsRayQueryParameters3D.create(look, cam_p, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return cam_p
	var p: Vector3 = hit.position
	return p + (look - p).normalized() * 0.6


func _place() -> void:
	var dir := (_look - _from)
	var push := dir.normalized() * minf(_t * 0.25, dir.length() * 0.15)
	var p := _from + push
	if p.distance_to(_look) > 0.2:
		_cam.global_transform = Transform3D(Basis.looking_at((_look - p).normalized(), Vector3.UP), p)


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_place()
	if not _waiting_lines and _t >= _hold:
		_next_shot()


func _on_lines_done(_choice: int) -> void:
	if active and _waiting_lines:
		_waiting_lines = false
		_hold = minf(_t + 0.4, _t + 0.4)


func _end() -> void:
	active = false
	_bars.visible = false
	if _prev_cam and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	finished.emit()


## Two black bars, top and bottom.
class Letterbox:
	extends Control

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_d: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var vs := get_viewport_rect().size
		var h := vs.y * 0.11
		draw_rect(Rect2(0, 0, vs.x, h), Color.BLACK)
		draw_rect(Rect2(0, vs.y - h, vs.x, h), Color.BLACK)
