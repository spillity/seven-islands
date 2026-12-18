extends Node3D
## The game: June in Girgaon and Marine Drive. Streams the open district,
## puts Adi, his scooter and four other vehicles in it, places mission
## givers, runs the missions and saves progress.
##
## Command-line options (after `--`): --new-game ignores the save,
## --autoplay plays every mission with the StoryBot and writes screenshots to
## --shots-out=DIR, --touch forces the phone controls.

const ENTER_RANGE := 3.5
const GIVER_RANGE := 3.0
const AUTOSAVE_EVERY := 60.0

const PARKED := [
	# kind, axis, line, dir, along
	["scooter", 1, 500.0, 1, 1330.0],
	["motorbike", 1, 900.0, -1, 1285.0],
	["taxi", 1, 300.0, 1, 1420.0],
	["hatch", 0, 1400.0, 1, 735.0],
	["tempo", 0, 1200.0, -1, 1090.0],
]

const GIVER_LOOKS := {
	"Aai": [Color(0.5, 0.34, 0.24), Color(0.62, 0.15, 0.3), Color(0.62, 0.15, 0.3), Color(0.08, 0.06, 0.05), Color(0.1, 0.08, 0.06)],
	"ZipZap": [Color(0.45, 0.3, 0.22), Color(0.95, 0.45, 0.1), Color(0.15, 0.15, 0.2), Color(0.05, 0.05, 0.05), Color(0.1, 0.08, 0.06)],
	"Pandu-kaka": [Color(0.42, 0.28, 0.2), Color(0.88, 0.85, 0.78), Color(0.88, 0.85, 0.78), Color(0.6, 0.6, 0.58), Color(0.25, 0.2, 0.15)],
	"Tanvi": [Color(0.52, 0.36, 0.26), Color(0.85, 0.75, 0.25), Color(0.2, 0.25, 0.45), Color(0.05, 0.04, 0.03), Color(0.15, 0.1, 0.08)],
	"Bhau": [Color(0.4, 0.27, 0.2), Color(0.95, 0.9, 0.8), Color(0.95, 0.9, 0.8), Color(0.05, 0.05, 0.05), Color(0.8, 0.45, 0.1)],
}

var cfg: Node
var state: StoryState
var player: Player
var vehicles: Array[Vehicle] = []
var traffic: TrafficManager
var npcs: NpcManager
var crowd: Crowd
var cam: ShoulderCamera
var touch: TouchControls
var hud: GameHud
var dialogue: DialogueBox
var rhythm: RhythmOverlay
var input := PlayerInput.new()
var runner := MissionRunner.new()
var objective_marker: WorldMarker
var giver_markers := {}            ## mission id -> WorldMarker
var giver_npcs := {}               ## name -> Humanoid
var chase: ChaseRunner
var bot: StoryBot
var autoplay := false
var new_game := false
var shots_out := ""
var _touch_interact := false
var _touch_snap := false
var _autosave_t := 0.0
var _failed_reason := ""
var _zipzap_seed := 1
var _quitting := false


