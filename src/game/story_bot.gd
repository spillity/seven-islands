class_name StoryBot
extends Node
## Plays the June missions start to finish (--autoplay) so CI and the lead
## can check the whole flow in the real scene: walks up to each giver, reads
## the dialogue, rides the scooter, chases, frames the photos and plays the
## dhol. Travel is by hops along the straight line to the objective (it is
## a flow test, not a driving test). Writes a screenshot per beat and a
## log, then quits with 0 if every mission completed.

const ORDER := ["home_1", "rider_1", "tapri_1", "creator_1", "dhol_1", "zipzap"]
## --story: every story mission in MissionDefs order, whichever is open next.
static var story_completed := 0
static var story_t := 0.0
static var ride_tested := false
const HOP_SPEED := 40.0           ## m/s while travelling to an objective
const TIMEOUT := 420.0
const STORY_TIMEOUT := 3600.0

var _snap_spots := {}

var world: Node
var out_dir := ""
var t := 0.0
var idx := 0
var log_lines: PackedStringArray = []
var done := false
var _wait := 1.5
var _shots := 0
var _beat := ""
var _pending_interact := false
var _snap_i := 0
var _completed := 0
var _aim_tries := 0
var _misses := 0
var _shot_ride := false
var _ride_t := 0.0
var _ride_start := Vector3.ZERO

const RIDE_TEST := 7.0             ## seconds of real scooter riding before the missions


func _init(w: Node, dir: String) -> void:
	world = w
	out_dir = dir
	name = "StoryBot"


func _ready() -> void:
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("autoplay")
	DirAccess.make_dir_recursive_absolute(out_dir)
	world.runner.completed.connect(_on_completed)
	world.runner.failed.connect(_on_failed)
	# --fast-shots: draw only the frames that are saved (software renderers)
	if OS.get_cmdline_user_args().has("--fast-shots"):
		RenderingServer.render_loop_enabled = false
	_log("autoplay start")


func _on_completed(m: Dictionary) -> void:
	_log("walk stats at completion %s: last step walked %.0f s, %.0f m" % [m.get("id", "?"), _wk_t, _wk_d])
	_completed += 1
	story_completed += 1
	_wait = 1.0
	_log("completed %s (day %d, money %d)" % [m.get("id", "?"), world.state.day, world.state.money])


func _on_failed(m: Dictionary, reason: String) -> void:
	_log("FAILED step %d of %s: %s" % [world.runner.step_index, m.get("id", "?"), reason])


func _log(s: String) -> void:
	var line := "[%6.1f] %s" % [t, s]
	print("STORYBOT ", line)
	log_lines.append(line)


func shot(label: String) -> void:
	_shots += 1
	if DisplayServer.get_name() == "headless":
		return
	if not RenderingServer.render_loop_enabled:
		RenderingServer.force_draw(false)
	var img := world.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	var path := out_dir.path_join("%02d_%s.png" % [_shots, label])
	img.save_png(path)
	_log("shot " + path.get_file())


