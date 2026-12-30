class_name Cheats
extends Node
## Cheat codes, Online only. Press Enter, type the word, pick a friend. Every
## game in the room hears of a code and draws it; what it does to somebody is
## decided by that somebody's own game, like every other hit.
##
## One of these hangs under Online. `off` (a reason, or "") switches the codes
## off for as long as a race or a match wants.

## Packet types, clear of the activities that start at 40.
const CAST := 60                   ## u8 code, u8 who it is aimed at (0: nobody), pos
const END := 61                    ## u8 code: mine is over early
const LANDED := 62                 ## u8 code, u8 whose it was: it got me

enum { UPARSE, CHAPPAL, KAUWA, VADAPAV, NAACHO }
const CODES := [
	{"word": "UPARSE", "aimed": true, "cool": 60.0, "what": "Orbital strike on a friend"},
	{"word": "CHAPPAL", "aimed": true, "cool": 30.0, "what": "A flying chappal hunts a friend"},
	{"word": "KAUWA", "aimed": true, "cool": 40.0, "what": "Crows ruin a friend's view"},
	{"word": "VADAPAV", "aimed": false, "cool": 45.0, "what": "You grow into a giant"},
	{"word": "NAACHO", "aimed": false, "cool": 60.0, "what": "Everybody drops their guns and dances"},
]
const SPARED := 30.0               ## s the last one hit cannot be picked again
const FUSE := 3.0                  ## s of siren before the strike
const BLAST_R := 9.0
const SLIPPER_LIFE := 30.0
const SLIPPER_HIT := 35.0
const CROWS_FOR := 15.0
const GIANT_FOR := 20.0
const GIANT := 3.0
const DANCE_FOR := 5.0

var online: Online
var world: Node
var off := ""
var box: CheatBox
var wait := [0.0, 0.0, 0.0, 0.0, 0.0]  ## cooldown left, by code
var last_hit := 0                  ## who was aimed at last, and how long ago
var last_hit_t := 0.0
var giant_t := 0.0                 ## mine
var dance_t := 0.0                 ## the room's
var crows_t := 0.0                 ## over me
var _giants := {}                  ## friend id -> seconds left
var _strikes: Array = []           ## {node, ring, beam, at, t, by, on}
var _slippers: Array = []          ## {node, by, on, t, speed}
var _flocks := {}                  ## id -> {node, t}
var _taken := {}                   ## id of the victim -> [what, who], for the feed
var _heard := {}                   ## Vector2i(caster, code) -> msec
var _caw_t := 0.0
var _music: AudioStreamPlayer


func setup(o: Online, ui: CanvasLayer) -> void:
	online = o
	world = o.world
	name = "Cheats"
	process_physics_priority = 20      # after bodies are posed
	box = CheatBox.new()
	box.cheats = self
	ui.add_child(box)
	_music = AudioStreamPlayer.new()
	add_child(_music)


func typing() -> bool:
	return box != null and box.open


func dancing() -> bool:
	return dance_t > 0.0 and not playing(_me())


func _me() -> int:
	return online.link.id


## In cricket or football: codes leave them alone.
func playing(id: int) -> bool:
	return online.games != null and online.games.matches.values().any(func(m: GroundMatch) -> bool: return m.place_of(id) >= 0)


# ------------------------------------------------------------------ casting

## Why `code` cannot be used on `on` (0: nobody) right now, or "".
func why_not(code: int, on := 0) -> String:
	if off != "":
		return off
	if online.dead > 0.0:
		return "Not while you are down."
	if playing(_me()):
		return "Not during a match."
	if wait[code] > 0.0:
		return "%s again in %d s." % [CODES[code].word, ceili(wait[code])]
	if code == VADAPAV and (world.player.in_vehicle != null or world.crashes.is_adi_down()):
		return "Get on your own two feet first."
	if CODES[code].aimed:
		if online.friends.is_empty():
			return "No friend here to use it on."
		if on != 0:
			var f: NetPlayer = online.friends.get(on)
			if f == null or not f.visible:
				return "They are not here yet."
			if playing(on):
				return "%s is in a match." % f.who
			if on == last_hit and last_hit_t < SPARED:
				return "%s was just picked on. Give them %d s." % [f.who, ceili(SPARED - last_hit_t)]
	return ""


