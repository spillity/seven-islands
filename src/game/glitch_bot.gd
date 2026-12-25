class_name GlitchBot
extends Node
## Looks for visible glitches without playing any story (`--glitch-bot`, best
## with `--story-from=a4_visarjan` so every district is open): visits a spread
## of places, lets the street run for a few seconds at each, and counts
## people and vehicles inside walls, floating, sunk, overlapping, jumping or
## appearing in plain view. `--glitch-spots=N`, `--glitch-secs=N`.
## With `--shots-out=DIR` it saves a street picture at each place instead;
## `--glitch-from=N` starts at the Nth, to split the work over processes.
## Place 7 is Kalbadevi and place 8 Bhendi Bazaar, the heaviest streets.

const SHOW := 4                 ## examples printed per kind of glitch

var game: Node
var spots := 24
var secs := 5.0
var shots := ""
var _i := -1
var _t := 0.0
var _places: Array[Vector3] = []
var _count := {}
var _shown := {}
var _was := {}
var _rescued := false
var _samples := 0
var _frames := 0
var _since := 0
var _slowest := 0


func _init(g: Node) -> void:
	game = g
	name = "GlitchBot"
	process_physics_priority = 200
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glitch-spots="):
			spots = int(a.substr(15))
		elif a.begins_with("--glitch-secs="):
			secs = float(a.substr(14))
		elif a.begins_with("--shots-out="):
			shots = a.substr(12)
		elif a.begins_with("--glitch-from="):
			_i = int(a.substr(14)) - 1


func _ready() -> void:
	var map := MapData.get_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var best := 0.0
	for id in ["tapri", "chowpatty", "sea_flat", "fort_fountain", "colaba_causeway", "nariman_point", "mills", "kalbadevi"]:
		_places.append(Places.pos(id))
	for e in map.edge_count():           # and the longest street of the densest area
		var mid := map.edge_point(e, map.edge_length(e) * 0.5)
		if map.area_id(mid.x, mid.z) == "bhendi_bazaar" and map.e_rank[e] <= 2 and map.edge_length(e) > best:
			best = map.edge_length(e)
			if _places.size() > 8:
				_places.pop_back()
			_places.append(mid)
	while _places.size() < spots:
		var e := rng.randi() % map.edge_count()
		var p := map.edge_point(e, map.edge_length(e) * 0.5)
		if map.e_rank[e] <= 2 and map.district_open(p, game.state.month()) and map.is_land_at(p):
			_places.append(p)


func _note(kind: String, what: String) -> void:
	_count[kind] = int(_count.get(kind, 0)) + 1
	var key := "%s@%d" % [kind, _i]
	if int(_shown.get(kind, 0)) < SHOW and not _shown.has(key):
		_shown[kind] = int(_shown.get(kind, 0)) + 1
		_shown[key] = 1
		print("GLITCH %-26s %s" % [kind, what])


## Frame rate at each place, once it has settled (only means much in a window).
func _process(delta: float) -> void:
	if _i < 0 or _t > secs:
		_frames = 0
		_slowest = 0
		_since = Time.get_ticks_usec()
		return
	_frames += 1
	_slowest = maxi(_slowest, int(delta * 1000.0))


func _physics_process(delta: float) -> void:
	_t -= delta
	if game.dialogue.is_open():
		game.dialogue.advance()
	if _t <= 0.0:
		if _i >= 0 and _frames > 1:
			print("GLITCH FPS %d %.0f average, slowest frame %d ms" % [_i, _frames * 1e6 / maxf(1.0, Time.get_ticks_usec() - _since), _slowest])
		if shots != "" and _samples > 0:
			DirAccess.make_dir_recursive_absolute(shots)
			game.get_viewport().get_texture().get_image().save_png("%s/%02d.png" % [shots, _i])
		_i += 1
		if _i >= mini(spots, _places.size()):
			for k in _count:
				print("GLITCH TOTAL %-26s %d" % [k, _count[k]])
			print("GLITCH DONE %d places, %d samples" % [_i, _samples])
			game.quit_game(0)
			return
		_t = secs + 1.5
		_was.clear()
		var road := MapData.get_map().nearest_road(_places[_i], 60.0)
		var at: Vector3 = _places[_i]
		if not road.is_empty():
			at = MapData.get_map().walk_pos(road.e, 1.0, road.s, 0.0)
		game._teleport(at + Vector3(0, 0.2, 0))
		print("GLITCH PLACE %d %s" % [_i, at.round()])
		if not road.is_empty():
			game.cam.yaw = atan2(-road.dir.x, -road.dir.z)
		game.cam.snap()
		return
	if game._rescue_t > 0.0 and not _rescued:
		_count["Adi fell out of the world"] = _count.get("Adi fell out of the world", 0) + 1
	_rescued = game._rescue_t > 0.0
	if _t > secs:
		return                       # settling after the jump
	_samples += 1
	if shots != "":
		return
	_people()
	_vehicles(delta)


