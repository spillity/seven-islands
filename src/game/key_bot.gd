class_name KeyBot
extends Node
## Drives with real key presses (`--key-bot --new-game`): the events go through
## the input map, the steering and the camera exactly as a player's do, so it
## feels what they feel. One vehicle per run (`--key-kind=taxi`), a set of
## moves on a long open road (`--key-moves=launch,corner,...`, default all).
## Prints one KEY line every 0.1 s and a summary per move; `--shots-out=DIR`
## saves a picture every `--key-shot=0.5` seconds.

## Each move: [entry speed km/h, [[seconds, keys held], ...]]
const MOVES := {
	"launch": [0, [[4.0, "W"], [1.5, ""], [3.0, "S"], [1.5, "W"]]],
	"taps": [40, [[1.0, "W"], [0.12, "WD"], [1.0, "W"], [0.12, "WA"], [1.0, "W"], [0.25, "WA"], [1.0, "W"], [0.25, "WD"], [1.2, "W"]]],
	"corner": [35, [[0.5, "W"], [0.4, "S"], [1.3, "D"], [0.6, "WD"], [1.5, "W"]]],
	"sweep": [50, [[0.5, "W"], [2.5, "WA"], [1.5, "W"]]],
	"flick": [45, [[0.5, "W"], [0.6, "WD"], [0.6, "WA"], [1.5, "W"]]],
	"brake": [45, [[0.5, "W"], [2.5, "S"], [0.5, ""]]],
	"trail": [45, [[0.5, "W"], [1.2, "SA"], [1.0, "WA"], [1.0, "W"]]],
	"hb_line": [45, [[0.5, "W"], [3.0, "_"], [0.5, ""]]],
	"hb_tap": [45, [[0.5, "W"], [0.2, "D"], [0.4, "D_"], [0.8, "W"], [1.5, "W"]]],
	"hb_hold": [45, [[0.5, "W"], [0.2, "D"], [1.8, "D_"], [1.5, "W"]]],
	"hb_gas": [45, [[0.5, "W"], [1.2, "WD_"], [1.5, "W"]]],
}
const CODES := {"W": KEY_W, "A": KEY_A, "S": KEY_S, "D": KEY_D, "_": KEY_SPACE}

var game: Node
var out_dir := ""
var kind := "taxi"
var moves: Array = MOVES.keys()
var shot_every := 0.5
var quiet := false
var pad := false                  ## `--key-pad`: on a bare slab over the city, nothing to hit
var _slab: StaticBody3D
var _i := -1
var _t := 0.0
var _seg := 0
var _seg_t := 0.0
var _v: Vehicle
var _held := ""
var _next_log := 0.0
var _next_shot := 0.0
var _wait := 0.0
var _edge := -1
var _stat := {}
var _yaw0 := 0.0
var _turned := 0.0
var _was_yaw := 0.0


func _init(g: Node, shots: String) -> void:
	game = g
	out_dir = shots
	name = "KeyBot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key-kind="):
			kind = a.substr(11)
		elif a.begins_with("--key-moves="):
			moves = Array(a.substr(12).split(","))
		elif a.begins_with("--key-shot="):
			shot_every = float(a.substr(11))
		elif a == "--key-pad":
			pad = true
		elif a == "--key-quiet":
			quiet = true


static func hold_keys(was: String, now: String) -> void:
	for c: String in CODES:
		var a := was.contains(c)
		var b := now.contains(c)
		if a == b:
			continue
		var ev := InputEventKey.new()
		ev.physical_keycode = CODES[c]
		ev.keycode = CODES[c]
		ev.pressed = b
		Input.parse_input_event(ev)


func _press(now: String) -> void:
	hold_keys(_held, now)
	_held = now


func _physics_process(delta: float) -> void:
	if game.dialogue.is_open():
		game.dialogue.advance()
	if _i >= 0 and _wait > 0.0:                # settle on the road first
		_wait -= delta
		if _wait <= 0.0:
			_v.linear_velocity = -_v.global_basis.z * float(MOVES[moves[_i]][0]) / 3.6
			_v._prev_v = _v.linear_velocity
		return
	if _i >= 0 and _seg < MOVES[moves[_i]][1].size():
		var row: Array = MOVES[moves[_i]][1][_seg]
		_press(row[1])
		_seg_t += delta
		_t += delta
		if _seg_t >= float(row[0]) - 0.001:
			_seg += 1
			_seg_t = 0.0
		_look()
		return
	if _i >= 0:
		_report()
	_press("")
	_i += 1
	if _i >= moves.size():
		game.quit_game(0)
		return
	_start()