## Use a code. False (and the reason on screen) if it cannot be.
func cast(code: int, on := 0) -> bool:
	var why := why_not(code, on)
	if why == "" and CODES[code].aimed and on == 0:
		why = "Pick a friend."
	if why != "":
		online.hud.say(why)
		return false
	var at: Vector3 = online.friends[on].here() if on != 0 else world._focus()
	wait[code] = CODES[code].cool
	online._out.u8(CAST)
	online._out.u8(code)
	online._out.u8(on)
	online._out.pos(at)
	_start(code, _me(), on, at)
	return true


func hear(type: int, r: NetPack.Reader, f: NetPlayer) -> void:
	var code := r.u8()
	var on := r.u8() if type != END else 0
	var at := r.pos() if type == CAST else Vector3.ZERO
	if r.bad or code >= CODES.size():
		return
	match type:
		CAST:
			var k := Vector2i(f.id, code)
			var now := Time.get_ticks_msec()
			if off != "" or now - int(_heard.get(k, -1000000)) < int(CODES[code].cool * 500.0):
				return
			if CODES[code].aimed and on != _me() and not online.friends.has(on):
				return
			_heard[k] = now
			_start(code, f.id, on, at)
		END:
			if code == VADAPAV:
				_end_giant(f.id)
		LANDED:
			_landed(code, on, f.id)


func _start(code: int, by: int, on: int, at: Vector3) -> void:
	var who := online.link.name_of(by)
	var word: String = CODES[code].word
	if CODES[code].aimed:
		last_hit = on
		last_hit_t = 0.0
		online.hud.say("%s typed %s on %s" % [who, word, online.link.name_of(on)], Online.colour(by))
	else:
		online.hud.say("%s typed %s" % [who, word], Online.colour(by))
	match code:
		UPARSE: _start_strike(by, on, at)
		CHAPPAL: _start_slipper(by, on)
		KAUWA: _start_crows(on)
		VADAPAV: _start_giant(by)
		NAACHO: _start_dance()


## It got `who`: the feed says whose it was, also when they fall from it.
func _landed(code: int, by: int, who: int) -> void:
	_taken[who] = [CODES[code].word, by, Time.get_ticks_msec()]
	online.hud.say("%s's %s got %s" % [online.link.name_of(by), CODES[code].word, online.link.name_of(who)], Online.colour(by))
	if code == CHAPPAL:
		for s: Dictionary in _slippers.duplicate():
			if s.on == who:
				_sound("wash_slap", s.node.global_position, 8.0)
				s.node.queue_free()
				_slippers.erase(s)


## Did a code bring `who` down just now? (So the feed need not say it twice.)
func felled(who: int) -> bool:
	return _taken.has(who) and Time.get_ticks_msec() - int(_taken[who][2]) < 1500


func _tell_landed(code: int, by: int) -> void:
	online._out.u8(LANDED)
	online._out.u8(code)
	online._out.u8(by)
	_landed(code, by, _me())


# ------------------------------------------------------------------ every tick

func _physics_process(delta: float) -> void:
	for i in wait.size():
		wait[i] = maxf(0.0, wait[i] - delta)
	last_hit_t += delta
	if playing(_me()):
		shrink()
		crows_t = 0.0
	_tick_strikes(delta)
	_tick_slippers(delta)
	_tick_crows(delta)
	_tick_giants(delta)
	_tick_dance(delta)


## A friend left: what was theirs, or after them, goes with them.
func forget(id: int) -> void:
	_giants.erase(id)
	if _flocks.has(id):
		_flocks[id].node.queue_free()
		_flocks.erase(id)
	for s: Dictionary in _slippers.duplicate():
		if s.on == id:
			s.node.queue_free()
			_slippers.erase(s)
	if last_hit == id:
		last_hit = 0


## Where somebody is drawn, or INF.
func _where(id: int) -> Vector3:
	if id == _me():
		return world._focus()
	var f: NetPlayer = online.friends.get(id)
	if f == null or not f.visible:
		return Vector3.INF
	return f.head() - Vector3.UP * 1.6 if f.is_down() else f.here()


func _sound(id: String, at: Vector3, vol := 0.0) -> void:
	world.combat._sfx(id, at, vol)


# ------------------------------------------------------------------ UPARSE