func _in_wall(p: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = r
	q.shape = ball
	q.transform.origin = p
	q.collision_mask = 1
	return not game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ground_gap(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.9, 0), p - Vector3(0, 3.0, 0), 1)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
	return 0.0 if hit.is_empty() else p.y - hit.position.y


func _person(kind: String, id: String, p: Vector3) -> void:
	if p.y < -10.0:
		return
	if _in_wall(p + Vector3(0, 1.1, 0), 0.2):
		_note(kind + " in a wall", "%s at %s" % [id, p.snappedf(0.1)])
	var gap := _ground_gap(p)
	if gap > 0.12:
		_note(kind + " floating", "%s at %s, %.2f m up" % [id, p.snappedf(0.1), gap])
	elif gap < -0.12:
		_note(kind + " sunk", "%s at %s, %.2f m down" % [id, p.snappedf(0.1), gap])
	if _was.has(id):
		var d := p.distance_to(_was[id])
		if d > 0.6 and p.distance_to(game.player.global_position) < 45.0 and d < 30.0:
			_note(kind + " jumped", "%s moved %.1f m in a tick near %s" % [id, d, p.snappedf(0.1)])
		elif d >= 30.0 and p.distance_to(game.player.global_position) < 35.0:
			_note(kind + " popped in", "%s at %.0f m" % [id, p.distance_to(game.player.global_position)])
	_was[id] = p


func _people() -> void:
	var tick := _samples % 6
	for n: Npc in game.npcs.npcs:
		_person("npc", n.name, n.global_position)
	for i: int in game.crowd.instance_total():
		if i % 6 == tick or _was.has("c%d" % i):
			_person("walker", "c%d" % i, game.crowd.walker_xf(i).origin)


func _vehicles(_delta: float) -> void:
	var cars: Array = game.traffic.cars
	for i in cars.size():
		var c: RoadTraffic.Car = cars[i]
		if not c.body.visible:
			continue
		var p := c.body.global_position
		var far := p.distance_to(game.player.global_position)
		var id := "t%d" % i
		if far < 110.0:
			if _in_wall(p + Vector3(0, 1.0, 0), 0.4):
				_note("traffic in a wall", "%s at %s" % [c.kind, p.snappedf(0.1)])
			if _was.has(id) and p.distance_to(_was[id]) > 1.2:
				_note("traffic jumped", "%s %.1f m in a tick at %.0f m, near %s" % [c.kind, p.distance_to(_was[id]), far, p.snappedf(0.1)])
			var f := -c.body.global_basis.z
			if _was.has(id + "f") and f.angle_to(_was[id + "f"]) > 0.35:
				_note("traffic snapped round", "%s %.0f degrees in a tick near %s" % [c.kind, rad_to_deg(f.angle_to(_was[id + "f"])), p.snappedf(0.1)])
			_was[id + "f"] = f
			for j in range(i + 1, cars.size()):
				var o: RoadTraffic.Car = cars[j]
				if o.body.visible and _overlap(c, o):
					_note("traffic overlapping", "%s and %s near %s" % [c.kind, o.kind, p.snappedf(0.1)])
		else:
			_was.erase(id + "f")
		_was[id] = p
	for v: Vehicle in game.vehicles:
		if v.global_position.distance_to(game.player.global_position) < 120.0 and _in_wall(v.global_position + Vector3(0, 1.0, 0), 0.3):
			_note("parked vehicle in a wall", "%s at %s" % [v.kind, v.global_position.snappedf(0.1)])


## Do two traffic boxes really cut into each other (ends and middle)?
func _overlap(a: RoadTraffic.Car, b: RoadTraffic.Car) -> bool:
	if a.body.global_position.distance_to(b.body.global_position) > (a.length + b.length) * 0.5:
		return false
	var inv := a.body.global_transform.affine_inverse()
	var half := a.shape.size * 0.5
	for k in [-0.45, -0.2, 0.0, 0.2, 0.45]:
		var q: Vector3 = inv * (b.body.global_transform * Vector3(0, 0, b.length * k))
		if absf(q.x) < half.x - 0.05 and absf(q.z) < half.z - 0.05:
			return true
	return false
