class_name PerfBot
extends Node
## Finds out what a frame costs on this computer (`--new-game --perf-bot`):
## stands at a few busy spots, turns one thing off at a time and prints how
## much faster the picture gets. Needs a window; takes about two minutes.

const SPOTS := [Vector3(1723, 0, 4390), Vector3(1506, 0, 4682)]
const PARTS := ["Player", "Traffic", "Transit", "Police", "Crowd", "Npcs", "Crashes", "CameraRig", "UI", "Landmarks", "ReelSite", "Weather"]
const SETTLE := 0.4
const MEASURE := 1.0

var game: Node
var _spot := -1
var _case := 0
var _t := 0.0
var _ms := PackedFloat32Array()
var _last := 0
var _full := 0.0                ## ms a frame took with everything on just before
var _plain := true              ## timing everything on, before the next case
var _hidden: Array[Node3D] = []
var _env: Environment
var _stopped := []
var stops := false
var hours := false                ## `--perf-bot=light`: the afternoon against dusk
var _list := []


func _init(g: Node) -> void:
	game = g
	name = "PerfBot"
	stops = OS.get_cmdline_user_args().has("--perf-bot=stop")
	hours = OS.get_cmdline_user_args().has("--perf-bot=light")
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	game.cfg.auto_picture = false          # it would trade the picture away while we measure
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
	_plain = true
	_list = _cases()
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


## [name, what to change]. `--perf-bot=stop` stops or hides one moving part of
## the world at a time instead, to see what the moving costs.
func _cases() -> Array:
	var vp := get_viewport()
	if hours:
		var each := []
		for i in 3:
			each.append(["dusk", func() -> void: game.weather.light.ask("dusk", true)])
			each.append(["light changing", func() -> void: game.weather.light.ask("dusk")])
		return each
	if stops:
		var out := []
		for n in game.get_children():
			if n.name in PARTS:
				out.append(["%s stopped" % n.name, func() -> void: _stop(n)])
		out.append_array([
			["no Adi", func() -> void: _hide(game.player)],
			["no crowd", func() -> void: _hide(game.crowd)],
			["no close-up people", func() -> void: _hide(game.npcs)],
			["no drivers", func() -> void: _hide_people(game.traffic)],
			["nobody with bones", func() -> void: _hide_people(game)],
			["no traffic", func() -> void: _hide(game.traffic)],
			["no shadows", func() -> void: game.sun.shadow_enabled = false],
			["no evening out of ticks", func() -> void: get_tree().physics_interpolation = false],
			["world stopped", func() -> void: get_tree().paused = true],
		])
		return out
	return [
		["2x smoothing", func() -> void: vp.msaa_3d = Viewport.MSAA_2X],
		["no smoothing", func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED],
		["half the pixels", func() -> void: vp.scaling_3d_scale *= 0.707],
		["quarter of the pixels", func() -> void: vp.scaling_3d_scale *= 0.5],
		["small shadow map", func() -> void: RenderingServer.directional_shadow_atlas_set_size(2048, true)],
		["no shadows", func() -> void: game.sun.shadow_enabled = false],
		["no glow", func() -> void: _env.glow_enabled = false],
		["no city", func() -> void: _hide(game.get_node("Blocks"))],
		["no landmarks", func() -> void: _hide(game.landmarks)],
		["flat windows", func() -> void: WorldMaterials.world().set_shader_parameter("window_depth", 0.0)],
		["no text on screen", func() -> void: game.hud.visible = false],
		["world stopped", func() -> void: get_tree().paused = true],
	]


func _hide_people(under: Node) -> void:
	for n in under.find_children("*", "Skeleton3D", true, false):
		_hide(n)


func _hide(n: Node) -> void:
	if n is Node3D and (n as Node3D).visible:
		(n as Node3D).visible = false
		_hidden.append(n)


func _stop(n: Node) -> void:
	_stopped = [n, n.process_mode]
	n.process_mode = Node.PROCESS_MODE_DISABLED


func _put_back() -> void:
	if not _stopped.is_empty():
		_stopped[0].process_mode = _stopped[1]
		_stopped = []
	get_tree().paused = false
	get_tree().physics_interpolation = true
	for n in _hidden.filter(is_instance_valid):
		n.visible = true
	_hidden.clear()
	_env.glow_enabled = true
	if hours:
		game.weather.light.ask("day", true)
	game.hud.visible = true
	WorldMaterials.world().set_shader_parameter("window_depth", null)
	game.sun.shadow_enabled = true
	game.cfg.apply_graphics(get_viewport())
	Engine.max_fps = 10000       # 0 is held to 145 without a window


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
	_plain = not _plain
	if not _plain:
		_begin()
		return
	_case += 1
	if _case >= _list.size():
		_put_back()
		_next_spot()
	else:
		_begin()


func _begin() -> void:
	_put_back()
	if not _plain:
		_list[_case][1].call()
	_t = 0.0
	_ms.clear()


## Everything is timed once more before each case, because the street changes.
func _report() -> void:
	var ms := 0.0
	var worst := 0.0
	for m in _ms:
		ms += m / _ms.size()
		worst = maxf(worst, m)
	if _plain:
		_full = ms
		return
	if _case == 0:
		var p: Vector3 = game.player.global_position
		print("PERF at %s" % MapData.get_map().area_id(p.x, p.z))
	print("PERF   %-24s %6.1f ms, %6.1f with everything on, %+5.1f ms  %d draws, %dk triangles, worst %.1f ms" % [_list[_case][0], ms, _full, ms - _full,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, worst])
