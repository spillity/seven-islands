class_name StoryPlay
extends Node
## The parts of a mission that happen while Adi is doing something: talk over
## a ride ("banter"), things that spill ("load"), Pinto's cars ("pursuit"),
## following somebody ("tail"), the hands-on games ("sneak", "serve", "haul")
## and the parades. GameWorld owns one and tells it when a step starts.

const GAMES := ["sneak", "serve", "haul"]
const GOON_CAR := "patthar"

var world: Node3D
var runner: MissionRunner
var banter: Banter
var game: MiniGame
var goons: PoliceChase
var parade: ParadeStage
var autoplay := false
var shoves := 0                   ## times Pinto's cars have hit him in this step
var _load := {}                   ## the load being carried, to grade on arrival
var _spill := 0.0
var _said_for := {}


func setup(w: Node3D, ui: CanvasLayer) -> void:
	name = "StoryPlay"
	world = w
	runner = w.runner
	banter = Banter.new()
	ui.add_child(banter)
	goons = PoliceChase.new()
	goons.car = GOON_CAR
	goons.ram = true
	goons.month = w.state.month()
	goons.target = w.state.player_pos
	w.add_child(goons)
	goons.name = "Goons"
	goons.caught.connect(func() -> void: runner.fail_now(runner.step().get("boxed", "They boxed you in. Keep moving.")))
	goons.rammed.connect(_on_rammed)
	runner.said.connect(func(line: Array) -> void: banter.cut_in(line))


## A shove from one of Pinto's cars: knocks him off his line and shakes what
## he carries, but never stops him dead.
func _on_rammed(dir: Vector3) -> void:
	var v: Vehicle = world.player.in_vehicle
	if v == null:
		return
	shoves += 1
	var side := v.global_basis.x * (1.0 if v.global_basis.x.dot(dir) >= 0.0 else -1.0)
	v.linear_velocity += (dir * 0.6 + side * 0.9)   # the hit itself does the rest (Crashes)
	v.angular_velocity.y += (0.25 if shoves % 2 == 0 else -0.25)
	world.cam.bump(6.0)
	runner.jolt(3.0)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.sfx("crash_light", null, 0.0)


func busy() -> bool:
	return game != null or parade != null


# ------------------------------------------------------------------ steps

func on_step(s: Dictionary) -> void:
	_grade_load()
	_load = s.get("load", {})
	shoves = 0
	_spill = 0.0
	if s.type in ["talk", "cutscene"]:
		banter.stop()
	elif s.has("banter") and not s.has("parade") and _said_for != s:
		banter.play(s.banter)      # once: not again when the step is retried
	_said_for = s
	goons.set_level(int(s.get("pursuit", 0)))
	if s.has("bring"):
		_bring(s.bring, s.pos)
	if s.type == "tail":
		_start_tail(s)
	elif s.type in GAMES:
		_open_game(s)
	elif s.type == "rhythm" and s.has("parade"):
		_open_parade(s)
	if s.type not in ["tail", "stall"] and not s.has("load"):
		world.hud.gauge = {}
	if s.type != "stall" and world.hud.meter_text.begins_with("DELAY"):
		world.hud.meter_text = ""


## Before every runner.tick.
func feed(focus: Vector3) -> void:
	var v: Vehicle = world.player.in_vehicle
	runner.velocity = v.linear_velocity if v else world.player.velocity
	goons.target = focus
	goons.target_len = v.profile.box.z if v else 1.0
	goons.target_speed = Vector2(runner.velocity.x, runner.velocity.z).length()
	goons.view_dir = world.traffic.view_dir
	if world.chase is TailTarget:
		runner.watched = (world.chase as TailTarget).watching
	var s := runner.step()
	var hud: GameHud = world.hud
	banter.lift = 104.0 if hud.prompt != "" else 0.0
	if not _load.is_empty():
		_spill = runner.spill
		hud.gauge = {"label": _load.get("meter", "SPILLED"), "value": runner.spill}
	elif s.get("type", "") in ["tail", "stall"]:
		hud.gauge = {"label": "SUSPICION", "value": runner.suspicion}
	if s.get("type", "") == "stall":
		hud.meter_text = "DELAY  %d of %d min" % [int(runner.clock), int(s.minutes)]


## A mission ended or was dropped.
func clear() -> void:
	banter.stop()
	goons.set_level(0)
	_load = {}
	world.hud.gauge = {}
	if world.hud.meter_text.begins_with("DELAY"):
		world.hud.meter_text = ""
	_close_game()
	_close_parade()


