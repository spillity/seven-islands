class_name GroundMatch
extends Node3D
## A game on a ground, for friends in an Online room: eight places in two teams,
## friends in as many as there are friends and computer players in the rest.
##
## One computer, the umpire's, runs the computer players and keeps the score,
## and says how things stand with every packet (`write`). Everybody else asks it
## for things (`ask`). Whoever touches the ball works out where it goes, so a
## bat or a boot answers at once however slow the line is (`_mine_first`). If
## the umpire leaves or goes quiet, the friend with the lowest number carries on
## from the last word.
##
## Everything is in the ground's own metres: x across, z along, this node in
## the middle. Even places are team 0, odd ones team 1.

enum Kind { NONE, CRICKET, FOOTBALL, HOLI, HANDI, KITES, CARROM, FISHING, AUTO_FOOTBALL = 11, BARAAT = 12 }
enum { JOIN = 1, LEAVE, START }    ## ops; each game has its own from 10

const PLACES := 8
const NOBODY := 255
const RUN := 6.2
const SEEN := 170.0                ## m: further off nobody is drawn
const QUIET := 9.0                 ## s without a word from the umpire
const GATHER := 0                  ## the phase every game begins with
const OVER := 99
const TEAMS := ["SEA FACE", "CHAWL"]
const TEAM_COLOURS := [Color(0.13, 0.66, 0.63), Color(0.95, 0.50, 0.16)]
const NAMES := ["Bunty", "Chintu", "Guddu", "Sonu", "Pappu", "Babloo", "Munna", "Raghu"]
const DRESSED := [["male", "student"], ["male_thin", "student"], ["male", "runner"], ["male_thin", "lad"],
	["male", "visitor"], ["male", "local"], ["male_thin", "junior"], ["male_thin", "student"]]


class Place:
	var who := 0                    ## a friend's number, 0 for a computer player
	var pos := Vector3.ZERO
	var yaw := 0.0
	var speed := 0.0
	var act := 0                    ## SportPose
	var act_t := 0.0
	var body: Humanoid              ## only for computer players
	var ring: MeshInstance3D
	var track := NetTrack.new()
	var mind := {}                  ## the umpire's: what this computer player is up to


var games: Node                    ## GroundGames
var online: Online
var link: NetLink
var world: Node
var kind := Kind.NONE
var title := ""
var umpire := 0                    ## friend's number; 0: nobody is playing
var term := 0                      ## goes up when somebody takes over from a silent umpire
var places: Array[Place] = []
var phase := GATHER
var phase_t := 0.0
var opened_by := 0
## the ball
var seq := 0                       ## goes up with every change below
var holder := NOBODY               ## place
var held_t := 0.0
var flight: BallFlight
var before: BallFlight             ## what it was doing until `flight` sets off
var ball: MeshInstance3D
var _ball_r := 0.12                  ## m from its middle to its skin, for how fast it rolls
var _shadow: MeshInstance3D
var _seen_at := Vector3.ZERO
var _ease := Vector3.ZERO
var _guess := {}                   ## what my own touch did, until the umpire has said so
var _own_act := [0, -99.0]
var _was_in := -1
var _rng := RandomNumberGenerator.new()
var _dressed_f := -1
var _grounded := false
var on_the_way := "On the way to the ground"
var lowest := -INF                 ## m: turf that is drawn above what the feet feel
var paint_y := 0.035               ## rings and shadows, above whatever is painted there
var _silent := 0.0                 ## s since the umpire last said how things stand


func set_up(g: Node, what: int, at: Transform3D, ball_r: float, ball_mat: Material) -> void:
	games = g
	online = g.online
	link = online.link
	world = online.world
	kind = what as Kind
	transform = at
	_rng.randomize()
	for i in PLACES:
		places.append(Place.new())
	ball = MeshInstance3D.new()
	_ball_r = maxf(ball_r, 0.12)
	var m := SphereMesh.new()
	m.radius = ball_r
	m.height = ball_r * 2.0
	m.radial_segments = 14 if ball_r < 0.5 else 28
	m.rings = 8 if ball_r < 0.5 else 16
	m.material = ball_mat
	ball.mesh = m
	ball.visible = false
	ball.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ball)
	_shadow = flat_disc(ball_r * 1.5, Color(0.03, 0.03, 0.02, 0.55))
	add_child(_shadow)