## Fills input for this frame; may also move Adi directly.
func step(input: PlayerInput) -> void:
	var delta := get_process_delta_time()
	t += delta
	story_t += delta
	input.move = Vector2.ZERO
	input.throttle = 0.0
	input.brake = 0.0
	input.steer = 0.0
	input.look = Vector2.ZERO
	input.interact = false
	if done:
		return
	if (t > TIMEOUT and not world.story_mode) or story_t > STORY_TIMEOUT:
		_finish("timeout")
		return
	if _wk != "" and world.runner.is_running() and "%s_%d" % [world.runner.mission.id, world.runner.step_index] != _wk:
		_log("walk %s done in %.0f s, %.0f m walked, spill %.2f" % [_wk, _wk_t, _wk_d, world.runner.spill])
		_wk = ""
	if OS.get_environment("STAIRS") != "":
		_stair_step(input, delta)
		return
	if OS.get_environment("KERB") != "":
		_kerb_step(input, delta)
		return
	if _pending_interact:
		_pending_interact = false
		input.interact = true
		return
	if _shot_next != "":
		_shot_delay -= delta
		if _shot_delay <= 0.0:
			shot(_shot_next)
			_shot_next = ""
	_wait -= delta
	if _wait > 0.0:
		return
	var r: MissionRunner = world.runner
	if world.story_from != "":
		ride_tested = true         # started mid-story, the scooter is back home
	if _ride_t < RIDE_TEST and not ride_tested:
		_ride_test(input, delta)
		return
	ride_tested = true
	if world.hud.big_t > 0.0:
		return                     # month card / end title showing
	if not r.is_running():
		var id := ""
		if world.story_mode:
			if world.state.flags.has("story_done"):
				_finish("ok")
				return
			var av: Array[Dictionary] = MissionDefs.available(world.state)
			if av.is_empty():
				_log("story: nothing available (month %d, done %s)" % [world.state.month(), world.state.completed])
				_finish("stuck")
				return
			id = av[0].id
		else:
			if idx >= ORDER.size():
				_finish("ok")
				return
			id = ORDER[idx]
		var marker: WorldMarker = world.giver_markers.get(id)
		if marker == null:
			_log("no giver marker for %s" % id)
			_finish("missing giver")
			return
		if world.player.in_vehicle:
			world.player.exit_vehicle()
		var mp: Vector3 = marker.global_position
		var rr := MapData.get_map().nearest_road(mp, 40.0)
		var stand := mp + Vector3(0, 0.3, 1.2)
		if not rr.is_empty():
			var to_road: Vector3 = rr.pos - mp
			to_road.y = 0.0
			stand = mp + to_road.normalized() * 1.4 + Vector3(0, 0.3, 0)
		if _travel(stand, delta):
			_face_toward(mp + Vector3(0, 1.5, 0))
			shot("%s_giver" % id)
			_check_spot(id + " giver", mp)
			_pending_interact = true
			idx += 1
			_wait = 0.6
		return
	var s := r.step()
	if world.cutscene.active:
		if world.dialogue.is_open():
			if world.dialogue.index == 0 and world.dialogue._reveal >= 1.0 and _beat != "cut_%s_%d_%d" % [r.mission.id, r.step_index, world.cutscene._i]:
				_beat = "cut_%s_%d_%d" % [r.mission.id, r.step_index, world.cutscene._i]
				shot("%s_cut%d" % [r.mission.id, r.step_index])
			if world.dialogue.showing_choices:
				shot("%s_cutchoice%d" % [r.mission.id, r.step_index])
				var pick := _calmest(s)
				for i in s.choices.size():
					if OS.get_environment("PLAY_PICK") != "" and String(s.choices[i].get("flag", "")) == OS.get_environment("PLAY_PICK"):
						pick = i
				world.dialogue.advance(pick)
			else:
				world.dialogue.advance()
				world.dialogue.advance()
			_wait = 0.3
		return
	if OS.get_environment("WALK") != "" and not r.mission.is_empty() and (s.type == "chase" or (s.type == "run" and s.get("need", "") == "foot")):
		_walk_step(r, s, input, delta)
		return
	match s.type:
		"escape":
			# a flow test: wait for the jeeps to show, then pay chai-paani
			if _beat != "escape_%s_%d" % [r.mission.id, r.step_index]:
				_beat = "escape_%s_%d" % [r.mission.id, r.step_index]
				_wait = 3.0 if world.heat.level < 4 else 1.2   # armed cops at 4+: don't hang about
				return
			if world.dialogue.is_open():
				world.dialogue.advance(0)
				return
			_log("escape step: clearing heat %d" % world.heat.level)
			shot("%s_escape" % r.mission.id)
			world.heat.clear()
			_wait = 1.5
		"talk":
			if world.dialogue.is_open():
				if world.dialogue.showing_choices:
					shot("%s_choice" % r.mission.id)
					var pick := _calmest(s)
					for i in s.choices.size():
						if OS.get_environment("PLAY_PICK") != "" and String(s.choices[i].get("flag", "")) == OS.get_environment("PLAY_PICK"):
							pick = i
					world.dialogue.advance(pick)
				else:
					if world.dialogue.index == 0 and world.dialogue._reveal >= 1.0:
						shot("%s_talk%d" % [r.mission.id, r.step_index])
					world.dialogue.advance()
					world.dialogue.advance()
				_wait = 0.35
		"goto", "run":
			if s.get("need", "any") == "vehicle" and world.player.in_vehicle == null:
				var want: String = s.get("vehicle", "scooter")
				var v: Vehicle = world._vehicle_of(want)
				var p: Vector3 = world.player.global_position
				if v == null:
					v = world._add_borrowed(want, 0, Transform3D(Basis.IDENTITY, p))
				v.place(p + Vector3(1.5, 0.3, 0), Vector3(0, 0, 1))
				_pending_interact = true
				_wait = 0.8
				return
			var cur: Vector3 = world._focus()
			if world.player.in_vehicle and _beat != "ride_%s_%d" % [r.mission.id, r.step_index] and cur.distance_to(s.pos) < 120.0 and cur.distance_to(s.pos) > 40.0:
				_beat = "ride_%s_%d" % [r.mission.id, r.step_index]
				var v: Vehicle = world.player.in_vehicle
				v.place(Vector3(cur.x, 0.3, cur.z), (s.pos - cur).normalized())
				_wait = 1.2
				return
			if _beat == "ride_%s_%d" % [r.mission.id, r.step_index] and _wait <= 0.0 and not _shot_ride:
				_shot_ride = true
				shot("%s_riding%d" % [r.mission.id, r.step_index])
			if _travel(s.pos, delta):
				_wait = 0.5
				_shot_ride = false
				shot("%s_arrive%d" % [r.mission.id, r.step_index])
				_check_spot("%s step %d" % [r.mission.id, r.step_index], s.pos)
		"chase":
			var c: Node3D = world.chase
			if c == null:
				return
			if _beat != "chase_" + r.mission.id:
				_beat = "chase_" + r.mission.id
				_face_toward(c.global_position + Vector3(0, 1.0, 0))
				shot("%s_chase" % r.mission.id)
				_wait = 2.0
				return
			_travel(c.global_position + Vector3(-1.0, 0.3, 0), delta)
		"snap":
			var targets: Array = s.targets
			for tg in targets:
				if r.snapped.has(tg.id):
					continue
				if world.player.in_vehicle:
					world.player.exit_vehicle()
				if not _snap_spots.has(tg.id) and world._focus().distance_to(tg.pos) > 60.0:
					_travel(Vector3(tg.pos.x, 0.3, tg.pos.z), delta)
					return
				var spot: Vector3 = _snap_spot(tg)
				if _travel(spot, delta):
					_face_toward(tg.pos)
					var c: Camera3D = world.cam.camera
					var aim := (-c.global_transform.basis.z).dot((tg.pos - c.global_position).normalized())
					_aim_tries += 1
					if aim > 0.995 or _aim_tries > 30:
						_aim_tries = 0
						var got: Array = world.take_photo()
						shot("%s_photo_%s" % [r.mission.id, tg.id])
						if got.is_empty():
							_misses += 1
							_log("photo missed %s (aim %.3f), try %d, cam %s, dist %.1f, step %s" % [tg.id, aim, _misses, c.global_position, c.global_position.distance_to(tg.pos), r.step_type()])
							if _misses >= 3:
								_finish("photo miss")
						_wait = 0.6
				return
		"tail":
			# hangs back at a safe distance and stands still while he looks round
			var c := world.chase as TailTarget
			if c == null:
				return
			if _beat != "tail_" + r.mission.id:
				_beat = "tail_" + r.mission.id
				_face_toward(c.global_position + Vector3(0, 1.2, 0))
				shot("%s_tail" % r.mission.id)
			var to: Vector3 = c.global_position - world._focus()
			to.y = 0.0
			if to.length() > 15.0 and not c.watching and c._state == 0:
				world.player.global_position += to.normalized() * 4.0 * delta
		"stall":
			_stall_step(r, s, delta)
		"sneak", "serve", "haul":
			var g: MiniGame = world.extras.game
			if g and g.t > 4.0 and _beat != "game_%s_%d" % [r.mission.id, r.step_index]:
				_beat = "game_%s_%d" % [r.mission.id, r.step_index]
				shot("%s_%s" % [r.mission.id, s.type])
		"shoot":
			_shoot_step(r, s, delta)
		"fight":
			_fight_step(r, s, delta)
		"reel":
			if world.reel.active and world.reel.t > 4.0 and _beat != "reel_%d" % r.step_index:
				_beat = "reel_%d" % r.step_index
				shot("%s_reel_%s" % [r.mission.id, s.id])
		"rhythm":
			if world.rhythm.visible and world.rhythm.chart and world.rhythm.chart.t > 6.0 and _beat != "rhythm":
				_beat = "rhythm"
				shot("%s_rhythm" % r.mission.id)


