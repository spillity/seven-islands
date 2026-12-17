class_name Bot
extends RefCounted
## Plays the benchmark routes through the same PlayerInput a person uses.
## Deterministic: fixed routes, no randomness, so runs are repeatable.
##
## Scenarios (also the Firebase Test Lab game-loop numbers):
##   1 walk 180s, 2 drive 180s, 3 soak 15 min (drive and walk in turns),
##   4 headroom: the drive route with the frame cap off.

const NAMES := {1: "walk", 2: "drive", 3: "soak", 4: "headroom"}
const DEFAULT_S := {1: 180.0, 2: 180.0, 3: 900.0, 4: 180.0}

var scenario := 1
var duration := 180.0
var t := 0.0
var done := false
var phase := "walk"          ## walk | drive | stop | exit | stroll | board
var cam_yaw := 0.0

var _walk_pts := PackedVector3Array()
var _walk_i := 0
var _loop := PackedVector3Array()
var _loop_i := 1
var _phase_t := 0.0
var _stuck_t := 0.0
var _reverse_t := 0.0
var _shots: Array[float] = []


func _init(s: int, d: float) -> void:
	scenario = s
	duration = d if d > 0.0 else DEFAULT_S.get(s, 180.0)
	_loop = BotRoutes.drive_loop()
	_walk_pts = BotRoutes.walk_route()
	phase = "walk" if s == 1 else "drive"
	_shots = [duration * 0.17, duration * 0.5, duration * 0.83]


func route_name() -> String:
	return NAMES.get(scenario, "free")


func starts_in_taxi() -> bool:
	return scenario != 1


## Returns a screenshot label when one is due this frame, else "".
func due_shot() -> String:
	if not _shots.is_empty() and t >= _shots[0]:
		_shots.pop_front()
		return str(3 - _shots.size())
	return ""


## One bot step. `world` gives player, taxi and traffic.
func step(delta: float, out: PlayerInput, player: Player, taxi: Taxi, traffic: TrafficManager) -> void:
	t += delta
	_phase_t += delta
	out.move = Vector2.ZERO
	out.throttle = 0.0
	out.brake = 0.0
	out.steer = 0.0
	out.sprint = false
	out.interact = false
	out.horn = false
	out.look = Vector2.ZERO
	if t >= duration:
		done = true
		return
	if scenario == 3:
		_soak_schedule(player, taxi)
	match phase:
		"walk", "stroll":
			_walk(out, player)
		"drive":
			_drive(delta, out, taxi, traffic)
		"stop":
			out.brake = 1.0
			if absf(taxi.speed()) < 0.4:
				phase = "exit"
				_phase_t = 0.0
		"exit":
			out.interact = true
			phase = "stroll"
			_phase_t = 0.0
		"board":
			if player.in_vehicle:
				phase = "drive"
				_phase_t = 0.0
				_loop_i = _nearest_loop_index(taxi.global_position)
			elif player.global_position.distance_to(taxi.global_position) < 3.0:
				out.interact = true
			else:
				_walk_to(out, player, taxi.global_position)


## Soak: 100s driving, then park, walk away along the footpath and back, board.
func _soak_schedule(player: Player, taxi: Taxi) -> void:
	if phase == "drive" and _phase_t > 100.0:
		phase = "stop"
		_phase_t = 0.0
	elif phase == "stroll" and _phase_t < 0.05:
		var p := taxi.global_position
		var side := taxi.global_transform.basis.x
		var fwd := -taxi.global_transform.basis.z
		# nearest footpath: out to the kerb on the left, then along it and back
		var kerb := p - side * (CityLayout.WALK_OFFSET - CityLayout.LANE_OFFSETS[0] + 0.5)
		kerb.y = CityLayout.KERB_H
		_walk_pts = PackedVector3Array([kerb, kerb + fwd * 60.0, kerb, p + side * 1.8])
		_walk_i = 0
	elif phase == "stroll" and _walk_i >= _walk_pts.size():
		phase = "board"
		_phase_t = 0.0
	if player.in_vehicle == null and phase == "drive":
		phase = "board"