static func flat_disc(r: float, col: Color, hole := 0.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 28:
		var a := Vector3(cos(i * TAU / 28.0), 0, sin(i * TAU / 28.0))
		var b := Vector3(cos((i + 1) * TAU / 28.0), 0, sin((i + 1) * TAU / 28.0))
		for v: Vector3 in [a * hole, a * r, b * r, a * hole, b * r, b * hole]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	return mi


# ------------------------------------------------------------------ who is who

func age() -> float:
	return link.room_age


func on() -> bool:
	return umpire != 0


func ruling() -> bool:
	return umpire != 0 and umpire == link.id


func my_place() -> int:
	return place_of(link.id) if on() else -1


func place_of(id: int) -> int:
	if id > 0:
		for i in PLACES:
			if places[i].who == id:
				return i
	return -1


static func team(i: int) -> int:
	return i % 2


func humans() -> Array:
	return places.filter(func(p: Place) -> bool: return p.who > 0).map(func(p: Place) -> int: return p.who)


func called(i: int) -> String:
	if i < 0 or i >= PLACES:
		return ""
	return link.name_of(places[i].who) if places[i].who > 0 else NAMES[i]


## Where somebody is, in the ground's metres.
func where(i: int) -> Vector3:
	var p := places[i]
	if p.who == 0:
		return p.pos
	if p.who == link.id:
		return to_ground((world.player as Player).global_position)
	var f: NetPlayer = online.friends.get(p.who)
	return to_ground(f.global_position) if f != null and f.visible else p.pos


func to_ground(p: Vector3) -> Vector3:
	return global_transform.affine_inverse() * p


func body_of(i: int) -> Humanoid:
	var p := places[i]
	if p.who == 0:
		return p.body
	if p.who == link.id:
		return (world.player as Player).body
	var f: NetPlayer = online.friends.get(p.who)
	return f.body if f != null and f.visible and not f.is_down() else null


## Where it is played, for the map: [[place, name]]; and whether `p` is a place to begin it.
func grounds() -> Array:
	return [[global_position, title]]


func is_near(p: Vector3, r: float) -> bool:
	return p.distance_to(global_position) < r


static func yaw_to(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


static func facing(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


# ------------------------------------------------------------------ opening and shutting

## I am getting a game up.
func open() -> void:
	_clear()
	umpire = link.id
	opened_by = link.id
	term = 1
	phase = GATHER
	phase_t = age()
	_line_up()
	_let_in(link.id)


func close() -> void:
	umpire = 0
	_left()
	for p in places:
		_empty_hands(p.who)
		_undress(p)
		p.who = 0
	_clear()


func _clear() -> void:
	seq += 1
	holder = NOBODY
	flight = null
	before = null
	_guess = {}
	_own_act = [0, -99.0]
	for p in places:
		p.who = 0
		p.act = 0
		p.mind = {}
		p.track = NetTrack.new()
	_begin()


## A friend who plays no more puts away what they held.
func _empty_hands(id: int) -> void:
	var f: NetPlayer = online.friends.get(id)
	if f != null and f.body != null:
		SportPose.on(f.body).show_act(0, 0.0)
		SportPose.on(f.body).give(null)


func _undress(p: Place) -> void:
	for n: Node in [p.body, p.ring]:
		if n != null:
			n.queue_free()
	p.body = null
	p.ring = null


## The umpire: a friend wants to play. They get the place of a computer player
## in the team with fewer friends.
func _let_in(id: int) -> void:
	if place_of(id) >= 0:
		return
	var n := [0, 0]
	for i in PLACES:
		n[team(i)] += 1 if places[i].who > 0 else 0
	var first := 0 if n[0] <= n[1] else 1
	for t: int in [first, 1 - first]:
		for easy: bool in [true, false]:
			for i: int in _order_in(t):
				if places[i].who == 0 and (not easy or not _busy_place(i)):
					places[i].who = id
					_undress(places[i])
					return


func _let_go(id: int) -> void:
	var i := place_of(id)
	if i < 0:
		return
	places[i].pos = where(i)
	places[i].pos.y = 0.0
	places[i].who = 0
	_empty_hands(id)
	places[i].mind = {}
	if holder == i:
		held_t = age()


## Somebody is gone from the room.
func gone(id: int) -> void:
	if not on():
		return
	var lost := umpire == id
	_let_go(id)
	if lost:
		_take_over(id)


func _take_over(from: int) -> void:
	var left := humans().filter(func(h: int) -> bool:
		return h != from and (h == link.id or online.friends.has(h) and (online.friends[h] as NetPlayer).quiet < QUIET))
	if left.is_empty():
		close()
		return
	umpire = left.min()
	if ruling():
		term += 1


func start_or_join() -> void:
	if not on():
		open()
	elif my_place() < 0:
		ask(JOIN)
	elif phase == GATHER:
		ask(START)


func leave() -> void:
	if my_place() < 0:
		return
	ask(LEAVE)
	if ruling():
		if humans().is_empty():
			close()
		else:                          # the rest carry on: somebody else's computer does the work
			umpire = humans().min()
			term += 1
			_silent = 0.0
			games.say(self, online._out)
	_left()


## Anything I ask the umpire.
func ask(op: int, a := Vector3.ZERO, b := Vector3.ZERO, t := 0.0, n := 0) -> void:
	if ruling():
		_op(link.id, op, a, b, t, n)
		return
	var w: NetPack.Writer = online._out
	w.u8(NetPack.GAME_ASK)
	w.u8(kind)
	w.u8(op)
	for x: float in [a.x, a.y, a.z, b.x, b.y, b.z]:
		w.f32(x)
	w.u32(BallFlight.ms(t))
	w.u8(n)


func _op(from: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	match op:
		JOIN: _let_in(from)
		LEAVE: _let_go(from)
		START:
			if phase == GATHER and place_of(from) >= 0:
				phase_t = -99.0
		_:
			var i := place_of(from)
			if i >= 0:
				_told(i, op, a, b, t, n)


# ------------------------------------------------------------------ for each game to fill in

func _begin() -> void: pass                          ## forget the last match
func _line_up() -> void: pass                        ## computer players to where they start
func _rule(_delta: float) -> void: pass              ## the umpire, every tick
func _told(_i: int, _op: int, _a: Vector3, _b: Vector3, _t: float, _n: int) -> void: pass
func _play(_delta: float, _inp: PlayerInput) -> void: pass     ## my controls
func _say(_w: NetPack.Writer) -> void: pass
func _hear(_r: NetPack.Reader) -> void: pass
func _ball_rules() -> Dictionary: return {}
func _overheard(_i: int, _op: int, _a: Vector3, _b: Vector3, _t: float, _n: int) -> void: pass   ## what a friend asks the umpire, on every computer
func seats() -> int: return PLACES                   ## a game may use only the first few places
func shirt_of(i: int) -> Color: return TEAM_COLOURS[team(i)]
func _busy_place(_i: int) -> bool: return false      ## not the moment to give this place to a friend
func _order_in(t: int) -> Array: return [t, t + 2, t + 4, t + 6]
func _show(_delta: float) -> void: pass
func paint(_hud: Control, _u: float) -> void: pass
func gather_secs() -> float: return 12.0 if not online.friends.is_empty() else 5.0
func eye(_delta: float) -> Dictionary: return {}     ## {at, to, fov}: my camera, {} for the usual one


## Where the rules want somebody to be, or {} if they run about freely.
func stand(_i: int) -> Dictionary: return {}


## Where somebody who joins now appears.
func spot(_i: int) -> Vector3: return Vector3.ZERO


# ------------------------------------------------------------------ every tick

func tick(delta: float) -> void:
	if not on():
		return
	if not ruling():
		var f: NetPlayer = online.friends.get(umpire)
		_silent += delta                 # not by the clock: it is me who may have been frozen
		if f == null or _silent > QUIET or _silent > 4.0 and f.quiet < 0.5:
			_take_over(umpire)
			if not on():
				return
	if ruling():
		if humans().is_empty():
			close()
			return
		_rule(delta)
	var me := my_place()
	if me != _was_in:
		if _was_in < 0:
			_came_in(me)
		elif me < 0:
			_left()
		_was_in = me
	if me >= 0:
		online.safe = maxf(online.safe, 0.5)
		_keep_me_up()
		_put_me(me, delta)
	_bodies()


func _came_in(i: int) -> void:
	var player: Player = world.player
	if player.in_vehicle:
		player.exit_vehicle()
	world.combat.arsenal.holster()
	world.hud.clear_toasts()
	var at := spot(i)                  # not `places`: there I am still where I came from
	var to := global_transform * (at + Vector3(0, 0.05, 0))
	games.arriving = 0.001 if world._focus().distance_to(to) > 50.0 else 0.0
	world._teleport(to, false)
	settle_height()
	world.cam.yaw = global_rotation.y + yaw_to(-at)
	world.cam.sport = true
	world.cam.snap()


func _left() -> void:
	if _was_in < 0 and not world.player.held:
		return
	_was_in = -1
	world.player.held = false
	world.player.foot_pace = 0.0
	world.cam.sport = false
	SportPose.on(world.player.body).show_act(0, 0.0)
	SportPose.on(world.player.body).give(null)
	games.drop_camera()


## The ground's real height, once it is there to be measured.
func settle_height() -> void:
	if _grounded:
		return
	var y := Footing.height(get_world_3d().direct_space_state, global_position)
	if y != global_position.y:           # else the street is still loading: ask again
		global_position.y = maxf(y, lowest)
		_grounded = true


## A slow computer may still be loading the ground I have just been put on.
func _keep_me_up() -> void:
	var player: Player = world.player
	if player.global_position.y < global_position.y - 0.4 and to_ground(player.global_position).length() < 60.0:
		player.global_position.y = global_position.y
		player.velocity.y = 0.0


## While the rules place me, they move me; otherwise my own feet do.
func _put_me(i: int, delta: float) -> void:
	var player: Player = world.player
	var s := stand(i)
	player.held = not s.is_empty() or games.arriving > 0.0      # nothing to stand on yet
	if s.is_empty():
		return
	var at := to_ground(player.global_position)
	var to: Vector3 = s.pos
	var d := Vector3(to.x - at.x, 0, to.z - at.z)
	var pace: float = s.get("pace", RUN)
	var v := Vector3.ZERO
	if d.length() > 14.0 or s.get("exact", false):
		v = d / delta if d.length() < 1.0 else Vector3.ZERO
		at = to
	else:
		var step := d.limit_length(pace * delta)
		v = step / delta
		at += step
	at.y = 0.0
	var going := v.length() > 0.6
	var yaw: float = yaw_to(v) if going and not s.get("exact", false) else float(s.yaw)
	player.global_position = global_transform * at
	player.velocity = global_basis * v
	player.settle()
	var turn := Basis(Vector3.UP, global_rotation.y + yaw)
	player.body.basis = player.body.basis.slerp(turn, 1.0 - exp(-12.0 * delta)).orthonormalized()
	player.body.set_speed(minf(v.length(), 8.0))
	player.body.look(0.0)
	player.body.lean(0.0, 0.0)


## Everybody's body, ring and move.
func _bodies() -> void:
	var near: bool = world._focus().distance_to(global_position) < SEEN
	if near:
		settle_height()
	for i in seats():
		var p := places[i]
		if not near:
			if p.ring != null:
				_undress(p)
			continue
		if p.ring == null:
			p.ring = flat_disc(0.55, Color(shirt_of(i), 0.85), 0.42)
			add_child(p.ring)
		if p.who == 0:
			_computer_body(i, p)
		var b := body_of(i)
		p.ring.visible = b != null
		if b == null:
			continue
		var act := p.act
		var act_t := p.act_t
		if p.who == link.id and _own_act[1] > act_t and age() - _own_act[1] < 2.0:
			act = _own_act[0]
			act_t = _own_act[1]
		var pose := SportPose.on(b)
		pose.show_act(act, age() - act_t if not act in SportPose.LOOPS else 0.0)
		_in_hand(i, pose)


## Is everybody who should be on the ground drawn there?
func dressed() -> bool:
	return range(seats()).all(func(i: int) -> bool: return places[i].who > 0 or places[i].body != null)


func _in_hand(_i: int, _pose: SportPose) -> void:
	pass


func _computer_body(i: int, p: Place) -> void:
	if p.body == null:
		if _dressed_f == Engine.get_process_frames():
			return                       # one new person a frame
		_dressed_f = Engine.get_process_frames()
		p.body = Humanoid.create(0, outfit(i, shirt_of(i)))
		p.body.set_shadows(true)
		add_child(p.body)
		p.body.position = p.pos
	if not ruling():
		var f: NetPlayer = online.friends.get(umpire)
		var a := p.track.at(f.then()) if f != null else {}
		if not a.is_empty():
			p.pos = a.pos
			p.yaw = (a.rot as Quaternion).get_euler().y
			p.speed = (a.vel as Vector3).length()
	var far := p.body.position.distance_to(p.pos) > 5.0
	p.body.transform = Transform3D(Basis(Vector3.UP, p.yaw), p.pos)
	if far:
		p.body.reset_physics_interpolation()
	p.body.set_speed(p.speed)


static func outfit(i: int, shirt: Color = TEAM_COLOURS[i % 2]) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + i * 7
	var o := Wardrobe.dressed(DRESSED[i][0], DRESSED[i][1], rng).duplicate(true)
	o.cols[1] = shirt
	o.cols[4] = Color(0.86, 0.85, 0.82)
	o.prop = ""
	o.walk = "easy"
	return o


## A computer player runs towards `to`.
func steer(p: Place, to: Vector3, top: float, delta: float, look := Vector3.INF) -> void:
	var d := to - p.pos
	d.y = 0.0
	var far := d.length()
	var want := minf(top, far * 3.5) if far > 0.12 else 0.0
	p.speed = move_toward(p.speed, want, 11.0 * delta)
	if far > 0.12:
		p.pos += d / far * minf(p.speed * delta, far)
	for o in places:              # nobody stands inside somebody else
		if o != p:
			var gap := p.pos - o.pos
			gap.y = 0.0
			if o.who == 0 and gap.length() < 0.6 and gap.length() > 0.01:
				p.pos += gap.normalized() * delta * 1.2
	var face := d if p.speed > 0.7 else ((look - p.pos) if look != Vector3.INF else Vector3.ZERO)
	if Vector2(face.x, face.z).length() > 0.05:
		p.yaw = lerp_angle(p.yaw, yaw_to(face), 1.0 - exp(-10.0 * delta))


func do_act(i: int, what: int, t := -1.0) -> void:
	places[i].act = what
	places[i].act_t = age() if t < 0.0 else t


## My own move, shown without waiting for the umpire to agree.
func _i_do(what: int, t := -1.0) -> void:
	_own_act = [what, age() if t < 0.0 else t]
	if ruling():
		do_act(my_place(), what, t)


# ------------------------------------------------------------------ the ball

## Sets off now or in a moment; until then it goes on as it was.
func send_ball(p: Vector3, v: Vector3, t: float, more := {}) -> void:
	before = flight if holder == NOBODY else null
	flight = BallFlight.make(t, p, v, _ball_rules().merged(more, true))
	holder = NOBODY
	seq += 1


func give_ball(i: int) -> void:
	holder = i
	held_t = age()
	flight = null
	before = null
	seq += 1


## What I did to the ball counts here at once, and until the umpire's word has
## caught up or a second has gone by.
func _mine_first(what: Dictionary) -> void:
	if not ruling():
		_guess = what
		_guess.seq = seq
		_guess.until = age() + 1.0


## [holder, flight, before] as this computer sees it.
func ball_now() -> Array:
	if not _guess.is_empty():
		if age() < _guess.until and _guess.seq == seq:
			return [_guess.holder, _guess.get("flight"), _guess.get("before")]
		_guess = {}
	return [holder, flight, before]


func ball_at(t: float) -> Vector3:
	var b := ball_now()
	if b[0] != NOBODY:
		return _held_at(b[0], t)
	var f: BallFlight = b[1]
	if f == null:
		return Vector3(0, -5, 0)
	return (b[2] as BallFlight).at(t) if b[2] != null and t < f.t0 else f.at(t)


func ball_vel(t: float) -> Vector3:
	var b := ball_now()
	if b[0] != NOBODY or b[1] == null:
		return Vector3.ZERO
	var f: BallFlight = b[1]
	return (b[2] as BallFlight).vel(t) if b[2] != null and t < f.t0 else f.vel(t)


func _held_at(i: int, _t: float) -> Vector3:
	return hand_of(i)


## The palm of the hand they throw with.
func hand_of(i: int) -> Vector3:
	var b := body_of(i)
	if b == null or not b.is_inside_tree():
		return where(i) + Vector3(0, 1.2, 0)
	var hand := b.skeleton.get_bone_global_pose(SportPose.ARM[0][2]) * Vector3(0, -0.09, -0.03)
	return to_ground(b.skeleton.get_global_transform_interpolated() * hand)


func frame(delta: float) -> void:
	if not on():
		ball.visible = false
		_shadow.visible = false
		return
	var near: bool = world._focus().distance_to(global_position) < SEEN
	var at := ball_at(age())
	if at.distance_to(_seen_at) > 1.2 + ball_vel(age()).length() * delta * 2.0 and at.distance_to(_seen_at) < 9.0:
		_ease = _seen_at - at        # the line was slow: catch up instead of jumping
	_ease = _ease.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
	if _ease.length() < 0.02:
		_ease = Vector3.ZERO
	var now := at + _ease
	_seen_at = now
	ball.visible = near and now.y > -1.0
	_shadow.visible = ball.visible
	ball.position = now
	var v := ball_vel(age())
	if Vector2(v.x, v.z).length() > 0.3:
		ball.rotate(Vector3(v.z, 0, -v.x).normalized(), minf(v.length() * delta / _ball_r, 1.2))
	_shadow.position = Vector3(now.x, paint_y - 0.005, now.z)
	var s := 1.0 + clampf(now.y * 0.12, 0.0, 1.6)
	_shadow.scale = Vector3(s, 1, s)
	for i in PLACES:
		if places[i].ring != null:
			var b := body_of(i)
			if b != null:
				var p := to_ground(b.get_global_transform_interpolated().origin)
				places[i].ring.position = Vector3(p.x, paint_y, p.z)
	if near:
		_show(delta)


func sfx(id: String, at: Vector3, vol := 0.0) -> void:
	if world._focus().distance_to(global_position) < SEEN:
		world.combat._sfx(id, global_transform * at, vol)


# ------------------------------------------------------------------ on the line

func write(w: NetPack.Writer) -> void:
	w.u8(umpire)
	w.u8(term)
	w.u8(phase)
	w.u32(BallFlight.ms(phase_t))
	w.u8(opened_by)
	for p in places:
		w.u8(p.who)
		w.u8(p.act)
		w.u32(BallFlight.ms(p.act_t))
		w.small(p.pos.x)
		w.small(p.pos.z)
		w.angle(p.yaw)
		w.u8(roundi(p.speed * 20.0))
	w.u16(seq)
	w.u8(holder)
	w.u32(BallFlight.ms(held_t))
	w.u8((1 if flight != null else 0) | (2 if before != null else 0))
	if flight != null:
		flight.write(w)
	if before != null:
		before.write(w)
	_say(w)


func hear(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	var ump := r.u8()
	var term_was := r.u8()
	var ph := r.u8()
	var ph_t := r.u32() / 1000.0
	var by := r.u8()
	var rows: Array = []
	for i in PLACES:
		rows.append([r.u8(), r.u8(), r.u32() / 1000.0, r.small(), r.small(), r.angle(), r.u8() / 20.0])
	var sq := r.u16()
	var h := r.u8()
	var h_t := r.u32() / 1000.0
	var has := r.u8()
	var fl := BallFlight.read(r, _ball_rules()) if has & 1 else null
	var bf := BallFlight.read(r, _ball_rules()) if has & 2 else null
	# is it for me to believe?
	var take := not r.bad and (umpire == 0 or umpire == f.id or term_was > term or term_was == term and f.id < umpire)
	if umpire == 0 and ph == OVER:
		take = false
	if not take:
		return
	_silent = 0.0
	var lost_mine := ruling() and _was_in >= 0
	var fresh := umpire == 0
	umpire = ump if ump > 0 and ump <= RoomServer.MOST else f.id
	term = term_was
	phase = ph
	phase_t = ph_t
	opened_by = by
	for i in PLACES:
		var p := places[i]
		var a: Array = rows[i]
		if p.who != a[0]:
			_empty_hands(p.who)
			if a[0] != 0:
				_undress(p)
			p.who = a[0]
			p.track = NetTrack.new()
		p.act = a[1]
		p.act_t = a[2]
		var rot := Quaternion(Vector3.UP, a[5])
		p.track.add({"t": t, "pos": Vector3(a[3], 0, a[4]), "rot": rot, "vel": rot * Vector3.FORWARD * a[6]})
		if fresh or p.who > 0:
			p.pos = Vector3(a[3], 0, a[4])
	seq = sq
	holder = h if h < PLACES else NOBODY
	held_t = h_t
	flight = fl
	before = bf
	_hear(r)
	if phase == OVER:
		close()
	elif fresh and phase == GATHER:
		games.invited(self)
	elif lost_mine and place_of(link.id) < 0:
		ask(JOIN)