## A timed talk has one answer that raises no suspicion; anywhere else the first will do.
func _calmest(s: Dictionary) -> int:
	var best := 0
	if s.has("timer"):
		for i in s.choices.size():
			if float(s.choices[i].get("sus", 0.0)) < float(s.choices[best].get("sus", 0.0)):
				best = i
	return best


## Drives the bus from sight to sight, then round and round until time is up.
func _stall_step(r: MissionRunner, s: Dictionary, delta: float) -> void:
	if world.player.in_vehicle == null:
		world.player.enter(world._vehicle_of(s.get("vehicle", "team_bus")))
		return
	if _beat != "stall_" + r.mission.id:
		_beat = "stall_" + r.mission.id
		_stall_at = world._focus()
		shot("%s_stall" % r.mission.id)
	var sp := r.next_spot(world._focus())
	var goal: Vector3 = sp.get("pos", _stall_at + Vector3(0, 0, 260) * (1.0 if int(t / 20.0) % 2 else -1.0))
	var v: Vehicle = world.player.in_vehicle
	var to := goal - v.global_position
	to.y = 0.0
	if to.length() > 2.0:
		var dir := to.normalized()
		v.place(v.global_position + dir * 11.0 * delta, dir)
		v.linear_velocity = dir * 11.0


var _stall_at := Vector3.ZERO


