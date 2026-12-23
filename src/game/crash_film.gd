class_name CrashFilm
extends Node
## Review films of crashes on a real street (`--crash-film=DIR --new-game`,
## run with --fixed-fps 30): Adi drives into a held traffic car, once per
## TAKES row, and every EVERY-th frame is saved as DIR/<take>_<n>.jpg.
## `--crash-take=N` plays one row only.

## Adi's vehicle, what he hits, speed, metres to the side, seconds
const TAKES := [
	["taxi", "hatch", 17.0, 0.5, 5.0],
	["scooter", "taxi", 13.0, 0.0, 6.5],
	["pahadi", "daudh_lite", 14.0, 0.2, 4.5],
	["hatch", "auto", 15.0, -0.5, 5.0],
]
const EVERY := 2

var game: Node
var out := ""
var _take := -1
var _only := -1
var _t := 0.0
var _f := 0
var _slowest := 0.0


func _init(g: Node) -> void:
	game = g
	name = "CrashFilm"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--crash-film="):
			out = a.substr(13)
		elif a.begins_with("--crash-take="):
			_only = int(a.substr(13))
			_take = _only - 1


func _process(_delta: float) -> void:
	if _take >= 0 and _f % EVERY == 0 and _t < TAKES[_take][4]:
		get_viewport().get_texture().get_image().save_jpg("%s/%d_%03d.jpg" % [out, _take, _f / EVERY], 0.9)
	_f += 1


func _physics_process(delta: float) -> void:
	if game.dialogue.is_open():
		game.dialogue.advance()
	_t -= delta
	_slowest = maxf(_slowest, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if _t > 0.0:
		return
	if _take >= 0:
		print("CrashFilm: take %d, slowest physics tick %.1f ms" % [_take, _slowest])
	_take += 1
	if _take >= TAKES.size() or (_only >= 0 and _take > _only):
		game.quit_game(0)
		return
	_set_up(TAKES[_take])


func _set_up(row: Array) -> void:
	var map := MapData.get_map()
	var tr: RoadTraffic = game.traffic
	var road := map.nearest_road(Places.pos("tapri"), 200.0)
	var best := -1
	for e: int in map.edges_in_rect(Rect2(road.pos.x - 250, road.pos.z - 250, 500, 500)):
		if map.e_rank[e] <= 2 and map.edge_length(e) > 65.0 and map.is_land_at(map.edge_point(e, 30.0)) and map.district_open(map.edge_point(e, 30.0), 6):
			best = e
			break
	var at := map.lane_point(best, 1, 0, 45.0)
	var dir := (map.lane_point(best, 1, 0, 47.0) - at).normalized()
	game._teleport(at - dir * 20.0 + Vector3(0, 0.3, 0))
	BlockStreamer.update_focus(at)
	BlockStreamer.flush()
	tr.focus = at
	tr.clear_around(at, 60.0)
	var c: RoadTraffic.Car = tr.cars[_take]
	c.roster = false
	tr._dress(c, row[1])
	c.e = best
	c.dir = 1
	c.lane = 0
	c.s = 45.0
	c.turning = false
	tr._apply(c, at, dir)
	c.body.reset_physics_interpolation()
	tr.hold(c, 30.0)
	var right := dir.cross(Vector3.UP)
	var back := at - dir * 22.0 + right * float(row[3])
	var v: Vehicle = game._add_borrowed(row[0], 1, Transform3D(Basis.looking_at(dir, Vector3.UP), back + Vector3(0, 0.3, 0)))
	game.player.enter(v)
	v.linear_velocity = dir * float(row[2])
	game.cam.yaw = atan2(-dir.x, -dir.z) - 0.6
	game.cam.pitch = -0.2
	game.cam._manual_t = 99.0
	game.cam.target = v
	game.cam.in_car = true
	game.cam.snap()
	_t = row[4]
	_f = 0
	_slowest = 0.0
