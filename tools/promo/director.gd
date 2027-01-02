extends Node
## One promo shot per run, filmed by Godot's movie writer:
##   godot ... --write-movie out.avi -s tools/promo/shoot.gd -- --new-game --story-from=a4_visarjan --shot=NAME
## Prints "PROMO START <frame>" where the wanted part of the movie begins.

const Drive := preload("res://tools/promo/drive.gd")

var game: Node
var shot := "drone_marine"
var secs := 5.0
var pre := 4.0             ## seconds played unfilmed first
var stills := false        ## draw only one frame in `every`, to check framing
var every := 30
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
		if a.begins_with("--every="): every = int(a.substr(8))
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
		"train": pass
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


## A local pulling into the first open mid-line station, seen from its platform.
var _plat := {}

func _train() -> void:
	var tr: Transit = game.transit
	var map := MapData.get_map()
	if _plat.is_empty():
		for li in tr.net.lines.size():
			var l: TransitNet.Line = tr.net.lines[li]
			for st: Dictionary in l.stations:
				var i := l.station_index(st.id)
				if _plat.is_empty() and i > 0 and i < l.stations.size() - 1 and map.district_open(l.point(float(st.s)), tr.month):
					_plat = {"li": li, "line": l, "st": st}
		var l0: TransitNet.Line = _plat.line
		var fr := TransitWorld.line_frame(l0, float(_plat.st.s) + 45.0)
		game.player.visible = false
		game._teleport(fr[0] + fr[2] * (TransitNet.PLATFORM_EDGE + 3.0) + Vector3(0, TransitWorld.PLAT_Y + 0.3, 0))
		var w: float = tr.trains.next_call(_plat.li, _plat.st.id, 1)[0]
		tr.trains.clock += w - (pre + 4.5) if w > pre + 4.5 else w + TrainService.HEADWAY - (pre + 4.5)
		return
	var l: TransitNet.Line = _plat.line
	var s0 := float(_plat.st.s)
	var k := clampf((_t - pre) / secs, 0.0, 1.0)
	var near := TransitWorld.line_frame(l, s0 + lerpf(42.0, 36.0, k))
	var far := TransitWorld.line_frame(l, s0 - 30.0)
	_cam.global_position = near[0] + near[2] * (TransitNet.PLATFORM_EDGE + 1.3) + Vector3(0, TransitWorld.PLAT_Y + 1.9, 0)
	_cam.fov = 70
	_cam.look_at(far[0] + far[2] * 1.5 + Vector3(0, TransitWorld.PLAT_Y + 1.2, 0))
	_cam.current = true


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
	RenderingServer.render_loop_enabled = (_started and (not stills or _f % every == 0)) or (not stills and _t > pre - 0.2)
	if shot == "crash" and _started and game.player.in_vehicle == null and k < 0.1:
		_launch()
	if shot == "cops" and _t > 2.0:
		if game.heat.level < 3:
			game.heat.crime(3, 3)
		game.combat.hp = 100.0
	if shot == "train":
		_train()
	elif shot.begins_with("drone"):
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
	if _started and stills and _f % every == 0:
		RenderingServer.frame_post_draw.connect(_save.bind(int(k * 30.0)), CONNECT_ONE_SHOT)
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
	RenderingServer.render_loop_enabled = (_started and (not stills or _f % every == 0)) or (not stills and _t > pre - 0.2)
	if game.online.hud != null:
		game.online.hud.visible = false       # the room code and score list
	if shot == "on_autofb" or shot == "on_baraat":
		_match_cam()
	if shot == "on_trip":
		_trip()
	if shot == "on_kite":
		_kite()
	if shot == "on_giant":
		_giant()
	if shot == "on_chappal" or shot == "on_uparse":
		_code()
	if _started and stills and _f % every == 0:
		RenderingServer.frame_post_draw.connect(_save.bind(int(k * 30.0)), CONNECT_ONE_SHOT)
	if k >= secs:
		game.quit_game(0)


func _view() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="): return a.substr(7)
	return "game"