func _start_strike(by: int, on: int, at: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.5, 0), at + Vector3(0, -20, 0), 1))
	if not hit.is_empty():
		at.y = hit.position.y
	var node := Node3D.new()
	world.add_child(node)
	node.global_position = at
	var ring := TorusMesh.new()
	ring.inner_radius = BLAST_R - 0.5
	ring.outer_radius = BLAST_R
	var r := _part(node, ring, Color(1.0, 0.15, 0.1, 0.85))
	r.position.y = 0.25
	var beam := CylinderMesh.new()
	beam.top_radius = 1.0
	beam.bottom_radius = 1.0
	beam.height = 300.0
	beam.cap_top = false
	beam.cap_bottom = false
	var b := _part(node, beam, Color(1.0, 0.2, 0.15, 0.45))
	b.position.y = 150.0
	b.scale = Vector3(0.25, 1, 0.25)
	var siren := AudioStreamPlayer3D.new()
	siren.stream = load("res://art/audio/siren.wav")
	siren.unit_size = 25.0
	siren.bus = "SFX"
	node.add_child(siren)
	siren.play()
	_strikes.append({"node": node, "ring": r, "beam": b, "siren": siren, "at": at, "t": 0.0, "by": by, "on": on, "blown": false})


func _tick_strikes(delta: float) -> void:
	for s: Dictionary in _strikes.duplicate():
		s.t += delta
		var node: Node3D = s.node
		if not s.blown:
			var left: float = FUSE - s.t
			if s.on == _me() and left > 0.0:
				world.hud.big_title = "BHAAG!  %d" % ceili(left)
				world.hud.big_sub = "Orbital strike from %s. Get out of the red ring." % online.link.name_of(s.by)
				world.hud.big_t = 0.3
			(s.ring as Node3D).visible = fmod(s.t, 0.3) < 0.22
			if left <= 0.0:
				_blow(s)
		else:
			var k: float = clampf((s.t - FUSE) / 0.9, 0.0, 1.0)
			(s.beam as Node3D).scale = Vector3(lerpf(BLAST_R * 0.8, 0.1, k), 1, lerpf(BLAST_R * 0.8, 0.1, k))
			(s.ball as Node3D).scale = Vector3.ONE * lerpf(2.0, BLAST_R * 1.2, sqrt(k))
			for m: MeshInstance3D in [s.beam, s.ball]:
				(m.material_override as StandardMaterial3D).albedo_color.a = (1.0 - k) * 0.85
			if k >= 1.0:
				node.queue_free()
				_strikes.erase(s)


func _blow(s: Dictionary) -> void:
	s.blown = true
	var at: Vector3 = s.at
	(s.ring as Node3D).visible = false
	(s.siren as AudioStreamPlayer3D).stop()
	(s.beam as MeshInstance3D).material_override = _paint(Color(1.0, 0.93, 0.7, 0.85))
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	s["ball"] = _part(s.node, ball, Color(1.0, 0.55, 0.15, 0.85))
	_sound("thunder_1", at + Vector3(0, 3, 0), 10.0)
	_sound("crash_heavy", at, 8.0)
	for i in 6:
		var p := at + Vector3(BLAST_R * 0.5, 0, 0).rotated(Vector3.UP, i * TAU / 6.0)
		world.crashes.fx.crash(p + Vector3(0, 0.5, 0), Vector3.UP, 14.0, at.y, false)
	var me: Vector3 = world._focus()
	var away := Vector2(me.x - at.x, me.z - at.z).length()
	if away < 60.0:
		world.cam.bump(clampf(14.0 - away * 0.2, 2.0, 14.0))
	if s.on == _me() and not playing(_me()) and away < BLAST_R and absf(me.y - at.y) < 12.0 and online.dead <= 0.0 and online.safe <= 0.0:
		var push := Vector3(me.x - at.x, 0, me.z - at.z).normalized() * 9.0 + Vector3.UP * 8.0
		_tell_landed(UPARSE, s.by)
		online.hurt_by(s.by, 1000.0, "", push)


# ------------------------------------------------------------------ CHAPPAL

func _start_slipper(by: int, on: int) -> void:
	var at := _where(on)
	if at == Vector3.INF:
		return
	var node := Node3D.new()
	var sole := CylinderMesh.new()
	sole.top_radius = 0.5
	sole.bottom_radius = 0.5
	sole.height = 0.22
	var s := _part(node, sole, Color(0.13, 0.45, 0.85), false)
	s.scale = Vector3(1.0, 1.0, 2.1)
	for side in [-1.0, 1.0]:
		var strap := BoxMesh.new()
		strap.size = Vector3(0.1, 0.09, 0.95)
		var m := _part(node, strap, Color(0.95, 0.9, 0.82), false)
		m.position = Vector3(side * 0.22, 0.24, -0.08)
		m.rotation.y = side * 0.55
	node.scale = Vector3.ONE * 1.4
	world.add_child(node)
	var from := _where(by)
	var back := (from - at) if from != Vector3.INF else Vector3(1, 0, 1)
	back.y = 0.0
	node.global_position = at + back.normalized() * 35.0 + Vector3(0, 14, 0)
	_sound("whoosh", node.global_position, 6.0)
	_slippers.append({"node": node, "by": by, "on": on, "t": 0.0, "speed": 9.0})