## Nothing solid between a shooter standing at `from` and a person at `to`.
func _clear_shot(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.45, 0), to + Vector3(0, 1.2, 0), 1 | 2 | 8)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Shoot step: walk to 9 m from the bottles, aim at each and fire. The
## shot goes through Combat exactly like the player's (spread included),
## so a miss is a real miss and it tries again.
func _shoot_step(r: MissionRunner, s: Dictionary, delta: float) -> void:
	var cb: Combat = world.combat
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	var tg := {}
	for t in s.targets:
		if not r.shot.has(t.id):
			tg = t
			break
	if tg.is_empty():
		return
	var stand := _shoot_spot(s)
	if not _travel(stand, delta):
		return
	_ready_gun(cb, s.get("gun", ""))
	_face_toward(tg.pos)
	_fire_at(cb, tg.pos, "%s_shoot" % r.mission.id)


var _shoot_spots := {}


## A spot 6-11 m from the bottles with nothing (a parked tempo...) between.
func _shoot_spot(s: Dictionary) -> Vector3:
	var key := str(s.targets[0].pos)
	if _shoot_spots.has(key):
		return _shoot_spots[key]
	var mid := Vector3.ZERO
	for t in s.targets:
		mid += t.pos
	mid /= s.targets.size()
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var best := mid + Vector3(0, 0.3, 8)
	var found := false
	for r: float in [8.0, 6.5, 10.0, 11.5]:
		for k in 16:
			var a := TAU * k / 16.0
			var p := mid + Vector3(cos(a), 0, sin(a)) * r
			var ground := MapData.get_map().nearest_road(p, 6.0)
			if ground.is_empty() or not MapData.get_map().is_land_at(p):
				continue
			p.y = mid.y - 0.95
			var clear := true
			for t in s.targets:
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), t.pos, 1 | 2 | 8)
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear:
				best = p + Vector3(0, 0.3, 0)
				found = true
				break
		if found:
			break
	_log("shoot spot %s (clear %s)" % [best, found])
	_shoot_spots[key] = best
	return best


## Fight step: get close, then shoot the nearest goon still standing.
func _fight_step(r: MissionRunner, s: Dictionary, delta: float) -> void:
	var cb: Combat = world.combat
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	var pp: Vector3 = world.player.global_position
	var best: Victim = null
	var near: Victim = null
	var bd := 1e9
	var nd := 1e9
	for v in cb.hostiles:
		if v.kind.begins_with("goon") and not v.is_out():
			var d := v.global_position.distance_to(pp)
			if d < nd:
				nd = d
				near = v
			if d < bd and d <= 20.0 and _clear_shot(pp, v.global_position):
				bd = d
				best = v
	if near == null:
		return
	if best == null:
		# nobody in sight: go round to somewhere the nearest one can be seen
		var at := near.global_position
		var spot := at + Vector3(0, 0.3, 4)
		for radius: float in [7.0, 5.0, 10.0, 3.0]:
			var found := false
			for k in 12:
				var p := at + Vector3(cos(TAU * k / 12.0), 0, sin(TAU * k / 12.0)) * radius
				if MapData.get_map().is_land_at(p) and _clear_shot(p, at):
					spot = p + Vector3(0, 0.3, 0)
					found = true
					break
			if found:
				break
		_travel(spot, delta)
		return
	_ready_gun(cb, "")
	var aim := best.global_position + Vector3(0, 1.25, 0)
	_face_toward(aim)
	_fire_at(cb, aim, "%s_fight" % r.mission.id)
	var outs: int = s.enemies.size() - cb.fight_left()
	if outs != _outs_seen:
		_outs_seen = outs
		_shot_next = "%s_fight_down%d" % [r.mission.id, outs]
		_shot_delay = 0.9


var _shot_n := 0
var _outs_seen := 0
var _shot_next := ""
var _shot_delay := 0.0


func _ready_gun(cb: Combat, want: String) -> void:
	if cb.arsenal.current == "" or (want != "" and cb.arsenal.current != want):
		for g in ([want] if want != "" else []) + ["donali", "pistol", "revolver", "katta"]:
			if cb.arsenal.owned.has(g):
				cb.arsenal.draw(g)
				break
	if cb.arsenal.rounds() == 0 and cb.arsenal.reserve() == 0:
		# a flow test, not an ammo test
		cb.arsenal.add_ammo(cb.arsenal.current, 12)
		_log("bot: topped up %s" % cb.arsenal.current)
	if cb.arsenal.rounds() == 0 and not cb.arsenal.reloading():
		cb.arsenal.reload()