func _walk(out: PlayerInput, player: Player) -> void:
	while _walk_i < _walk_pts.size():
		var to := _walk_pts[_walk_i] - player.global_position
		to.y = 0
		if to.length() >= 1.2:
			_walk_to(out, player, _walk_pts[_walk_i])
			return
		_walk_i += 1


func _walk_to(out: PlayerInput, player: Player, target: Vector3) -> void:
	var to := target - player.global_position
	to.y = 0
	var d := to.normalized()
	var want_yaw := atan2(-d.x, -d.z)
	cam_yaw = lerp_angle(cam_yaw, want_yaw, 0.15)
	player.camera_yaw = cam_yaw
	# convert the world direction into camera-relative stick input
	var cam_fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	var cam_right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	out.move = Vector2(d.dot(cam_right), d.dot(cam_fwd)).limit_length(1.0)
	out.sprint = to.length() > 4.0


func _nearest_loop_index(p: Vector3) -> int:
	# the next corner ahead: the corner after the closest edge
	var best := 0
	var best_d := INF
	for i in _loop.size():
		var a := _loop[i]
		var b := _loop[(i + 1) % _loop.size()]
		var q := Geometry3D.get_closest_point_to_segment(p, a, b)
		var dd := q.distance_to(p)
		if dd < best_d:
			best_d = dd
			best = (i + 1) % _loop.size()
	return best


func _drive(delta: float, out: PlayerInput, taxi: Taxi, traffic: TrafficManager) -> void:
	var pos := taxi.global_position
	pos.y = 0
	var corner := _loop[_loop_i]
	var prev := _loop[(_loop_i - 1 + _loop.size()) % _loop.size()]
	var nxt := _loop[(_loop_i + 1) % _loop.size()]
	var to_corner := corner - pos
	to_corner.y = 0
	if to_corner.length() < 9.0:
		_loop_i = (_loop_i + 1) % _loop.size()
		return
	# pure pursuit: aim 12m ahead along the path, cutting into the next edge near a corner
	var seg_dir := (corner - prev).normalized()
	var along := (pos - prev).dot(seg_dir)
	var look := along + 12.0
	var seg_len := prev.distance_to(corner)
	var aim: Vector3
	if look < seg_len:
		aim = prev + seg_dir * look
	else:
		aim = corner + (nxt - corner).normalized() * (look - seg_len)
	var fwd := -taxi.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var to_aim := (aim - pos).normalized()
	var ang := fwd.signed_angle_to(to_aim, Vector3.UP)
	out.steer = clampf(-ang * 2.2, -1.0, 1.0)
	var v := taxi.speed()
	var dist_corner := to_corner.length()
	var target_v := 21.5
	if dist_corner < 45.0:
		target_v = lerpf(8.0, 21.5, clampf((dist_corner - 12.0) / 33.0, 0.0, 1.0))
	if absf(ang) > 0.5:
		target_v = minf(target_v, 7.0)
	# keep clear of traffic ahead
	var gap := _gap_ahead(pos, fwd, traffic)
	if gap < INF:
		target_v = minf(target_v, maxf(0.0, (gap - 4.0) * 0.8))
	if _reverse_t > 0.0:
		_reverse_t -= delta
		out.brake = 1.0
		out.steer = -out.steer
		return
	if v < target_v - 0.5:
		out.throttle = clampf((target_v - v) * 0.4, 0.3, 1.0)
	elif v > target_v + 1.0:
		out.brake = clampf((v - target_v) * 0.25, 0.1, 1.0)
	# unstick: no progress while asking to move
	if v < 0.6 and target_v > 3.0:
		_stuck_t += delta
		if _stuck_t > 3.0:
			_stuck_t = 0.0
			_reverse_t = 1.5
	else:
		_stuck_t = 0.0


func _gap_ahead(pos: Vector3, fwd: Vector3, traffic: TrafficManager) -> float:
	var best := INF
	if traffic == null:
		return best
	for c in traffic.cars:
		var rel := c.body.global_position - pos
		rel.y = 0
		var ahead := rel.dot(fwd)
		if ahead < 0.0 or ahead > 35.0:
			continue
		if absf(rel.cross(fwd).y) > 2.0:
			continue
		best = minf(best, ahead - 2.0 - c.length * 0.5)
	return best
