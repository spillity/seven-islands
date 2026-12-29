class_name GroundGames
extends Node
## The games people play in places of their own (cricket, Holi, kites, carrom...),
## for whoever is in the room (ONLINE.md). Holds the matches, and is the only thing the
## rest of the game talks to about them.

const CRICKET := 1
const FOOTBALL := 2
const HOLI := 3
const HANDI := 4                     ## dahi handi
const KITES := 5
const CARROM := 6
const FISHING := 7
const RACE := 9                    ## through the city, so not in AT
const DASH := 10
const AUTO_FOOTBALL := 11
const BARAAT := 12                 ## a wedding procession: through the city too
## Where each is played. Cricket bowls along the stadium's long strip with the
## sun behind the batter's camera.
const AT := {CRICKET: [Vector3(1495.54, 0.09, 5043.6), -1.5416 + PI], FOOTBALL: [Vector3(1489.0, 0.09, 4922.0), 0.217],
	HOLI: [Vector3(867.8, 0.09, 4163.9), -0.75], HANDI: [Vector3(913.0, 0.09, 3643.1), 0.0],
	KITES: [Vector3(852.0, 0.1, 4192.0), 2.705],              # Chowpatty, facing the sea
	CARROM: [Vector3(1178.4, 0.0, 4155.2), 0.0],              # the yard beside Adi's building
	AUTO_FOOTBALL: [Vector3(1678.0, 0.09, 5610.1), 0.0],      # Anda Maidan, between its pavilion and its railing
	FISHING: [Vector3(1975.0, 0.0, 5938.0), -PI / 2.0]}       # the quay at Darya Darwaza; FishingMatch.SPOTS has the others
const NEAR := {CRICKET: 40.0, FOOTBALL: 27.0, HOLI: 22.0, HANDI: 14.0, KITES: 16.0, CARROM: 3.6, FISHING: 9.0, AUTO_FOOTBALL: 32.0}      ## m from the middle where E begins a game
const AWAY := 95.0                 ## m: further off than this somebody has left
const PIN := Color(0.55, 0.85, 0.35)
const INVITE_FOR := 25.0
const ARRIVE_LEAST := 0.5          ## s
const ARRIVE_MOST := 12.0

var online: Online
var world: Node
var matches := {}                  ## kind -> GroundMatch
var _sets := {}
var _cam: Camera3D
var _hud: MatchHud
var _invite := 0                   ## the kind of game I was last asked to
var _invite_t := 0.0
var _j_was := false
var _away_t := 0.0
var arriving := 0.0                ## s since I was sent to a ground that is still being built, 0 = there
var _calm := 0                     ## frames in a row with nothing left to build


func setup(o: Online) -> void:
	online = o
	world = o.world
	name = "GroundGames"
	process_physics_priority = 12      # after the player has moved
	for kind: int in AT:
		var m := _new(kind)
		var ball_r := 0.1
		var mat := StandardMaterial3D.new()
		if kind == CRICKET:                 # a tennis ball
			ball_r = 0.075
			mat.albedo_color = Color(0.80, 0.93, 0.22)
			mat.emission_enabled = true
			mat.emission = Color(0.35, 0.42, 0.06)
		elif kind == FOOTBALL:
			ball_r = 0.13
			mat.albedo_texture = GroundSet.football_skin()
		elif kind == AUTO_FOOTBALL:
			ball_r = AutoFootball.BALL_R
			mat.albedo_texture = GroundSet.football_skin()
		mat.roughness = 0.8
		matches[kind] = m
		m.name = {CRICKET: "Cricket", FOOTBALL: "Football", HOLI: "Holi", HANDI: "DahiHandi", KITES: "Kites", CARROM: "Carrom", FISHING: "Fishing", AUTO_FOOTBALL: "AutoFootball"}[kind]
		world.add_child(m)
		m.set_up(self, kind, Transform3D(Basis(Vector3.UP, AT[kind][1]), AT[kind][0]), ball_r, mat)
		m._begin()
		if kind == CRICKET or kind == FOOTBALL:     # the others draw their own things
			var s := GroundSet.new()
			s.setup("cricket" if kind == CRICKET else "football")
			m.add_child(s)
			_sets[kind] = s
	for kind: int in [RACE, DASH, BARAAT]:
		var m: RoamMatch = {RACE: CityRace, DASH: TrainDash, BARAAT: Baraat}[kind].new()
		matches[kind] = m
		world.add_child(m)
		m.set_up(self, kind, Transform3D.IDENTITY, 0.1, null)
		m._begin()
	_cam = Camera3D.new()
	_cam.name = "MatchCamera"
	_cam.near = 0.15
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(_cam)
	_hud = MatchHud.new()
	_hud.games = self
	online.hud.get_parent().add_child(_hud)


