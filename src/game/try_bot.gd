class_name TryBot
extends Node
## Looks at single mission steps without playing up to them:
##   -- --new-game --story-from=ID --try=ID:3,5 --shots-out=DIR [--try-secs=8]
## runs each of those steps for a few seconds with the games on autoplay and
## saves pictures as it goes. Travel steps drive the vehicle they need at a
## steady pace along the route. Prints how each step ended.

var world: Node
var out := ""
var id := ""
var steps: Array[int] = []
var secs := 9.0
var shots := 3
var _t := 0.0
var _i := -1
var _shot := 0
var _wait := 2.0
var _ended := false
var _said := ""


static func parse(spec: String, args: PackedStringArray) -> TryBot:
	var b := TryBot.new()
	b.name = "TryBot"
	var p := spec.split(":")
	b.id = p[0]
	for x in (p[1] if p.size() > 1 else "").split(",", false):
		b.steps.append(int(x))
	for a in args:
		if a.begins_with("--try-secs="):
			b.secs = float(a.substr(11))
		elif a.begins_with("--try-shots="):
			b.shots = int(a.substr(12))
		elif a.begins_with("--shots-out="):
			b.out = a.substr(12)
	return b


func _ready() -> void:
	RenderingServer.render_loop_enabled = false       # only the saved frames are drawn
	world.extras.autoplay = true
	world.rhythm.autoplay = true
	world.reel.autoplay = true
	world.combat.god = true
	DirAccess.make_dir_recursive_absolute(out)
	world.runner.failed.connect(func(_m: Dictionary, why: String) -> void:
		_said = "FAILED: " + why
		_ended = true)
	world.runner.step_started.connect(func(_s: Dictionary) -> void:
		if world.runner.mission.get("try", false) and world.runner.step_index > 0:
			_said = "done"
			_ended = true)


func _process(delta: float) -> void:
	_t += delta
	_wait -= delta
	if _wait > 0.0:
		return
	if _i >= 0 and _i < steps.size():
		if not _ended:
			_drive()
		if _shot < shots and _t > secs * (_shot + 0.6) / shots:
			_snap()
		if not _ended and _t < secs:
			return
		print("TRY %s:%d %s after %.1f s, spill %.2f, suspicion %.2f, clock %.1f" % [id, steps[_i], _said if _ended else "still running", _t, world.runner.spill, world.runner.suspicion, world.runner.clock])
		world.cutscene.abort()
		world._drop_mission("")
		world._drop_companion()
	_i += 1
	if _i >= steps.size():
		world.quit_game()
		return
	_begin(steps[_i])


func _snap() -> void:
	_shot += 1
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(out.path_join("%s_%02d_%d.jpg" % [id, steps[_i], _shot]), 0.85)


func _begin(k: int) -> void:
	var m := MissionDefs.by_id(id).duplicate()
	var s: Dictionary = m.steps[k].duplicate()
	s.erase("if_flag")
	s.erase("unless_flag")
	var at: Vector3 = m.start
	for j in range(k - 1, -1, -1):
		if m.steps[j].has("pos"):
			at = m.steps[j].pos
			break
	if s.has("path"):
		at = s.path[0] - (s.path[2] - s.path[0]).normalized() * 9.0
	elif s.has("pos") and s.type in ["reel", "sneak", "serve", "haul"]:
		at = s.pos
	world._teleport(at + Vector3(0, 0.3, 0))
	BlockStreamer.update_focus(at)
	BlockStreamer.flush()
	if s.get("need", "") == "vehicle" or s.type == "stall":
		var lane: Array = Places.lane_near(at)
		var v: Vehicle = world._add_borrowed(s.get("vehicle", "scooter"), 0, Transform3D(Basis.looking_at(lane[1], Vector3.UP), lane[0] + Vector3(0, 0.3, 0)))
		world.player.enter(v)
	m.steps = [s, {"type": "goto", "pos": at + Vector3(500, 0, 0), "radius": 1.0, "text": ""}]
	m["try"] = true
	_t = 0.0
	_shot = 0
	_wait = 1.0
	_ended = false
	_said = ""
	world.start_mission_data(m)


## Drives along the GPS line, or walks after whoever is being followed.
func _drive() -> void:
	var s: Dictionary = world.runner.step()
	if world.chase is TailTarget:
		var c: TailTarget = world.chase
		var to: Vector3 = c.global_position - world.player.global_position
		to.y = 0.0
		world.input.move = Vector2.ZERO
		if to.length() > 13.0 and not c.watching and c._state == 0:
			world.player.global_position += to.normalized() * 2.4 * get_process_delta_time()
		return
	var v: Vehicle = world.player.in_vehicle
	if v == null or not s.has("text"):
		return
	var path: PackedVector2Array = world.hud.route
	var here := Vector2(v.global_position.x, v.global_position.z)
	var goal := Vector2.INF
	for p in path:
		if p.distance_to(here) > 9.0:
			goal = p
			break
	if goal == Vector2.INF:
		return
	var f := -v.global_transform.basis.z
	var ang := Vector3(f.x, 0, f.z).signed_angle_to(Vector3(goal.x - here.x, 0, goal.y - here.y), Vector3.UP)
	v.input.steer = clampf(-ang * 1.6, -1.0, 1.0)
	v.input.throttle = 0.7 if v.speed() < 9.0 else 0.0
	v.input.brake = 0.0
