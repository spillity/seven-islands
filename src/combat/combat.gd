class_name Combat
extends Node3D
## Guns, getting hurt and falling down (research/weapons, approved by Aarsh
## Dec 20 2026). One node in the game world owns:
## - Adi's Arsenal, his health and what happens when it runs out
##   (hospital: pay the bill, lose the guns, no game over);
## - shooting: a hitscan ray from the camera centre, checked again from
##   the muzzle so walls stop bullets; street walkers are tested as
##   capsules and promoted to a full Victim with a ragdoll when hit;
## - the pool of Victims, the caps on live ragdolls, freezing settled
##   bodies, clearing them after 30 s or 400 m;
## - gunfire as a crime: witnesses, heat 2-5, crowd panic;
## - hostiles: mission goons and, at heat 4+, armed cops who shoot back;
## - mission steps "shoot" (bottles), "fight" (put the goons down) and
##   "give" (a gun handed over), and Lobo's stall for guns and rounds;
## - no-fire zones (shrines, the Visarjan procession);
## - the blood setting (F8, or BLOOD on touch), saved in user://combat.cfg.

signal player_down

const MAX_HP := 100.0
const REGEN_DELAY := 7.0
const REGEN_RATE := 5.0
const BODY_TIME := 30.0
const BODY_FAR := 400.0
const CIV_FAR := 90.0
const SETTINGS := "user://combat.cfg"
const SHOT_MASK := 1 | 2 | 4 | 8 | Victim.LAYER | Ragdoll.LAYER
const PUNCH_R := 2.0
## places where a gun stays in the bag
const NO_FIRE := [["haji_ali", 140.0]]
const NO_FIRE_MISSIONS := ["dhol_1", "a4_dhol", "a4_visarjan", "a4_aai", "home_1"]
const LOBO_AT := ["colaba_tip", 22.0, 14.0]
const HOSPITAL := ["the_terminus", -46.0, 28.0]
const HOSPITAL_BILL := 2000

var world: Node
var arsenal := Arsenal.new()
var hp := MAX_HP
var blood := true
var god := false                   ## bot: never drops below 1 HP
var phone := false
var max_sim := 12                  ## ragdolls simulating at once
var pool_size := 24
var pool: Array[Victim] = []
var hostiles: Array[Victim] = []   ## mission goons and armed cops
var targets: Array = []            ## shoot step: [{id, pos, node, hit}]
var fight_on := false
var heat_hold := false             ## a mission fight: crimes don't count until its escape step
var _quiet_mission := ""           ## mission whose fight is won but not yet escaped
var kills := 0
var civ_kills := 0
var shots := 0
var hits := 0
var aiming := false
var _menace_t := 0.0               ## before the next look at who a raised gun scares
var aim_at: Victim = null          ## what the crosshair is over (HUD colour)
var hud: CombatHud
var fx: CombatFx
var last_hit_kill := false
var _rng := RandomNumberGenerator.new()
var _hurt_t := 99.0
var _gun_node: Node3D
var _gun_shown := ""
var _los_t := 0.0
var _cop_t := 0.0
var _hip_t := 0.0                  ## firing from the hip raises the gun for a moment
var _nofire_told := false
var folk: StreetFolk               ## everyone who can be hit
var _lobo: Humanoid
var _lobo_marker: WorldMarker
var _punch_cool := 0.0
var _busy := false                 ## a dialogue or cutscene is up: nobody attacks
var range_quiet := false           ## shoot step at Lobo's range: gunfire there is nobody's business


func setup(w: Node) -> void:
	world = w
	name = "Combat"
	_rng.seed = 2012
	var cfg: Node = w.cfg
	phone = OS.has_feature("mobile") or cfg.smart_npcs <= 10
	max_sim = 3 if phone else 12
	pool_size = 8 if phone else 24
	fx = CombatFx.new()
	fx.max_blood = 16 if phone else 64
	add_child(fx)
	folk = StreetFolk.new()
	folk.setup(w)
	add_child(folk)
	_load_settings()
	for i in pool_size:
		var v := Victim.new()
		v.setup(i * 5 % Humanoid.VARIANTS)
		add_child(v)
		v.retire()
		v.died.connect(_on_died)
		pool.append(v)
	# dress the armed police now, not in the middle of a chase
	for i in 4:
		Humanoid.mesh_for(_hostile_outfit("encounter", i))
		if i < 2:
			Humanoid.mesh_for(_hostile_outfit("cop", i))
	arsenal.load_dict(w.state.guns)
	arsenal.changed.connect(_sync_gun)
	hud = CombatHud.new()
	hud.combat = self
	_refresh_lobo()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		blood = bool(cf.get_value("combat", "blood", true))
	fx.blood = blood


func set_blood(on: bool) -> void:
	blood = on
	fx.blood = on
	if not on:
		fx.clear_blood()
	var cf := ConfigFile.new()
	cf.set_value("combat", "blood", on)
	cf.save(SETTINGS)


