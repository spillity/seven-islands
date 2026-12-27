class_name GunBot
extends Node
## Tries every gun in the street (`--gun-bot --new-game [--shots-out=DIR]`):
## stands three goons up in front of Adi, takes each gun out by its number
## key, and fires it through the ordinary controls while running sideways.
## Reports shots a second, how many hit and how long a goon lasted; then a
## rocket at his own feet, which has to lift him off the ground. Exits 1 if a
## gun did nothing. `--gun-only=pistol,ladi` tries just those.

const EACH := 6.0
const PACE := 0.6                  ## s to one side, then the other

var game: Node
var out_dir := ""
var guns: Array = WeaponDefs.ORDER.duplicate()
var _i := -1
var _t := 0.0
var _tick := 0
var _foes: Array[Victim] = []
var _at := Vector3.ZERO
var _yaw := 0.0
var _shots0 := 0
var _hits0 := 0
var _first := -1.0                 ## when the first shot went
var _last := 0.0
var _down := -1.0
var _bad := 0
var _seen := {}
var _peak := 0.0
var _flight := false


func _init(g: Node, shots: String) -> void:
	game = g
	out_dir = shots
	name = "GunBot"
	process_physics_priority = -20
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gun-only="):
			guns = Array(a.substr(11).split(","))


func _physics_process(delta: float) -> void:
	_t += delta
	_tick += 1
	game.heat.clear()
	game.combat.hp = 100.0
	if game.dialogue.is_open():
		game.dialogue.advance()
	if _i < 0:
		if _t > 4.0:
			_begin()
		return
	if _flight:
		_fly()
		return
	if _t > EACH or _down >= 0.0 and _t > _last + 1.2 and _foes.all(func(v: Victim) -> bool: return not is_instance_valid(v) or v.is_out() or not v.in_use):
		_report()
		_next()
		return
	_play()


func _ready() -> void:
	if out_dir != "":
		RenderingServer.render_loop_enabled = false


func _begin() -> void:
	var lane := Places.lane_near(Places.pos("adi_chawl"))
	_at = lane[0] + Vector3(0, 0.3, 0)
	var dir: Vector3 = lane[1]
	_yaw = atan2(-dir.x, -dir.z)
	game.combat.range_quiet = true
	for v: Vehicle in game.vehicles.duplicate():
		game._drop_vehicle(v)
	for g: String in WeaponDefs.ORDER:
		game.combat.arsenal.give(g, 400)
	_next()


func _next() -> void:
	for v in _foes:
		if is_instance_valid(v) and v in game.combat.hostiles:
			game.combat._retire(v)
	_foes.clear()
	_i += 1
	_t = 0.0
	_first = -1.0
	_down = -1.0
	_seen.clear()
	_stand()
	if _i >= guns.size():
		_flight = true
		_peak = 0.0
		return
	var gun: String = guns[_i]
	var far := 7.0 if int(WeaponDefs.get_def(gun).pellets) > 1 else (24.0 if WeaponDefs.is_scoped(gun) else 12.0)
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	for k in 3:
		var v: Victim = game.combat.spawn_hostile("goon_melee", _at + fwd * (far + k * 1.2) + fwd.cross(Vector3.UP) * (k - 1) * 0.9)
		v.strike_cool = 999.0
		_foes.append(v)
	_shots0 = game.combat.shots
	_hits0 = game.combat.hits


func _stand() -> void:
	game.player.global_position = _at
	game.player.velocity = Vector3.ZERO
	game.player.reset_physics_interpolation()
	game.cam.yaw = _yaw
	game.cam.pitch = -0.02
	game.cam.snap()


func _play() -> void:
	var inp: PlayerInput = game.input
	var gun: String = guns[_i]
	var c: Combat = game.combat
	if c.arsenal.current != gun:
		if _tick % 6 == 0:
			inp.gun_slot = int(WeaponDefs.get_def(gun).slot)
		return
	var foe: Victim = null
	for v in _foes:
		if is_instance_valid(v) and v.in_use and v.is_alive():
			foe = v
			break
	inp.move = Vector2(1.0 if fmod(_t, PACE * 2.0) < PACE else -1.0, 0.0)
	inp.aim = WeaponDefs.is_scoped(gun)
	inp.fire = _t > 0.6 and foe != null
	inp.fire_pressed = inp.fire and _first < 0.0
	if foe != null:
		var low := 0.1 if WeaponDefs.is_blast(gun) else 1.2
		var to: Vector3 = foe.global_position + Vector3(0, low, 0) - game.cam.camera.global_position
		game.cam.yaw = lerp_angle(game.cam.yaw, atan2(-to.x, -to.z), 0.35)
		game.cam.pitch = lerpf(game.cam.pitch, atan2(to.y, Vector2(to.x, to.z).length()), 0.35)
	if c.shots > _shots0:
		if _first < 0.0:
			_first = _t
		_last = _t
		if foe != null and c.shots - _shots0 in [1, 2, 6]:
			_snap("%02d_%s_%d" % [_i, gun, c.shots - _shots0])
	if _down < 0.0 and _first >= 0.0 and foe != _foes[0]:
		_down = _t - _first
	if c.arsenal.reloading() and c.arsenal.reload_frac() > 0.4:
		_snap("%02d_%s_reload" % [_i, gun])


func _report() -> void:
	var c: Combat = game.combat
	var n: int = c.shots - _shots0
	var out := _foes.filter(func(v: Victim) -> bool: return not is_instance_valid(v) or v.is_out() or not v.in_use).size()
	print("GunBot %-11s %3d shots in %.1f s, %3d hits, first goon down after %s, %d of 3 down" % [guns[_i], n,
		_last - _first, c.hits - _hits0, "%.2f s" % _down if _down >= 0.0 else "never", out])
	if n == 0 or out == 0:
		_bad += 1


## Jump, and a rocket at his feet.
func _fly() -> void:
	var inp: PlayerInput = game.input
	var c: Combat = game.combat
	if _t < 0.6:
		c.arsenal.draw("rocket")
		c.arsenal.fill()
		game.cam.pitch = -1.0
		return
	game.cam.pitch = -1.0
	inp.move = Vector2(0, 0.6)
	inp.jump = _t < 0.65
	inp.fire_pressed = _t > 0.72 and _t < 0.76
	_peak = maxf(_peak, game.player.global_position.y - _at.y)
	if _peak > 1.6:
		_snap("99_rocket_jump")
	if _t > 4.0:
		print("GunBot rocket jump: %.1f m up, hp %d, landed %.1f m away" % [_peak, int(c.hp), game.player.global_position.distance_to(_at)])
		if _peak < 1.8:
			_bad += 1
		_flight = false
		set_physics_process(false)
		game.input.gun_wheel = true
		game.input.look = Vector2(0.2, -0.05)
		await get_tree().create_timer(0.4).timeout
		_snap("99_wheel")
		await get_tree().create_timer(0.4).timeout
		game.quit_game(1 if _bad > 0 else 0)


## Draws only the frames it keeps, because the cloud draws very slowly: wants
## --fixed-fps.
func _snap(label: String) -> void:
	if out_dir == "" or _seen.has(label) or DisplayServer.get_name() == "headless":
		return
	_seen[label] = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out_dir.path_join(label + ".jpg"), 0.88)
	RenderingServer.render_loop_enabled = false
