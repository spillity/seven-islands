class_name Rockets
extends Node3D
## Shots that take their time: Diwali rockets, with a trail of sparks, and
## the bang where they end. Combat asks `ahead` what is in the way of one of
## Adi's and says what the bang did; a friend's only flies and goes bang here,
## because their game decides who it hit. All pooled.

signal trail(at: Vector3)          ## a spark wanted here

const ROOM := 8
const TRAIL := 0.035               ## s between two sparks of the trail
const COLOURS := [Color(1.0, 0.82, 0.3), Color(1.0, 0.35, 0.55), Color(0.3, 0.9, 0.85), Color(0.75, 0.5, 1.0)]

class Shot:
	var node: Node3D
	var from := Vector3.ZERO
	var dir := Vector3.FORWARD
	var gun := ""
	var speed := 30.0
	var left := 0.0                 ## metres still to go
	var mine := false
	var live := false
	var trail_t := 0.0


var ahead := Callable()            ## (from, dir, metres) -> {pos, ...} or {}: what stops one of Adi's
var bang := Callable()             ## (pos, dir, gun, mine)
var _shots: Array[Shot] = []
var _bursts: Array[CPUParticles3D] = []
var _burst_i := 0
var _smoke: CPUParticles3D
var _light: OmniLight3D
var _light_t := 0.0


func _ready() -> void:
	name = "Rockets"
	var mesh := _rocket_mesh()
	for i in ROOM:
		var s := Shot.new()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		s.node = mi
		_shots.append(s)
	for i in 6:
		_bursts.append(_burst(70, 0.75, 6.0, 19.0, COLOURS[i % COLOURS.size()], 0.12))
	_smoke = _burst(22, 1.1, 1.0, 5.0, Color(0.8, 0.72, 0.62, 0.7), 1.1)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.45)
	_light.omni_range = 14.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)


static func _rocket_mesh() -> ArrayMesh:
	var m := MeshBuilder.new()
	GunMesh._tube(m, 0.0, 0.16, -0.16, 0.045, GunMesh.PINK, 8)
	GunMesh._tube(m, 0.0, -0.16, -0.20, 0.050, GunMesh.AMBER, 8)
	GunMesh._tube(m, 0.0, -0.20, -0.28, 0.028, GunMesh.AMBER, 8)
	GunMesh._tube(m, -0.05, 0.60, -0.05, 0.008, GunMesh.WOOD, 4)
	return m.build(GunMesh.material())


func _burst(n: int, life: float, v0: float, v1: float, col: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()               # particle billboards take no scale of their own
	q.size = Vector2.ONE * size
	q.material = CrashFx.puff_mesh().material
	p.mesh = q
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 1.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -7.0 if size < 1.0 else 0.8, 0)
	p.damping_min = 4.0
	p.damping_max = 9.0
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	var g := Gradient.new()
	g.set_color(0, col.lightened(0.5))
	g.add_point(0.35, col)
	g.set_color(g.get_point_count() - 1, Color(col, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func launch(from: Vector3, dir: Vector3, gun: String, mine: bool, metres: float) -> void:
	var g := WeaponDefs.get_def(gun)
	var s: Shot = _shots[0]
	for t in _shots:
		if not t.live:
			s = t
			break
	s.from = from
	s.dir = dir
	s.gun = gun
	s.speed = float(g.get("speed", 30.0))
	s.left = metres
	s.mine = mine
	s.live = true
	s.trail_t = 0.0
	s.node.visible = true
	_place(s)


func live_count() -> int:
	return _shots.filter(func(s: Shot) -> bool: return s.live).size()


func _place(s: Shot) -> void:
	s.node.global_transform = Transform3D(Basis.looking_at(s.dir, Vector3.UP if absf(s.dir.y) < 0.98 else Vector3.RIGHT), s.from)


func _physics_process(delta: float) -> void:
	for s in _shots:
		if not s.live:
			continue
		var go := minf(s.speed * delta, s.left)
		var met: Dictionary = ahead.call(s.from, s.dir, go) if s.mine and ahead.is_valid() else {}
		if not met.is_empty():
			_end(s, met.pos)
			continue
		s.from += s.dir * go
		s.left -= go
		if s.left <= 0.0:
			_end(s, s.from)
			continue
		_place(s)


func _end(s: Shot, at: Vector3) -> void:
	s.live = false
	s.node.visible = false
	boom(at)
	if bang.is_valid():
		bang.call(at, s.dir, s.gun, s.mine)


## A firework going off on the ground.
func boom(at: Vector3) -> void:
	for i in 3:
		var p := _bursts[_burst_i]
		_burst_i = (_burst_i + 1) % _bursts.size()
		p.global_position = at
		p.restart()
	_smoke.global_position = at
	_smoke.restart()
	_light.global_position = at + Vector3(0, 0.6, 0)
	_light_t = 0.25


func _process(delta: float) -> void:
	if _light_t > 0.0:
		_light_t = maxf(0.0, _light_t - delta)
		_light.light_energy = 7.0 * _light_t / 0.25
	for s in _shots:
		if s.live:
			s.trail_t -= delta
			if s.trail_t <= 0.0:
				s.trail_t = TRAIL
				trail.emit(s.from - s.dir * 0.3)