func _tick_slippers(delta: float) -> void:
	for s: Dictionary in _slippers.duplicate():
		s.t += delta
		var node: Node3D = s.node
		var at := _where(s.on)
		if s.t > SLIPPER_LIFE or at == Vector3.INF or playing(s.on):
			node.queue_free()
			_slippers.erase(s)
			continue
		var goal := at + Vector3(0, 1.2, 0)
		s.speed = minf(45.0, s.speed + 5.0 * delta)
		var to := goal - node.global_position
		var step: float = s.speed * delta
		var mine: bool = s.on == _me()
		var safe: bool = mine and (online.dead > 0.0 or online.safe > 0.0 or world.crashes.is_adi_down())
		if safe or (not mine and to.length() < 2.5):
			# hovering over its mark, waiting for the word
			goal += Vector3(2.5, 1.8, 0).rotated(Vector3.UP, s.t * 4.0)
			to = goal - node.global_position
		node.global_position += to.limit_length(step)
		node.rotation = Vector3(sin(s.t * 13.0) * 0.7, s.t * 11.0, 0.3)
		if mine and not safe and node.global_position.distance_to(goal) < 1.5:
			_slap(s, to.normalized())


func _slap(s: Dictionary, dir: Vector3) -> void:
	(s.node as Node3D).queue_free()
	_slippers.erase(s)
	_sound("wash_slap", world._focus(), 10.0)
	_tell_landed(CHAPPAL, s.by)
	dir.y = 0.0
	dir = dir.normalized()
	var v: Vehicle = world.player.in_vehicle
	online.hurt_by(s.by, SLIPPER_HIT, "", dir * 5.0)
	world.cam.bump(9.0)
	if online.dead > 0.0:
		return
	if v == null or v.is_two_wheeler():
		world.crashes.knock_adi(dir * 7.0 + Vector3.UP * 2.5)
	elif not v.puppet:
		v.apply_central_impulse((dir * 5.0 + Vector3.UP) * v.mass)
		v.apply_torque_impulse(Vector3.UP * v.mass * 3.0)


# ------------------------------------------------------------------ KAUWA

func _start_crows(on: int) -> void:
	if on == _me():
		crows_t = CROWS_FOR
		box.splats.clear()
	if _flocks.has(on):
		_flocks[on].t = CROWS_FOR
		return
	var node := flock()
	world.add_child(node)
	_flocks[on] = {"node": node, "t": CROWS_FOR}


## Nine crows, for `flap` to fly round whatever they are after.
static func flock() -> Node3D:
	var node := Node3D.new()
	for i in 9:
		var bird := Node3D.new()
		bird.scale = Vector3.ONE * 0.65
		var body := SphereMesh.new()
		body.radius = 0.16
		body.height = 0.32
		var b := _part(bird, body, Color(0.04, 0.04, 0.05), false)
		b.scale = Vector3(1, 0.9, 1.9)
		var head := _part(bird, body, Color(0.2, 0.2, 0.22), false)
		head.scale = Vector3.ONE * 0.6
		head.position = Vector3(0, 0.08, -0.34)
		for side in [-1.0, 1.0]:
			var hinge := Node3D.new()
			var wing := BoxMesh.new()
			wing.size = Vector3(0.55, 0.03, 0.28)
			var w := _part(hinge, wing, Color(0.03, 0.03, 0.04), false)
			w.position.x = side * 0.3
			bird.add_child(hinge)
		node.add_child(bird)
	return node


static func flap(node: Node3D, t: float) -> void:
	for i in node.get_child_count():
		var bird: Node3D = node.get_child(i)
		var a := t * (2.6 + (i % 3) * 0.5) + i * TAU / 9.0
		var r := 0.7 + (i % 4) * 0.3
		bird.position = Vector3(cos(a) * r, 2.3 + (i % 3) * 0.3 + sin(t * 3.0 + i) * 0.3, sin(a) * r)
		bird.rotation.y = -a + PI
		for k in 2:
			(bird.get_child(2 + k) as Node3D).rotation.z = sin(t * 17.0 + i) * (0.8 if k == 0 else -0.8)


