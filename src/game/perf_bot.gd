class_name PerfBot
extends Node
## Finds out what a frame costs on this computer (`--new-game --perf-bot`):
## stands at a few busy spots, turns one thing off at a time and prints how
## much faster the picture gets. Needs a window; takes about two minutes.

const SPOTS := [Vector3(1092, 0, 3718), Vector3(1723, 0, 4390), Vector3(1506, 0, 4682)]
const SETTLE := 0.8
const MEASURE := 1.5

var game: Node
var _spot := -1
var _case := 0
var _t := 0.0
var _ms := PackedFloat32Array()
var _last := 0
var _full := 0.0                ## ms a frame takes with everything on, here
var _hidden: Array[Node3D] = []
var _env: Environment


func _init(g: Node) -> void:
	game = g
	name = "PerfBot"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_env = (game.get_node("WorldEnvironment") as WorldEnvironment).environment
	var size := get_window().size
	print("PERF %s, window %dx%d, quality %s, 3D scale %.2f" % [RenderingServer.get_video_adapter_name(), size.x, size.y,
		game.cfg.quality, get_viewport().scaling_3d_scale])
	_next_spot()


func _next_spot() -> void:
	_spot += 1
	_case = 0
	_t = -8.0 if _spot == 0 else -4.0                    # streets need a moment to load
	if _spot >= SPOTS.size():
		print("PERF DONE")
		game.quit_game(0)
		return
	var p: Vector3 = SPOTS[_spot]
	var road := MapData.get_map().nearest_road(p, 60.0)
	if not road.is_empty():
		p = MapData.get_map().walk_pos(road.e, 1.0, road.s, 0.0)
		game.cam.yaw = atan2(-road.dir.x, -road.dir.z)
	game._teleport(p + Vector3(0, 0.2, 0))
	game.cam.snap()


## [name, what to change]
func _cases() -> Array:
	var vp := get_viewport()
	return [
		["everything on", func() -> void: pass],
		["2x smoothing", func() -> void: vp.msaa_3d = Viewport.MSAA_2X],
		["no smoothing", func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED],
		["half the pixels", func() -> void: vp.scaling_3d_scale *= 0.707],
		["quarter of the pixels", func() -> void: vp.scaling_3d_scale *= 0.5],
		["small shadow map", func() -> void: RenderingServer.directional_shadow_atlas_set_size(2048, true)],
		["no shadows", func() -> void: game.sun.shadow_enabled = false],
		["no glow", func() -> void: _env.glow_enabled = false],
		["no crowd", func() -> void: _hide(game.crowd)],
		["no people at all", func() -> void:
			_hide(game.crowd)
			_hide(game.npcs)],
		["no traffic", func() -> void: _hide(game.traffic)],
		["no city", func() -> void: _hide(game.get_node("Blocks"))],
		["no landmarks", func() -> void: _hide(game.landmarks)],
		["flat windows", func() -> void: WorldMaterials.world().set_shader_parameter("window_depth", 0.0)],
		["no text on screen", func() -> void: game.hud.visible = false],
		["world stopped", func() -> void: get_tree().paused = true],
		["everything on, again", func() -> void: pass],
	]


func _hide(n: Node) -> void:
	if n is Node3D and (n as Node3D).visible:
		(n as Node3D).visible = false
		_hidden.append(n)


func _put_back() -> void:
	get_tree().paused = false
	for n in _hidden:
		n.visible = true
	_hidden.clear()
	_env.glow_enabled = true
	game.hud.visible = true
	WorldMaterials.world().set_shader_parameter("window_depth", null)
	game.sun.shadow_enabled = true
	game.cfg.apply_graphics(get_viewport())
	Engine.max_fps = 0


func _process(delta: float) -> void:
	if _spot >= SPOTS.size():
		return
	if game.dialogue.is_open():
		game.dialogue.advance()
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	var before := _t
	_t += delta
	if before < 0.0:
		if _t < 0.0:
			return
		_begin()
		return
	if _t < SETTLE:
		return
	_ms.append(ms)
	if _t < SETTLE + MEASURE:
		return
	_report()
	_case += 1
	if _case >= _cases().size():
		_put_back()
		_next_spot()
	else:
		_begin()


func _begin() -> void:
	_put_back()
	_cases()[_case][1].call()
	_t = 0.0
	_ms.clear()


func _report() -> void:
	var sorted := _ms.duplicate()
	sorted.sort()
	var mid := sorted[sorted.size() / 2]
	if _case == 0:
		_full = mid
		var p: Vector3 = game.player.global_position
		print("PERF at %s" % MapData.get_map().area_id(p.x, p.z))
	print("PERF   %-24s %6.1f ms %4.0f fps  %+5.1f ms  %d draws, %dk triangles" % [_cases()[_case][0], mid, 1000.0 / mid, mid - _full,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