func _start() -> void:
	var map := MapData.get_map()
	if _edge < 0:
		var best := 0.0
		for e in map.e_a.size():
			var mid := map.edge_point(e, map.edge_length(e) * 0.5)
			if map.e_rank[e] <= 1 and map.edge_length(e) > best and map.district_open(mid, game.state.month()):
				best = map.edge_length(e)
				_edge = e
		print("KeyBot: road %d, %.0f m long" % [_edge, best])
	game.heat.clear()
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	for v: Vehicle in game.vehicles.duplicate():
		game._drop_vehicle(v)
	var at := map.lane_point(_edge, 1, 0, 12.0)
	if pad:
		at.y = 60.0
		if _slab == null:
			_slab = StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			cs.shape.size = Vector3(900, 2, 900)
			cs.position = Vector3(at.x, 59.0, at.z)
			_slab.add_child(cs)
			game.add_child(_slab)
	var dir := (map.lane_point(_edge, 1, 0, 16.0) - map.lane_point(_edge, 1, 0, 12.0)).normalized()
	game._teleport(at + Vector3(0, 0.3, 0))
	BlockStreamer.update_focus(at)
	BlockStreamer.flush()
	game.traffic.focus = at
	game.traffic.clear_around(at, 160.0)
	_v = game._add_borrowed(kind, 1, Transform3D(Basis.looking_at(dir, Vector3.UP), at + Vector3(0, 0.3, 0)))
	game.player.enter(_v)
	game.cam.target = _v
	game.cam.yaw = atan2(-dir.x, -dir.z)
	game.cam.snap()
	_yaw0 = _v.global_rotation.y
	_was_yaw = _yaw0
	_turned = 0.0
	_t = 0.0
	_seg = 0
	_seg_t = 0.0
	_next_log = 0.0
	_next_shot = 0.0
	_wait = 0.8
	_stat = {"slip": 0.0, "lat": 0.0, "yaw": 0.0, "dec": 0.0, "was": -1.0, "cam": 0.0, "from": at}


func _look() -> void:
	var v := _v.linear_velocity
	var sp := _v.speed()
	var flat := Vector3(v.x, 0, v.z)
	var slip := rad_to_deg(atan2(v.dot(_v.global_basis.x), absf(sp))) if flat.length() > 1.5 else 0.0
	var w := _v.angular_velocity.y
	_turned += angle_difference(_was_yaw, _v.global_rotation.y)
	_was_yaw = _v.global_rotation.y
	var view := rad_to_deg(angle_difference(game.cam.yaw, _v.global_rotation.y))
	var acc := (sp - float(_stat.was)) * 30.0 if _stat.was >= 0.0 else 0.0
	_stat.was = sp
	_stat.slip = maxf(_stat.slip, absf(slip))
	_stat.lat = maxf(_stat.lat, absf(w * sp))
	_stat.yaw = maxf(_stat.yaw, absf(w))
	_stat.dec = minf(_stat.dec, acc)
	_stat.cam = maxf(_stat.cam, absf(view))
	if not quiet and _t >= _next_log:
		_next_log += 0.1
		print("KEY %s %-7s t %4.1f [%-3s] %5.1f km/h acc %5.1f steer %5.1f yaw %5.1f/s turned %6.1f slip %5.1f lean %5.1f view %5.1f" % [kind, moves[_i], _t, _held,
			sp * 3.6, acc, rad_to_deg(-_v.steer_angle), rad_to_deg(-w), rad_to_deg(-_turned), slip, rad_to_deg(_v.lean), view])
	if out_dir != "" and _t >= _next_shot and DisplayServer.get_name() != "headless":
		_next_shot += shot_every
		_save.call_deferred("%s/%s_%s_%04d.jpg" % [out_dir, kind, moves[_i], int(_t * 100.0)])


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)


func _report() -> void:
	print("KEYSUM %-10s %-8s end %5.1f km/h, turned %6.1f, max slip %5.1f deg, cornering %4.1f, yaw %5.1f deg/s, braking %4.1f, view off %4.1f deg, moved %4.0f m" % [kind, moves[_i],
		_v.speed() * 3.6, rad_to_deg(-_turned), _stat.slip, _stat.lat, rad_to_deg(_stat.yaw), -float(_stat.dec), _stat.cam, _v.global_position.distance_to(_stat.from)])