func _tick_crows(delta: float) -> void:
	_caw_t -= delta
	if crows_t > 0.0:
		crows_t = maxf(0.0, crows_t - delta)
		if crows_t > 2.0 and box.splats.size() < 16 and randf() < delta * 2.2:
			box.splat()
			_sound("splash_small", world._focus() + Vector3(0, 2, 0), -4.0)
	for id: int in _flocks.keys():
		var f: Dictionary = _flocks[id]
		f.t -= delta
		var at := _where(id)
		var node: Node3D = f.node
		if f.t <= 0.0 or at == Vector3.INF:
			node.queue_free()
			_flocks.erase(id)
			continue
		node.global_position = at
		var t: float = CROWS_FOR - f.t
		flap(node, t)
		if _caw_t <= 0.0:
			_sound("crow_%d" % (1 + randi() % 4), at + Vector3(0, 2.5, 0), 4.0)
			_caw_t = 0.55


# ------------------------------------------------------------------ VADAPAV

func _start_giant(by: int) -> void:
	_sound("whoosh", _where(by) if _where(by) != Vector3.INF else world._focus(), 8.0)
	if by == _me():
		giant_t = GIANT_FOR
	else:
		_giants[by] = GIANT_FOR


## Mine is over, early or not (a ragdoll and a car seat are both man-sized).
func shrink() -> void:
	if giant_t <= 0.0:
		return
	giant_t = 0.0
	_size_me(1.0)
	online._out.u8(END)
	online._out.u8(VADAPAV)


func _end_giant(id: int) -> void:
	_giants.erase(id)
	var f: NetPlayer = online.friends.get(id)
	if f != null:
		f.grow(1.0)


func _size_me(k: float) -> void:
	world.player.body.skeleton.scale = Vector3.ONE * k
	world.cam.big = 1.0 + (k - 1.0) * 0.75


func _tick_giants(delta: float) -> void:
	if giant_t > 0.0:
		if world.player.in_vehicle != null or world.crashes.is_adi_down() or online.dead > 0.0 or giant_t <= delta:
			shrink()
		else:
			giant_t -= delta
			_size_me(move_toward(world.player.body.skeleton.scale.x, GIANT, delta * 6.0))
	for id: int in _giants.keys():
		var f: NetPlayer = online.friends.get(id)
		_giants[id] -= delta
		if f == null or _giants[id] <= 0.0:
			_end_giant(id)
		elif not f.is_down() and f.ride == null:
			f.grow(move_toward(f.big, GIANT, delta * 6.0))
		else:
			f.grow(1.0)


# ------------------------------------------------------------------ NAACHO

func _start_dance() -> void:
	dance_t = DANCE_FOR
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		_music.stream = audio.stream("loop_festival")
		_music.bus = "Music"
		if _music.stream != null:
			_music.play()


func _tick_dance(delta: float) -> void:
	if dance_t <= 0.0:
		return
	dance_t -= delta
	var over := dance_t <= 0.0
	var t := DANCE_FOR - dance_t
	var me: Player = world.player
	var mine := not playing(_me())
	if mine:
		world.combat.arsenal.holster()
	if mine and me.in_vehicle == null and not world.crashes.is_adi_down() and online.dead <= 0.0:
		_dance(me.body, t, over)
		if not over:
			me.body.rotate_y(delta * (7.0 if fmod(t, 2.5) > 1.7 else 0.0))
	for f: NetPlayer in online.friends.values():
		var on := not over and f.ride == null and not f.is_down() and not playing(f.id)
		if on or f.dancing:
			f.dancing = on
			_dance(f.body, t + f.id * 0.3, not on)
	if over:
		_music.stop()


static func _dance(h: Humanoid, t: float, over: bool) -> void:
	var beat := t * 2.2
	h.skeleton.position.y = 0.0 if over else absf(sin(beat * PI)) * 0.16
	h.acting().pose = "" if over else ("dance_a" if int(beat) % 2 == 0 else "dance_b")


# ------------------------------------------------------------------ shapes

static func _paint(col: Color, lit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if not lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _part(under: Node3D, mesh: Mesh, col: Color, unshaded := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _paint(col, not unshaded)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(m)
	return m
