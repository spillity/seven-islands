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
const WEB_AUTOSAVE_EVERY := 10.0     ## a browser tab closes without warning

## What the other driver shouts when you hit them (Mumbai street Hindi).
const SHOUTS := [
	"अबे! अंधा है क्या?",
	"ओए! देख के चला ना!",
	"साला, गाड़ी है या टैंक?",
	"भाई, ब्रेक किस लिए है?",
	"अरे बाप रे! पगला गया क्या?",
	"ए हीरो, लाइसेंस है क्या?",
	"तेरी तो...! रुक, रुक!",
	"घर पे बता के आया क्या?",
]

const PARKED := [
	# kind, place, metres east, metres south (snapped to the nearest lane)
	["scooter", "adi_chawl", 0.0, 0.0],
	["motorbike", "tanvi", 20.0, 10.0],
	["taxi", "sea_flat", 0.0, 0.0],
	["hatch", "grant_road", 0.0, 0.0],
	["tempo", "zipzap_hub", 15.0, 0.0],
	["auto", "tapri", 14.0, 0.0],
]

## Borrow fee and the driver's first line, by roster role.
const BORROW_FEE := {"bike": 100, "scooter": 100, "cycle": 30, "auto": 150, "taxi": 200, "cab": 250, "car": 250,
	"luxury": 800, "goods": 300, "truck": 500}
const DRIVER := {
	"bike": ["Biker", "क्या हुआ भाई? जल्दी बोल।"],
	"scooter": ["Scooterwali", "हाँ? क्या चाहिए? मुझे देर हो रही है।"],
	"cycle": ["Dabbawala", "अरे बाबा, डब्बे लेट हो जाएंगे!"],
	"auto": ["Rikshawala", "कहाँ जाना है? मीटर से चलेगा, हाँ।"],
	"taxi": ["Taxiwala", "बोलो साहब, किधर चलना है?"],
	"cab": ["Cab driver", "OTP बोलो सर... अरे, आप तो मेरी बुकिंग नहीं हो।"],
	"car": ["Driver", "क्या है? हटो सामने से!"],
	"luxury": ["Chauffeur", "साहब की गाड़ी है, हाथ मत लगाना!"],
	"goods": ["Tempowala", "माल की डिलीवरी है, टाइम नहीं है।"],
	"truck": ["Truckwala", "ऊपर मत चढ़, नीचे बात कर!"],
}

const VICTIM_SHOUTS := ["अबे चोर! पुलिस! पुलिस!", "मेरी गाड़ी! पकड़ो साले को!", "अरे रुक, हरामखोर!"]
const MAX_BORROWED := 3


var cfg: Node
var state: StoryState
var player: Player
var vehicles: Array[Vehicle] = []
var traffic: RoadTraffic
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
var waypoint_marker: WorldMarker
var nav := Navigator.new()          ## GPS line to the objective
var waypoint_nav := Navigator.new() ## GPS line to the player's waypoint
var giver_markers := {}            ## mission id -> WorldMarker
var giver_npcs := {}               ## name -> Humanoid
var chase: Node3D                  ## ChaseRunner on foot, or CarChase
var companion: Companion           ## someone riding along for this mission
var reel: ReelOverlay
var bot: StoryBot
var moments: MomentDirector          ## one-minute surprises between missions
var jobs: StreetJobs               ## races and drift trials
var chaos: Chaos                    ## street score and small tasks
var extras: StoryPlay                ## banter, loads, tails, goon cars, hands-on games, parades
var autoplay := false
var story_mode := false            ## --story: the bot plays the whole story, across month reloads
var story_from := ""               ## --story-from=ID (testing): start a new game with every earlier mission done
static var _resuming := false      ## a month change reloaded the scene: keep the save
var _paid_in_mission := 0
var _owed := 0                     ## a pay step Adi couldn't cover yet; taken from the mission reward
static var _carry: StoryState = null  ## the state handed across that reload (autoplay never saves)
var new_game := false
var shots_out := ""
var _touch_interact := false
var _touch_snap := false
var _touch_map := false
var _map_held := false
var map_screen: MapScreen
var pause_menu: PauseMenu      ## Esc on a computer
var sun: DirectionalLight3D
var landmarks: LandmarkLayer
var reel_site: ReelSite           ## the painted Girgaon lane
var _landmark_here := ""       ## id of the landmark Adi is at, for the name card
var _web_save_t := 0.0
var _failed_reason := ""
var _checkpoint := {}          ## where the running step began: a retry starts there
var _begin := {}               ## and where the mission began, for Restart
var _woke_elsewhere := false   ## hospital: no going back after this failure
var _zipzap_seed := 1
var _quitting := false
var heat := Heat.new()
var police: PoliceChase
var booths: PoliceBooths           ## roadside chowkis that take chai-paani
var _crowd_t := 0.0
var _in_crowd := false
var _dialog_cb := Callable()       ## non-mission dialogue (borrow, caught) answers here
var meter: MeterDown
var cutscene: CutscenePlayer
var deliveries: TempoDeliveries
var weather: Weather
var film_set: FilmSet
var ride: HailedRide               ## Adi in the back of a hailed auto or taxi
var online: Online                 ## friends in the same city (src/net/); null in the story
var combat: Combat                 ## guns, health, ragdolls (src/combat/)
var getting_in: GettingIn          ## Adi at a car door
var crashes: Crashes               ## knocked-loose traffic, wrecks, thrown riders
var transit: Transit               ## buses, trains, stops and stations (src/transit/)
var _meter_obj := false            ## the HUD objective belongs to Meter Down
var _hail_rng := RandomNumberGenerator.new()
var _horn_was := false
var _steer := 0.0                  ## ramped steering (digital thumbs and keys)
var _horn_times: Array[float] = []