## Auto football or the Baraat Express, played by the net bot, without the
## panels. "game" is the player's own camera; the others stand outside.
func _match_cam() -> void:
	for n in game.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	game.combat.hp = 100.0
	var view := _view()
	if view == "game" or game.online.games == null:
		return
	var from: Vector3
	var at: Vector3
	if shot == "on_autofb":
		var m: AutoFootball = game.online.games.matches[GroundGames.AUTO_FOOTBALL]
		if m.my_place() < 0:
			return
		var ball: Vector3 = m.global_transform * m.ball_at(m.age())
		var side := m.global_basis.x
		if view == "side":                 # low from the boards, following the ball
			from = m.global_position + side * 15.0 + m.global_basis.z * ((ball - m.global_position).dot(m.global_basis.z) * 0.85) + Vector3(0, 3.0, 0)
			at = ball + Vector3(0, 1.4, 0)
		else:                              # behind the ball, low
			from = ball + side * 8.0 + Vector3(0, 2.2, 0)
			at = ball + Vector3(0, 0.4, 0)
	else:
		var m: Baraat = game.online.games.matches[GroundGames.BARAAT]
		if m.my_place() < 0 or m.driver < 0 or m._cake_on == null or not is_instance_valid(m._cake_on):
			return
		var xf := m._cake_on.get_global_transform_interpolated()
		var fwd := -xf.basis.z
		var right := xf.basis.x
		match view:
			"front": from = xf.origin + fwd * 7.5 + right * 2.2 + Vector3(0, 2.4, 0)
			"side": from = xf.origin + right * 6.0 + fwd * 1.0 + Vector3(0, 2.2, 0)
			_: from = xf.origin - fwd * 8.0 + right * 1.0 + Vector3(0, 4.2, 0)
		at = xf.origin + Vector3(0, 1.7, 0) + (fwd * 5.0 if view == "back" else Vector3.ZERO)
	_eye = from if _eye == Vector3.ZERO else _eye.lerp(from, 0.25)
	_look = at if _look == Vector3.ZERO else _look.lerp(at, 0.35)
	_cam.global_position = _eye
	_cam.fov = 70
	_cam.look_at(_look)
	_cam.current = true


## Driving to a game with a full auto (or scooter, or hatchback): the friends are
## made up here, as the net bot's "poser" does, and Adi drives for real.
var ride := "auto"

func _trip() -> void:
	for n in game.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var online: Online = game.online
	if _t > 0.3 and online.friends.is_empty():
		for id: int in [2, 3, 4]:
			online.link.peers[id] = {"name": ["Rohan", "Zoya", "Kabir"][id - 2], "look": id}
			online._on_joined(id)
		game.combat.arsenal.give("pistol", 0)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ride="): ride = a.substr(7)
		_go(ride, "fort_fountain")
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--place="): _drive.place = a.substr(8)
	var v: Vehicle = game.player.in_vehicle
	if v == null or online.friends.is_empty():
		return
	game.combat.hp = 100.0
	var now := Time.get_ticks_msec() / 1000.0
	var yaw := v.global_basis.get_euler().y
	var aim := [0.35, 1.4, -1.5]
	for id: int in [2, 3, 4]:
		var i := id - 2
		online.friends[id].seat = i
		var fits := i < Companion.seats(v)
		online.friends[id].heard({"t": now, "flags": (NetPlayer.PASSENGER | NetPlayer.AIMING) if fits else 0, "pos": v.global_position + Vector3(0, -40, 0),
			"rot": Quaternion(Vector3.UP, yaw + aim[i] + 0.25 * sin(_t * 2.3 + i * 2.0)), "pitch": 0.0, "vel": Vector3.ZERO,
			"gun": ["pistol", "machhar", "sarkari"][i], "hp": 100, "kills": 0, "downs": 0, "ride_of": online.link.id, "ride": online.number_of(v)}, now)
	var view := _view()
	if view == "game":
		game.cam.camera.fov = 78
		return
	var xf := v.get_global_transform_interpolated()
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var from := xf.origin + fwd * 4.6 + right * 2.6 + Vector3(0, 1.7, 0)
	if view == "side": from = xf.origin + right * 4.2 + fwd * 0.8 + Vector3(0, 1.5, 0)
	elif view == "low": from = xf.origin + fwd * 3.8 - right * 2.4 + Vector3(0, 0.8, 0)
	_eye = from if _eye == Vector3.ZERO else _eye.lerp(from, 0.5)
	_cam.global_position = _eye
	_cam.fov = 68
	_cam.look_at(xf.origin + Vector3(0, 1.1, 0))
	_cam.current = true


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
	if _t > pre + 0.6 and not _cast:
		_cast = true
		game.online.cheats.cast(3)
	game.cam.yaw = atan2(-_dir.x, -_dir.z)
	game.input.move = Vector2(0, 0.6) if _t > pre + 1.4 else Vector2.ZERO
	# low among the passers-by, so the street gives the size away
	_cam.global_position = _a + _dir * 14.0 + _dir.cross(Vector3.UP) * 0.8 + Vector3(0, 1.1, 0)
	_cam.fov = 70
	_cam.look_at(game.player.global_position + Vector3(0, 3.4, 0))
	_cam.current = true


