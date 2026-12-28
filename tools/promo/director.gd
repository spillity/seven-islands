extends Node
## One promo shot per run, filmed by Godot's movie writer:
##   godot ... --write-movie out.avi -s tools/promo/shoot.gd -- --new-game --story-from=a4_visarjan --shot=NAME
## Prints "PROMO START <frame>" where the wanted part of the movie begins.

const Drive := preload("res://tools/promo/drive.gd")

var game: Node
var shot := "drone_marine"
var secs := 5.0
var pre := 4.0             ## seconds played unfilmed first
var stills := false        ## draw only one frame a second, to check framing
var _t := 0.0
var _f := 0
var _started := false
var _cam := Camera3D.new()
var _drive: DriveBot
var _a := Vector3.ZERO
var _dir := Vector3.FORWARD


func _ready() -> void:
	process_priority = 500
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.substr(7)
		if a.begins_with("--secs="): secs = float(a.substr(7))
		if a.begins_with("--pre="): pre = float(a.substr(6))
		if a == "--stills": stills = true
	_cam.fov = 75
	_cam.far = 700
	add_child(_cam)
	RenderingServer.render_loop_enabled = false     # needs --fixed-fps


func _road(place: String) -> void:
	var r := MapData.get_map().nearest_road(Places.pos(place), 80.0)
	_a = r.pos
	_dir = Vector3(r.dir.x, 0, r.dir.z).normalized()


func _set_up() -> void:
	match shot:
		"drone_marine", "drone_city", "drone_fort":
			_road({"drone_marine": "sea_curve", "drone_city": "tapri", "drone_fort": "the_terminus"}[shot])
			game._teleport(_a + Vector3(0, 0.3, 0))
			pre = 2.0
		"scooter": _go("scooter", "tapri")
		"auto": _go("auto", "fort_fountain")
		"taxi": _go("taxi", "sea_flat")
		"bike": _go("motorbike", "colaba_causeway")
		"cops":
			_go("taxi", "chowpatty")
			pre = 9.0
		"crash": _crash()
		"guns":
			var gb := GunBot.new(game, "")
			gb.guns = ["dhamaka", "rocket"]
			add_child(gb)
			pre = 3.8
		"walk":
			_road("tapri")
			var r := MapData.get_map().nearest_road(_a, 40.0)
			var side := 1.0 if MapData.get_map().walk_side_ok(r.e, 1.0) else -1.0
			_a = MapData.get_map().walk_pos(r.e, side, maxf(2.0, r.s - 10.0), 1.0)
			game._teleport(_a + Vector3(0, 0.2, 0))
			for v: Vehicle in game.vehicles.duplicate():
				game._drop_vehicle(v)
			game.cam.yaw = atan2(-_dir.x, -_dir.z)


## A held hatchback across the lane, and Adi's taxi coming at it (as CrashFilm does).
func _crash() -> void:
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
	var c: RoadTraffic.Car = tr.cars[0]
	c.roster = false
	tr._dress(c, "hatch")
	tr._place(c, best, 1, 0, 45.0)
	c.body.reset_physics_interpolation()
	tr.hold(c, 30.0)
	_a = at
	_dir = dir
	pre = 0.4


func _launch() -> void:
	var back := _a - _dir * 22.0 + _dir.cross(Vector3.UP) * 0.5
	var v: Vehicle = game._add_borrowed("taxi", 1, Transform3D(Basis.looking_at(_dir, Vector3.UP), back + Vector3(0, 0.3, 0)))
	game.player.enter(v)
	v.linear_velocity = _dir * 17.0
	game.cam.yaw = atan2(-_dir.x, -_dir.z) - 0.6
	game.cam.pitch = -0.2
	game.cam._manual_t = 99.0
	game.cam.target = v
	game.cam.in_car = true
	game.cam.snap()


func _go(kind: String, place: String) -> void:
	_drive = Drive.new(game, "")
	_drive.kinds = [kind]
	_drive.secs = 999.0
	_drive.place = place
	add_child(_drive)