func toggle_blood() -> void:
	set_blood(not blood)
	world.hud.toast("Blood: " + ("on (low)" if blood else "off"), 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		toggle_blood()


# ------------------------------------------------------------------ frame

## Called by the world every frame after the camera moved.
func update(delta: float, input: PlayerInput, busy: bool) -> void:
	_busy = busy
	var player: Player = world.player
	var on_foot: bool = player.in_vehicle == null and not world.transit.riding() and world.ride == null
	arsenal.tick(delta)
	_punch_cool = maxf(0.0, _punch_cool - delta)
	_ran_cool = maxf(0.0, _ran_cool - delta)
	_hurt_t += delta
	_menace_t -= delta
	if _hurt_t > REGEN_DELAY and hp < MAX_HP:
		hp = minf(MAX_HP, hp + REGEN_RATE * delta)
	if _no_fire_here(player.global_position):
		if arsenal.current != "":
			arsenal.holster()
			if not _nofire_told:
				world.hud.toast("Not here. The gun stays in the bag.", 2.5)
				_nofire_told = true
	else:
		_nofire_told = false
		if not busy and on_foot:
			if input.cycle_gun:
				var g := arsenal.cycle()
				world.hud.toast(WeaponDefs.get_def(g).name if g != "" else "Gun away", 1.2)
			if input.reload and arsenal.reload():
				_sfx("gun_reload", player.global_position)
	if not on_foot or busy:
		_set_aiming(false, player)
	else:
		_hip_t = maxf(0.0, _hip_t - delta)
		var armed := arsenal.current != ""
		_set_aiming(armed and (input.aim or _hip_t > 0.0), player)
		if input.swap_shoulder:
			world.cam.shoulder = -world.cam.shoulder
		if armed:
			var semi := float(WeaponDefs.get_def(arsenal.current).rpm) < 300.0
			if input.fire_pressed or (input.fire and not semi):
				_hip_t = 1.2
				_set_aiming(true, player)
				trigger()
		elif input.fire_pressed and _punch_cool <= 0.0:
			punch()
	_update_aim_target()
	_tick_people(delta)
	_armed_police(delta)
	_check_fight()
	hud.queue_redraw()


func _set_aiming(on: bool, player: Player) -> void:
	aiming = on
	world.cam.aiming = on
	player.aiming = on
	var g := WeaponDefs.get_def(arsenal.current)
	if on:
		_menace(player)
	player.body.set_aim(("aim_two" if g.get("hold", "one") == "two" else "aim") if on else "", 1.0)


## A gun is up: people in front of it run, and keep running while it is.
func _menace(player: Player) -> void:
	if range_quiet or _menace_t > 0.0:
		return
	_menace_t = 0.7
	var at := player.global_position
	var dir: Vector3 = -world.cam.camera.global_basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var ran := 0
	if world.crowd:
		ran += world.crowd.scare(at, dir)
	for npc: Npc in world.npcs.npcs:
		var d := npc.global_position - at
		d.y = 0.0
		if npc.visible and d.length() < 14.0 and d.dot(dir) > 0.6 * d.length():
			npc.threaten(at, Vector3.ZERO)
			ran += 1
	if ran > 0 and has_node("/root/Audio"):
		get_node("/root/Audio").bark("panic", at + dir * 5.0 + Vector3(0, 1.5, 0), 5.0)


func _sync_gun() -> void:
	var want := arsenal.current
	if want == _gun_shown:
		return
	if _gun_node:
		_gun_node.queue_free()
		_gun_node = null
	_gun_shown = want
	if want != "":
		_gun_node = GunMesh.attach(world.player.body, want)
		_sfx("gun_draw", world.player.global_position)


func _no_fire_here(p: Vector3) -> bool:
	if world.runner.is_running() and NO_FIRE_MISSIONS.has(str(world.runner.mission.get("id", ""))):
		return true
	for z in NO_FIRE:
		if Places.has(z[0]) and Vector2(p.x, p.z).distance_to(_flat(Places.pos(z[0]))) < float(z[1]):
			return true
	return false


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# ------------------------------------------------------------------ shooting

## Pull the trigger of the gun in hand. `at` (world point) aims there
## instead of down the crosshair (the bot, and touch lock-on).
func trigger(at = null) -> String:
	var res := arsenal.pull(_rng)
	var pp: Vector3 = world.player.global_position
	match res:
		"empty":
			_sfx("gun_click", pp)
			if arsenal.reloading():
				_sfx("gun_reload", pp)
		"misfire":
			_sfx("gun_click", pp)
			world.hud.toast("Click. The katta didn't fire.", 1.5)
		"fired":
			_shoot(at)
	return res


func _muzzle() -> Vector3:
	if _gun_node and _gun_node.get_child_count() > 0:
		var mi: Node3D = _gun_node.get_child(0)
		return mi.global_transform * GunMesh.muzzle(arsenal.current)
	return world.player.global_position + Vector3(0, 1.4, 0) - world.player.body.global_basis.z * 0.5


func _shoot(at = null) -> void:
	var gun := arsenal.current
	var g := WeaponDefs.get_def(gun)
	var c: Camera3D = world.cam.camera
	var from := c.global_position
	var fwd := -c.global_basis.z
	var target_pt = at
	if target_pt == null and world.cfg.is_touch():
		# touch: soft lock on the nearest threat in a cone (hostiles first,
		# never someone with their hands up)
		var lock := _lock_target(from, fwd, 9.0)
		if lock:
			target_pt = lock.global_position + Vector3(0, 1.25, 0)
	if target_pt != null:
		fwd = ((target_pt as Vector3) - from).normalized()
	var muzzle := _muzzle()
	shots += 1
	var quiet := range_quiet       # the shot that breaks the last bottle ends the step: still the range
	var spread := float(g.spread) * (0.6 if aiming and _hip_t < 1.1 else 1.4)
	if world.player.velocity.length() > 3.0:
		spread *= 1.6
	for k in int(g.pellets):
		var dir := _jitter(fwd, spread)
		_pellet(from, dir, muzzle, gun)
	if world.online:
		var ray := PhysicsRayQueryParameters3D.create(muzzle, from + fwd * float(g.range), SHOT_MASK, [world.player.get_rid()])
		var end := get_world_3d().direct_space_state.intersect_ray(ray)
		world.online.fired(muzzle, end.position if not end.is_empty() else ray.to, gun)
	fx.muzzle_flash(muzzle)
	_sfx(str(g.sfx), muzzle, 2.0)
	world.cam.kick = deg_to_rad(float(g.recoil)) * 0.12
	world.cam.bump(float(g.recoil) * 0.25)
	if not quiet:
		_gunfire_heard(muzzle, float(g.loud))


func _jitter(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var r := deg_to_rad(deg) * sqrt(_rng.randf())
	var a := _rng.randf() * TAU
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.5:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	return (dir + (side * cos(a) + up * sin(a)) * tan(r)).normalized()


## One pellet: camera ray, then the walkers, then a muzzle check.
func _pellet(from: Vector3, dir: Vector3, muzzle: Vector3, gun: String) -> void:
	var g := WeaponDefs.get_def(gun)
	var rng_m := float(g.range)
	var space := get_world_3d().direct_space_state
	# start the ray level with Adi so things between him and the camera don't count
	var skip := maxf(0.0, (world.player.global_position - from).dot(dir))
	var start := from + dir * skip
	var q := PhysicsRayQueryParameters3D.create(start, start + dir * rng_m, SHOT_MASK, [world.player.get_rid()])
	var hit := space.intersect_ray(q)
	var dist := rng_m if hit.is_empty() else start.distance_to(hit.position)
	var info := {}
	if not hit.is_empty():
		info = {"pos": hit.position, "collider": hit.collider, "normal": hit.normal}
	if world.online:
		var fr: Dictionary = world.online.along(start, dir, dist, info.get("collider"))
		if not fr.is_empty():
			info = {"pos": fr.pos, "friend": fr.friend}
			dist = fr.t
	var tgt := _target_hit(start, dir, dist)
	if not tgt.is_empty():
		_hit_target(tgt)
		return
	var cw: Dictionary = world.crowd.hit_test(start, dir, dist) if world.crowd else {}
	if not cw.is_empty():
		var j: String = Wardrobe.of(world.crowd.body_of(cw.i))[world.crowd._outfit[cw.i]].id
		if not StreetFolk.is_kid(j):
			info = {"pos": cw.pos, "crowd": cw}
			dist = cw.t
	var fk := folk.along(start, dir, dist)
	if not fk.is_empty():
		info = {"pos": fk.pos, "folk": fk.one}
	if info.is_empty():
		return
	# walls between the muzzle and the point stop the bullet there
	var mq := PhysicsRayQueryParameters3D.create(muzzle, info.pos, 1, [world.player.get_rid()])
	var block := space.intersect_ray(mq)
	if not block.is_empty() and block.position.distance_to(info.pos) > 0.3:
		fx.dust(block.position)
		return
	_apply_hit(info, dir, muzzle.distance_to(info.pos), gun)


func _apply_hit(info: Dictionary, dir: Vector3, dist: float, gun: String) -> void:
	var g := WeaponDefs.get_def(gun)
	var v: Victim = null
	var bone := ""
	if info.has("crowd"):
		var cw: Dictionary = info.crowd
		v = _promote(cw.xf, world.crowd.outfit_of(cw.i))
		world.crowd.remove_walker(cw.i)
	elif info.has("folk"):
		v = _knocked(info.folk)
	elif info.has("friend"):
		world.online.shot_friend(info.friend, info.pos, dir, dist, gun)
		hits += 1
		return
	else:
		var col: Object = info.collider
		if world.online and world.online.shot_at(col, info.pos, dir, dist, gun):
			hits += 1
			return
		if col is Victim:
			v = col
		elif col is PhysicalBone3D:
			var n: Node = col
			while n and not (n is Victim):
				n = n.get_parent()
			v = n as Victim
			bone = (col as PhysicalBone3D).bone_name
		elif col is Npc:
			var npc: Npc = col
			v = _promote(npc.global_transform, npc.body.outfit_worn)
			world.npcs.retire_npc(npc)
		elif world.crashes.shot(col, info.pos, dir, float(g.damage)):
			hits += 1
			hud.hit_marker(false)
			return
	if v == null:
		fx.dust(info.pos)
		_sfx("bullet_hit_wall", info.pos, -4.0)
		return
	var part := "body"
	if bone == "":
		part = WeaponDefs.part_at(info.pos.y - v.global_position.y)
		bone = _bone_for(part, info.pos, v)
	else:
		part = "head" if bone == "Head" else ("legs" if bone.contains("Leg") else "body")
	var dmg := WeaponDefs.damage(gun, dist, part)
	var imp := dir * float(g.push) * 11.0 / float(g.pellets)
	var was := v.life
	var res := v.hit(dmg, imp, bone, world.player.global_position)
	hits += 1
	_sfx("bullet_hit_body", info.pos, -2.0)
	if blood:
		fx.splat(Vector3(info.pos.x, v.global_position.y, info.pos.z) + dir * 0.4, 0.3)
	last_hit_kill = res == "dead" and was != Victim.Life.DEAD
	hud.hit_marker(last_hit_kill)
	_crime_for_hit(v, res, was)


func _crime_for_hit(v: Victim, res: String, was: int) -> void:
	if res == "":
		return
	var cop: bool = v.is_police() or v.get_meta("cop", false)
	if res == "dead" and was != Victim.Life.DEAD:
		kills += 1
		if not v.is_hostile():
			civ_kills += 1
		world.state.flags["blood_on_hands"] = true
		_crime(5 if cop else 4)
	elif cop:
		_crime(5)
	elif not v.is_hostile():
		_crime(3)


func _bone_for(part: String, at: Vector3, v: Victim) -> String:
	match part:
		"head": return "Head"
		"legs":
			var right := v.global_basis.x
			return "L_UpperLeg" if (at - v.global_position).dot(right) > 0.0 else "R_UpperLeg"
	return "Chest" if at.y - v.global_position.y > 1.1 else "Spine"


## A pooled Victim standing where `xf` is, with that person's look.
func _promote(xf: Transform3D, who: Dictionary) -> Victim:
	var v := _free_victim(who)
	# a walker's transform faces -Z down the footpath; keep only the yaw
	v.spawn(xf)
	v.set_meta("cop", false)
	return v


## A body in the place of whoever `one` is.
func _knocked(one: StreetFolk.One) -> Victim:
	var v := _promote(one.xf, folk.outfit(one))
	v.set_meta("cop", one.cop)
	folk.take(one, v)
	return v


func _free_victim(who: Dictionary) -> Victim:
	var pick: Victim = null
	for v in pool:
		if not v.in_use and v.body.body_type == Humanoid.body_of(who):
			pick = v
			break
	if pick == null:
		for v in pool:
			if not v.in_use:
				pick = v
				break
	if pick == null:
		# recycle: the oldest body, else the civilian furthest away
		var best := -1.0
		for v in pool:
			var score := v.age + (1000.0 if v.life == Victim.Life.DEAD else 0.0)
			if score > best:
				best = score
				pick = v
		pick.retire()
	pick.body.wear(who)
	return pick


## Fists when no gun is out: a shove that can knock someone over.
func punch() -> void:
	_punch_cool = 0.6
	var p: Vector3 = world.player.global_position
	var fwd: Vector3 = -world.player.body.global_basis.z
	world.player.body.set_state("strike")
	get_tree().create_timer(0.45).timeout.connect(func(): world.player.body.set_state("loco"))
	var best: Victim = null
	var best_d := PUNCH_R
	for v in pool + hostiles:
		if v.in_use and v.is_alive():
			var to := v.global_position - p
			to.y = 0.0
			if to.length() < best_d and to.normalized().dot(fwd) > 0.3:
				best_d = to.length()
				best = v
	var who: StreetFolk.One = null
	for one in folk.near(p, PUNCH_R + 0.5):
		var to := one.xf.origin - p
		if absf(to.y) > 1.0:
			continue
		to.y = 0.0
		if to.length() < best_d and to.normalized().dot(fwd) > 0.3:
			best_d = to.length()
			who = one
	if who != null:
		best = _knocked(who)
	if best == null:
		if world.online and world.online.punched(p, fwd):
			return
		if not _punch_vehicle(p, fwd):
			_sfx("whoosh", p)
		return
	_sfx("punch_1", best.global_position)
	world.cam.bump(2.5)
	world.hit_stop(0.05)
	var was := best.life
	var res := best.hit(_rng.randf_range(12.0, 20.0), fwd * 45.0 + Vector3.UP * 10.0, "Chest", p)
	if res == "hurt":
		best.reel(fwd * 2.6)
	if not best.is_hostile():
		_crime(1 if res == "hurt" else 2, Heat.STREET_MAX)
		best.flee_from(p, 10.0)
	elif best.is_police():
		_crime(2, Heat.STREET_MAX)
	_crime_for_hit(best, res if res == "dead" else "", was)


## Nobody in reach but a vehicle: he thumps that.
func _punch_vehicle(p: Vector3, fwd: Vector3) -> bool:
	for h: float in [0.9, 0.5, 1.3]:
		var from := p + Vector3(0, h, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 1.5, 1 | 2 | 8, [world.player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and world.crashes.thumped(hit.collider, hit.position, fwd):
			return true
	return false


# ------------------------------------------------------------------ road accidents

const HIT_SPEED := 2.2             ## m/s: slower than this they just step aside
const KNOCK_SPEED := 4.5           ## up to here they are sent staggering, faster they go down
const NUDGE_SPEED := 0.5           ## and slower than this nobody minds
const BODY_KG := 60.0
var _ran_cool := 0.0


## People in the way of vehicle `v` this tick are knocked down; returns how
## many. `mine`: Adi is driving, so it can be a crime.
func run_over(v: Vehicle, mine: bool) -> int:
	var sp := v.linear_velocity.length()
	if sp < NUDGE_SPEED:
		return 0
	if sp < HIT_SPEED:
		_nudge(v)
		return 0
	var hit_now: Array[Victim] = []
	for one in folk.near(v.global_position, v.profile.box.z * 0.5 + 2.0):
		if v.covers(one.xf.origin):
			hit_now.append(_knocked(one))
	for w in pool + hostiles:
		if w.in_use and w.is_alive() and not (w in hit_now) and v.covers(w.global_position, 0.2):
			hit_now.append(w)
	var dir := v.linear_velocity / sp
	var fresh := 0
	for w in hit_now:
		if w.is_reeling() and sp < KNOCK_SPEED:
			continue
		fresh += 1
		var side := w.global_position - v.global_position
		side -= dir * side.dot(dir)
		side.y = 0.0
		if sp < KNOCK_SPEED and w.is_alive():
			w.hp = maxf(w.hp - 3.0, Victim.DOWNED_HP + 5.0)
			w.threat = v.global_position
			w.reel(dir * sp * 1.25 + side.normalized() * 2.2)
			_sfx("punch_2", w.global_position)
			continue
		var push := (dir * sp * 0.75 + side.normalized() * 1.5 + Vector3.UP * minf(sp * 0.16, 2.2)) * BODY_KG * 0.35
		var res := w.knock_down(clampf((sp - 3.0) * 6.5, 4.0, 130.0), push, v.global_position)
		if res != "":
			_sfx("bullet_hit_body" if sp > 9.0 else "punch_2", w.global_position)
			if res == "dead" and blood:
				fx.splat(w.global_position + dir * 0.4, 0.4)
			if mine:
				_road_crime(w, res, sp)
			v.lose_momentum(BODY_KG)
	return fresh


## A bumper creeping into somebody standing there: he gets out of its way.
## (Walkers and smart NPCs step aside on their own.)
func _nudge(v: Vehicle) -> void:
	for one in folk.others(v.global_position, v.profile.box.z * 0.5 + 1.0):
		if not v.covers(one.xf.origin, 0.1):
			continue
		var w := _knocked(one)
		var away := one.xf.origin - v.global_position
		w.hit(0.0, Vector3(away.x, 0, away.z).normalized() * 30.0, "Chest", v.global_position)


## A knock is an accident; killing someone, or hitting a cop, is not. During
## a mission a light knock never brings the police.
func _road_crime(w: Victim, res: String, sp: float) -> void:
	if res == "dead":
		kills += 1
		if not w.is_hostile():
			civ_kills += 1
		_crime(2, Heat.STREET_MAX)
	elif w.is_police() or w.get_meta("cop", false):
		_crime(2, Heat.STREET_MAX)
	elif sp > 7.0 and _ran_cool <= 0.0 and not world.runner.is_running():
		_crime(1, Heat.STREET_MAX)
		_ran_cool = 6.0


# ------------------------------------------------------------------ heat

func _crime(level: int, cap := Heat.MAX, heard := 22.0) -> void:
	if range_quiet:
		return
	if heat_hold:
		return
	world.commit_crime(level, cap, heard)


## A shot rang out at `pos`: who heard it, who runs, how wanted Adi is.
func _gunfire_heard(pos: Vector3, loud: float) -> void:
	var witnesses := 0
	if world.crowd:
		witnesses += world.crowd.panic_from(pos, loud)
	for npc in world.npcs.npcs:
		if npc.global_position.distance_to(pos) < loud:
			npc.threaten(pos, Vector3.ZERO)
			witnesses += 1
	for v in pool:
		if v.in_use and not v.is_hostile() and v.global_position.distance_to(pos) < loud:
			v.flee_from(pos, 10.0)
			witnesses += 1
	for u in world.police.units:
		if not u.leaving and u.body.global_position.distance_to(pos) < 100.0:
			witnesses += 3
	if witnesses > 0:
		_crime(2, Heat.MAX, loud)
	if has_node("/root/Audio") and witnesses > 0:
		get_node("/root/Audio").bark("panic", pos + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6)), 2.5)


# ------------------------------------------------------------------ people

func _tick_people(delta: float) -> void:
	var pp: Vector3 = world.player.global_position
	var simulating: Array[Victim] = []
	_los_t -= delta
	var do_los := _los_t <= 0.0
	if do_los:
		_los_t = 0.3
	for v in pool + hostiles:
		if not v.in_use:
			continue
		if v.is_hostile():
			if not v.is_police():
				v.goal = pp
			elif v.kind != "constable":        # PoliceChase tells the havaldars
				v.goal = world.police.believed()
			if do_los and v.is_alive():
				v.sees_target = _los(v.global_position + Vector3(0, 1.5, 0), pp + Vector3(0, 1.3, 0)) and (not v.is_police() or world.police.knows())
		if v.is_stand_in() and (v.is_home() or world.cutscene.active or world.dialogue.is_open()):
			_retire(v)
			continue
		v.tick(delta)
		if v.is_hostile() and v.is_alive():
			_hostile_attack(v, pp, delta)
		var far := v.global_position.distance_to(pp)
		match v.life:
			Victim.Life.DEAD:
				var lim := 3.0 if phone else 6.0
				if v.ragdoll.mode == Ragdoll.Mode.LIMP:
					if v.still_time() > 1.2 or v.ragdoll.limp_t > lim:
						_freeze(v)
					else:
						simulating.append(v)
				if (v.age > BODY_TIME or far > BODY_FAR) and not (v in hostiles and fight_on):
					_retire(v)
			Victim.Life.DOWNED:
				if v.ragdoll.mode == Ragdoll.Mode.LIMP:
					simulating.append(v)
			_:
				if v.is_police() and far > 90.0:
					_retire(v)            # lost him; fresh ones come from nearer by
				elif not v.is_hostile() and (far > CIV_FAR or (v.age > 25.0 and v.mind == Victim.Mind.WALK)):
					_retire(v)
	# cap: the oldest falls freeze first
	if simulating.size() > max_sim:
		simulating.sort_custom(func(a, b): return a.ragdoll.limp_t > b.ragdoll.limp_t)
		for i in simulating.size() - max_sim:
			var v := simulating[i]
			if v.is_stand_in():
				_retire(v)
				continue
			if v.life == Victim.Life.DEAD:
				_freeze(v)
			else:
				v.hit(999.0, Vector3.ZERO)   # a downed body past the cap bleeds out now
				_freeze(v)


func _freeze(v: Victim) -> void:
	v.ragdoll.freeze()
	if blood:
		fx.pool(Vector3(v.ragdoll.hips_position().x, v.global_position.y, v.ragdoll.hips_position().z))


func _retire(v: Victim) -> void:
	v.retire()
	if v in hostiles:
		hostiles.erase(v)
		v.queue_free()


func _on_died(_v: Victim) -> void:
	pass


func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Number of simulating ragdolls right now (bench and tests).
func simulating_count() -> int:
	var n := 0
	for v in pool + hostiles:
		if v.in_use and v.ragdoll.is_simulating():
			n += 1
	return n


func active_count() -> int:
	var n := 0
	for v in pool + hostiles:
		if v.in_use:
			n += 1
	return n


# ------------------------------------------------------------------ hostiles

const ENEMY_GUN := {"goon_gun": [10.0, 1.6], "cop": [11.0, 1.4], "encounter": [14.0, 1.0]}


func _hostile_attack(v: Victim, pp: Vector3, _delta: float) -> void:
	if _busy or v.kind == "constable":
		return                     # he wants to grab Adi, not hurt him
	var d := v.global_position.distance_to(pp)
	if v.armed != "":
		if v.sees_target and d < 30.0 and v.gun_cool <= 0.0:
			var spec: Array = ENEMY_GUN.get(v.kind, [10.0, 1.6])
			v.gun_cool = float(spec[1]) * _rng.randf_range(0.8, 1.4)
			var muzzle := v.global_position + Vector3(0, 1.42, 0) - v.global_basis.z * 0.6
			fx.muzzle_flash(muzzle)
			_sfx(str(WeaponDefs.get_def(v.armed).get("sfx", "gun_pistol")), muzzle, 0.0)
			var moving: float = world.player.velocity.length()
			var chance := clampf(0.55 - d * 0.018, 0.12, 0.55) * (0.55 if moving > 3.0 else 1.0)
			if v.kind == "encounter":
				chance *= 1.3
			if world.player.in_vehicle:
				chance *= 0.4
			if _rng.randf() < chance:
				damage_player(float(spec[0]) * _rng.randf_range(0.8, 1.2), v.global_position)
			else:
				_sfx("bullet_whiz", pp + Vector3(_rng.randf_range(-1, 1), 1.5, _rng.randf_range(-1, 1)), -3.0)
	elif d < 2.0 and v.strike_cool <= 0.0 and world.player.in_vehicle == null:
		v.strike_cool = _rng.randf_range(1.0, 1.5)
		damage_player(_rng.randf_range(7.0, 11.0), v.global_position)
		_sfx("punch_2", pp)


func damage_player(dmg: float, from: Vector3) -> void:
	if hp <= 0.0:
		return
	hp -= dmg
	_hurt_t = 0.0
	hud.hurt(from)
	world.cam.bump(3.0)
	if hp <= 0.0:
		if god:
			hp = 1.0
			return
		hp = 0.0
		player_down.emit()


## Spawn a hostile at `pos` (kind goon_melee, goon_gun, cop, encounter).
func spawn_hostile(kind: String, pos: Vector3, gun := "") -> Victim:
	var v := Victim.new()
	var dress := _hostile_outfit(kind, hostiles.size())
	Humanoid.mesh_for(dress)
	v.setup(0, dress)
	add_child(v)
	var to: Vector3 = world.player.global_position - pos
	to.y = 0.0
	var yaw := atan2(-to.x, -to.z) if to.length() > 0.1 else 0.0
	v.spawn(Transform3D(Basis(Vector3.UP, yaw), pos), kind, gun)
	v.died.connect(_on_died)
	hostiles.append(v)
	return v


## The khaki uniform.
static func cop_outfit(i: int) -> Dictionary:
	var o := Humanoid.outfit(Humanoid.SKINS[i % Humanoid.SKINS.size()], Color(0.66, 0.56, 0.38), Color(0.62, 0.52, 0.36),
		{"look": ["constable", "shinde", "male.guard"][i % 3]})
	o["cols"][4] = Color(0.12, 0.09, 0.07)
	o["cols"][5] = Color(0.66, 0.56, 0.38)
	return o


func _hostile_outfit(kind: String, i: int) -> Dictionary:
	var skin: Color = Humanoid.SKINS[i % Humanoid.SKINS.size()]
	match kind:
		"cop", "constable":
			return cop_outfit(i)
		"encounter":
			return Humanoid.outfit(skin, [Color(0.2, 0.22, 0.26), Color(0.36, 0.3, 0.26), Color(0.9, 0.9, 0.88)][i % 3],
				Color(0.18, 0.2, 0.28), {"look": ["male.local", "raju", "male_heavy.uncle"][i % 3]})
	# goons: vests, loud shirts, a lungi or two
	var tops := [Color(0.85, 0.84, 0.8), Color(0.55, 0.12, 0.14), Color(0.2, 0.35, 0.3), Color(0.72, 0.5, 0.2)]
	var o := Humanoid.outfit(skin, tops[i % tops.size()], [Color(0.2, 0.2, 0.22), Color(0.36, 0.3, 0.42)][i % 2],
		{"look": ["dhobi", "male.local", "male_heavy.shopkeeper", "male_thin.lad"][i % 4]})
	return o


## Heat 4: two armed cops come for Adi; heat 5: the Encounter Squad (four).
func _armed_police(delta: float) -> void:
	var lvl: int = world.heat.level
	var want := 0 if lvl < 4 else (2 if lvl == 4 else 4)
	var cops := hostiles.filter(func(v): return (v.kind == "cop" or v.kind == "encounter") and v.is_alive())
	if cops.size() > want:
		# stood down: they walk off and are gone once out of sight
		for v: Victim in cops.slice(want):
			walk_off(v)
		return
	_cop_t -= delta
	if cops.size() >= want or _cop_t > 0.0 or fight_on or not world.police.knows():
		return
	_cop_t = 5.0
	var at := _cop_spawn_point()
	if at == Vector3.INF:
		return
	var kind := "encounter" if lvl >= 5 else "cop"
	spawn_hostile(kind, at, "pistol" if kind == "encounter" else "revolver")
	if lvl >= 5 and cops.is_empty():
		world.hud.toast("Encounter Squad. They don't do chai-paani.", 3.0)


## A cop who is no longer after Adi goes his way, and is gone once out of sight.
func walk_off(v: Victim) -> void:
	if not v.is_alive() or v.global_position.distance_to(world.player.global_position) > 25.0:
		if v.is_alive():
			_retire(v)
		return
	v.kind = "civilian"
	v.armed = ""
	v._set_gun_mesh("")
	v.body.set_aim("")
	v.mind = Victim.Mind.WALK
	v.flee_from(world.player.global_position, 30.0)


func _cop_spawn_point() -> Vector3:
	var pp: Vector3 = world.player.global_position
	for u in world.police.units:
		if not u.leaving and u.body.global_position.distance_to(pp) < 60.0:
			return u.body.global_position + u.body.global_basis.x * 2.2
	var map := MapData.get_map()
	for attempt in 10:
		var pick := map.random_walk_edge(pp, 45.0, _rng, world.state.month())
		if pick.is_empty():
			continue
		var p := map.walk_pos(pick[0], pick[1], _rng.randf() * map.edge_length(pick[0]), 0.0)
		var d := p.distance_to(pp)
		if d > 22.0 and d < 45.0:
			return p + Vector3(0, 0.2, 0)
	return Vector3.INF


## Touch lock-on: the best target within `cone` degrees of `fwd`.
func _lock_target(from: Vector3, fwd: Vector3, cone: float) -> Victim:
	var best: Victim = null
	var best_s := -1.0
	for v in hostiles + pool:
		if not v.in_use or not v.is_alive():
			continue
		var to := v.global_position + Vector3(0, 1.2, 0) - from
		var d := to.length()
		if d > 50.0:
			continue
		var c := fwd.dot(to / d)
		if c < cos(deg_to_rad(cone)):
			continue
		var s := c - d * 0.002 + (1.0 if v.is_hostile() and v.armed != "" else (0.5 if v.is_hostile() else 0.0))
		if s > best_s:
			best_s = s
			best = v
	return best


func _update_aim_target() -> void:
	aim_at = null
	if not aiming:
		return
	var c: Camera3D = world.cam.camera
	aim_at = _lock_target(c.global_position, -c.global_basis.z, 2.5)


# ------------------------------------------------------------------ missions

## Shoot step: bottles on a wall. targets: [{id, pos}]
func start_targets(list: Array) -> void:
	clear_targets()
	range_quiet = true
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.045
	mesh.height = 0.26
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.42, 0.22)
	mat.roughness = 0.2
	mat.metallic = 0.1
	mesh.material = mat
	var drum := CylinderMesh.new()
	drum.top_radius = 0.29
	drum.bottom_radius = 0.29
	drum.height = 0.9
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.22, 0.32, 0.5)
	dm.roughness = 0.7
	drum.material = dm
	for t in list:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		add_child(mi)
		mi.global_position = t.pos + Vector3(0, 0.13, 0)
		var dr := MeshInstance3D.new()   # the oil drum it stands on
		dr.mesh = drum
		mi.add_child(dr)
		dr.position = Vector3(0, -0.13 - 0.47, 0)
		targets.append({"id": t.id, "pos": t.pos + Vector3(0, 0.13, 0), "node": mi, "bottle": mi, "hit": false})