func _fire_at(cb: Combat, at: Vector3, label: String) -> void:
	cb._set_aiming(true, world.player)
	cb._hip_t = 1.0
	var res := cb.trigger(at)
	if res == "fired":
		_shot_n += 1
		if _shot_n <= 2 or _shot_n % 6 == 0:
			_shot_next = "%s_fire%d" % [label, _shot_n]   # next frame: flash and hit drawn
			_shot_delay = 0.0
		_wait = 0.35
	elif res == "":
		_wait = 0.1


## Real riding on real physics: get on the scooter, ride south down the
## lane for a few seconds, photograph it, check it moved and stayed upright.
func _ride_test(input: PlayerInput, delta: float) -> void:
	var sc: Vehicle = world._vehicle_of("scooter")
	if world.player.in_vehicle == null:
		world.player.global_position = sc.global_position + Vector3(-1.2, 0.2, 0)
		_ride_start = sc.global_position
		input.interact = true
		world.cam.yaw = PI
		return
	_ride_t += delta
	# keep to the lane: aim at the lane point 14 m ahead along the street
	var map := MapData.get_map()
	var rr := map.nearest_road(sc.global_position, 30.0)
	if not rr.is_empty():
		var f := -sc.global_transform.basis.z
		var d: int = 1 if f.dot(rr.dir) >= 0.0 else -1
		var ahead := map.lane_point(rr.e, d, 0, rr.s + 14.0 * d) + DriveBot.round_bus(world, sc.global_position, f)
		var to := ahead - sc.global_position
		to.y = 0.0
		input.steer = clampf(sc.global_transform.basis.x.dot(to.normalized()) * 2.5, -1.0, 1.0)
	input.throttle = 1.0 if _ride_t < 5.5 else 0.0
	input.brake = 0.0 if _ride_t < 5.5 else 1.0
	if absf(_ride_t - 4.0) < delta * 0.5:
		shot("scooter_ride")
	if _ride_t >= RIDE_TEST:
		var moved := sc.global_position.distance_to(_ride_start)
		var up := sc.global_transform.basis.y.y
		_log("ride test: %.1f m in %.0f s, top %.0f km/h, upright %.2f" % [moved, RIDE_TEST, _top_kmh, up])
		if moved < 30.0 or up < 0.95:
			_finish("ride test failed")
			return
		world.player.exit_vehicle()
	_top_kmh = maxf(_top_kmh, sc.speed() * 3.6)


var _top_kmh := 0.0


## Logs a story spot that is inside a wall or a landmark, where a player
## could not stand (the bot itself hops and would not notice).
func _check_spot(what: String, p: Vector3) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.2
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 1.1, p.z))
	q.collision_mask = 1
	for h in world.get_world_3d().direct_space_state.intersect_shape(q, 4):
		_log("SPOT BLOCKED %s at %s by %s" % [what, p, h.collider.get_path()])


## Moves Adi (or his vehicle) toward p. Returns true on arrival.
var _wk := ""
var _wk_t := 0.0
var _wk_d := 0.0
var _wk_last := Vector3.ZERO
var _wk_still := 0.0
var _wk_jink := 0.0
var _wk_path := PackedVector2Array()


## A way round walls and stalls: a 0.5 m grid of where Adi's body fits.
func _foot_path(from: Vector3, to: Vector3) -> PackedVector2Array:
	var cell := 0.5
	var lo := Vector2(minf(from.x, to.x), minf(from.z, to.z)) - Vector2(30, 30)
	var hi := Vector2(maxf(from.x, to.x), maxf(from.z, to.z)) + Vector2(30, 30)
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, int((hi.x - lo.x) / cell) + 1, int((hi.y - lo.y) / cell) + 1)
	g.cell_size = Vector2(cell, cell)
	g.offset = lo
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = world.player.collision_mask
	q.exclude = [world.player.get_rid()]
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for x in g.region.size.x:
		for y in g.region.size.y:
			var p := g.get_point_position(Vector2i(x, y))
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 1.05, p.y))
			var hits := space.intersect_shape(q, 4)
			for h in hits:
				if h.collider is PhysicsBody3D and not h.collider is CharacterBody3D:
					g.set_point_solid(Vector2i(x, y), true)
					break
	var a := Vector2i(((Vector2(from.x, from.z) - lo) / cell).round())
	var b := Vector2i(((Vector2(to.x, to.z) - lo) / cell).round())
	g.set_point_solid(a, false)
	var path := g.get_point_path(a, b, true)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i - 1])
	_log("foot path %.0f m, ends %.1f m from goal (goal solid %s)" % [length, path[-1].distance_to(Vector2(to.x, to.z)) if path.size() else -1.0, g.is_point_solid(b)])
	return path