static func _new(kind: int) -> GroundMatch:
	match kind:
		CRICKET: return CricketMatch.new()
		HOLI: return HoliMatch.new()
		HANDI: return HandiMatch.new()
		FOOTBALL: return FootballMatch.new()
		KITES: return KiteMatch.new()
		CARROM: return CarromMatch.new()
		AUTO_FOOTBALL: return AutoFootball.new()
	return FishingMatch.new()


## The middle of a game's ground, now.
func at(kind: int) -> Vector3:
	return matches[kind].home if matches[kind] is RoamMatch else matches[kind].global_position


func ground_set(kind: int) -> GroundSet:
	return _sets[kind]


## The match I play in, or null.
func mine() -> GroundMatch:
	for m: GroundMatch in matches.values():
		if m.my_place() >= 0:
			return m
	return null


## A match I stand beside without playing.
func watching() -> GroundMatch:
	var best: GroundMatch = null
	var least := 60.0
	for k: int in matches:                 # Holi and the kites are neighbours: the nearer one
		if matches[k] is RoamMatch:
			continue
		var d: float = world._focus().distance_to(at(k))
		if matches[k].on() and d < least:
			least = d
			best = matches[k]
	return best


func until_start(m: GroundMatch) -> float:
	return maxf(m.gather_secs() - (m.age() - m.phase_t), 0.0)


# ------------------------------------------------------------------ every tick

func _physics_process(delta: float) -> void:
	for k: int in matches:
		var m: GroundMatch = matches[k]
		m.tick(delta)
		if AT.has(k) and m.my_place() >= 0 and m._was_in >= 0:
			_away_t = _away_t + delta if world._focus().distance_to(at(k)) > AWAY else 0.0
			if _away_t > 1.5:
				_away_t = 0.0
				m.leave()


func _process(delta: float) -> void:
	_arrive(delta)
	_invite_t -= delta
	for k: int in matches:
		if _sets.has(k):
			_sets[k].visible = world._focus().distance_to(at(k)) < 260.0
		matches[k].frame(delta)
	var j := Input.is_physical_key_pressed(KEY_J)
	if j and not _j_was and _invite_t > 0.0 and mine() == null:
		join(_invite)
	_j_was = j


## The street at the ground is built a little every frame behind a card, not all
## at once: in a browser that was a second of frozen picture.
func _arrive(delta: float) -> void:
	if arriving <= 0.0:
		return
	var m := mine()
	arriving += delta
	var ready := m != null and BlockStreamer.has_ground(m.global_position if AT.has(m.kind) else world._focus()) and m.dressed()
	_calm = _calm + 1 if ready else 0
	if m == null or arriving > ARRIVE_MOST or arriving > ARRIVE_LEAST and _calm > 5:
		arriving = 0.0


func join(kind: int) -> void:
	if online.dead > 0.0 or world.crashes.is_adi_down():
		return
	var now := mine()
	if now != null and now.kind != kind:
		now.leave()
	_invite_t = 0.0
	(matches[kind] as GroundMatch).start_or_join()


func leave() -> void:
	if mine() != null:
		mine().leave()


## Somebody has begun a game, and I may be anywhere in the city.
func invited(m: GroundMatch) -> void:
	_invite = m.kind
	_invite_t = INVITE_FOR
	if online.chalo._wait_kind == m.kind:     # we have only just driven here for it
		return
	online.hud.say("%s is getting up a game: %s. Press J to join." % [online.link.name_of(m.opened_by), m.title.to_lower()], PIN)