func clear_targets() -> void:
	range_quiet = false
	for t in targets:
		if is_instance_valid(t.node):
			t.node.queue_free()
	targets.clear()


func _target_hit(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	for t in targets:
		if t.hit:
			continue
		var rel: Vector3 = t.pos - from
		var along := rel.dot(dir)
		if along < 0.0 or along > max_d + 0.2:
			continue
		if (rel - dir * along).length() < 0.2:
			return t
	return {}


func _hit_target(t: Dictionary) -> void:
	t.hit = true
	if is_instance_valid(t.node):
		t.node.mesh = null         # the bottle goes, the drum stays
	_sfx("glass_break", t.pos)
	fx.dust(t.pos)
	hud.hit_marker(false)
	world.runner.target_shot(t.id)


func targets_left() -> int:
	return targets.filter(func(t): return not t.hit).size()


## Fight step: spawn the crew; done when every one is down or dead.
func start_fight(s: Dictionary) -> void:
	end_fight(false)
	fight_on = true
	heat_hold = true
	for e in s.get("enemies", []):
		spawn_hostile(str(e.get("kind", "goon_melee")), e.pos, str(e.get("gun", "")))


func fight_left() -> int:
	return hostiles.filter(func(v): return v.kind.begins_with("goon") and not v.is_out()).size()


func _check_fight() -> void:
	if _quiet_mission != "" and str(world.runner.mission.get("id", "")) != _quiet_mission:
		release_heat()
	if not fight_on:
		return
	if world.runner.step_type() != "fight":
		end_fight(false)
		return
	world.runner.fight_left = fight_left()
	if fight_left() == 0:
		end_fight(true)
		world.runner.fight_done()


func end_fight(won: bool) -> void:
	if not fight_on:
		return
	fight_on = false
	if won:
		# the city hears about it at the mission's own escape step: until then
		# nobody arrests Adi in the middle of the talk that follows
		_quiet_mission = str(world.runner.mission.get("id", ""))
		return
	release_heat()
	for v in hostiles.duplicate():
		if v.kind.begins_with("goon"):
			_retire(v)


## Crimes count again (an escape step began, or the mission is over). The
## escape step sets the wanted level itself.
func release_heat() -> void:
	heat_hold = false
	_quiet_mission = ""


## A gun handed over in a mission.
func give(gun: String, rounds: int) -> void:
	var had := arsenal.owned.has(gun)
	arsenal.give(gun, rounds)
	if not had:
		arsenal.draw(gun)
	var g := WeaponDefs.get_def(gun)
	world.hud.toast("%s: %s" % [g.name, g.desc], 4.0)
	if not had and not world.cfg.is_touch():
		world.hud.toast("Right mouse aims, left mouse fires, R reloads, Q swaps or puts it away", 5.0)


# ------------------------------------------------------------------ hospital

## Adi went down: Seva Hospital, a bill, and the guns are gone.
func hospital_stay() -> Dictionary:
	var bill := mini(HOSPITAL_BILL, int(world.state.money))
	world.state.money -= bill
	var lost := arsenal.has_any()
	arsenal.take_all()
	hp = MAX_HP
	_hurt_t = 99.0
	for v in hostiles.duplicate():
		_retire(v)
	fight_on = false
	release_heat()
	return {"bill": bill, "lost_guns": lost, "pos": hospital_pos()}


static func hospital_pos() -> Vector3:
	return Places.lane_near(Places.pos(HOSPITAL[0]) + Vector3(HOSPITAL[1], 0, HOSPITAL[2]))[0] + Vector3(0, 0.3, 0)


## Busted at heat 4+: the guns go into the evidence room.
func confiscate() -> bool:
	var had := arsenal.has_any()
	arsenal.take_all()
	return had


# ------------------------------------------------------------------ Lobo

## Pinto's "arms guy" behind the Colaba fish docks, once Adi has met him.
func _refresh_lobo() -> void:
	var on: bool = world.state.flags.has("met_lobo")
	if on and _lobo == null:
		var o := Humanoid.outfit(Color(0.5, 0.37, 0.3), Color(0.24, 0.3, 0.42), Color(0.86, 0.84, 0.78),
			{"look": "male_heavy.trader", "idle": "idle_cross"})
		_lobo = Humanoid.create(0, o)
		_lobo.name = "Lobo"
		add_child(_lobo)
		var p := lobo_pos()
		_lobo.global_position = p
		_lobo.set_state("loco")
		_lobo_marker = WorldMarker.make(Color(0.85, 0.3, 0.2), false, 2.3)
		add_child(_lobo_marker)
		_lobo_marker.global_position = p


static func lobo_pos() -> Vector3:
	return Places.lane_near(Places.pos(LOBO_AT[0]) + Vector3(LOBO_AT[1], 0, LOBO_AT[2]))[0]


func near_lobo(p: Vector3) -> bool:
	return _lobo != null and _flat(p).distance_to(_flat(_lobo.global_position)) < 3.0


## E next to Lobo: what he sells, what it costs.
func open_lobo() -> void:
	var st: Object = world.state
	var ids: Array[String] = []
	var choices: Array = []
	for gun in ["revolver", "pistol", "donali"]:
		var g := WeaponDefs.get_def(gun)
		if not arsenal.owned.has(gun):
			ids.append("buy:" + gun)
			choices.append({"text": "%s, ₹%d" % [g.name, int(g.price)]})
	for gun in arsenal.owned:
		var g := WeaponDefs.get_def(gun)
		ids.append("ammo:" + gun)
		choices.append({"text": "%d rounds for the %s, ₹%d" % [int(g.ammo_pack), g.name, int(g.ammo_price)]})
	ids.append("")
	choices.append({"text": "\"Nothing. Just looking.\""})
	world.dialogue.open({"lines": [["Lobo", "Pinto's boy. Cash only, no receipts, and you never came here."],
		["Lobo", "Bol. What do you need?"]], "choices": choices})
	world._dialog_cb = func(choice: int) -> void:
		var pick: String = ids[choice] if choice >= 0 and choice < ids.size() else ""
		if pick == "":
			return
		var gun := pick.get_slice(":", 1)
		var g := WeaponDefs.get_def(gun)
		var price := int(g.price) if pick.begins_with("buy:") else int(g.ammo_price)
		if st.money < price:
			world.hud.toast("Lobo laughs. \"Come back with ₹%d.\"" % price, 2.5)
			return
		st.money -= price
		if pick.begins_with("buy:"):
			arsenal.give(gun)
			arsenal.draw(gun)
			world.hud.toast("Bought the %s (−₹%d)" % [g.name, price], 2.5)
		else:
			arsenal.add_ammo(gun, int(g.ammo_pack))
			world.hud.toast("+%d rounds (−₹%d)" % [int(g.ammo_pack), price], 2.0)
		_sfx("gun_reload", world.player.global_position)


func refresh_story() -> void:
	_refresh_lobo()


func _sfx(id: String, pos: Vector3, vol := 0.0) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").sfx(id, pos, vol)