func _ready() -> void:
	cfg = get_node("/root/Config")
	if cfg.scenario > 0:
		# benchmark runs (CI, Test Lab) use the bench scene
		set_process(false)
		set_physics_process(false)
		get_tree().change_scene_to_file.call_deferred("res://scenes/bench_world.tscn")
		return
	for a in OS.get_cmdline_user_args():
		if a == "--autoplay":
			autoplay = true
		elif a == "--new-game":
			new_game = true
		elif a.begins_with("--shots-out="):
			shots_out = a.substr(12)
	if autoplay:
		new_game = true
	var vp := get_viewport()
	vp.scaling_3d_scale = cfg.render_scale
	vp.use_occlusion_culling = cfg.occlusion
	Lighting.golden_hour(self, cfg)

	state = null if new_game else StoryState.load_from()
	if state == null:
		state = StoryState.new()
		state.player_pos = MapLayout.landmark_pos("adi_chawl") + Vector3(0, 0.2, 6)

	var blocks_root := Node3D.new()
	blocks_root.name = "Blocks"
	add_child(blocks_root)
	BlockStreamer.month = state.month()
	BlockStreamer.block_loaded.connect(_on_block_loaded)
	BlockStreamer.attach(blocks_root)
	BlockStreamer.update_focus(state.player_pos)
	BlockStreamer.flush()
	_build_sea_and_edges()

	for spec in PARKED:
		var v := Vehicle.create(spec[0])
		add_child(v)
		var pnt := CityLayout.lane_point(spec[1], spec[2], spec[3], 1, spec[4])
		v.place(pnt + Vector3(0, 0.3, 0), CityLayout.axis_dir(spec[1], spec[3]))
		vehicles.append(v)
	var sc := _vehicle_of("scooter")
	if state.vehicle_pos != Vector3.ZERO and sc:
		sc.place(state.vehicle_pos, Basis(Vector3.UP, state.vehicle_yaw) * Vector3.FORWARD)

	player = Player.new()
	add_child(player)
	player.global_position = state.player_pos

	traffic = TrafficManager.new()
	traffic.month = state.month()
	traffic.allow_autos = false
	add_child(traffic)
	traffic.setup(cfg.traffic_cars, cfg.traffic_buses, cfg.traffic_small, 99, state.player_pos)
	npcs = NpcManager.new()
	add_child(npcs)
	npcs.setup(cfg.smart_npcs, 1234, state.player_pos)
	crowd = Crowd.new()
	add_child(crowd)
	crowd.setup(cfg.crowd_size, 777, state.player_pos)

	cam = ShoulderCamera.new()
	add_child(cam)
	cam.setup(cfg.far_plane)
	cam.mode = cfg.camera_mode
	cam.target = player
	cam.yaw = PI * 0.5
	cam.snap()

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = GameHud.new()
	ui.add_child(hud)
	touch = TouchControls.new()
	ui.add_child(touch)
	touch.visible = cfg.is_touch()
	touch.interact_pressed.connect(func(): _touch_interact = true)
	touch.snap_pressed.connect(func(): _touch_snap = true)
	dialogue = DialogueBox.new()
	ui.add_child(dialogue)
	dialogue.finished.connect(_on_dialogue_finished)
	rhythm = RhythmOverlay.new()
	ui.add_child(rhythm)
	rhythm.finished.connect(_on_rhythm_finished)

	objective_marker = WorldMarker.make(GameHud.TEAL, true, 2.2)
	add_child(objective_marker)
	objective_marker.visible = false
	runner.objective.connect(_on_objective)
	runner.timer_changed.connect(func(t): hud.timer = maxf(t, 0.0))
	runner.step_started.connect(_on_step_started)
	runner.completed.connect(_on_mission_completed)
	runner.failed.connect(_on_mission_failed)
	_spawn_givers()
	_refresh_givers()

	if autoplay:
		bot = StoryBot.new(self, shots_out)
		add_child(bot)
		rhythm.autoplay = true
	elif DisplayServer.get_name() != "headless" and not cfg.is_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if state.completed.is_empty():
		hud.toast("June. Girgaon. Aai wants a word.", 5.0)


# ------------------------------------------------------------------ world