func _walk_step(r: MissionRunner, s: Dictionary, input: PlayerInput, delta: float) -> void:
	var cur: Vector3 = world.player.global_position
	var goal: Vector3 = s.pos if s.type == "run" else (world.chase.global_position if world.chase else cur)
	var k := "%s_%d" % [r.mission.id, r.step_index]
	if _wk != k:
		_wk = k
		_wk_t = 0.0
		_wk_d = 0.0
		_wk_last = cur
		_wk_path = _foot_path(cur, goal) if s.type == "run" else PackedVector2Array()
		_log("walk %s from %s to %s, straight %.0f m, route points %d, limit %s" % [k, cur.snapped(Vector3.ONE), goal.snapped(Vector3.ONE), Vector2(goal.x - cur.x, goal.z - cur.z).length(), _wk_path.size(), s.get("time", "-")])
		shot("%s_walkstart%d" % [r.mission.id, r.step_index])
	_wk_t += delta
	var moved := Vector2(cur.x - _wk_last.x, cur.z - _wk_last.z).length()
	_wk_d += moved
	_wk_last = cur
	_wk_still = _wk_still + delta if moved < 0.3 * delta else 0.0
	if _wk_still > 1.0:
		_wk_jink = 1.0
		if OS.get_environment("HOP") != "":
			input.jump = true
		_wk_still = 0.0
		var touching := []
		for ci in world.player.get_slide_collision_count():
			var col = world.player.get_slide_collision(ci).get_collider()
			if col and absf(world.player.get_slide_collision(ci).get_normal().y) < 0.7:
				touching.append("%s(%s)" % [col.name, col.get_class()])
		_log("walk %s blocked at %s by %s" % [k, cur.snapped(Vector3.ONE * 0.1), touching])
	var aim := goal
	var c2 := Vector2(cur.x, cur.z)
	if Vector2(goal.x, goal.z).distance_to(c2) > 2.0 and _wk_path.size() > 1:
		var best := 0
		for i in _wk_path.size():
			if _wk_path[i].distance_to(c2) < _wk_path[best].distance_to(c2):
				best = i
		var j := mini(best + 1, _wk_path.size() - 1)
		while j < _wk_path.size() - 1 and _wk_path[j].distance_to(c2) < 0.9:
			j += 1
		aim = Vector3(_wk_path[j].x, cur.y, _wk_path[j].y)
	var to := aim - cur
	if _wk_jink > 0.99:
		var kc := KinematicCollision3D.new()
		var d := Vector3(to.x, 0, to.z).normalized() * 0.4
		var hit: bool = world.player.test_move(world.player.global_transform, d, kc)
		var rays := []
		var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
		for h in [0.05, 0.2, 0.4, 0.8, 1.5]:
			var q := PhysicsRayQueryParameters3D.create(cur + Vector3(0, h, 0), cur + Vector3(0, h, 0) + d * 3.0, world.player.collision_mask, [world.player.get_rid()])
			var res := space.intersect_ray(q)
			if res:
				rays.append("h%.2f at %.2f" % [h, (res.position - cur - Vector3(0, h, 0)).length()])
		print("BLOCK cur %s aim %s hit %s at %s normal %s y=%.2f rays %s" % [cur.snapped(Vector3.ONE * 0.01), aim.snapped(Vector3.ONE * 0.01), hit, kc.get_position().snapped(Vector3.ONE * 0.01) if hit else "-", kc.get_normal().snapped(Vector3.ONE * 0.01) if hit else "-", cur.y, rays])
	world.cam.yaw = atan2(-to.x, -to.z)
	_wk_jink -= delta
	input.move = Vector2(1.0, 0.2) if _wk_jink > 0.0 else Vector2(0, 1.0)
	input.sprint = s.type == "chase" or OS.get_environment("WALK") == "sprint"
	if int(_wk_t / 10.0) != int((_wk_t - delta) / 10.0):
		_log("walk %s %.0f s, at %s, %.0f m to go, spill %.2f, clock %.1f" % [k, _wk_t, cur.snapped(Vector3.ONE), Vector2(goal.x - cur.x, goal.z - cur.z).length(), r.spill, r.clock])
		shot("%s_walk%d_%d" % [r.mission.id, r.step_index, int(_wk_t)])


var _sl: Array = []
var _sn := 0
var _st := -1.0