## My keys, before anything else in the game sees them. True while I play.
func take_input(delta: float, inp: PlayerInput, busy: bool) -> bool:
	var m := mine()
	if m == null or m._was_in < 0:
		return false
	if m.phase == GroundMatch.GATHER:
		if m is RoamMatch and not busy:
			(m as RoamMatch)._gather(inp)
		if inp.interact and not busy and m.age() - m.phase_t > 0.5:
			m.start_or_join()
	elif not busy and arriving <= 0.0:
		m._play(delta, inp)
	inp.interact = false
	inp.talk = false
	inp.fire = false
	inp.fire_pressed = false
	inp.aim = false
	inp.cycle_gun = false
	inp.gun_slot = 0
	inp.gun_step = 0
	inp.gun_wheel = false
	if world.player.held:
		inp.jump = false
	return true


## True if the match has its own camera at the moment.
func camera(delta: float) -> bool:
	var m := mine()
	var e := m.eye(delta) if m != null and m._was_in >= 0 else {}
	if e.is_empty():
		drop_camera()
		return false
	var at := m.global_transform * (e.at as Vector3)
	var to := m.global_transform * (e.to as Vector3)
	var want := Transform3D(Basis.looking_at(to - at, Vector3.UP), at)
	var k := 1.0 - exp(-7.0 * delta)
	if not _cam.current:
		_cam.far = world.cam.camera.far
		_cam.global_transform = want
		_cam.fov = e.fov
		_cam.current = true
	elif e.get("hard", false):              # goes along with something quick
		_cam.global_transform = want
		_cam.fov = e.fov
	else:
		_cam.global_transform = Transform3D(want.basis, _cam.global_position.lerp(at, k)) if _cam.global_position.distance_to(at) < 12.0 else want
		_cam.fov = lerpf(_cam.fov, e.fov, k)
	var f := -_cam.global_basis.z
	world.cam.yaw = atan2(-f.x, -f.z)       # and mine looks the same way when I get it back
	return true


func drop_camera() -> void:
	if _cam != null and _cam.current:
		world.cam.camera.current = true
		world.cam.snap()


## What E would do here, for the line on the screen.
func near_ground(p: Vector3) -> int:
	var best := 0
	for k: int in matches:                      # Holi and the kites are neighbours: the nearer one
		if matches[k].is_near(p, NEAR.get(k, 7.0)) and (best == 0 or p.distance_to(at(k)) < p.distance_to(at(best))):
			best = k
	return best


func prompt(p: Vector3) -> String:
	if mine() != null:
		return ""
	var k := near_ground(p)
	if k == 0:
		return ""
	var m: GroundMatch = matches[k]
	return "E  ·  Join the %s" % m.title.to_lower() if m.on() else "E  ·  Play %s" % m.title.to_lower()


func interact(p: Vector3) -> bool:
	var k := near_ground(p)
	if k == 0 or mine() != null:
		return false
	join(k)
	return true


func pins() -> Array:
	var out: Array = []
	for k: int in matches:
		for g: Array in matches[k].grounds():
			out.append({"pos": g[0], "title": g[1], "kind": "ground", "colour": PIN})
	return out


## Racers driven by the computer are in the way of my traffic.
func add_obstacles(out: Array) -> void:
	for m: GroundMatch in matches.values():
		if m is RoamMatch:
			(m as RoamMatch).add_obstacles(out)


# ------------------------------------------------------------------ on the line

func gone(id: int) -> void:
	for m: GroundMatch in matches.values():
		m.gone(id)


func say_all(w: NetPack.Writer) -> void:
	for m: GroundMatch in matches.values():
		if m.ruling():
			say(m, w)


func say(m: GroundMatch, w: NetPack.Writer) -> void:
	var own := NetPack.Writer.new()
	m.write(own)
	w.u8(NetPack.GAME)
	w.u8(m.kind)
	w.chunk(own.bytes())


func hear(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	var kind := r.u8()
	var own := r.chunk()
	if not r.bad and matches.has(kind):
		matches[kind].hear(own, f, t)


func hear_ask(r: NetPack.Reader, f: NetPlayer) -> void:
	var kind := r.u8()
	var op := r.u8()
	var a := Vector3(r.f32(), r.f32(), r.f32())
	var b := Vector3(r.f32(), r.f32(), r.f32())
	var t := r.u32() / 1000.0
	var n := r.u8()
	if r.bad or not matches.has(kind):
		return
	var m: GroundMatch = matches[kind]
	if m.on() and m.place_of(f.id) >= 0:
		m._overheard(m.place_of(f.id), op, a, b, t, n)
	if m.ruling():
		m._op(f.id, op, a, b, t, n)
