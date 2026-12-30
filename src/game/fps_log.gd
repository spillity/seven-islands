class_name FpsLog
extends Node
## Writes the frame rate to the log while someone plays (`--fps-log`): one
## line every 20 seconds with the average, the slowest frame and where Adi is,
## so slow streets can be found afterwards, and a line for every frame that
## stuttered, saying what took the time. Nothing leaves the computer.

const EVERY := 20.0
const HITCH := 0.09             ## s, a frame this long is written down with what took the time
const HITCHES := 200            ## lines at most, so a slow computer does not fill the log

## One at the very start and one at the very end of every tick and frame, to
## tell the game's own work from the drawing.
class Clock extends Node:
	var of: FpsLog
	var last := false

	func _physics_process(_d: float) -> void:
		if last:
			of._phys += Time.get_ticks_usec() - of._at
			of._ticks += 1
		else:
			of._at = Time.get_ticks_usec()

	func _process(_d: float) -> void:
		if last:
			of._proc = Time.get_ticks_usec() - of._at
		else:
			of._at = Time.get_ticks_usec()

var game: Node
var _t := 0.0
var _frames := 0
var _slowest := 0.0
var _at := 0
var _phys := 0                  ## microseconds of ticks since the last frame
var _ticks := 0
var _proc := 0
var _frame_at := 0
var _usual := 0.0               ## ms, what a frame has been taking lately
var _written := 0
var _was := []                  ## what was there the frame before: [children, nodes, video MB]


func _init(g: Node) -> void:
	game = g
	name = "FpsLog"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100001
	for last: bool in [false, true]:
		var c := Clock.new()
		c.of = self
		c.last = last
		c.process_priority = 100000 if last else -100000
		c.process_physics_priority = c.process_priority
		add_child(c)


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_slowest = maxf(_slowest, delta)
	_hitch()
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


## This runs first in a frame, so it looks back on the whole of the last one:
## its ticks and scripts, and what is left over is drawing and waiting.
func _hitch() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _frame_at) / 1000.0
	# the ticks counted so far belong to this frame already: they ran just now
	var ticks := _phys / 1000.0
	var seen := [game.get_child_count(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]
	if _frame_at > 0 and ms > maxf(HITCH * 1000.0, _usual * 2.5) and not _was.is_empty() and _written < HITCHES:
		_written += 1
		var p: Vector3 = game.player.global_position
		var doing := []
		if game.dialogue.is_open():
			doing.append("talking")
		if game.cutscene.active:
			doing.append("cutscene")
		if game.map_screen.visible:
			doing.append("map")
		if game.player.in_vehicle != null:
			doing.append("driving")
		if game.runner.is_running():
			doing.append("mission %s:%d" % [game.runner.mission.id, game.runner.step_index])
		print("HITCH %d ms: ticks %.0f (%d), scripts %.0f, drawing and waiting %.0f, nodes %+d, video memory %+.1f MB, at (%d, %d) %s" % [
			ms, ticks, _ticks, _proc / 1000.0, ms - ticks - _proc / 1000.0, seen[1] - _was[1], seen[2] - _was[2],
			roundi(p.x), roundi(p.z), ", ".join(PackedStringArray(doing))])
	_usual = lerpf(_usual, ms, 0.05) if _usual > 0.0 else ms
	_was = seen
	_frame_at = now
	_phys = 0
	_ticks = 0