func _stair_step(input: PlayerInput, delta: float) -> void:
	if _sl.is_empty():
		var home := Places.pos("adi_chawl")
		var all := []
		for l in world.transit.net.lines:
			for st in l.stations:
				for side in [-1.0, 1.0]:
					var sv := TransitWorld.stairs(l, st, side)
					var fr := TransitWorld.line_frame(l, sv.x)
					var out: Vector3 = fr[2] * side
					var top: Vector3 = fr[0] + out * TransitWorld.platform_edge(l, st, sv.x, side)
					all.append({"d": home.distance_to(top), "name": "%s side %d" % [st.id, int(side)], "len": sv.y, "top": top, "out": out})
		all.sort_custom(func(a, b): return a.d < b.d)
		_sl = all
		var ends := []
		for l in world.transit.net.lines:
			for st in l.stations:
				if st.id != "girgaon_halt":
					continue
				for side in [-1.0, 1.0]:
					for end in [-1.0, 1.0]:
						var se: float = float(st.s) + end * TransitNet.PLATFORM_LEN * 0.5
						var a := TransitWorld.line_frame(l, se)
						var out: Vector3 = -a[1] * end
						var w: float = TransitWorld.platform_edge(l, st, se - end, side) - TransitNet.PLATFORM_EDGE
						var top: Vector3 = a[0] + a[2] * side * (TransitNet.PLATFORM_EDGE + w * 0.5)
						ends.append({"d": home.distance_to(top), "name": "%s side %d END RAMP %d" % [st.id, int(side), int(end)], "len": 9.0, "top": top, "out": -out})
		_sl.append_array(ends)
		for e in _sl:
			_log("stairs %s %.0f m from chawl, length %.1f" % [e.name, e.d, e.len])
		return
	if _sn >= _sl.size():
		_finish("ok")
		return
	var e: Dictionary = _sl[_sn]
	var from: Vector3 = e.top + e.out * (e.len + 2.5)
	if _st < 0.0:
		BlockStreamer.update_focus(from)
		BlockStreamer.flush()
		world.player.global_position = from + Vector3(0, 0.3, 0)
		world.player.velocity = Vector3.ZERO
		_st = 0.0
		return
	if _st > 0.5 and _st - delta <= 0.5:
		var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
		var prof := []
		for f in [1.0, 0.75, 0.5, 0.25, 0.0]:
			var q: Vector3 = e.top + e.out * (e.len * f - 0.05 if f > 0.0 else 0.1)
			var ray := PhysicsRayQueryParameters3D.create(q + Vector3(0, 2.2, 0), q + Vector3(0, -1, 0), 0xffffffff, [world.player.get_rid()])
			var res := space.intersect_ray(ray)
			prof.append("%.2f" % res.position.y if res else "-")
		_log("stairs %s solid height from street end to platform: %s" % [e.name, prof])
	var before := _st
	_st += delta
	world.cam.yaw = atan2(e.out.x, e.out.z)
	if _st < 1.0:
		return
	if before < 1.0:
		shot("stair%d_foot" % _sn)
	var y: float = world.player.global_position.y
	var inward: float = (from - world.player.global_position).dot(e.out)
	if _st < 6.0 and inward < e.len + 4.0:
		input.move = Vector2(0, 1)
		if OS.get_environment("HOP") != "" and int(_st * 30.0) % 20 == 0:
			input.jump = true
		return
	var hits := []
	for ci in world.player.get_slide_collision_count():
		var c = world.player.get_slide_collision(ci)
		if absf(c.get_normal().y) < 0.7:
			var o = c.get_collider()
			var sh = o.shape_owner_get_shape(o.shape_find_owner(c.get_collider_shape_index()), 0) if o is CollisionObject3D else null
			hits.append("%s at %s size %s parent %s" % [o.name, c.get_position().snapped(Vector3.ONE * 0.01), sh.size if sh is BoxShape3D else sh, o.get_parent().name])
	_log("stairs %s blocked by %s, adi %s, top %s" % [e.name, hits, world.player.global_position.snapped(Vector3.ONE * 0.01), e.top.snapped(Vector3.ONE * 0.01)])
	shot("stair%d_top" % _sn)
	_log("stairs %s: walked %.1f m in, ended at height %.2f (platform %.2f) %s" % [e.name, inward, y, TransitWorld.PLAT_Y, "UP" if y > TransitWorld.PLAT_Y - 0.15 else "NOT UP"])
	_sn += 1
	_st = -1.0


var _kn := 0
var _kt := -1.0
var _kfrom := Vector3.ZERO
var _kdir := Vector3.ZERO
var _kres := {"climbed": 0, "stopped at kerb": 0, "stopped by other": 0, "flat": 0}
var _krng := RandomNumberGenerator.new()
var _kmax := 0.0


