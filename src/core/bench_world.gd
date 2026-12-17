extends Node3D
## The benchmark world: streamed greybox city, player, taxi, NPCs, crowd,
## traffic, camera and touch UI. With --scenario=N a bot plays the route and
## the BenchRecorder writes the results; without it you can play freely.
##
## This scene is the seed of the vertical slice: missions plug in on top.

const ENTER_RANGE := 3.5

var player: Player
var taxi: Taxi
var traffic: TrafficManager
var npcs: NpcManager
var crowd: Crowd
var cam: ShoulderCamera
var touch: TouchControls
var hud: Label
var bot: Bot
var input := PlayerInput.new()
var _touch_interact := false
var _horn_cooldown := 0.0
var _finished := false
var _cfg: Node


func _ready() -> void:
	_cfg = get_node("/root/Config")
	_apply_render_settings()
	Lighting.golden_hour(self, _cfg)

	var blocks_root := Node3D.new()
	blocks_root.name = "Blocks"
	add_child(blocks_root)
	BlockStreamer.attach(blocks_root)

	if _cfg.scenario > 0:
		bot = Bot.new(_cfg.scenario, _cfg.duration)

	var start := BotRoutes.walk_start()
	var taxi_xf := BotRoutes.parked_taxi()
	if bot and bot.starts_in_taxi():
		taxi_xf = BotRoutes.drive_start()
		start = taxi_xf.origin
	BlockStreamer.update_focus(start)
	BlockStreamer.flush()

	taxi = Taxi.new()
	add_child(taxi)
	taxi.place(taxi_xf.origin, -taxi_xf.basis.z)

	player = Player.new()
	add_child(player)
	player.global_position = start + Vector3(0, 0.1, 0)

	traffic = TrafficManager.new()
	add_child(traffic)
	traffic.setup(_cfg.traffic_cars, _cfg.traffic_buses, _cfg.traffic_small, 99, start)

	npcs = NpcManager.new()
	add_child(npcs)
	npcs.setup(_cfg.smart_npcs, 1234, start)

	crowd = Crowd.new()
	add_child(crowd)
	crowd.setup(_cfg.crowd_size, 777, start)

	cam = ShoulderCamera.new()
	add_child(cam)
	cam.setup(_cfg.far_plane)
	cam.mode = _cfg.camera_mode
	cam.target = player

	if bot and bot.starts_in_taxi():
		player.enter(taxi)
		cam.target = taxi
		cam.in_car = true
		cam.yaw = atan2(taxi_xf.basis.z.x, taxi_xf.basis.z.z)
	cam.snap()

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	touch = TouchControls.new()
	ui.add_child(touch)
	touch.visible = _cfg.is_touch()
	touch.interact_pressed.connect(func(): _touch_interact = true)
	hud = Label.new()
	hud.name = "Hud"
	hud.position = Vector2(12, 8)
	hud.add_theme_font_size_override("font_size", 16)
	hud.add_theme_color_override("font_color", Color(1, 1, 1))
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hud.add_theme_constant_override("outline_size", 4)
	ui.add_child(hud)

	if bot:
		if bot.scenario == 4:
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var out: String = _cfg.bench_out
		if out == "":
			out = OS.get_user_data_dir().path_join("bench/%s_%s" % [bot.route_name(), Time.get_datetime_string_from_system().replace(":", "-")])
		BenchRecorder.start(bot.route_name(), out, 600.0 if bot.scenario == 3 else -1.0)
		BenchRecorder.set_extra("preset", {
			"render_scale": _cfg.render_scale, "shadow_distance": _cfg.shadow_distance,
			"shadow_splits": _cfg.shadow_splits, "smart_npcs": _cfg.smart_npcs, "crowd": _cfg.crowd_size,
			"far_plane": _cfg.far_plane, "camera": _cfg.camera_mode, "occlusion": _cfg.occlusion,
		})
		print("BENCH start route=%s out=%s" % [bot.route_name(), out])
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not _cfg.is_touch() and DisplayServer.get_name() != "headless" else Input.MOUSE_MODE_VISIBLE


func _apply_render_settings() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = _cfg.render_scale
	vp.use_occlusion_culling = _cfg.occlusion
	vp.msaa_3d = Viewport.MSAA_DISABLED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if _finished:
		return
	_gather_input(delta)
	var driving := player.in_vehicle != null
	if input.interact:
		_toggle_vehicle()
		driving = player.in_vehicle != null
	if driving:
		taxi.input.copy_from(input)
	else:
		player.input.copy_from(input)
	cam.in_car = driving
	cam.target = taxi if driving else player
	cam.update_camera(delta, input.look)
	if not bot:
		player.camera_yaw = cam.yaw
	elif not driving:
		cam.yaw = bot.cam_yaw
	var focus := taxi.global_position if driving else player.global_position
	BlockStreamer.update_focus(focus)
	crowd.update_crowd(delta, focus)
	var mode := "car" if driving else "foot"
	var near := player.global_position.distance_to(taxi.global_position) < ENTER_RANGE
	if touch.mode != mode or touch.can_enter != near:
		touch.mode = mode
		touch.can_enter = near
		touch.queue_redraw()
	_update_hud(driving)
	input.clear_edges()
	if bot:
		var shot := bot.due_shot()
		if shot != "" and _cfg.screenshots:
			BenchRecorder.screenshot(shot)
		if bot.done:
			_finish()


func _physics_process(delta: float) -> void:
	var driving := player.in_vehicle != null
	var focus := taxi.global_position if driving else player.global_position
	var threats := []
	if taxi.linear_velocity.length() > 4.0:
		threats.append({"pos": taxi.global_position, "vel": taxi.linear_velocity, "radius": 10.0})
	_horn_cooldown -= delta
	if input.horn and _horn_cooldown <= 0.0:
		_horn_cooldown = 1.0
		threats.append({"pos": focus, "vel": Vector3.ZERO, "radius": 15.0})
	npcs.update_npcs(delta, focus, threats)
	traffic.focus = focus
	traffic.obstacles = [{"pos": taxi.global_position, "vel": taxi.linear_velocity, "radius": 1.2}]
	if not driving:
		traffic.obstacles.append({"pos": player.global_position, "vel": player.velocity, "radius": 0.6})


func _gather_input(delta: float) -> void:
	if bot:
		bot.step(delta, input, player, taxi, traffic)
		return
	var keep_interact := input.interact
	InputSetup.read_desktop(input)
	if touch.visible:
		touch.apply(input)
	input.interact = input.interact or _touch_interact or keep_interact
	_touch_interact = false


func _toggle_vehicle() -> void:
	if player.in_vehicle:
		if absf(taxi.speed()) < 3.0:
			player.exit_vehicle()
	elif player.global_position.distance_to(taxi.global_position) < ENTER_RANGE:
		player.enter(taxi)


func _update_hud(driving: bool) -> void:
	var fps := Engine.get_frames_per_second()
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var txt := "%d fps  %d draws  %dk tris  block %s" % [fps, dc, tris / 1000, BlockCoords.block_id(BlockStreamer.current_cell)]
	if driving:
		txt += "  %d km/h" % int(absf(taxi.speed()) * 3.6)
	if bot:
		txt += "  bot:%s %.0fs" % [bot.route_name(), bot.t]
	hud.text = txt


func _finish() -> void:
	_finished = true
	var s := BenchRecorder.stop()
	print("BENCH done ", JSON.stringify(s))
	DeviceInfo.game_loop_finish()
	get_tree().quit(0)