## The last thing carried got there: say how much of it did.
func _grade_load() -> void:
	if _load.is_empty() or runner.state != MissionRunner.State.RUNNING:
		return
	var left := int(round((1.0 - clampf(_spill, 0.0, 1.0)) * 100.0))
	var tip := int(float(_load.get("tip", 60)) * left / 100.0)
	world.state.money += tip
	world.hud.toast("%d%% of the %s made it.  Tip ₹%d" % [left, _load.get("name", "load"), tip], 3.0)


func _start_tail(s: Dictionary) -> void:
	world._drop_chase()
	var npc := TailTarget.new()
	world.chase = npc
	npc.setup(s.path, s.get("who", "Red File Man"), world.player)
	world.add_child(npc)
	npc.reached_end.connect(func() -> void: runner.chase_at_end = true)
	runner.chase_pos = s.path[0]
	var to: Vector3 = s.path[0] - world.adi_spot()
	if world.player.in_vehicle == null and to.length() > 1.0:
		world.cam.yaw = atan2(-to.x, -to.z)
		world.cam.snap()


## The vehicle a step needs is waiting at the kerb when none is near.
func _bring(kind: String, near: Vector3) -> void:
	if world.player.in_vehicle and world.player.in_vehicle.kind == kind:
		return
	for v: Vehicle in world.vehicles:
		if v.kind == kind and v.global_position.distance_to(near) < 14.0:
			return
	var lane: Array = Places.lane_near(near)
	world.traffic.clear_around(lane[0], 9.0)
	world._add_borrowed(kind, 0, Transform3D(Basis.looking_at(lane[1], Vector3.UP), lane[0] + Vector3(0, 0.3, 0)))


# ------------------------------------------------------------------ hands-on games

func _get_off() -> void:
	if world.player.in_vehicle:
		var v: Vehicle = world.player.in_vehicle
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		world.player.exit_vehicle()


func _hide_play(hidden: bool) -> void:
	world.player.visible = not hidden
	world.hud.visible = not hidden
	world.touch.visible = world.cfg.is_touch() and not hidden
	world.combat.hud.visible = not hidden
	if hidden:
		world.objective_marker.visible = false
	else:
		world.cam.camera.current = true
		world.crowd.keep_out = []


func _open_game(s: Dictionary) -> void:
	_close_game()
	_get_off()
	_hide_play(true)
	var home: Transform3D = world.reel_mark(s.get("pos", world.adi_spot()))
	world.clear_set(home.origin)
	world.crowd.keep_out = [[home.origin, 4.5], [home * Vector3(0, 0, -4.0), 2.5]]
	game = MiniGame.make(s.type)
	game.autoplay = autoplay
	world.touch.get_parent().add_child(game)
	game.finished.connect(_on_game)
	game.open(s, world, home)


func _on_game(score: float) -> void:
	_close_game()
	runner.game_done(score)


func _close_game() -> void:
	if game == null:
		return
	if game.active:
		game.close()
	game.queue_free()
	game = null
	_hide_play(false)


# ------------------------------------------------------------------ parades

## A rhythm step with "parade": {kind, from, to, who, banner}. The beat is
## played over it (RhythmOverlay), the picture is the procession.
func _open_parade(s: Dictionary) -> void:
	_close_parade()
	_get_off()
	var p: Dictionary = s.parade
	parade = ParadeStage.new()
	world.add_child(parade)
	if not parade.setup(p.get("kind", "bus"), p.from, p.to, world.state.month(), p.get("who", []), p.get("banner", "")):
		parade.queue_free()
		parade = null
		return
	parade.bpm = float(s.get("bpm", 100.0))
	_hide_play(true)
	world.scene_focus = parade.position_now()
	BlockStreamer.update_focus(world.scene_focus)
	BlockStreamer.flush()
	parade.camera.current = true
	if s.has("banter"):
		banter.lift = 0.0
		banter.centre = 0.40       # beside the drum lanes
		banter.play(s.banter, 3.0)


func _close_parade() -> void:
	if parade == null:
		return
	parade.queue_free()
	parade = null
	banter.centre = 0.5
	world.scene_focus = Vector3.INF
	_hide_play(false)
	BlockStreamer.update_focus(world.adi_spot())
	BlockStreamer.flush()


func _process(_delta: float) -> void:
	if parade == null:
		return
	world.scene_focus = parade.position_now()
	world.traffic.clear_around(parade.position_now(), 26.0)
	world.crowd.keep_out = [[parade.position_now(), 24.0]]
	for n in world.npcs.npcs:
		n.visible = n.global_position.distance_to(parade.position_now()) > 24.0
	var c: RhythmChart = world.rhythm.chart
	if c and c.hits + c.misses > 0:
		parade.energy = lerpf(parade.energy, float(c.hits) / (c.hits + c.misses), 0.02)


func rhythm_closed() -> void:
	if parade:
		for n in world.npcs.npcs:
			n.visible = true
	_close_parade()
