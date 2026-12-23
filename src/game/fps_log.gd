class_name FpsLog
extends Node
## Writes the frame rate to the log while someone plays (`--fps-log`): one
## line every 20 seconds with the average, the slowest frame and where Adi is,
## so slow streets can be found afterwards. Nothing leaves the computer.

const EVERY := 20.0

var game: Node
var _t := 0.0
var _frames := 0
var _slowest := 0.0


func _init(g: Node) -> void:
	game = g
	name = "FpsLog"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_slowest = maxf(_slowest, delta)
	if _t < EVERY:
		return
	var p: Vector3 = game.player.global_position
	print("FPS %.0f average, slowest frame %d ms, %s at (%d, %d), %d draws, %dk triangles%s" % [
		_frames / _t, roundi(_slowest * 1000.0), MapData.get_map().area_id(p.x, p.z), roundi(p.x), roundi(p.z),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		", paused" if get_tree().paused else ""])
	_t = 0.0
	_frames = 0
	_slowest = 0.0