## Water west of the sea wall, the sea wall, Chowpatty sand, and the walls
## that keep Adi inside the open district. Placeholder looks; the art thread
## replaces the visuals, the collision stays.
func _build_sea_and_edges() -> void:
	var rect := MapLayout.open_rect(state.month())
	var z0 := rect.position.y
	var z1 := rect.end.y
	var sea_x := 286.0
	var water := MeshInstance3D.new()
	water.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 2400)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.13, 0.27, 0.3)
	wm.roughness = 0.55
	wm.metallic_specular = 0.25
	water.material_override = wm
	water.position = Vector3(sea_x - 700, 0.2, (z0 + z1) * 0.5)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_box("SeaWall", Vector3(sea_x - 0.5, 0.45, (z0 + 1100 + z1) * 0.5), Vector3(3.0, 0.9, z1 - z0 - 100), Color(0.62, 0.56, 0.48), true)
	_box("Sand", Vector3(218, 0.12, 1050), Vector3(136, 0.24, 100), Color(0.86, 0.72, 0.5), true)
	# invisible walls: sea, beach edge, district borders
	_wall(Vector3(sea_x + 0.6, 0, (1100 + z1) * 0.5), Vector3(1.0, 6, z1 - 1100))
	_wall(Vector3(150, 0, 1050), Vector3(1.0, 6, 100))
	_wall(Vector3(218, 0, 1100.5), Vector3(136, 6, 1.0))
	_wall(Vector3(800, 0, z0 + CityLayout.ROAD_HALF), Vector3(1600, 6, 1.0))
	_wall(Vector3(800, 0, z1 - CityLayout.ROAD_HALF), Vector3(1600, 6, 1.0))
	_wall(Vector3(CityLayout.WORLD_X - CityLayout.ROAD_HALF, 0, (z0 + z1) * 0.5), Vector3(1.0, 6, z1 - z0))
	# striped barricades on the district borders (monsoon road works)
	for z in [z0 + CityLayout.ROAD_HALF, z1 - CityLayout.ROAD_HALF]:
		_box("Barricade", Vector3(943, 0.55, z), Vector3(1314, 1.1, 0.4), Color(0.95, 0.72, 0.1), false)