func _kerb_step(input: PlayerInput, delta: float) -> void:
	var map := MapData.get_map()
	if _kt < 0.0:
		if _kn >= 60:
			_log("kerb survey %s" % _kres)
			_finish("ok")
			return
		var e := -1
		var mid := Vector3.ZERO
		while e < 0:
			var p := Places.pos("adi_chawl") + Vector3(_krng.randf_range(-150, 150), 0, _krng.randf_range(-150, 150))
			var rr := map.nearest_road(p, 25.0)
			if rr.is_empty() or map.e_w[rr.e] > 14.0:
				continue
			e = rr.e
			mid = rr.pos
			var side := Vector3(-rr.dir.z, 0, rr.dir.x).normalized() * (1.0 if _krng.randf() < 0.5 else -1.0)
			_kdir = side
			_kfrom = mid + side * maxf(map.e_w[e] * 0.5 - 1.5, 0.0)
		BlockStreamer.update_focus(_kfrom)
		BlockStreamer.flush()
		world.player.global_position = _kfrom + Vector3(0, 0.1, 0)
		world.player.velocity = Vector3.ZERO
		_kt = 0.0
		_kmax = 0.0
		return
	_kt += delta
	world.cam.yaw = atan2(-_kdir.x, -_kdir.z)
	if _kt < 0.4:
		return
	input.move = Vector2(0, 1)
	_kmax = maxf(_kmax, world.player.global_position.y)
	if _kt < 2.4:
		return
	var went := Vector2(world.player.global_position.x - _kfrom.x, world.player.global_position.z - _kfrom.z).length()
	if went > 3.2:
		_kres["climbed" if _kmax > 0.1 else "flat"] += 1
	else:
		var kc := KinematicCollision3D.new()
		if world.player.test_move(world.player.global_transform, _kdir * 0.3, kc) and kc.get_position().y > 0.05 and kc.get_position().y < 0.25:
			_kres["stopped at kerb"] += 1
			if _kres["stopped at kerb"] <= 6:
				_log("kerb stop at %s" % world.player.global_position.snapped(Vector3.ONE * 0.1))
		else:
			_kres["stopped by other"] += 1
	_kn += 1
	_kt = -1.0


func _travel(p: Vector3, delta: float) -> bool:
	var v: Vehicle = world.player.in_vehicle
	var cur: Vector3 = v.global_position if v else world.player.global_position
	var to := Vector3(p.x - cur.x, 0, p.z - cur.z)
	var d := to.length()
	if d < 1.0:
		return true
	var hop := minf(d, HOP_SPEED * delta * 4.0)
	var np := cur + to / d * hop
	np.y = p.y if d - hop < 1.0 else maxf(p.y, 0.3)
	if v:
		v.place(np, to / d)
	else:
		world.player.global_position = np
		world.player.velocity = Vector3.ZERO
	world.cam.yaw = atan2(-to.x / d, -to.z / d)
	return d - hop < 1.0


## A footpath spot 20-45 m along the street from a photo target with a clear
## line of sight to it. Cached per target.
func _snap_spot(tg: Dictionary) -> Vector3:
	if _snap_spots.has(tg.id):
		return _snap_spots[tg.id]
	var map := MapData.get_map()
	var target: Vector3 = tg.pos
	var r := map.nearest_road(target, 150.0)
	var best := target + Vector3(0, 0.3, 25)
	BlockStreamer.update_focus(world._focus())
	BlockStreamer.flush()
	if not r.is_empty():
		var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
		var found := false
		for off: float in [25.0, -25.0, 35.0, -35.0, 18.0, -18.0, 45.0, -45.0]:
			for side: float in [1.0, -1.0]:
				var s: float = clampf(r.s + off, 0.0, map.edge_length(r.e))
				var p := map.walk_pos(r.e, side, s, 0.0)
				if not map.is_land_at(p):
					continue
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.6, 0), target, 1)
				if space.intersect_ray(q).is_empty():
					best = p + Vector3(0, 0.3, 0)
					found = true
					break
			if found:
				break
	_snap_spots[tg.id] = best
	return best


func _face_toward(target: Vector3) -> void:
	var from: Vector3 = world.cam.camera.global_position
	var d := target - from
	world.cam.yaw = atan2(-d.x, -d.z)
	var h := Vector2(d.x, d.z).length()
	world.cam.pitch = clampf(atan2(d.y, h), -0.6, 0.3)


func _finish(why: String) -> void:
	done = true
	_log("autoplay end: %s, %d missions completed" % [why, story_completed if world.story_mode else _completed])
	var f := FileAccess.open(out_dir.path_join("log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines) + "\n")
	await get_tree().create_timer(0.5).timeout
	world.quit_game(0 if why == "ok" else 1)