func _ready() -> void:
	cfg = get_node("/root/Config")
	if OS.has_feature("web"):
		# ask the browser not to throw the save away when it runs short of room
		JavaScriptBridge.eval("navigator.storage && navigator.storage.persist && navigator.storage.persist()", true)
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
		elif a == "--story":
			story_mode = true
		elif a.begins_with("--story-from="):
			story_from = a.substr(13)
	if autoplay and not _resuming:
		new_game = true
	if _resuming:
		new_game = false
	_resuming = false
	var vp := get_viewport()
	cfg.apply_graphics(vp)
	if not vp.size_changed.is_connected(_on_window_resized):
		vp.size_changed.connect(_on_window_resized)
	vp.use_occlusion_culling = cfg.occlusion
	sun = Lighting.golden_hour(self, cfg)
	BlockStreamer.use_real_map()
	Footways.load_baked()
	Navigator.prepare()

	var link := NetLink.current
	state = null if new_game or link != null else StoryState.load_from()
	if _carry != null:
		state = _carry
		_carry = null
	if state == null:
		state = StoryState.new()
		if story_from != "":
			_skip_to(story_from)
	if link != null:
		# a city of its own: September, every district open, nothing of the story
		state.for_keeps = false
		state.day = (9 - MapLayout.START_MONTH) * StoryState.DAYS_PER_MONTH + 1
		state.player_pos = Online.start_place(link.id)
	if not _spot_ok(state.player_pos):
		state.player_pos = Places.pos("adi_chawl") + Vector3(0, 0.2, 0)
	if not _spot_ok(state.vehicle_pos):
		state.vehicle_pos = Vector3.ZERO

	var blocks_root := Node3D.new()
	blocks_root.name = "Blocks"
	add_child(blocks_root)
	BlockStreamer.month = state.month()
	BlockStreamer.attach(blocks_root)
	BlockStreamer.update_focus(state.player_pos)
	BlockStreamer.settle()
	_build_sea_and_edges()
	landmarks = LandmarkLayer.new()
	landmarks.month = state.month()
	landmarks.focus = state.player_pos
	add_child(landmarks)
	add_child(FishingBoats.new())
	reel_site = ReelSite.new()
	add_child(reel_site)
	reel_site.use_light(sun)

	for spec: Array in PARKED if link == null else []:
		var v := Vehicle.create(spec[0])
		add_child(v)
		var lane: Array = Places.lane_near(Places.pos(spec[1]) + Vector3(spec[2], 0, spec[3]))
		v.place(lane[0] + Vector3(0, 0.3, 0), lane[1])
		v.set_meta("home", v.global_transform)
		v.crashed.connect(_on_vehicle_crashed.bind(v))
		v.tipped.connect(_on_vehicle_tipped.bind(v))
		vehicles.append(v)
	var sc := _vehicle_of("scooter")
	if state.vehicle_pos != Vector3.ZERO and sc:
		sc.place(state.vehicle_pos, Basis(Vector3.UP, state.vehicle_yaw) * Vector3.FORWARD)

	player = Player.new()
	if link != null:
		player.outfit = Online.outfit(link.look)
	add_child(player)
	player.global_position = state.player_pos

	traffic = RoadTraffic.new()
	traffic.month = state.month()
	# the roster's mix: no autos south of Bandra and Sion (real rule, Aarsh
	# approved it with the top-50 research, Dec 20 2026); they come with the suburbs
	add_child(traffic)
	# transit: scheduled SBT buses replace the random traffic buses
	if link != null:
		traffic.setup(Online.CARS * 3 / 5, 0, Online.CARS - Online.CARS * 3 / 5, randi(), state.player_pos)
	else:
		traffic.setup(cfg.traffic_cars, 0, cfg.traffic_small, 99, state.player_pos)
	transit = Transit.new()
	add_child(transit)
	transit.with_buses = link == null      # a train's place is a sum on the clock; a bus is driven
	transit.setup(self, state.month(), float(state.day) * 3600.0 if link == null else 3600.0 + link.room_age)
	police = PoliceChase.new()
	police.radio.connect(_on_police_radio)
	police.ran_block.connect(func() -> void: chaos.add("Through the roadblock", 250))
	police.month = state.month()
	police.target = state.player_pos
	police.heat = heat
	police.world = self
	add_child(police)
	booths = PoliceBooths.new()
	add_child(booths)
	police.caught.connect(_on_caught)
	meter = MeterDown.new()
	meter.month = state.month()
	add_child(meter)
	meter.toast_fn = func(t: String, sec: float) -> void: hud.toast(t, sec)
	meter.paid.connect(_on_fare_paid)
	weather = Weather.new()
	add_child(weather)
	weather.lane = reel_site.light
	weather.light.clock = link.room_age if link != null else 0.0      # friends see the same hour
	weather.light.share = Daylight.share_at(weather.light.clock)
	weather.setup((get_node("WorldEnvironment") as WorldEnvironment).environment, sun, state.month())
	deliveries = TempoDeliveries.new()
	deliveries.month = state.month()
	add_child(deliveries)
	deliveries.toast_fn = func(t: String, sec: float) -> void: hud.toast(t, sec)
	deliveries.delivered.connect(func(pay: int, kept: int) -> void:
		state.money += pay
		hud.toast("Delivered %d of %d crates: ₹%d" % [kept, TempoDeliveries.CRATES, pay], 3.0))
	heat.changed.connect(_on_heat_changed)
	npcs = NpcManager.new()
	add_child(npcs)
	npcs.hour = traffic.hour
	npcs.setup(cfg.smart_npcs if link == null else Online.PEOPLE, 1234 if link == null else randi(), state.player_pos, true, state.month())
	crowd = Crowd.new()
	add_child(crowd)
	crowd.hour = traffic.hour
	crowd.setup(cfg.street_crowd() if link == null else 0, 777, state.player_pos, true, state.month())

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
	map_screen = MapScreen.new()
	touch = TouchControls.new()
	ui.add_child(touch)
	touch.visible = cfg.is_touch()
	touch.interact_pressed.connect(func(): _touch_interact = true)
	touch.snap_pressed.connect(func(): _touch_snap = true)
	touch.map_pressed.connect(func(): _touch_map = true)
	touch.guns_pressed.connect(func() -> void: combat.wheel.open(true))
	map_screen.close_pressed.connect(func(): _touch_map = true)
	ui.add_child(map_screen)
	hud.key_hints = not cfg.is_touch()
	pause_menu = PauseMenu.new()
	pause_menu.cfg = cfg
	pause_menu.quality_changed.connect(_on_window_resized)
	pause_menu.restart_chosen.connect(restart_mission)
	pause_menu.leave_chosen.connect(leave_mission)
	pause_menu.replay_chosen.connect(replay_mission)
	pause_menu.quit_chosen.connect(func() -> void:
		save_game()
		if OS.has_feature("web"):      # a browser tab cannot be quit from inside
			pause_menu.close()
			hud.toast("Saved.", 2.0)
			return
		quit_game())
	dialogue = DialogueBox.new()
	ui.add_child(dialogue)
	dialogue.finished.connect(_on_dialogue_finished)
	cutscene = CutscenePlayer.new()
	cutscene.world = self
	add_child(cutscene)
	cutscene.finished.connect(_on_cutscene_finished)
	runner.pay_requested.connect(_on_pay_requested)
	rhythm = RhythmOverlay.new()
	rhythm.touch = cfg.is_touch()
	ui.add_child(rhythm)
	rhythm.finished.connect(_on_rhythm_finished)
	combat = Combat.new()
	add_child(combat)
	combat.setup(self)
	combat.god = autoplay
	ui.add_child(combat.hud)
	ui.move_child(combat.hud, hud.get_index() + 1)
	combat.player_down.connect(_on_player_down)
	crashes = Crashes.new()
	add_child(crashes)
	crashes.setup(self)
	for v in vehicles:
		crashes.watch(v)
	reel = ReelOverlay.new()
	ui.add_child(reel)
	reel.finished.connect(_on_reel_finished)
	jobs = StreetJobs.new()
	jobs.world = self
	add_child(jobs)
	chaos = Chaos.new()
	chaos.world = self
	chaos.enabled = not autoplay
	chaos.tasks.enabled = link == null and not autoplay
	chaos.tasks.from_dict(state.small_jobs)
	chaos.tasks.done.connect(_on_task_done)
	chaos.banked.connect(_on_combo)
	add_child(chaos)
	extras = StoryPlay.new()
	add_child(extras)
	extras.setup(self, ui)
	extras.autoplay = autoplay
	moments = MomentDirector.new()
	moments.world = self
	moments.enabled = not autoplay and link == null
	add_child(moments)
	if link != null:
		online = Online.new()
		add_child(online)
		online.setup(self, link, ui)
		online.ended.connect(_to_title)
		online.bring_scooter()
		hud.online = true
		pause_menu.online = online
		pause_menu.room_left.connect(_to_title.bind(""))
	ui.add_child(pause_menu)          # on top of everything

	objective_marker = WorldMarker.make(GameHud.TEAL, true, 2.2)
	add_child(objective_marker)
	objective_marker.visible = false
	waypoint_marker = WorldMarker.make(GameHud.WAYPOINT, true, 1.8)
	add_child(waypoint_marker)
	waypoint_marker.visible = false
	map_screen.waypoint_changed.connect(_on_waypoint)
	Navigator.gap_links(MapData.get_map())   # once, now, not mid-ride
	runner.objective.connect(_on_objective)
	runner.timer_changed.connect(func(t): hud.timer = maxf(t, 0.0))
	runner.step_started.connect(_on_step_started)
	runner.completed.connect(_on_mission_completed)
	runner.failed.connect(_on_mission_failed)
	_spawn_givers()
	_refresh_givers()
	ShaderWarmup.start(cam.camera)
	add_child(PeopleRate.new())
	getting_in = GettingIn.new(self)
	add_child(getting_in)
	var passing := TrafficSound.new()
	passing.world = self
	add_child(passing)
	if cfg.quality != "" and not autoplay:
		var auto := AutoPicture.new()
		auto.cfg = cfg
		add_child(auto)
	if has_node("/root/Audio"):
		get_node("/root/Audio").attach_game(self)   # music, voices, ambience, barks

	if autoplay:
		bot = StoryBot.new(self, shots_out)
		add_child(bot)
		rhythm.autoplay = true
		reel.autoplay = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--traffic-shots="):      # roster traffic review renders
			var ts := TrafficShots.new()
			ts.out = a.substr(16)
			ts.world = self
			add_child(ts)
	if OS.get_cmdline_user_args().has("--fps-log"):
		add_child(FpsLog.new(self))
	var scene_bot := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):              # play a mission's scenes only (review films)
			var sb := SceneBot.parse(a.substr(8))
			sb.world = self
			add_child(sb)
			scene_bot = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--try="):                # look at single mission steps
			var tb := TryBot.parse(a.substr(6), OS.get_cmdline_user_args())
			tb.world = self
			add_child(tb)
			scene_bot = true
	if scene_bot:
		pass
	elif online != null and Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--net-bot=")):
		add_child(NetBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--transit-bot"):   # transit: ride test
		add_child(TransitBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--perf-bot") or OS.get_cmdline_user_args().has("--perf-bot=stop") or OS.get_cmdline_user_args().has("--perf-bot=light"):   # what a frame costs here
		add_child(PerfBot.new(self))
	elif Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--gfx-bot=")):   # pictures and costs
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--gfx-bot="):
				add_child(GfxBot.new(self, a.substr(10)))
	elif OS.get_cmdline_user_args().has("--crash-bot"):   # collision soak
		add_child(CrashBot.new(self))
	elif OS.get_cmdline_user_args().has("--hit-bot"):   # does everyone react when hit?
		add_child(HitBot.new(self))
	elif Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--crash-film=")):
		add_child(CrashFilm.new(self))
	elif OS.get_cmdline_user_args().has("--glitch-bot"):  # looks for visible glitches
		add_child(GlitchBot.new(self))
	elif Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--street-film=")):
		add_child(StreetCam.new(self))
	elif OS.get_cmdline_user_args().has("--cops-bot"):   # wanted-level test
		add_child(CopsBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--key-bot"):   # driving moves on real key presses
		add_child(KeyBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--gun-bot"):   # every gun, on three goons
		add_child(GunBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--trip-bot"):    # from one Online game to the next
		add_child(TripBot.new(self, shots_out))
	elif OS.get_cmdline_user_args().has("--drive-bot"):   # street driving test
		add_child(DriveBot.new(self, shots_out))
	elif DisplayServer.get_name() != "headless" and not cfg.is_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if not PauseMenu.window_set and cfg.quality != "" and not autoplay \
				and Array(OS.get_cmdline_user_args()).all(func(a: String) -> bool: return a == "--fps-log"):
			PauseMenu.window_set = true
			PauseMenu.apply_window(cfg)
	if online:
		hud.toast("1 to 6 or the mouse wheel takes out a gun, hold Q to see them all. E gets in with a friend.", 6.0)
	elif state.completed.is_empty():
		hud.toast("June. Girgaon. Aai wants a word.", 5.0)


## Testing: every mission before `id` in story order counts as done (choices
## 0, like the bot), the calendar moves to its month.
func _skip_to(id: String) -> void:
	for m in MissionDefs.all():
		if m.id == id:
			state.day = maxi(state.day, (int(m.get("month", 6)) - MapLayout.START_MONTH) * StoryState.DAYS_PER_MONTH + 1)
			state.money = maxi(state.money, 20000)
			state.player_pos = m.start + Vector3(4, 0.3, 4)
			return
		state.completed.append(m.id)
		if m.has("redo"):
			state.flags[m.redo] = true


# ------------------------------------------------------------------ world

## One ocean under the whole map (cells draw no water, so nothing z-fights
## at the coast), and invisible walls: the open districts' north and south
## borders, with striped barricades where roads cross them, and the map's
## inland edges where the street data stops.
func _build_sea_and_edges() -> void:
	var map := MapData.get_map()
	add_child(SeaFront.ocean(map.size))
	var z0 := INF
	var z1 := -INF
	for d in map.districts:
		if int(d.month) <= state.month():
			z0 = minf(z0, float(d.z0))
			z1 = maxf(z1, float(d.z1))
	var w := map.size.x
	var edge := 152.0
	for z in [maxf(z0, edge) + 0.5, minf(z1, map.size.y - edge) - 0.5]:
		_wall(Vector3(w * 0.5, -2.0, z), Vector3(w, 8, 1.0))
		_barricades(map, z)
	_wall(Vector3(map.size.x - edge, -2.0, map.size.y * 0.5), Vector3(1.0, 8, map.size.y))
	_wall(Vector3(edge, -2.0, map.size.y * 0.5), Vector3(1.0, 8, map.size.y))


## Yellow-striped barricades across every road that crosses the line z.
func _barricades(map: MapData, z: float) -> void:
	var mb := MeshBuilder.new()
	for e in map.edges_in_rect(Rect2(0, z - 2.0, map.size.x, 4.0)):
		var pts: PackedVector2Array = map.e_pts[e]
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			if (a.y - z) * (b.y - z) > 0.0 or absf(b.y - a.y) < 0.01:
				continue
			var t := (z - a.y) / (b.y - a.y)
			var x := lerpf(a.x, b.x, t)
			var half: float = map.e_w[e] * 0.5 + MapData.FOOT
			for i in int(half * 2.0 / 2.0):
				var cx := x - half + 1.0 + i * 2.0
				mb.box(Vector3(cx, 0.55, z), Vector3(1.8, 1.1, 0.35), Color(0.95, 0.72, 0.1) if i % 2 == 0 else Color(0.12, 0.12, 0.12))
	if mb.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "Barricades"
	mi.mesh = mb.build(WorldMaterials.world())
	add_child(mi)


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


func _vehicle_of(kind: String) -> Vehicle:
	for v in vehicles:
		if v.kind == kind:
			return v
	return null


# ---------------------------------------------------------------- givers

func _spawn_givers() -> void:
	_place_givers()


## Each giver stands at the start of their next open mission; a giver with
## nothing open steps out of the world until they have.
func _place_givers() -> void:
	if NetLink.current != null:
		return
	var placed := {}
	var running_giver: String = runner.mission.get("giver", "") if runner.is_running() else ""
	for m in MissionDefs.available(state):
		var g: String = m.giver
		if placed.has(g) or g == running_giver:
			continue
		placed[g] = true
		var h: Humanoid = giver_npcs.get(g)
		if h == null:
			var outfit = Humanoid.giver_outfit(g)
			h = Humanoid.create(0, outfit)
			h.name = "Giver_" + g
			h.add_to_group(ShoulderCamera.BYSTANDERS)
			add_child(h)
			giver_npcs[g] = h
		var pos: Vector3 = m.start
		h.visible = true
		var off := _giver_offset(pos)
		h.global_position = Vector3(pos.x, CityLayout.KERB_H, pos.z) + off
		if off.length() > 0.1:
			h.look_at(Vector3(pos.x, h.global_position.y, pos.z), Vector3.UP)
		h.set_speed(0.0)
	for g in giver_npcs:
		if not placed.has(g) and g != running_giver:
			giver_npcs[g].visible = false


## Stand the giver on the building side of the footpath, facing the marker.
func _giver_offset(pos: Vector3) -> Vector3:
	var r := MapData.get_map().nearest_road(pos, 40.0)
	if r.is_empty():
		return Vector3.ZERO
	var away: Vector3 = pos - r.pos
	away.y = 0.0
	return away.normalized() * 1.2 if away.length() > 0.1 else Vector3.ZERO


func _refresh_givers() -> void:
	for id in giver_markers:
		giver_markers[id].queue_free()
	giver_markers.clear()
	if online:
		return
	var list: Array = []
	_place_givers()
	if not runner.is_running():
		for m in MissionDefs.available(state):
			_add_giver_marker(m.id, m.start, Color(0.95, 0.68, 0.25))
			list.append({"pos": m.start, "title": m.title, "kind": "mission"})
		if state.is_done("home_1"):
			_add_giver_marker("zipzap", MissionDefs.zipzap_delivery(0).start + Vector3(0, 0, 8), GameHud.TEAL)
			list.append({"pos": MissionDefs.zipzap_delivery(0).start, "title": "ZipZap delivery", "kind": "delivery"})
		for j in StreetJobs.open_now(state):
			var at := Places.pos(j.at)
			_add_giver_marker(j.id, at, StreetJobs.COLOR)
			var best := " (%d of 3)" % int(state.records[j.id].stars) if state.records.has(j.id) else ""
			list.append({"pos": at, "title": j.title + best, "kind": "job_" + j.kind})
	if moments:
		moments.mark()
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
	return best if best_d <= (GIVER_RANGE * 2.0 if best.begins_with("job_") else GIVER_RANGE) else ""


func nearest_giver_any(pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for id: String in giver_markers:
		if id.begins_with("job_"):
			continue                   # the arrow is for the story
		var d := MissionRunner._flat_dist(pos, giver_markers[id].global_position)
		if d < best_d:
			best_d = d
			best = {"id": id, "pos": giver_markers[id].global_position}
	return best


func start_mission(id: String) -> void:
	var m: Dictionary
	if id == "moment":
		m = moments.take()
	elif id.begins_with("job_"):
		var why := StreetJobs.refuses(id, player.in_vehicle)
		if why != "":
			hud.toast("%s: %s." % [StreetJobs.entry(id).title, why], 3.0)
			return
		m = StreetJobs.mission(id, player.in_vehicle.profile.top_speed, state.month())
	elif id == "zipzap":
		_zipzap_seed += 1
		m = MissionDefs.zipzap_delivery(_zipzap_seed + state.deliveries * 7)
	else:
		m = MissionDefs.by_id(id)
	if not m.is_empty():
		start_mission_data(m)


func start_mission_data(m: Dictionary) -> void:
	for k in giver_markers:
		giver_markers[k].queue_free()
	giver_markers.clear()
	hud.toast(m.title, 2.5)
	hud.result = {}
	if m.get("job", false):
		jobs.line_up(m)
	_begin = _mark_place()
	_checkpoint = _begin
	runner.global_flags = state.flags
	runner.heat_level = heat.level
	runner.start(m)


# --------------------------------------------------------------- missions

func _on_objective(text: String, pos: Vector3, has_pos: bool) -> void:
	hud.objective_text = text
	hud.has_objective = has_pos
	hud.objective_pos = pos
	objective_marker.visible = has_pos and not runner.step_type() in ["chase", "tail"]
	if has_pos:
		objective_marker.global_position = Vector3(pos.x, CityLayout.KERB_H, pos.z)


func _strike_set() -> void:
	weather.release()
	weather.light.ask("")
	if film_set:
		film_set.queue_free()
		film_set = null


## The sky a mission asks for: "weather" on the mission, or on the last step so
## far that names one. A scene cuts straight into it.
func _set_weather(now: bool) -> void:
	var w: Dictionary = runner.mission.get("weather", {})
	for i in runner.step_index + 1:
		w = runner.mission.steps[i].get("weather", w)
	weather.ask(w, now)
	var m := runner.mission
	var hour: String = m.get("light", "" if m.get("side", false) or m.get("job", false) or m.has("moment") else "day")
	if online == null:
		weather.light.ask(hour, now)


## "dressing" on a mission: what is standing at its start while it runs.
func _dress_set(home: Transform3D) -> void:
	if runner.mission.get("dressing", "") != "film_set" or film_set:
		return
	film_set = FilmSet.new()
	add_child(film_set)
	film_set.setup(home)


## Something solid that is not a building on the map: a compound wall, a stall.
func _walled(from: Vector3, out: Vector3, room: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.0, 0), from + out * room + Vector3(0, 1.0, 0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## A flat open spot at or near `at` with `room` metres free in front of it (-Z)
## and a few metres behind.
func open_ground(at: Vector3, room: float) -> Transform3D:
	var map := MapData.get_map()
	var best := Transform3D(Basis.IDENTITY, at)
	var most := -1.0
	for ring: float in [0.0, 5.0, 10.0]:
		for k in (1 if ring == 0.0 else 8):
			var home := at + Vector3(sin(k * TAU / 8.0), 0, cos(k * TAU / 8.0)) * ring
			if map.in_building(home, 2.5) or not map.is_land_at(home):
				continue
			for i in 16:
				var out := Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0))
				if _walled(home, out, room) or _walled(home, -out, 3.0):
					continue
				var free := -ring * 0.8                    # near the marker if it can be
				for lane: float in [-4.0, 0.0, 4.0]:
					for way: float in [1.0, -1.0]:
						for d in range(1, int(room if way > 0.0 else 4.0) + 1):
							var p := home + out * float(d) * way + out.cross(Vector3.UP) * lane
							if map.in_building(p, 0.6) or not map.is_land_at(p):
								break
							free += 1.0 if map.off_road(p, 0.0) else 0.75
				if free > most:
					most = free
					best = Transform3D(Basis.looking_at(out, Vector3.UP), home)
	best.origin.y = CityLayout.KERB_H if map.off_road(best.origin, 0.0) else 0.02
	return best


func _on_step_started(s: Dictionary) -> void:
	if not s.type in ["talk", "cutscene"]:
		_checkpoint = _mark_place()
	if s.type != "tail" and chase is TailTarget:
		_drop_chase()
	_set_weather(s.type in ["talk", "cutscene"] or runner.step_index == 0)
	if s.type not in ["talk", "cutscene"]:
		_dress_set(open_ground(runner.mission.start, 13.0))
	extras.on_step(s)
	jobs.on_step(s)
	hud.timer = runner.time_left if s.type in ["run", "drift"] else -1.0
	touch.snap_mode = s.type == "snap"
	touch.queue_redraw()
	if s.type == "goto" and runner.mission.has("companion"):
		_ensure_companion()
	if s.type != "shoot":
		combat.clear_targets()
	match s.type:
		"shoot":
			combat.start_targets(s.targets)
		"fight":
			combat.start_fight(s)
		"give":
			combat.give(str(s.gun), int(s.get("rounds", -1)))
		"talk":
			_play_scene(s)
		"rhythm":
			rhythm.open(s)
		"cutscene":
			_play_scene(s)
		"escape":
			combat.release_heat()
			heat.crime(int(s.level))
			if heat.level < int(s.level):
				heat.crime(int(s.level))
		"reel":
			_start_reel(s)
		"chase":
			_drop_chase()
			if s.has("car"):
				_start_car_chase(s)
			else:
				var runner_npc := ChaseRunner.new()
				chase = runner_npc
				add_child(runner_npc)
				runner_npc.setup(s.path, s.speed, player, s.get("who", ""))
				runner_npc.reached_end.connect(func(): runner.chase_at_end = true)
	if not s.type in ["chase", "tail"] and chase:
		if chase is CarChase:
			(chase as CarChase).stop()     # he stays put for the talking
		else:
			_drop_chase()


func _drop_chase() -> void:
	if chase:
		chase.queue_free()
		chase = null


## The car pulls out ahead of Adi, with a bike waiting for him by the stall.
func _start_car_chase(s: Dictionary) -> void:
	var car := CarChase.new()
	car.setup(s.path, player)
	add_child(car)
	chase = car
	runner.chase_pos = car.global_position
	if player.in_vehicle:
		return
	for v in vehicles:
		if v.kind == "motorbike" and v.global_position.distance_to(player.global_position) < 12.0:
			return
	var lane: Array = Places.lane_near(player.global_position)
	var dir: Vector3 = car.point_at(20.0) - car.point_at(0.0)
	dir.y = 0.0
	_add_borrowed("motorbike", 0, Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), lane[0] + Vector3(0, 0.3, 0)))


# ------------------------------------------------------------------ riding along and reels

func _ensure_companion() -> void:
	if companion:
		return
	var who: String = runner.mission.companion
	var giver: Humanoid = giver_npcs.get(who)
	var at := giver.global_position if giver else player.global_position + Vector3(1, 0, 0)
	if giver:
		giver.visible = false
	companion = Companion.new()
	add_child(companion)
	companion.setup(who, player, at)


func _drop_companion() -> void:
	if companion:
		companion.queue_free()
		companion = null


## Adi gets off and holds up his phone; she takes her mark at the spot.
func _start_reel(s: Dictionary) -> void:
	_ensure_companion()
	if player.in_vehicle:
		var v := player.in_vehicle
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		player.exit_vehicle()
	companion.busy = true
	player.visible = false
	hud.visible = false
	touch.visible = false
	# poles, leaves and stalls have no collision: learn what is really drawn there
	var walls: SightWalls = await SightWalls.round(s.pos, [self, BlockStreamer] as Array[Node])
	add_child(walls)
	for k in 2:
		await get_tree().physics_frame
	if runner.step_type() != "reel" or companion == null:     # given up meanwhile
		walls.queue_free()
		return
	var mark := reel_mark(s.pos)
	walls.queue_free()
	# and no passers-by in the frame
	crowd.keep_out = [[mark.origin, 5.0], [mark.origin - mark.basis.z * 3.5, 3.0]]
	for n in npcs.npcs:
		n.visible = crowd.keep_out.all(func(k: Array) -> bool: return n.global_position.distance_to(k[0]) > k[1])
	reel.open(s, companion.body, mark)


## Where she dances near `spot`, facing a phone held 4 m in front of her:
## on open ground, with the road side behind the phone so the view is behind her.
func reel_mark(spot: Vector3) -> Transform3D:
	var map := MapData.get_map()
	var r := map.nearest_road(spot, 30.0)
	var to_road := Vector3.BACK
	if not r.is_empty():
		var d: Vector3 = r.pos - spot
		d.y = 0.0
		if d.length() > 0.1:
			to_road = d.normalized()
	var space := get_world_3d().direct_space_state
	var home := Vector3(spot.x, CityLayout.KERB_H, spot.z)
	for k: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
		var front := to_road.rotated(Vector3.UP, k)
		var phone := home + front * ReelOverlay.DIST
		if map.in_building(phone, 0.3) or not map.is_land_at(phone):
			continue
		if not _clear_take(space, phone, home):
			continue
		return Transform3D(Basis.looking_at(front, Vector3.UP), home)
	return Transform3D(Basis.looking_at(to_road, Vector3.UP), home)


## Nothing in the picture between the phone and the dancer: not a post, not a
## wall, and above all not the scooter Adi has just got off.
func _clear_take(space: PhysicsDirectSpaceState3D, phone: Vector3, home: Vector3) -> bool:
	var side := (home - phone).cross(Vector3.UP).normalized()
	for x: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:     # the width of the frame at her
		for h: float in [0.5, 1.0, 1.7]:
			var q := PhysicsRayQueryParameters3D.create(phone + Vector3(0, 1.35, 0), home + side * x + Vector3(0, h, 0), 1 | 2 | 8 | CityCell.SHADE_LAYER | SightWalls.LAYER)
			if not space.intersect_ray(q).is_empty():
				return false
	var a := Vector2(phone.x, phone.z)
	var b := Vector2(home.x, home.z)
	for v in vehicles:
		var at := Vector2(v.global_position.x, v.global_position.z)
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < 1.6:
			return false
	return true


func _on_reel_finished(score: float) -> void:
	player.visible = true
	hud.visible = true
	touch.visible = cfg.is_touch()
	cam.camera.current = true
	companion.busy = false
	crowd.keep_out = []
	for n in npcs.npcs:
		n.visible = true
	if score >= runner.step().get("pass", 0.68):
		hud.toast("Got it. That take scored %d%%." % int(score * 100), 2.5)
		runner.reel_done(score)
	else:
		hud.toast("Tanvi: \"Dada, I'm half out of it. Again!\"", 2.5)
		get_tree().create_timer(2.0).timeout.connect(func() -> void: runner.reel_done(score))


# ------------------------------------------------------------------ scenes

var scene_focus := Vector3.INF     ## the city loads around a scene elsewhere


func _play_scene(s: Dictionary) -> void:
	hud.visible = false
	touch.visible = false
	combat.hud.visible = false
	objective_marker.visible = false
	cutscene.play(s, dialogue, str(runner.mission.get("id", "")))


## Where Adi is, for a scene.
func adi_spot() -> Vector3:
	return _focus_adi()


func scene_focus_now() -> Vector3:
	return _focus()


## A talk that happens in the saddle: Adi is on a vehicle and the other half
## is riding with him or sitting in the car he has just caught.
func seated_talk(s: Dictionary) -> bool:
	if player.in_vehicle == null:
		return false
	var who: String = s.get("speaker", "")
	return (companion != null and who == runner.mission.get("companion", "")) or chase is CarChase


func seated_people(s: Dictionary) -> Dictionary:
	var out := {"Adi": player.body}
	var who: String = s.get("speaker", "")
	if chase is CarChase and who.begins_with("Builder's"):
		out[who] = (chase as CarChase).driver
	elif companion:
		out[str(runner.mission.companion)] = companion.body
	return out


## Nobody walks or drives through the set. Called on a cut.
func clear_set(center: Vector3) -> void:
	crowd.keep_out = [[center, 4.2]]
	if cutscene.active and not cutscene.stage.seated:
		# the crew works behind the people talking, off to one side
		var st := cutscene.stage
		_dress_set(Transform3D(Basis.looking_at((st.axis * 0.45 - st.cam_side).normalized(), Vector3.UP), Vector3(center.x, st.ground_y(center), center.z)))
	traffic.clear_around(center, 16.0)
	traffic.untangle(center, 90.0)


func _keep_set_clear() -> void:
	var c := get_viewport().get_camera_3d()
	if cutscene.stage.seated or c == null:
		return
	var from := cutscene.stage.center
	crowd.keep_out = [[from, 4.2], [c.global_position, 1.6], [c.global_position.lerp(from, 0.5), 1.6]]
	for n in npcs.npcs:
		var clear := true
		for k in crowd.keep_out:
			clear = clear and n.global_position.distance_to(k[0]) > k[1]
		n.visible = clear
	if film_set:
		film_set.keep_clear(crowd.keep_out)


## The set is struck: Adi stands where he stood in the scene if that was
## here, and play goes on from behind him.
func after_scene(mark: Vector3, yaw: float) -> void:
	scene_focus = Vector3.INF
	if extras.busy():
		extras.take_screen.call_deferred()     # the next game opened under the scene
		return
	if reel.active:
		# she is already dancing: the talk before the take has only now struck
		reel.camera.current = true
		return
	crowd.keep_out = []
	for n in npcs.npcs:
		n.visible = true
	hud.visible = true
	touch.visible = cfg.is_touch()
	combat.hud.visible = true
	if player.in_vehicle == null and mark != Vector3.INF and mark.distance_to(player.global_position) < 26.0:
		player.global_position = mark + Vector3(0, 0.05, 0)
		player.velocity = Vector3.ZERO
		player.body.basis = Basis(Vector3.UP, yaw)
		player.reset_physics_interpolation()
		cam.yaw = yaw
		cam.pitch = -0.1
		cam.snap()


func _on_dialogue_finished(choice: int) -> void:
	if cutscene.active:
		return
	if _dialog_cb.is_valid():
		var cb := _dialog_cb
		_dialog_cb = Callable()
		cb.call(choice)
		return
	runner.talk_done(choice)


func _on_cutscene_finished(choice: int) -> void:
	if runner.step_type() == "talk":
		runner.talk_done(choice)
	else:
		runner.cutscene_done()


func _on_pay_requested(amount: int) -> void:
	var paid := mini(amount, state.money)
	state.money -= paid
	_paid_in_mission += paid
	_owed += amount - paid
	if _owed > 0:
		hud.toast("Paid ₹%d now; ₹%d comes out of this job's cut" % [paid, amount - paid], 3.0)
	else:
		hud.toast("Paid ₹%d" % paid, 3.0)


func _on_rhythm_finished(score: float) -> void:
	hud.toast("Beat: %d%%" % int(score * 100), 2.5)
	extras.rhythm_closed()
	runner.rhythm_done(score)


func _on_mission_completed(m: Dictionary) -> void:
	var stars := runner.score.stars()
	var before := int(state.records.get(m.id, {}).get("stars", 0))
	var again: bool = m.get("replay", false)
	var reward: int = m.get("reward", 0)
	if again:
		reward = 0
		state.money += _paid_in_mission      # it was only for old times' sake
	else:
		for f in runner.flags:
			state.flags[f] = true
		for f in m.get("sets", []):
			state.flags[f] = true
		for r in runner.reps:
			state.add_rep(r, 1)
		if m.has("moment"):
			state.flags["moment_" + m.moment] = true
			state.money += reward
		elif m.get("job", false):
			reward = StreetJobs.pay(m, before, stars)
			state.money += reward
		elif m.get("side", false):
			state.deliveries += 1
			state.money += reward
		else:
			state.complete(m.id, reward)
	_paid_in_mission = 0
	if _owed > 0:
		var take := mini(_owed, state.money)
		state.money -= take
		reward -= take
		_owed = 0
	_show_result(m, stars, reward)
	hud.objective_text = ""
	hud.has_objective = false
	hud.timer = -1.0
	objective_marker.visible = false
	touch.snap_mode = false
	_drop_chase()
	_drop_companion()
	jobs.clear()
	extras.clear()
	_strike_set()
	if m.has("redo") and not again:
		state.flags[m.redo] = true
	runner.abort()
	combat.clear_targets()
	combat.end_fight(false)
	combat.refresh_story()
	if m.get("final", false) and not again:
		_show_credits()
	var nm := 0 if again else int(m.get("advance_month", 0))
	if nm > state.month():
		state.day = maxi(state.day, (nm - MapLayout.START_MONTH) * StoryState.DAYS_PER_MONTH + 1)
		save_game()
		_month_card(nm)
		return
	_refresh_givers()
	save_game()


## The card at the end: stars, time and what would have made it better.
## Deliveries and Moments come by all day and get the short line instead.
func _show_result(m: Dictionary, stars: int, reward: int) -> void:
	if m.has("moment") or m.get("side", false) and not m.get("job", false):
		hud.toast("%s  complete   +₹%d" % [m.title, reward], 4.0)
		return
	var last: Dictionary = m.steps[-1]
	var notes := runner.score.notes()
	var time := runner.score.clock
	var points := 0
	if last.type == "race":
		time = runner.time_left
		notes.append("%s  ·  %s" % [MissionScore.clock_text(time), "you beat him" if runner.ahead else "he got there first"])
		if stars < 3:
			notes.append("Three stars under %s" % MissionScore.clock_text(last.times[0]))
	elif last.type == "drift":
		points = int(runner.points)
		time = 0.0
		notes.append("%d points" % points)
		if stars < 3:
			notes.append("Three stars from %d" % last.points[2])
	var best := MissionScore.keep(state.records, m.id, stars, time, points)
	if best:
		notes.append("New best!")
	elif state.records[m.id].has("time") and last.type == "race":
		notes.append("Best %s" % MissionScore.clock_text(state.records[m.id].time))
	hud.result = {"title": m.title, "stars": stars, "notes": notes, "pay": reward, "t": 5.0}


const MONTHS := {6: "June", 7: "July", 8: "August", 9: "September"}
const MONTH_LINES := {
	7: "July. The rains are here, and Fort has opened up.",
	8: "August. Colaba and the waterfront are open.",
	9: "September. Ganpati is coming. The mills are open.",
}


## A new month opens a new district: show the title card, then rebuild the
## world from the save so the district walls, traffic and police all know.
func _month_card(month: int) -> void:
	hud.big_title = MONTHS.get(month, "")
	hud.big_sub = MONTH_LINES.get(month, "")
	hud.big_t = 4.0
	await get_tree().create_timer(3.5).timeout
	if is_inside_tree():
		save_game()
		_resuming = true
		_carry = state
		get_tree().reload_current_scene()


func _show_credits() -> void:
	state.flags["story_done"] = true
	hud.big_title = "Bombay Tera Adda"
	hud.big_sub = "The end. The city is still yours."
	hud.big_t = 8.0


func _on_mission_failed(m: Dictionary, reason: String) -> void:
	cutscene.abort()
	extras.clear()
	_strike_set()
	_failed_reason = reason
	state.money += _paid_in_mission   # a retry asks for the payment again
	_paid_in_mission = 0
	_owed = 0
	if m.has("moment"):               # no second tries: the street has moved on
		_drop_mission(reason)
		hud.big_title = str(m.get("lost_title", "MISSION FAILED"))
		hud.big_sub = reason
		hud.big_t = 4.0
		return
	hud.toast(reason + ("  A little more time now." if runner.step_type() == "run" and runner.spare() > 1.0 else "  Again!"), 3.0)
	hud.timer = -1.0
	_drop_chase()
	# put Adi back where the failed step makes sense, then retry that step
	var s := runner.step()
	if _woke_elsewhere or s.type in ["talk", "cutscene"]:
		pass
	elif s.type == "race":
		if player.in_vehicle == null:
			_go_back(_checkpoint)
		jobs.line_up(runner.mission)
	elif s.type in ["chase", "tail"]:
		var start: Vector3 = s.path[0]
		if s.has("car") and player.in_vehicle:
			var ahead: Vector3 = s.path[mini(3, s.path.size() - 1)] - start
			ahead.y = 0.0
			player.in_vehicle.place(start + Vector3(0, 0.2, 0), ahead.normalized())
			BlockStreamer.update_focus(start)
		else:
			# a good way back down his road: at his elbow he'd spot Adi at once
			if player.in_vehicle and s.type == "tail":
				player.exit_vehicle()
			var back: float = 6.0 if s.type == "chase" else float(s.get("near", 7.0)) * 2.0
			_teleport(behind_spot(s.path, back))
	else:
		_go_back(_checkpoint)
	runner.retry()


func _mark_place() -> Dictionary:
	var v := player.in_vehicle
	var at: Node3D = v if v else player
	return {"pos": at.global_position, "vehicle": v, "forward": -at.global_transform.basis.z}


## Adi (and what he was riding) back where he stood at `mark`.
func _go_back(mark: Dictionary) -> void:
	if mark.is_empty():
		return
	var v: Variant = mark.vehicle
	var pos: Vector3 = mark.pos + Vector3(0, 0.2, 0)
	if v != null and (not is_instance_valid(v) or (v as Node).is_queued_for_deletion()):
		v = null
	if player.in_vehicle and player.in_vehicle != v:
		player.exit_vehicle()
	_teleport(pos)
	if v == null:
		return
	var f: Vector3 = mark.forward
	f.y = 0.0
	(v as Vehicle).place(pos, f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD)
	if player.in_vehicle != v:
		player.enter(v)


## Open ground about `back` metres short of the start of a walk along `path`.
func behind_spot(path: Array, back: float) -> Vector3:
	var map := MapData.get_map()
	var start: Vector3 = path[0]
	var way: Vector3 = path[1] - start
	way.y = 0.0
	way = way.normalized()
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]:
		for d: float in [back, back * 0.75, back * 1.25]:
			var p := start - way.rotated(Vector3.UP, turn) * d
			var clear := map.is_land_at(p)
			for i in range(1, 9):       # no wall between him and where Adi lands
				clear = clear and not map.in_building(start.lerp(p, i / 8.0), 0.6)
			if clear:
				return p + Vector3(0, 0.2, 0)
	return start + Vector3(0, 0.2, 0)


## Pause menu: the running mission again from its first step.
func restart_mission() -> void:
	var m := runner.mission
	if m.is_empty() or m.has("moment"):
		return
	var from := _begin
	leave_mission()
	_go_back(from)
	start_mission_data(m)


## Pause menu: a finished mission once more, for its stars.
func replay_mission(id: String) -> void:
	var m := MissionDefs.by_id(id)
	if m.is_empty() or runner.is_running() or heat.level > 0:
		return
	m["replay"] = true
	_teleport(m.start + Vector3(0, 0.2, 0))
	start_mission_data(m)


## Pause menu: give the running mission up; its giver is back on the street.
func leave_mission() -> void:
	if runner.mission.is_empty():
		return
	cutscene.abort()
	dialogue.hush()
	_dialog_cb = Callable()
	rhythm.visible = false
	if reel.active:
		reel.close()
		player.visible = true
		companion.busy = false
		crowd.keep_out = []
		cam.camera.current = true
	hud.visible = true
	combat.hud.visible = true
	touch.visible = cfg.is_touch()
	_drop_companion()
	_drop_mission("")


## The world holds its breath for a few hundredths of a second, so a blow is
## felt. Friends' clocks run on, so not Online.
func hit_stop(secs: float) -> void:
	if online or autoplay or Engine.time_scale < 1.0 or DisplayServer.get_name() == "headless":
		return
	Engine.time_scale = 0.04
	get_tree().create_timer(secs, true, false, true).timeout.connect(Engine.set_time_scale.bind(1.0))


## A hard knock with the player aboard: camera shake, and a hard enough hit
## throws a rider off the bike. What it hit is the business of Crashes.
func _on_vehicle_crashed(strength: float, other: Node, v: Vehicle) -> void:
	if player.in_vehicle != v:
		return
	cam.bump(strength)
	if strength > 5.0:
		hit_stop(clampf(strength * 0.006, 0.03, 0.08))
	runner.jolt(strength)
	chaos.crashed(strength)
	if police.is_police(other) and _rammed_them(v, other):
		commit_crime(2)
		hud.toast("तेरी तो! You rammed the police.", 2.5)
	if v.is_two_wheeler() and strength > Crashes.THROWN_AT:
		if autoplay:
			player.exit_vehicle()       # the story bot just gets back on
		else:
			crashes.throw_adi(v)
		hud.toast("Ouch. Back on the bike.", 2.5)
	elif strength > 4.0:
		var said := ""
		# the driver shouts, angrier the harder the knock
		if not police.is_police(other) and (other is AnimatableBody3D or (other is Vehicle and crashes.wreck_of(other) != null)):
			said = get_node("/root/Audio").bark("road_rage", v.global_position + Vector3(0, 1.4, 0), 2.5, strength / 8.0)
		hud.toast(said if said != "" else SHOUTS[randi() % SHOUTS.size()], 2.0)
	if strength > 4.0:
		meter.on_bump()


func _on_vehicle_tipped(v: Vehicle) -> void:
	if player.in_vehicle != v:
		return
	cam.bump(6.0)
	hud.toast("अरे बाप रे! Rikku is on its side. Hold on...", 2.5)


## A saved or rescue position is usable: on land, in an open district, not
## fallen through the world.
func _spot_ok(p: Vector3) -> bool:
	if p == Vector3.ZERO or p.y < -1.0:
		return false
	var map := MapData.get_map()
	# a map update can put a new building where an old save stood
	return map.in_map(p, 160.0) and map.is_land_at(p) and map.district_open(p, state.month()) and not map.in_building(p, 0.1)   # hugging a wall is fine


var _was_busy := false
var _rescue_t := 0.0


## Fell off the sea wall, a pier or through a gap: back onto the nearest
## open street on land (or home), with the city there loaded first.
func _rescue_from_sea(p: Vector3) -> void:
	var map := MapData.get_map()
	var on_land := map.is_land_at(p)
	var target := Places.pos("adi_chawl") + Vector3(0, 0.4, 0)
	var dir := Vector3.FORWARD
	var r := map.nearest_road(Vector3(p.x, 0, p.z), 300.0)
	if not r.is_empty():
		var lane := map.lane_point(r.e, 1, 0, r.s) + Vector3(0, 0.4, 0)
		if _spot_ok(lane):
			target = lane
			dir = r.dir
	BlockStreamer.update_focus(target)
	BlockStreamer.settle()
	_teleport(target)
	if player.in_vehicle:
		var v := player.in_vehicle
		v.place(target, dir)
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
	if _rescue_t <= 0.0:
		hud.toast("Back on solid ground." if on_land else "Fished out of the sea. Again.", 3.0)
	_rescue_t = 4.0


## A parked vehicle that dropped out of the world comes back to a lane near
## Adi. The ones parked round the city do so when they stand where the street
## is not loaded: those wait at their own spot, held, until he comes by (they
## used to pile up on top of each other beside him).
func _recover_vehicles() -> void:
	for v in vehicles:
		if v == player.in_vehicle:
			continue
		if v.has_meta("held") and v.global_position.distance_to(player.global_position) < 60.0 \
				and BlockStreamer.has_ground(v.global_position):
			v.remove_meta("held")
			v.freeze = false
		# a browser builds less round Adi: hold what stands past the built streets
		if BlockStreamer.sliced and not v.freeze and v.global_position.distance_to(player.global_position) > 60.0 \
				and not BlockStreamer.has_ground(v.global_position):
			v.freeze = true
			v.set_meta("held", true)
		if v.global_position.y > -3.0:
			continue
		if v.has_meta("home") and (v.get_meta("home") as Transform3D).origin.distance_to(player.global_position) > 60.0:
			v.linear_velocity = Vector3.ZERO
			v.angular_velocity = Vector3.ZERO
			v.global_transform = v.get_meta("home")
			v.freeze = true
			v.set_meta("held", true)
			continue
		var lane: Array = Places.lane_near(player.global_position + Vector3(6, 0, 6))
		v.freeze = false
		v.place(lane[0] + Vector3(0, 0.4, 0), lane[1])
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO


## Auto graphics on a slow processor, see AutoPicture.
func _quieten_street() -> void:
	crowd.thin(0.5)
	traffic.share = 0.5


## A browser can be outdriven: slow the vehicle short of a street that is not
## built yet, or it drops through the world.
func _wait_for_street() -> void:
	var v := player.in_vehicle
	if v == null:
		return
	v.ground_cap = INF
	var go := Vector3(v.linear_velocity.x, 0, v.linear_velocity.z)
	if go.length() < 0.5:
		# standing at the edge: look where the gas would take it
		go = -v.global_basis.z * (-1.0 if input.brake > 0.0 else 1.0)
		go.y = 0.0
	var d := BlockStreamer.clear_ahead(v.global_position, go.normalized(), 60.0)
	if d < INF:
		v.ground_cap = sqrt(2.0 * 8.0 * maxf(0.0, d - 6.0))


## `wait` false: whoever asks hides the view and holds him until the street is there.
func _teleport(p: Vector3, wait := true) -> void:
	getting_in.cancel()
	var far := _focus().distance_to(p) > 50.0
	if player.in_vehicle:
		var v := player.in_vehicle
		v.place(p, -v.global_transform.basis.z)
	else:
		player.global_position = p
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	BlockStreamer.update_focus(p)
	if far and wait:
		BlockStreamer.settle()       # or he falls through a street that is still loading


func save_game() -> void:
	if not state.for_keeps:
		return
	var here := player.global_position + Vector3(0, 0.2, 0)
	if _spot_ok(here):          # against a wall he can read as inside it: keep the last good spot
		state.player_pos = here
	if combat:
		state.guns = combat.arsenal.to_dict()
	state.small_jobs = chaos.tasks.to_dict()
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
	if OS.has_feature("web"):
		_web_tick(delta)
	_gather_input(delta)
	var typing := online != null and online.cheats.typing()
	var no_hands := typing or online != null and online.cheats.dancing()
	if typing:
		input.clear()           # the keys are spelling a cheat code
	elif no_hands:
		input.move = Vector2.ZERO
		input.jump = false
	_update_navigation(delta)
	_update_map_screen(delta)
	var busy: bool = getting_in.active() or dialogue.is_open() or rhythm.visible or reel.active or map_screen.visible or cutscene.active or extras.busy() \
		or runner.is_running() and runner.count_in > 0.0 \
		or online != null and (pause_menu.visible or online.dead > 0.0)
	if busy:
		input.move = Vector2.ZERO
		input.throttle = 0.0
		input.sprint = false
		input.brake = 1.0
		input.interact = false
	if busy or _was_busy:
		input.jump = false          # the Space that closed a dialogue is not a jump
	_was_busy = busy
	var sport := online != null and online.games.take_input(delta, input, busy)
	if ride:
		_ride_tick()
		return
	# transit: on a bus or train, E dozes to the stop
	if transit.riding():
		transit.ride_tick(delta, input.interact)
		input.clear_edges()
		return
	var driving := player.in_vehicle != null
	var snap_now := (Input.is_physical_key_pressed(KEY_C) and not _snap_held) or _touch_snap
	_snap_held = Input.is_physical_key_pressed(KEY_C)
	_touch_snap = false
	if input.interact:
		var gid := _nearest_giver(_focus())
		if gid != "" and not runner.is_running():
			start_mission(gid)
		elif online and not driving and online.games.interact(player.global_position):
			pass
		elif not driving and combat.near_lobo(player.global_position):
			combat.open_lobo()
		elif booth_ready(_focus()) and _booth_blocked() == "":
			pass                       # E is for the havaldar, see tick_wanted
		elif player.in_vehicle or nearest_vehicle(player.global_position) or not transit.try_interact():   # transit: stops and platforms
			_toggle_vehicle()
		driving = player.in_vehicle != null
	elif input.talk and driving and online != null and not sport:
		online.back_on_the_road()
	elif input.talk and not driving and online == null:
		var near := traffic.nearest_car(player.global_position, ENTER_RANGE + 0.5) if nearest_vehicle(player.global_position) == null else null
		if near:
			_talk_to_driver(near)
	if snap_now and runner.step_type() == "snap":
		take_photo()
	if driving and input.horn and not _horn_was:
		_press_horn(player.in_vehicle)
		if chase is CarChase:
			runner.honked_at((chase as CarChase).gap)
	_horn_was = input.horn
	if driving:
		_shape_steering(player.in_vehicle, delta)
		player.in_vehicle.input.copy_from(input)
	else:
		var waiting := player.input.jump     # frames can be quicker than ticks
		player.input.copy_from(input)
		player.input.jump = input.jump or waiting
	cam.in_car = driving
	cam.on_bike = driving and player.in_vehicle.is_two_wheeler()
	if driving:
		cam.lean = player.in_vehicle.lean
		cam.vehicle_cam = player.in_vehicle.get_meta("cam", player.in_vehicle.profile.camera)
		cam.speed_t = absf(player.in_vehicle.speed()) / player.in_vehicle.profile.top_speed
	cam.target = player.in_vehicle if driving else player
	if crashes.is_adi_down():
		cam.target = crashes.eye()
	combat.pre_look(input, busy or sport or online != null and crashes.is_adi_down())
	if not reel.active and not extras.busy() and not (sport and online.games.camera(delta)):
		cam.update_camera(delta, input.look)
	player.camera_yaw = cam.yaw
	combat.update(delta, input, busy or sport or no_hands or online != null and crashes.is_adi_down())
	var focus := _focus()
	_rescue_t -= delta
	if focus.y < -2.0:
		_rescue_from_sea(focus)
		focus = _focus()
	_recover_vehicles()
	tick_wanted(delta, focus)
	if booth_ready(focus) and input.interact and not busy:
		pay_booth()
	meter.update(delta, player.in_vehicle, not runner.is_running() and heat.level == 0 and online == null)
	if runner.is_running():
		deliveries.put_away()
	deliveries.update(delta, player.in_vehicle, not runner.is_running() and heat.level == 0 and online == null)
	_meter_hud()
	moments.tick(delta, focus)
	if Engine.get_process_frames() % 30 == 0:
		_tidy_borrowed(focus)
	BlockStreamer.update_focus(focus)
	_wait_for_street()
	_crowd_threats(focus)
	if cutscene.active:
		_keep_set_clear()
	crowd.update_crowd(delta, focus)
	transit.update(delta, focus)   # transit
	if runner.is_running():
		if chase:
			runner.chase_pos = chase.global_position
			if chase is CarChase and driving:
				(chase as CarChase).player_ready = true
		runner.heat_level = heat.level
		runner.gate_shut = transit.gate_shut_near(focus)
		extras.feed(focus)
		jobs.tick(focus)
		runner.tick(delta, focus, player.in_vehicle.kind if driving else "")
	elif _meter_obj:
		hud.has_objective = true
		hud.objective_pos = _job_target()
	elif not hud.has_objective or not runner.is_running():
		var g := nearest_giver_any(focus)
		hud.has_objective = not g.is_empty()
		if not g.is_empty():
			hud.objective_pos = g.pos
	_update_hud(driving, focus)
	hud.combo = {} if not chaos.active() and not chaos.drift.sliding else {"points": chaos.total() + int(chaos.drift.points), "mult": chaos.mult,
		"left": chaos.left / Chaos.HOLD, "last": "Drift  %d" % int(chaos.drift.points) if chaos.drift.points > 30.0 else chaos.last}
	hud.count_in = runner.count_in if runner.is_running() else 0.0
	input.clear_edges()
	_web_save_t += delta
	if _web_save_t > (WEB_AUTOSAVE_EVERY if OS.has_feature("web") else AUTOSAVE_EVERY) and _autosave_ok():
		_web_save_t = 0.0
		save_game()


var _snap_held := false
var _map_closed_f := -10       ## Esc that closed the map must not also open the pause menu


func _focus() -> Vector3:
	return scene_focus if scene_focus != Vector3.INF else _focus_adi()


func _focus_adi() -> Vector3:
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
	if has_node("/root/Audio"):
		get_node("/root/Audio").ui("camera_shutter")
	var names: Array = runner.step().get("targets", [])
	var got := runner.snap_taken(from, fwd, vis)
	for id in got:
		for t in names:
			if t.id == id:
				hud.toast("Got it: " + t.name, 2.0)
	if got.is_empty():
		hud.toast("Not quite. Frame it closer.", 1.5)
	return got


func _physics_process(delta: float) -> void:
	var focus := _focus()
	_landmark_tick(focus)
	var threats := []
	for v in vehicles:
		if v.linear_velocity.length() > 4.0:
			threats.append({"pos": v.global_position, "vel": v.linear_velocity, "radius": 10.0})
	if input.horn:
		threats.append({"pos": focus, "vel": Vector3.ZERO, "radius": 15.0})
	if online:
		online.add_threats(threats)
	npcs.update_npcs(delta, focus, threats)
	_run_over_people(focus)
	traffic.focus = focus
	var vf := -cam.camera.global_transform.basis.z
	traffic.view_dir = Vector3(vf.x, 0, vf.z).normalized()
	traffic.obstacles.clear()
	traffic.sirens = police.siren_list()
	traffic.sirens.append_array(extras.goons.siren_list())
	if player.in_vehicle and player.in_vehicle.siren:
		var pv := player.in_vehicle
		traffic.sirens.append({"pos": pv.global_position, "fwd": -pv.global_transform.basis.z})
	for v in vehicles:
		if v.global_position.distance_to(focus) < 80.0:
			traffic.obstacles.append({"pos": v.global_position, "vel": v.linear_velocity, "radius": 1.2})
	if player.in_vehicle == null:
		traffic.obstacles.append({"pos": player.global_position, "vel": player.velocity, "radius": 0.6})
	if chase is CarChase and (chase as CarChase).speed > 1.0:
		var cc := chase as CarChase
		traffic.sirens.append({"pos": cc.global_position, "fwd": cc.heading()})
	if chase is CarChase:
		traffic.obstacles.append({"pos": chase.global_position, "vel": Vector3.ZERO, "radius": 1.4})
	traffic.obstacles.append_array(cutscene.road_blocks)
	if online:
		online.add_obstacles(traffic.obstacles)
	transit.add_obstacles(traffic.obstacles)   # transit: queue behind buses, wait at crossings


## Anyone in the way of a moving vehicle goes down.
func _run_over_people(focus: Vector3) -> void:
	for v in vehicles:
		if v.freeze or v.global_position.distance_to(focus) > 80.0:
			continue
		var mine := v == player.in_vehicle
		var sp := v.linear_velocity.length()
		var over := combat.run_over(v, mine)
		if online and mine:
			over += online.run_over(v)
		if over > 0 and mine:
			cam.bump(clampf(sp * 0.5, 2.0, 7.0))
			if sp > Combat.KNOCK_SPEED:
				hit_stop(clampf(sp * 0.004, 0.03, 0.06))
			if has_node("/root/Audio"):
				get_node("/root/Audio").bark("hit", v.global_position + Vector3(0, 1.4, 0), 2.0)
			if sp > 5.0:
				hud.toast(SHOUTS[randi() % SHOUTS.size()], 2.0)
				meter.on_bump()


func _gather_input(_delta: float) -> void:
	if bot:
		bot.step(input)
		return
	if has_node("DriveBot") or has_node("CopsBot") or has_node("CrashFilm") or has_node("TryBot") or has_node("GunBot"):
		return                  # it sets the controls itself
	var keep_interact := input.interact
	InputSetup.read_desktop(input)
	if touch.visible:
		touch.apply(input)
	input.interact = input.interact or _touch_interact or keep_interact
	_touch_interact = false


## M (or the MAP button) opens the full map; M, Esc or CLOSE shuts it.
func _update_map_screen(delta: float) -> void:
	var m_now := Input.is_physical_key_pressed(KEY_M)
	var toggle := (m_now and not _map_held) or _touch_map
	_map_held = m_now
	_touch_map = false
	if map_screen.visible and Input.is_physical_key_pressed(KEY_ESCAPE):
		toggle = true
	if toggle and not (online != null and online.cheats.typing()) and not dialogue.is_open() and not rhythm.visible and not reel.active and not extras.busy():
		if map_screen.visible:
			map_screen.close()
			_map_closed_f = Engine.get_process_frames()
			if not cfg.is_touch() and not autoplay:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			map_screen.month = state.month()
			map_screen.hud = hud
			map_screen.online = online != null
			_feed_map_screen()
			map_screen.open()
			if has_node("/root/Audio"):
				get_node("/root/Audio").ui("open")
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if map_screen.visible:
		_feed_map_screen()
		map_screen.tick(delta)


## The city goes on while the map is open, and friends move about.
func _feed_map_screen() -> void:
	map_screen.player_pos = _focus()
	map_screen.player_yaw = hud.player_yaw
	map_screen.objective_pos = hud.objective_pos
	map_screen.has_objective = hud.has_objective
	map_screen.objective_text = hud.objective_text
	map_screen.has_waypoint = hud.has_waypoint
	map_screen.waypoint_pos = hud.waypoint_pos
	map_screen.route = hud.route
	map_screen.waypoint_route = hud.waypoint_route
	var pins: Array = hud.givers
	if moments and not moments.offer.is_empty():
		pins = pins + [{"pos": moments.offer.start, "title": "Somebody is waving", "kind": "moment"}]
	map_screen.givers = pins


# ------------------------------------------------------------------ waypoint and GPS

const ARRIVE_M := 12.0        ## the waypoint clears when Adi gets this close
const COMPASS_AHEAD := 30.0


func _on_waypoint(p: Variant) -> void:
	waypoint_nav.clear()
	hud.has_waypoint = p != null
	waypoint_marker.visible = p != null
	if p != null:
		hud.waypoint_pos = p
		waypoint_marker.global_position = Vector3(p.x, CityLayout.KERB_H, p.z)
	else:
		hud.waypoint_route = PackedVector2Array()
	_update_navigation(0.0)
	map_screen.route = hud.route
	map_screen.waypoint_route = hud.waypoint_route


## Routes follow where the HUD says Adi is (on foot, driving, in a hailed
## auto or on a bus alike).
func _update_navigation(delta: float) -> void:
	var at := hud.player_pos
	if at == Vector3.ZERO:
		at = _focus()
	var driving := player.in_vehicle != null or ride != null
	var month := state.month()
	if hud.has_waypoint and Vector2(at.x - hud.waypoint_pos.x, at.z - hud.waypoint_pos.z).length() < ARRIVE_M:
		hud.has_waypoint = false
		hud.waypoint_route = PackedVector2Array()
		map_screen.has_waypoint = false
		waypoint_marker.visible = false
		waypoint_nav.clear()
		hud.toast("Reached your waypoint.", 2.0)
	if hud.has_objective:
		nav.update(at, hud.objective_pos, driving, month, delta)
		hud.route = nav.path
	else:
		nav.clear()
		hud.route = nav.path
	var lead := nav
	if hud.has_waypoint:
		waypoint_nav.update(at, hud.waypoint_pos, driving, month, delta)
		hud.waypoint_route = waypoint_nav.path
		lead = waypoint_nav
	if hud.has_objective or hud.has_waypoint:
		hud.compass_to = lead.ahead(COMPASS_AHEAD)
		hud.compass_dist = lead.remaining()


## The driver Adi pulled out shouts after him.
func _shout_thief() -> void:
	var said: String = get_node("/root/Audio").bark("carjacked", player.global_position + Vector3(2, 1.4, 0), 2.0, 1.0)
	hud.toast(said if said != "" else VICTIM_SHOUTS[randi() % VICTIM_SHOUTS.size()], 2.5)


func _toggle_vehicle() -> void:
	if crashes.is_adi_down():
		return
	if player.in_vehicle:
		if absf(player.in_vehicle.speed()) < 3.0:
			player.exit_vehicle()
		return
	var v := nearest_vehicle(player.global_position)
	var by_hand := online == null and not autoplay
	if v and by_hand:
		var w := crashes.wreck_of(v)
		getting_in.board(v, w != null and w.driver != null)
		return
	if v:
		if crashes.claim(v):
			commit_crime(1)
			_shout_thief()
		player.enter(v)
		return
	if online and online.get_in():
		return
	if heat.level >= 2:
		var u := police.stealable(player.global_position)
		if u and by_hand:
			getting_in.board_jeep(u)
			return
		if u:
			_steal_police_jeep(u)
			return
	var c := traffic.nearest_car(player.global_position, ENTER_RANGE + 0.5)
	if c and by_hand:
		getting_in.board_car(c, true)
	elif c:
		_talk_to_driver(c)


## The street's body of a vehicle gives way to a drivable one, its driver
## still at the wheel (GettingIn deals with him).
func take_over(c: RoadTraffic.Car, u: PoliceChase.Unit) -> Vehicle:
	if u != null:
		var jeep := _add_borrowed("police_jeep", 0, police.take(u))
		jeep.stolen = true
		heat.crime(3)
		hud.toast("पुलिस की गाड़ी?! अब तो गया तू।", 3.0)
		return jeep
	_make_room()
	var kind := VehicleRoster.drive_kind(c.kind)
	if kind == VehicleRoster.LEGACY.get(c.kind, c.kind) and c.driver != null:
		return crashes._take_car(c, kind)
	var info := traffic.take(c)
	return _add_borrowed(kind, info.variant, info.xform)


func stole(v: Vehicle) -> void:
	chaos.tasks.count("take")
	v.stolen = true
	commit_crime(1)
	heat.stolen(v.get_instance_id(), v.label().to_lower())
	_shout_thief()


## Something that moves Adi about by itself is on.
func scene_running() -> bool:
	return dialogue.is_open() or rhythm.visible or reel.active or cutscene.active or extras.busy()


# ------------------------------------------------------------------ other people's vehicles

## Walk up to any car, auto or bike in traffic: its driver stops and you can
## pay to borrow it, or pull them out and take it (that's a crime).
func _talk_to_driver(c: RoadTraffic.Car) -> void:
	if online:                       # nobody haggles here
		_swap_into(c, true)
		_shout_thief()
		return
	traffic.hold(c, 60.0)
	var role := VehicleRoster.role(c.kind)
	var who: Array = DRIVER.get(role, DRIVER.car)
	var fee: int = BORROW_FEE.get(role, 200)
	var ids: Array[String] = []
	var choices: Array = []
	if state.money >= fee:
		ids.append("pay")
		choices.append({"text": "Pay ₹%d to borrow it" % fee})
	var hail_to := Vector3.ZERO
	if role in ["auto", "taxi"] and hud.has_objective:
		hail_to = hud.objective_pos
		var est := Fares.for_game_m(role, player.global_position.distance_to(hail_to) * 1.3)
		if state.money >= est:
			ids.append("hail")
			choices.append({"text": "Meter down: take me to the marker (about ₹%d)" % est})
	ids.append("take")
	choices.append({"text": "Get out. I'm taking it."})
	ids.append("leave")
	choices.append({"text": "Never mind"})
	dialogue.open({"lines": [[who[0], who[1]]], "choices": choices})
	_dialog_cb = func(choice: int) -> void:
		var pick: String = ids[choice] if choice >= 0 and choice < ids.size() else "leave"
		match pick:
			"pay":
				state.money -= fee
				if autoplay:
					_swap_into(c, false)
				else:
					getting_in.board_car(c, false)
				hud.toast("ठीक है, पर गाड़ी वापस लाना! (−₹%d)" % fee, 2.5)
			"hail":
				var km := Fares.real_km(player.global_position.distance_to(hail_to))
				if km < 1.2 and _hail_rng.randf() < 0.5:
					hud.toast("इतना पास? पैदल जाओ भाई!", 2.5)
					traffic.release(c)
				else:
					_start_ride(c, hail_to)
			"take":
				if not autoplay:
					getting_in.board_car(c, true)
					return
				commit_crime(1)
				_swap_into(c, true)
				heat.stolen(player.in_vehicle.get_instance_id(), player.in_vehicle.label().to_lower())
				_shout_thief()
			_:
				traffic.release(c)


## The traffic body leaves the road and a drivable Vehicle takes its place
## in the same frame, already moving at its speed.
func _swap_into(c: RoadTraffic.Car, stolen: bool) -> void:
	var info := traffic.take(c)
	var kind := VehicleRoster.drive_kind(info.kind)
	var v := _add_borrowed(kind, info.variant, info.xform)
	v.stolen = stolen
	player.enter(v)


func _add_borrowed(kind: String, mesh_variant: int, xf: Transform3D) -> Vehicle:
	_make_room()
	var v := Vehicle.create(kind, mesh_variant)
	v.borrowed = true
	add_child(v)
	v.place(xf.origin, -xf.basis.z)
	v.crashed.connect(_on_vehicle_crashed.bind(v))
	v.tipped.connect(_on_vehicle_tipped.bind(v))
	crashes.watch(v)
	vehicles.append(v)
	return v


func _make_room() -> void:
	var old := vehicles.filter(func(x): return x.borrowed and x != player.in_vehicle)
	if old.size() >= MAX_BORROWED:
		_drop_vehicle(old[0])


func _drop_vehicle(v: Vehicle) -> void:
	vehicles.erase(v)
	v.queue_free()


## Borrowed vehicles left far behind go back to the city.
func _tidy_borrowed(focus: Vector3) -> void:
	for v in vehicles.duplicate():
		if v.borrowed and v != player.in_vehicle and v.global_position.distance_to(focus) > 220.0:
			_drop_vehicle(v)


func _steal_police_jeep(u: PoliceChase.Unit) -> void:
	var xf := police.take(u)
	var v := _add_borrowed("police_jeep", 0, xf)
	v.stolen = true
	player.enter(v)
	heat.crime(3)
	hud.toast("पुलिस की गाड़ी?! अब तो गया तू।", 3.0)


## Steering feel per vehicle: a press ramps to full lock at the profile's
## rate (quicker back to centre), and lane assist eases the wheel toward the
## road's heading while the thumb is near centre.
func _shape_steering(v: Vehicle, delta: float) -> void:
	var want := input.steer
	_steer = v.ramp_steer(_steer, want, delta)
	var out := _steer
	if v.profile.lane_assist and absf(want) < 0.15 and absf(v.speed()) > 4.0:
		out = clampf(out + _lane_nudge(v), -1.0, 1.0)
	input.steer = out


func _lane_nudge(v: Vehicle) -> float:
	var r := MapData.get_map().nearest_road(v.global_position, 12.0)
	if r.is_empty():
		return 0.0
	var fwd := -v.global_transform.basis.z
	fwd.y = 0.0
	var dir: Vector3 = r.dir if fwd.dot(r.dir) >= 0.0 else -r.dir
	var ang := fwd.normalized().signed_angle_to(dir, Vector3.UP)
	if absf(ang) > 0.6:
		return 0.0                 # turning a corner on purpose
	return -clampf(ang * 1.5, -0.35, 0.35)


## Tap the horn: a honk (its own sound per vehicle), or on the police jeep
## the siren on/off. Leaning on it makes the street glare back.
func _press_horn(v: Vehicle) -> void:
	if v.profile.siren:
		v.toggle_siren()
		hud.toast("Siren on. Traffic edges over." if v.siren else "Siren off.", 1.5)
		return
	v.honk()
	var now := Time.get_ticks_msec() / 1000.0
	_horn_times.append(now)
	while not _horn_times.is_empty() and now - _horn_times[0] > 4.0:
		_horn_times.pop_front()
	if _horn_times.size() >= 6:
		_horn_times.clear()
		hud.toast(["क्या बजा रहा है? बंद कर!", "Horn not OK please, bhai.", "कान फट जाएंगे, यार!"][randi() % 3], 2.0)


# ------------------------------------------------------------------ rides and fares

func _start_ride(c: RoadTraffic.Car, to: Vector3) -> void:
	var info := traffic.take(c)
	ride = HailedRide.new()
	ride.traffic = traffic
	add_child(ride)
	ride.setup(info.kind, info.variant, info.xform, to, state.month())
	ride.arrived.connect(_on_ride_arrived)
	player.visible = false
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	player.settle()
	player.velocity = Vector3.ZERO
	hud.toast(["चलो, मीटर डाउन।", "बैठो। रास्ता मुझे पता है।"][_hail_rng.randi() % 2], 2.5)


## While riding in the back: the camera follows the ride, E skips to the end.
func _ride_tick() -> void:
	var delta := get_process_delta_time()
	var rp := ride.position_now()
	player.global_position = rp + Vector3(0, 0.3, 0)
	if input.interact and not dialogue.is_open():
		ride.skip()
		input.clear_edges()
		return
	cam.in_car = true
	cam.on_bike = false
	cam.target = ride.body
	cam.update_camera(delta, input.look)
	BlockStreamer.update_focus(rp)
	_crowd_threats(rp)
	crowd.update_crowd(delta, rp)
	traffic.focus = rp
	tick_wanted(delta, rp, true)
	if runner.is_running():
		runner.tick(delta, rp, "")
	hud.meter_text = "METER  ₹%d  ·  %.1f km" % [ride.fare(), Fares.real_km(ride.meter_m)]
	hud.prompt = "E  ·  Skip the ride (₹%d)" % ride.fare(ride.meter_m + ride.remaining()) if not cfg.is_touch() else ""
	if touch.enter_label != "SKIP" or not touch.can_enter:
		touch.can_enter = true
		touch.enter_label = "SKIP"
		touch.queue_redraw()
	hud.player_pos = rp
	hud.camera_yaw = cam.yaw
	input.clear_edges()


func _on_ride_arrived(fare: int) -> void:
	var r := ride
	ride = null
	var paid := mini(fare, state.money)
	state.money -= paid
	var at := Places._street_point(MapData.get_map(), r.position_now())
	r.queue_free()
	player.set_physics_process(true)
	player.visible = true
	player.collision_layer = 16
	player.collision_mask = 1 | 2 | 8 | 32
	_teleport(at)
	hud.meter_text = ""
	hud.toast("Paid the meter: ₹%d%s" % [paid, "" if paid == fare else " (all you had)"], 3.0)


func _on_fare_paid(fare: int, tip: int) -> void:
	state.money += fare + tip
	hud.toast("Fare ₹%d%s" % [fare, "  + tip ₹%d" % tip if tip > 0 else "  (no tip, bumpy ride)"], 3.0)


func _job_target() -> Vector3:
	if deliveries.active:
		return deliveries.dest
	return meter.target if meter.state == MeterDown.State.PICKUP else meter.dest


## Meter Down borrows the objective card and compass while no mission runs.
func _meter_hud() -> void:
	if not runner.is_running():
		hud.meter_text = meter.meter_text()
	if runner.is_running():
		_meter_obj = false
		return
	if meter.state == MeterDown.State.PICKUP or meter.state == MeterDown.State.RIDE or deliveries.active:
		_meter_obj = true
		hud.objective_text = deliveries.objective_text() if deliveries.active else meter.objective_text()
		var to := _job_target()
		objective_marker.visible = true
		objective_marker.global_position = Vector3(to.x, CityLayout.KERB_H, to.z)
	elif _meter_obj:
		_meter_obj = false
		hud.objective_text = ""
		objective_marker.visible = false


# ------------------------------------------------------------------ wanted level

func _on_heat_changed(level: int) -> void:
	police.set_level(level)
	if level == 0 and heat.gave_up:
		hud.toast(_getaway_line(), 2.5)


## Adi did something. If a cop saw it they come at once; if only people on
## the street did, one of them phones it in some seconds later; if nobody
## did, nothing happens. `heard` is how far off it was noticed, m.
func commit_crime(level: int, cap := Heat.STREET_MAX, heard := 22.0) -> void:
	if online:
		return                      # no police between friends
	var at := _focus()
	_note_ride()
	if police.seen or heat.tip > 0.0 or booths.watching(at) or police.units.any(func(u: PoliceChase.Unit) -> bool:
			return not u.leaving and u.body.global_position.distance_to(at) < 25.0):
		heat.crime(level, cap)
		return
	var people := crowd.count_near(at, heard)
	for n in npcs.npcs:
		if n.visible and n.global_position.distance_to(at) < heard:
			people += 1
	if people == 0:
		return
	if heat.call_t <= 0.0:
		hud.toast("Somebody saw that. They're calling the police.", 2.5)
	heat.report(level, at, 3.0 if level >= 4 else clampf(8.0 - people * 0.2, 4.0, 8.0))


## Only a cop he drove into, not one who drove into him or stood in his way.
func _rammed_them(v: Vehicle, other: Node) -> bool:
	var to: Vector3 = (other as Node3D).global_position - v.global_position
	to.y = 0.0
	to = to.normalized()
	var theirs := Vector3.ZERO
	if other is Vehicle:
		theirs = (other as Vehicle)._hit_v
	for u: PoliceChase.Unit in police.units:
		if u.body == other:
			theirs = u.heading * u.speed
	var mine := v._hit_v.dot(to)
	return mine > 5.0 and mine > -theirs.dot(to) + 1.0


func _note_ride() -> void:
	var v := player.in_vehicle
	if transit.riding() or ride != null:
		heat.ride = -1
		heat.ride_name = "in a ride"
	else:
		heat.ride = v.get_instance_id() if v else 0
		heat.ride_name = v.label().to_lower() if v else "on foot"


## Every frame, whatever he is riding: what the police can see and know.
## `carried`: he sits in the back of something, out of sight.
func tick_wanted(delta: float, at: Vector3, carried := false) -> void:
	var v := player.in_vehicle
	police.target = at
	police.target_speed = absf(v.speed()) if v else Vector3(player.velocity.x, 0, player.velocity.z).length()
	police.target_len = v.profile.box.z if v else 1.0
	police.target_top = v.profile.top_speed if v else 0.0
	police.on_foot = v == null and not carried
	police.blind = carried
	police.view_dir = traffic.view_dir
	booths.update(delta, at)
	_note_ride()
	_crowd_t -= delta
	if heat.level == 0:
		_in_crowd = false
	elif _crowd_t <= 0.0:
		_crowd_t = 0.25
		_in_crowd = police.on_foot and not police.seen and police.target_speed < 2.8 and _company(at) >= CROWD_HIDES
	police.hidden = _in_crowd
	var knew := heat.known
	heat.tick(delta, police.seen, at, _in_crowd or carried)
	if knew and not heat.known and heat.level > 0 and heat.wanted_name != "":
		hud.toast("They're looking for " + _description() + ". Not you.", 2.5)


const CROWD_HIDES := 3             ## people close by that make him one of many


func _company(at: Vector3) -> int:
	var n := crowd.count_near(at, 5.0)
	for p in npcs.npcs:
		if p.visible and p.global_position.distance_to(at) < 5.0:
			n += 1
	return n


## "a scooter", "someone on foot": what the police were told.
func _description() -> String:
	if heat.wanted_ride == 0:
		return "someone on foot"
	return ("an " if heat.wanted_name.substr(0, 1) in "aeiou" else "a ") + heat.wanted_name


func _getaway_line() -> String:
	if _in_crowd:
		return "They walked right past you. Chill."
	if police.blind:
		return "Next station: freedom. Lost them."
	if not heat.known:
		return "They're still looking for " + _description() + ". Chill."
	return "Lost them. Chill."


## At a chowki with the police after him, but not on his heels.
func booth_ready(at: Vector3) -> bool:
	return heat.level > 0 and not dialogue.is_open() and booths.in_reach(at) and police.target_speed < 3.0


func _booth_blocked() -> String:
	if police.seen:
		return "The chowki: not while they can see you"
	if heat.no_bribe() and not (state.flags.has("met_lobo") or runner.has_flag("met_lobo")):
		return "The chowki: no chai-paani for a shooting"
	if state.money < heat.booth_price():
		return "The chowki: chai-paani is ₹%d" % heat.booth_price()
	return ""


func _booth_prompt() -> String:
	var no := _booth_blocked()
	if no != "":
		return no
	return "E  ·  %s ₹%d, and they forget you" % ["Ring Pinto from the chowki:" if heat.no_bribe() else "Chai-paani", heat.booth_price()]


func pay_booth() -> void:
	if _booth_blocked() != "":
		return
	var fee := heat.booth_price()
	state.money -= fee
	if heat.no_bribe():
		state.flags["salvi_ledger"] = true
	booths.cop.set_state("wave")
	get_tree().create_timer(2.0).timeout.connect(func() -> void: booths.cop.set_state("loco"))
	if has_node("/root/Audio"):
		get_node("/root/Audio").bark("cop_bribe", booths.cop.global_position + Vector3(0, 1.5, 0), 0.5)
	heat.clear()
	hud.toast("Chai-paani paid (−₹%d). Nobody saw anything." % fee, 3.0)


func _wanted_hud(focus: Vector3) -> void:
	hud.heat_mode = heat.mode
	hud.hold = 0.0 if dialogue.is_open() else police.hold
	hud.call_left = heat.call_t
	hud.heat_note = ""
	hud.cops.clear()
	hud.booths = []
	if heat.level == 0:
		return
	hud.search_at = heat.center
	hud.search_r = heat.radius()
	for s: Transform3D in PoliceBooths.spots():
		hud.booths.append(s.origin)
	for w: Array in police._watchers():
		hud.cops.append({"pos": w[0], "fwd": w[1], "reach": w[2]})
	if heat.mode == Heat.Mode.CHASE:
		hud.heat_note = "THEY SEE YOU" if police.seen else "THEY'RE COMING"
		return
	var left := ceili(heat.seconds_left(focus, police.hidden or police.blind))
	var how := "LOST SIGHT"
	if police.hidden:
		how = "LOST IN THE CROWD"
	elif police.blind:
		how = "OUT OF SIGHT"
	elif not heat.known:
		how = "WRONG " + ("GUY" if heat.wanted_ride == 0 else "RIDE")
	elif heat.in_circle(focus):
		how = "LEAVE THE CIRCLE"
	hud.heat_note = "%s  ·  %d s" % [how, left]


## Everything a jeep has to steer round.
func _movers(focus: Vector3) -> Array:
	var out := []
	for c in traffic.cars:
		if c.body.visible and not c.parked and c.at.distance_to(focus) < 200.0:
			out.append({"pos": c.at, "fwd": c.fwd, "speed": c.speed, "hw": c.shape.size.x * 0.5, "hl": c.shape.size.z * 0.5})
	for b: BusService.Bus in transit.buses.buses:
		if b.near:
			out.append({"pos": b.xf.origin, "fwd": -b.xf.basis.z, "speed": b.speed, "hw": 1.3, "hl": 5.6})
	for v in vehicles:
		if v != player.in_vehicle and v.global_position.distance_to(focus) < 200.0:
			out.append({"pos": v.global_position, "fwd": -v.global_basis.z, "speed": v.speed(), "hw": v.profile.box.x * 0.5, "hl": v.profile.box.z * 0.5})
	return out


## A jeep pulled up while Adi was stopped: pay chai-paani or spend the night
## in the thana. Never a game over.
func _on_caught() -> void:
	if dialogue.is_open() or heat.level == 0 or combat.fight_on:
		return
	if heat.no_bribe():
		_caught_armed()
		return
	var fine := heat.bribe()
	var ids: Array[String] = []
	var choices: Array = []
	if state.money >= fine:
		ids.append("pay")
		choices.append({"text": "Pay ₹%d chai-paani" % fine})
	ids.append("thana")
	choices.append({"text": "Night in the thana"})
	ids.append("run")
	choices.append({"text": "भाग! Run for it"})
	var lines := [["Havaldar", "बस! बहुत भाग लिया। गाड़ी साइड में लगा।"],
		["Havaldar", "₹%d दे, या थाने में रात गुज़ार। बोल?" % fine]]
	dialogue.open({"lines": lines, "choices": choices})
	_dialog_cb = func(choice: int) -> void:
		var pick: String = ids[choice] if choice >= 0 and choice < ids.size() else "thana"
		if pick == "pay":
			state.money -= fine
			heat.clear()
			hud.toast("Chai-paani paid (−₹%d). Havaldar waves you on." % fine, 3.0)
		elif pick == "run":
			police.stun(3.5)
			heat.crime(mini(heat.level + 1, Heat.STREET_MAX))
			hud.toast("अबे! पकड़ो उसे! You have a head start. Go.", 2.5)
		else:
			_night_in_thana()


## Caught after a shooting: no chai-paani for that. Pinto can make it go
## away for a lot of money (it goes in Inspector Salvi's ledger); otherwise
## the guns go to the evidence room, 10% of the cash goes with them, and
## Adi sleeps in the thana.
func _caught_armed() -> void:
	var price := heat.pinto_price()
	var ids: Array[String] = []
	var choices: Array = []
	if (state.flags.has("met_lobo") or runner.has_flag("met_lobo")) and state.money >= price:
		ids.append("pinto")
		choices.append({"text": "Call Pinto (₹%d)" % price})
	ids.append("thana")
	choices.append({"text": "Hands up"})
	dialogue.open({"lines": [["Inspector", "हाथ ऊपर! बंदूक नीचे! एक भी हरकत की तो..."],
		["Inspector", "Firing in my area? This is not a chai-paani matter, hero."]], "choices": choices})
	_dialog_cb = func(choice: int) -> void:
		var pick: String = ids[choice] if choice >= 0 and choice < ids.size() else "thana"
		if pick == "pinto":
			state.money -= price
			heat.clear()
			state.flags["salvi_ledger"] = true
			hud.toast("Pinto made a call (−₹%d). The inspector suddenly remembers another case." % price, 4.0)
		else:
			var fine := state.money / 10
			state.money -= fine
			var had := combat.confiscate()
			_night_in_thana()
			if had:
				hud.toast("The guns went into the evidence room, and ₹%d with them." % fine, 4.0)


## Adi's health hit zero: Seva Hospital. A bill, no game over. Outside a
## mission the guns are gone too; inside one, Pinto's doctor keeps quiet.
func _on_player_down() -> void:
	if online:
		online.go_down()
		return
	var in_mission := runner.is_running()
	var keep := combat.arsenal.to_dict() if in_mission else {}
	var v := player.in_vehicle
	if v:
		player.exit_vehicle()
	var stay := combat.hospital_stay()
	if in_mission:
		combat.arsenal.load_dict(keep)
		for g in combat.arsenal.owned:
			combat.arsenal.add_ammo(g, int(WeaponDefs.get_def(g).ammo_pack))
	heat.clear()
	state.day += 1
	_teleport(stay.pos)
	if in_mission:
		_woke_elsewhere = true
		runner.fail_now("Adi woke up in Seva Hospital.")
		_woke_elsewhere = false
	hud.toast("Seva Hospital. Stitches, a lecture, a bill of ₹%d.%s" % [stay.bill,
		" The guns are gone." if stay.lost_guns and not in_mission else ""], 5.0)
	save_game()


## The running mission is off: clear its objective, runner and goons, give
## back what Adi paid in it, and put the givers back on the street so it can
## be started again.
func _drop_mission(reason: String) -> void:
	_failed_reason = reason
	state.money += _paid_in_mission
	_paid_in_mission = 0
	_owed = 0
	runner.abort()
	jobs.clear()
	extras.clear()
	_strike_set()
	combat.end_fight(false)
	combat.release_heat()
	combat.clear_targets()
	if chase:
		chase.queue_free()
		chase = null
	hud.objective_text = ""
	hud.has_objective = false
	hud.timer = -1.0
	objective_marker.visible = false
	touch.snap_mode = false
	_refresh_givers()


func _night_in_thana() -> void:
	var v := player.in_vehicle
	if v:
		player.exit_vehicle()
		if v.borrowed:
			_drop_vehicle(v)
	heat.clear()
	if runner.is_running():
		_drop_mission("You spent the night in the thana.")
	state.day += 1
	_teleport(Places.pos("thana"))
	hud.toast("Morning. Thana steps, no phone charge, and Aai has heard. Everyone has heard.", 5.0)
	save_game()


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
	hud.heat = heat.level
	hud.heat_cool = heat.cooling()
	_wanted_hud(focus)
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
	var talk := false
	if not dialogue.is_open() and not rhythm.visible and not getting_in.active():
		var gid := _nearest_giver(focus) if not runner.is_running() else ""
		if gid != "":
			var title: String = "ZipZap orders" if gid == "zipzap" else (str(moments.offer.title) if gid == "moment" else str((StreetJobs.entry(gid) if gid.begins_with("job_") else MissionDefs.by_id(gid)).title))
			prompt = "E  ·  Start: " + title
			if gid.begins_with("job_") and StreetJobs.refuses(gid, player.in_vehicle) != "":
				prompt = "%s  ·  %s" % [title, StreetJobs.refuses(gid, player.in_vehicle)]
			can = true
			label = "START"
		elif booth_ready(focus) and (_booth_blocked() == "" or not driving and nearest_vehicle(player.global_position) == null):
			prompt = _booth_prompt()
			can = true
			label = "PAY"
		elif driving:
			if online and online.jammed():
				prompt = "T  ·  Back on the road"
			else:
				prompt = "E  ·  Get off" if absf(player.in_vehicle.speed()) < 3.0 and not (online and online.games.mine() != null) else ""
		else:
			var v := nearest_vehicle(player.global_position)
			var c := traffic.nearest_car(player.global_position, ENTER_RANGE + 0.5) if v == null else null
			if online and online.games.mine() != null:
				prompt = ""
			elif online and online.games.prompt(player.global_position) != "":
				prompt = online.games.prompt(player.global_position)
				can = true
				label = "PLAY"
			elif combat.near_lobo(player.global_position):
				prompt = "E  ·  Talk to Lobo"
				can = true
				label = "TALK"
			elif v:
				prompt = "E  ·  Get in: " + v.label() if not v.is_two_wheeler() else "E  ·  Get on: " + v.label()
				can = true
			elif online and online.get_in_prompt(player.global_position) != "":
				prompt = online.get_in_prompt(player.global_position)
				can = true
			elif heat.level >= 2 and police.stealable(player.global_position):
				prompt = "E  ·  Steal the police jeep"
				can = true
				label = "STEAL"
			elif c:
				prompt = "E  ·  Take the %s      T  ·  Talk to the driver" % c.kind_name() if online == null else "E  ·  Take it"
				can = true
				label = "TAKE"
				talk = online == null
			elif transit.prompt != "":   # transit: at a stop or on a platform
				prompt = transit.prompt
				can = true
				label = transit.prompt_label
		if runner.step_type() == "snap":
			prompt = "C  ·  Take photo" if prompt == "" else prompt
	hud.prompt = prompt if not cfg.is_touch() else ""
	var mode := "car" if driving else "foot"
	var buttons: bool = combat.arsenal.has_any() or online != null and online.games.mine() is FootballMatch      # to shoot and pass
	if touch.armed != buttons:
		touch.armed = buttons
		touch.queue_redraw()
	if touch.can_talk != talk:
		touch.can_talk = talk
		touch.queue_redraw()
	if touch.mode != mode or touch.can_enter != can or touch.enter_label != label:
		touch.mode = mode
		touch.can_enter = can
		touch.enter_label = label
		touch.queue_redraw()
	if OS.is_debug_build() and not autoplay:
		hud.debug_text = "%d fps  %d draws  %dk tris" % [Engine.get_frames_per_second(), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) / 1000]


func _on_window_resized() -> void:
	cfg.apply_graphics(get_viewport())
	if sun:
		sun.directional_shadow_max_distance = cfg.shadow_distance


func _unhandled_input(event: InputEvent) -> void:
	if pause_menu == null or cfg.is_touch() or autoplay:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if not map_screen.visible and Engine.get_process_frames() > _map_closed_f + 2:
			_open_pause()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not map_screen.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED     # clicked back into the window


var _mouse_was_captured := false


func _web_tick(delta: float) -> void:
	# the browser keeps Esc for itself to free the mouse, so the game never
	# sees the key: a freed mouse opens the pause menu instead
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _mouse_was_captured and not captured and not get_tree().paused and not map_screen.visible \
			and not dialogue.is_open() and not autoplay:
		_open_pause()
	_mouse_was_captured = captured


func _autosave_ok() -> bool:
	return state != null and player != null and not runner.is_running() and not extras.busy() \
		and not cutscene.active


## Finished missions and the street jobs, for the pause menu:
## [{id, title, stars, best}].
func _mission_log() -> Array:
	var out := []
	for id in state.completed:
		var m := MissionDefs.by_id(id)
		if not m.is_empty():
			out.append(_log_line(id, m.title))
	for j in StreetJobs.open_now(state):
		var line := _log_line(j.id, j.title)
		line["job"] = true
		out.append(line)
	return out


func _log_line(id: String, title: String) -> Dictionary:
	var r: Dictionary = state.records.get(id, {})
	var best := ""
	if r.has("points"):
		best = "%d points" % r.points
	elif r.has("time"):
		best = MissionScore.clock_text(r.time)
	return {"id": id, "title": title, "stars": int(r.get("stars", 0)), "best": best}


const RADIO_LINES := {"cut": "A jeep is coming round the front", "block": "Roadblock ahead! There's a gap"}


## Their wireless: Adi hears what they are up to in time to do something else.
func _on_police_radio(what: String) -> void:
	var said := ""
	if has_node("/root/Audio"):
		said = get_node("/root/Audio").bark("cop_radio_" + what, _focus() + Vector3(0, 1.6, 0), 3.0)
	if RADIO_LINES.has(what):
		hud.toast(RADIO_LINES[what] if said == "" else "%s  (%s)" % [said, RADIO_LINES[what]], 3.0)


func _on_combo(points: int) -> void:
	var s := Chaos.shout_for(points)
	if s.is_empty():
		return
	hud.toast("%s  %d points" % [s[1], points], 2.0)
	if s[2] and has_node("/root/Audio"):
		get_node("/root/Audio").bark("cheer", _focus() + Vector3(0, 1.6, 0) + cam.global_basis.x * 4.0, 4.0)
	MissionScore.keep(state.records, "combo", 0, 0.0, points)


func _on_task_done(text: String, pay: int, next: String) -> void:
	state.money += pay
	hud.toast("%s: done, +₹%d.  Next: %s" % [text, pay, next], 4.5)


func _open_pause() -> void:
	pause_menu.mission = str(runner.mission.get("title", ""))
	pause_menu.missions = _mission_log()
	pause_menu.tasks = chaos.tasks.slots if chaos.tasks.enabled else []
	pause_menu.can_restart = not runner.mission.has("moment")
	pause_menu.open()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("web") and _autosave_ok():
		save_game()
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if state and player:
			save_game()


## Out of the Online room, back to the choice of modes.
func _to_title(why := "") -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().paused = false
	if online:
		online.link.leave()
	TitleScreen.news = why
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred("res://scenes/title.tscn")


func quit_game(code := 0) -> void:
	_quitting = true
	get_tree().quit(code)


## The ground taken by the drivable vehicles near Adi, parked or moving.
static func vehicle_solids(list: Array, focus: Vector3) -> Array:
	var out: Array = []
	for v: Vehicle in list:
		if not is_instance_valid(v) or v.global_position.distance_to(focus) > 80.0:
			continue
		var side := v.global_transform.basis.x
		var ahead := v.global_transform.basis.z
		side.y = 0.0
		ahead.y = 0.0
		out.append({"pos": v.global_position, "side": side.normalized(), "ahead": ahead.normalized(),
			"half": Vector2(v.profile.box.x, v.profile.box.z) * 0.5})
	return out


## Moving vehicles near Adi that pedestrians should step away from.
func _crowd_threats(focus: Vector3) -> void:
	var t: Array = []
	for v: Vehicle in vehicles:
		if is_instance_valid(v) and v.linear_velocity.length() > 2.0 and v.global_position.distance_to(focus) < 80.0:
			t.append({"pos": v.global_position, "vel": v.linear_velocity})
	if police:
		var chased := police.units.size() + extras.goons.units.size() > 0 or heat.level > 0
		police.movers = _movers(focus) if chased else []
		extras.goons.movers = police.movers
		for u: PoliceChase.Unit in police.units + extras.goons.units:
			if is_instance_valid(u.body) and u.speed > 2.0:
				t.append({"pos": u.body.global_position, "vel": u.heading * u.speed})
	if traffic:
		for c in traffic.cars:
			if c.speed > 2.0 and is_instance_valid(c.body) and c.body.visible:
				var cp := c.body.global_position
				if cp.distance_to(focus) < 45.0:
					t.append({"pos": cp, "vel": traffic._fwd(c) * c.speed, "in_lane": true})
	crowd.threats = t
	crowd.solids = vehicle_solids(vehicles, focus)
	npcs.solids = crowd.solids
	crowd.adi_on_foot = player.in_vehicle == null and transit.ride.is_empty()


## Landmarks follow the focus; arriving at one shows its (invented) name.
func _landmark_tick(focus: Vector3) -> void:
	if landmarks == null:
		return
	landmarks.focus = focus
	reel_site.update_focus(focus)
	landmarks.camera = cam.camera if cam != null else null
	var near := Landmarks.nearest(focus, 60.0)
	var id: String = near.get("id", "")
	if id != _landmark_here:
		_landmark_here = id
		if id != "" and String(near.name) != "" and hud != null:
			hud.toast(String(near.name), 3.0)