func _box(n: String, center: Vector3, size: Vector3, col: Color, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	mi.position = center
	add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		sb.position = center
		add_child(sb)


func _wall(center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.name = "EdgeWall"
	sb.collision_layer = 32          # walls only: cameras and photo rays ignore them
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = center + Vector3(0, size.y * 0.5, 0)
	add_child(sb)


## Stopgap until the generator reads MapLayout: hide the generic buildings it
## puts on sea and beach lots, drop their colliders, and turn the block's
## occluder off so it can't hide the water.
func _on_block_loaded(b: Vector2i, _ms: float) -> void:
	var node: Node3D = BlockStreamer.loaded.get(b)
	if node == null:
		return
	var lots := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	var any_sea := false
	for li in 4:
		var lot: Vector2i = Vector2i(b.x * 2, b.y * 2) + lots[li]
		if MapLayout.is_land(MapLayout.lot_kind(lot)):
			continue
		any_sea = true
		for n in ["Shell%d" % li, "Detail%d" % li]:
			var c := node.get_node_or_null(n)
			if c:
				c.visible = false
	if not any_sea:
		return
	# merged per block, so they can't be split by lot: hide them on coast blocks
	for n in ["Occluder", "Cutout", "Props"]:
		var c := node.get_node_or_null(n)
		if c:
			c.visible = false
	var col := node.get_node_or_null("Collision")
	if col:
		var first := true
		for cs in col.get_children():
			if first:
				first = false
				continue
			var wp: Vector3 = CityLayout.block_origin(b) + cs.position
			if not MapLayout.is_land(MapLayout.lot_kind_at(wp)):
				cs.disabled = true


func _vehicle_of(kind: String) -> Vehicle:
	for v in vehicles:
		if v.kind == kind:
			return v
	return null


# ---------------------------------------------------------------- givers

func _spawn_givers() -> void:
	for m in MissionDefs.all():
		var g: String = m.giver
		if giver_npcs.has(g) or not GIVER_LOOKS.has(g):
			continue
		var h := Humanoid.create(0, GIVER_LOOKS[g])
		h.name = "Giver_" + g
		add_child(h)
		var pos: Vector3 = m.start
		h.global_position = Vector3(pos.x, CityLayout.KERB_H, pos.z) + _giver_offset(pos)
		h.look_at(Vector3(pos.x, h.global_position.y, pos.z), Vector3.UP)
		h.set_speed(0.0)
		giver_npcs[g] = h


## Stand the giver on the building side of the footpath, facing the marker.
func _giver_offset(pos: Vector3) -> Vector3:
	var fx := fposmod(pos.x, 100.0)
	var fz := fposmod(pos.z, 100.0)
	if absf(fx - 9.0) < 0.5:
		return Vector3(1.6, 0, 0)
	if absf(fx - 91.0) < 0.5:
		return Vector3(-1.6, 0, 0)
	if absf(fz - 9.0) < 0.5:
		return Vector3(0, 0, 1.6)
	return Vector3(0, 0, -1.6)


func _refresh_givers() -> void:
	for id in giver_markers:
		giver_markers[id].queue_free()
	giver_markers.clear()
	var list: Array = []
	if not runner.is_running():
		for m in MissionDefs.available(state):
			_add_giver_marker(m.id, m.start, Color(0.95, 0.68, 0.25))
			list.append({"pos": m.start, "title": m.title})
		if state.is_done("home_1"):
			_add_giver_marker("zipzap", MissionDefs.zipzap_delivery(0).start + Vector3(0, 0, 8), GameHud.TEAL)
			list.append({"pos": MissionDefs.zipzap_delivery(0).start, "title": "ZipZap"})
	hud.givers = list


func _add_giver_marker(id: String, pos: Vector3, col: Color) -> void:
	var mk := WorldMarker.make(col, false, 1.4)
	add_child(mk)
	mk.global_position = pos
	giver_markers[id] = mk


func _nearest_giver(pos: Vector3) -> String:
	var best := ""
	var best_d := INF
	for id in giver_markers:
		var d := MissionRunner._flat_dist(pos, giver_markers[id].global_position)
		if d < best_d:
			best_d = d
			best = id
	return best if best_d <= GIVER_RANGE else ""


func nearest_giver_any(pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for id in giver_markers:
		var d := MissionRunner._flat_dist(pos, giver_markers[id].global_position)
		if d < best_d:
			best_d = d
			best = {"id": id, "pos": giver_markers[id].global_position}
	return best


func start_mission(id: String) -> void:
	var m: Dictionary
	if id == "zipzap":
		_zipzap_seed += 1
		m = MissionDefs.zipzap_delivery(_zipzap_seed + state.deliveries * 7)
	else:
		m = MissionDefs.by_id(id)
	if m.is_empty():
		return
	for k in giver_markers:
		giver_markers[k].queue_free()
	giver_markers.clear()
	hud.toast(m.title, 2.5)
	runner.start(m)


# --------------------------------------------------------------- missions

func _on_objective(text: String, pos: Vector3, has_pos: bool) -> void:
	hud.objective_text = text
	hud.has_objective = has_pos
	hud.objective_pos = pos
	objective_marker.visible = has_pos and runner.step_type() != "chase"
	if has_pos:
		objective_marker.global_position = Vector3(pos.x, CityLayout.KERB_H, pos.z)


func _on_step_started(s: Dictionary) -> void:
	hud.timer = -1.0 if s.type != "run" else s.time
	touch.snap_mode = s.type == "snap"
	touch.queue_redraw()
	match s.type:
		"talk":
			dialogue.open(s)
			_frame_talk(s.get("speaker", ""))
		"rhythm":
			rhythm.open(s)
		"chase":
			if chase:
				chase.queue_free()
			chase = ChaseRunner.new()
			add_child(chase)
			chase.setup(s.path, s.speed, player)
			chase.reached_end.connect(func(): runner.chase_at_end = true)
	if s.type != "chase" and chase:
		chase.queue_free()
		chase = null


## Over-the-shoulder framing for a talk: turn Adi to the speaker and put
## the camera behind him, looking at them.
func _frame_talk(speaker: String) -> void:
	var h: Node3D = giver_npcs.get(speaker)
	if h == null and chase and speaker == "Builder's boy":
		h = chase
	if h == null:
		return
	var from := player.global_position
	var to := h.global_position - from
	to.y = 0
	if to.length() < 0.3 or to.length() > 12.0:
		return
	player.body.basis = Basis.looking_at(to.normalized(), Vector3.UP)
	cam.yaw = atan2(-to.x, -to.z) + 0.35
	cam.pitch = -0.08


func _on_dialogue_finished(choice: int) -> void:
	runner.talk_done(choice)


func _on_rhythm_finished(score: float) -> void:
	hud.toast("Beat: %d%%" % int(score * 100), 2.5)
	runner.rhythm_done(score)


func _on_mission_completed(m: Dictionary) -> void:
	for f in runner.flags:
		state.flags[f] = true
	for r in runner.reps:
		state.add_rep(r, 1)
	var reward: int = m.get("reward", 0)
	if m.get("side", false):
		state.deliveries += 1
		state.money += reward
	else:
		state.complete(m.id, reward)
	hud.toast("%s  complete   +₹%d" % [m.title, reward], 4.0)
	hud.objective_text = ""
	hud.has_objective = false
	hud.timer = -1.0
	objective_marker.visible = false
	touch.snap_mode = false
	if chase:
		chase.queue_free()
		chase = null
	runner.abort()
	_refresh_givers()
	save_game()


func _on_mission_failed(m: Dictionary, reason: String) -> void:
	_failed_reason = reason
	hud.toast("Mission failed: " + reason, 4.0)
	hud.timer = -1.0
	if chase:
		chase.queue_free()
		chase = null
	# put Adi back where the failed step makes sense, then retry that step
	var s := runner.step()
	if s.type == "chase":
		var start: Vector3 = s.path[0]
		_teleport(start + Vector3(-4, 0.2, 0))
	runner.state = MissionRunner.State.RUNNING
	runner.step_index -= 1
	runner.call("_next")


func _teleport(p: Vector3) -> void:
	if player.in_vehicle:
		var v := player.in_vehicle
		v.place(p, -v.global_transform.basis.z)
	else:
		player.global_position = p
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	BlockStreamer.update_focus(p)


func save_game() -> void:
	state.player_pos = player.global_position + Vector3(0, 0.2, 0)
	var sc := _vehicle_of("scooter")
	if sc:
		state.vehicle_pos = sc.global_position
		var f := -sc.global_transform.basis.z
		state.vehicle_yaw = atan2(-f.x, -f.z)
	if not autoplay:
		state.save()


# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	if _quitting:
		return
	_gather_input(delta)
	var busy := dialogue.is_open() or rhythm.visible
	if busy:
		input.move = Vector2.ZERO
		input.throttle = 0.0
		input.sprint = false
		input.brake = 1.0
		input.interact = false
	var driving := player.in_vehicle != null
	var snap_now := (Input.is_physical_key_pressed(KEY_C) and not _snap_held) or _touch_snap
	_snap_held = Input.is_physical_key_pressed(KEY_C)
	_touch_snap = false
	if input.interact:
		var gid := _nearest_giver(_focus())
		if gid != "" and not runner.is_running():
			start_mission(gid)
		else:
			_toggle_vehicle()
		driving = player.in_vehicle != null
	if snap_now and runner.step_type() == "snap":
		take_photo()
	if driving:
		player.in_vehicle.input.copy_from(input)
	else:
		player.input.copy_from(input)
	cam.in_car = driving
	cam.target = player.in_vehicle if driving else player
	cam.update_camera(delta, input.look)
	player.camera_yaw = cam.yaw
	var focus := _focus()
	BlockStreamer.update_focus(focus)
	crowd.update_crowd(delta, focus)
	if runner.is_running():
		if chase:
			runner.chase_pos = chase.global_position
		runner.tick(delta, focus, player.in_vehicle.kind if driving else "")
	elif not hud.has_objective or not runner.is_running():
		var g := nearest_giver_any(focus)
		hud.has_objective = not g.is_empty()
		if not g.is_empty():
			hud.objective_pos = g.pos
	_update_hud(driving, focus)
	_hide_far_sea()
	input.clear_edges()
	_autosave_t += delta
	if _autosave_t > AUTOSAVE_EVERY and not runner.is_running():
		_autosave_t = 0.0
		save_game()


var _snap_held := false


func _focus() -> Vector3:
	return player.in_vehicle.global_position if player.in_vehicle else player.global_position


func take_photo() -> Array[String]:
	var c := cam.camera
	var from := c.global_position
	var fwd := -c.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var vis := func(target: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(from, target, 1)
		var hit := space.intersect_ray(q)
		return hit.is_empty() or hit.position.distance_to(target) < 6.0
	hud.flash()
	var got := runner.snap_taken(from, fwd, vis)
	for id in got:
		for t in MissionDefs.creator_1().steps[1].targets:
			if t.id == id:
				hud.toast("Got it: " + t.name, 2.0)
	if got.is_empty():
		hud.toast("Not quite. Frame it closer.", 1.5)
	return got


func _hide_far_sea() -> void:
	for b in BlockStreamer.far_nodes:
		if b.x <= 1:
			BlockStreamer.far_nodes[b].visible = false


func _physics_process(delta: float) -> void:
	var focus := _focus()
	var threats := []
	for v in vehicles:
		if v.linear_velocity.length() > 4.0:
			threats.append({"pos": v.global_position, "vel": v.linear_velocity, "radius": 10.0})
	if input.horn:
		threats.append({"pos": focus, "vel": Vector3.ZERO, "radius": 15.0})
	npcs.update_npcs(delta, focus, threats)
	traffic.focus = focus
	traffic.obstacles.clear()
	for v in vehicles:
		if v.global_position.distance_to(focus) < 80.0:
			traffic.obstacles.append({"pos": v.global_position, "vel": v.linear_velocity, "radius": 1.2})
	if player.in_vehicle == null:
		traffic.obstacles.append({"pos": player.global_position, "vel": player.velocity, "radius": 0.6})


func _gather_input(_delta: float) -> void:
	if bot:
		bot.step(input)
		return
	var keep_interact := input.interact
	InputSetup.read_desktop(input)
	if touch.visible:
		touch.apply(input)
	input.interact = input.interact or _touch_interact or keep_interact
	_touch_interact = false


func _toggle_vehicle() -> void:
	if player.in_vehicle:
		if absf(player.in_vehicle.speed()) < 3.0:
			player.exit_vehicle()
		return
	var v := nearest_vehicle(player.global_position)
	if v:
		player.enter(v)


func nearest_vehicle(pos: Vector3) -> Vehicle:
	var best: Vehicle = null
	var best_d := ENTER_RANGE
	for v in vehicles:
		var d := pos.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best


func _update_hud(driving: bool, focus: Vector3) -> void:
	hud.money = state.money
	hud.day = state.day
	hud.month = state.month()
	hud.player_pos = focus
	var t := player.in_vehicle.global_transform if driving else player.body.global_transform
	var f := -t.basis.z if driving else t.basis.z
	hud.player_yaw = atan2(-f.x, -f.z)
	hud.camera_yaw = cam.yaw
	var prompt := ""
	var can := false
	var label := "RIDE"
	if not dialogue.is_open() and not rhythm.visible:
		var gid := _nearest_giver(focus) if not runner.is_running() else ""
		if gid != "":
			var title: String = "ZipZap orders" if gid == "zipzap" else MissionDefs.by_id(gid).title
			prompt = "E  ·  Start: " + title
			can = true
			label = "START"
		elif driving:
			prompt = "E  ·  Get off" if absf(player.in_vehicle.speed()) < 3.0 else ""
		else:
			var v := nearest_vehicle(player.global_position)
			if v:
				prompt = "E  ·  Ride the " + v.label().to_lower()
				can = true
		if runner.step_type() == "snap":
			prompt = "C  ·  Take photo" if prompt == "" else prompt
	hud.prompt = prompt if not cfg.is_touch() else ""
	var mode := "car" if driving else "foot"
	if touch.mode != mode or touch.can_enter != can or touch.enter_label != label:
		touch.mode = mode
		touch.can_enter = can
		touch.enter_label = label
		touch.queue_redraw()
	if OS.is_debug_build() and not autoplay:
		hud.debug_text = "%d fps  %d draws  %dk tris" % [Engine.get_frames_per_second(), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) / 1000]


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if state and player:
			save_game()


func quit_game(code := 0) -> void:
	_quitting = true
	get_tree().quit(code)