## Kite fighting: no score list or key help, and a note of when my kite cuts one.
var _cuts := 0
var _sky_layer: CanvasLayer

func _kite() -> void:
	for n in game.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = n == _sky_layer
	if game.online.games == null:
		return
	if _sky_layer == null:
		_sky_layer = CanvasLayer.new()
		var h: Control = load("res://tools/promo/kite_hud.gd").new()
		h.games = game.online.games
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sky_layer.add_child(h)
		game.add_child(_sky_layer)
	var m: KiteMatch = game.online.games.matches[GroundGames.KITES]
	if m.my_place() >= 0 and m.kites.size() > m.my_place():
		var c: int = m.kites[m.my_place()].cuts
		if c != _cuts and _started:
			print("PROMO CUT ", snappedf(_t - pre, 0.01))
		_cuts = c


## A friend's cheat code, seen by the one it was typed on: Adi runs at the
## camera while it comes for him.
var place := "fort_fountain"
var _eye := Vector3.ZERO

func _code() -> void:
	for n in game.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	if _t > 0.5 and _a == Vector3.ZERO:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--place="): place = a.substr(8)
		_road(place)
		if OS.get_cmdline_user_args().has("--flip"):
			_dir = -_dir
		var right := _dir.cross(Vector3.UP)
		_a += right * _side()
		game._teleport(_a + Vector3(0, 0.3, 0))
		for v: Vehicle in game.vehicles.duplicate():
			game._drop_vehicle(v)
	if _a == Vector3.ZERO:
		return
	game.traffic.clear_around(_a, 70.0)
	game.online.safe = 0.0
	game.combat.hp = 100.0
	var go := _t - pre          # the chase starts with the filming
	game.cam.yaw = atan2(-_dir.x, -_dir.z)
	var down: bool = game.crashes.is_adi_down()
	game.input.move = Vector2(0, 1) if go > -0.5 and not down and not _hit else Vector2.ZERO
	game.input.sprint = true
	if go >= 0.0 and not _cast:
		_cast = true
		var me: int = game.online.link.id
		game.online.cheats._start(1 if shot == "on_chappal" else 0, me, me, game._focus())
		if shot == "on_chappal":
			game.online.cheats._slippers[-1].node.global_position = game.player.global_position - _dir * 34.0 + _dir.cross(Vector3.UP) * -1.0 + Vector3(0, 6.0, 0)
	_hit = _hit or down
	var who: Vector3 = game.crashes.eye().global_position if down else game.player.global_position
	if not _hit:
		# backing away in front of him
		_eye = who + _dir * (3.8 if shot == "on_chappal" else 5.2) + _dir.cross(Vector3.UP) * 1.3 + Vector3(0, 1.5 if shot == "on_chappal" else 1.1, 0)
		_look = who + Vector3(0, 1.6 if shot == "on_chappal" else 2.6, 0)
	else:
		_eye = _eye.lerp(who + _dir * 3.6 + _dir.cross(Vector3.UP) * 1.3 + Vector3(0, 1.8, 0), 0.18)
		_look = _look.lerp(who + Vector3(0, 0.3, 0), 0.25)
	_cam.global_position = _eye
	_cam.fov = 72
	_cam.look_at(_look)
	_cam.current = true


var _hit := false
var _look := Vector3.ZERO

func _side() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="): return float(a.substr(7))
	return 0.0


func _save(i: int) -> void:
	get_viewport().get_texture().get_image().save_jpg("/tmp/promo/stills/%s_%04d.jpg" % [shot, i], 0.85)