func _process(delta: float) -> void:
	if game.dialogue.is_open():
		game.dialogue.advance()
	game.hud.visible = false
	game.weather.light.ask("dusk", true)
	if shot.begins_with("on_"):
		_online()
		return
	if _f == 0:
		_set_up()
	_f += 1
	_t += delta
	var k := _t - pre
	if k >= 0.0 and not _started:
		_started = true
		print("PROMO START ", Engine.get_process_frames())
	RenderingServer.render_loop_enabled = _started and (not stills or _f % 30 == 0) or _t > pre - 0.2
	if shot == "crash" and _started and game.player.in_vehicle == null and k < 0.1:
		_launch()
	if shot == "cops" and _t > 2.0:
		if game.heat.level < 3:
			game.heat.crime(3, 3)
		game.combat.hp = 100.0
	if shot.begins_with("drone"):
		var u := clampf(k / secs, 0.0, 1.0)
		var high := lerpf(30.0, 14.0, u)
		_cam.current = true
		game.player.visible = false
		_cam.global_position = _a + _dir * lerpf(-50.0, 0.0, u) + Vector3(0, high, 0)
		_cam.look_at(_a + _dir * lerpf(10.0, 55.0, u) + Vector3(0, 3.0, 0))
	elif shot == "walk":
		game.input.move = Vector2(0, 1) if _t > 1.0 else Vector2.ZERO
		game.cam.yaw = atan2(-_dir.x, -_dir.z)
		game.cam.camera.fov = 72
	elif shot == "cops":
		# from ahead of the taxi, looking back at who is after it
		var v: Vehicle = game.player.in_vehicle
		if v != null:
			var xf := v.get_global_transform_interpolated()
			var fwd := -xf.basis.z
			var want := xf.origin + fwd * 7.0 + Vector3(0, 2.6, 0) + fwd.cross(Vector3.UP) * 1.5
			_cam.global_position = want
			_cam.look_at(xf.origin - fwd * 4.0 + Vector3(0, 0.8, 0))
			_cam.current = true
	elif shot == "guns":
		game.cam.camera.fov = 70
	else:
		game.cam.camera.fov = 78
	if _started and stills and _f % 30 == 0:
		RenderingServer.frame_post_draw.connect(_save.bind(int(k)), CONNECT_ONE_SHOT)
	if k >= secs and shot != "guns":
		game.quit_game(0)


## Online on one computer: the room is on the filmed game's own clock, because
## matches keep real time and filming is slower than that.
func _online() -> void:
	_f += 1
	_t += get_process_delta_time()
	if game.online.link != null:
		game.online.link.room_age = _t
	var k := _t - pre
	if k >= 0.0 and not _started:
		_started = true
		print("PROMO START ", Engine.get_process_frames())
	RenderingServer.render_loop_enabled = _started and (not stills or _f % 30 == 0) or _t > pre - 0.2
	if game.online.hud != null:
		game.online.hud.visible = false       # the room code and score list
	if shot == "on_giant":
		_giant()
	if _started and stills and _f % 30 == 0:
		RenderingServer.frame_post_draw.connect(_save.bind(int(k)), CONNECT_ONE_SHOT)
	if k >= secs:
		game.quit_game(0)


## Adi types VADAPAV on Marine Drive and walks at the camera.
var _cast := false

func _giant() -> void:
	for n in game.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	if _t > 0.5 and _a == Vector3.ZERO:
		_road("tapri")
		game._teleport(_a + Vector3(0, 0.3, 0))
		for v: Vehicle in game.vehicles.duplicate():
			game._drop_vehicle(v)
		# parked cars beside his path give his size away
		var right := _dir.cross(Vector3.UP)
		for row: Array in [["taxi", 6.0, -2.8], ["auto", 8.5, 2.6], ["hatch", 2.5, 3.0], ["scooter", 9.5, -2.0]]:
			game._add_borrowed(row[0], 1, Transform3D(Basis.looking_at(_dir, Vector3.UP), _a + _dir * float(row[1]) + right * float(row[2]) + Vector3(0, 0.4, 0)))
	if _a == Vector3.ZERO:
		return
	if _t > 2.6 and not _cast:
		_cast = true
		game.online.cheats.cast(3)
	game.cam.yaw = atan2(-_dir.x, -_dir.z)
	game.input.move = Vector2(0, 0.6) if _t > 4.0 else Vector2.ZERO
	# low among the passers-by, so the street gives the size away
	_cam.global_position = _a + _dir * 14.0 + _dir.cross(Vector3.UP) * 0.8 + Vector3(0, 1.1, 0)
	_cam.fov = 70
	_cam.look_at(game.player.global_position + Vector3(0, 3.4, 0))
	_cam.current = true


func _save(i: int) -> void:
	get_viewport().get_texture().get_image().save_jpg("/tmp/promo/stills/%s_%02d.jpg" % [shot, i], 0.85)
