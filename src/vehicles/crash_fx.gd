class_name CrashFx
extends Node3D
## What flies off in a crash: glass and lamp shards that tumble, land and lie
## in the road for a while (one MultiMesh, one draw call), sparks along a
## scraped wall and a puff of dust. All pooled.

const SHARDS := 120
const LIE := 14.0                ## seconds a shard stays in the road
const GLASS := Color(0.75, 0.86, 0.88)
const LAMP := Color(0.95, 0.5, 0.15)

static var _puff: QuadMesh

var _mm := MultiMesh.new()
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _rot := PackedVector3Array()
var _left := PackedFloat32Array()
var _floor := PackedFloat32Array()
var _next := 0
var _live := 0
var _sparks: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _si := 0
var _di := 0
var _rng := RandomNumberGenerator.new()


static func puff_mesh() -> QuadMesh:
	if _puff == null:
		_puff = QuadMesh.new()
		_puff.size = Vector2(0.55, 0.55)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = CombatFx._soft_texture()
		_puff.material = m
	return _puff


func _ready() -> void:
	name = "CrashFx"
	_rng.seed = 404
	var tri := PrismMesh.new()
	tri.size = Vector3(0.09, 0.11, 0.012)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.15
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	tri.material = m
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = tri
	_mm.instance_count = SHARDS
	for i in SHARDS:
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_pos.resize(SHARDS)
	_vel.resize(SHARDS)
	_rot.resize(SHARDS)
	_left.resize(SHARDS)
	_floor.resize(SHARDS)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.custom_aabb = AABB(Vector3(-20000, -50, -20000), Vector3(40000, 200, 40000))
	add_child(mmi)
	for i in 4:
		_sparks.append(_burst(_spark_mesh(), 16, 0.45, 3.0, 7.0, Color(1.0, 0.75, 0.35), 9.8))
		_dust.append(_burst(puff_mesh(), 10, 0.9, 0.6, 2.2, Color(0.72, 0.64, 0.55, 0.45), -0.4))


func _spark_mesh() -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(0.02, 0.09, 0.02)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	b.material = m
	return b


func _burst(mesh: Mesh, n: int, life: float, v0: float, v1: float, col: Color, fall: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.local_coords = false
	p.spread = 55.0
	p.gravity = Vector3(0, -fall, 0)
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.particle_flag_align_y = fall > 0.0
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## A blow of `speed` at `at`; `away` is the way things fly, `ground` the road's height.
func crash(at: Vector3, away: Vector3, speed: float, ground: float, glass := true) -> void:
	_fire(_dust, _di, at, away)
	_di = (_di + 1) % _dust.size()
	if speed > 6.0:
		scrape(at, away)
	if speed < 5.0 or not glass:
		return
	for i in clampi(int(speed * 2.2), 8, 36):
		var k := _next
		_next = (_next + 1) % SHARDS
		_pos[k] = at + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.1, 0.5), _rng.randf_range(-0.4, 0.4))
		_vel[k] = away * _rng.randf_range(0.5, speed * 0.4) + Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(1.0, 3.6), _rng.randf_range(-2.0, 2.0))
		_rot[k] = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		_left[k] = LIE * _rng.randf_range(0.7, 1.0)
		_floor[k] = ground + 0.02
		_mm.set_instance_color(k, LAMP if i % 5 == 0 else GLASS)


## Metal along a wall.
func scrape(at: Vector3, away: Vector3) -> void:
	_fire(_sparks, _si, at, away)
	_si = (_si + 1) % _sparks.size()


func _fire(from: Array[CPUParticles3D], i: int, at: Vector3, away: Vector3) -> void:
	var p := from[i]
	p.global_position = at
	p.direction = (away + Vector3.UP * 0.6).normalized()
	p.restart()


func shards_live() -> int:
	return _live


func _process(delta: float) -> void:
	if _live == 0 and _left[posmod(_next - 1, SHARDS)] <= 0.0:
		return
	_live = 0
	for i in SHARDS:
		if _left[i] <= 0.0:
			continue
		_left[i] -= delta
		if _left[i] <= 0.0:
			_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue
		_live += 1
		if _vel[i] == Vector3.ZERO:
			continue               # lying in the road
		_vel[i].y -= 14.0 * delta
		_pos[i] += _vel[i] * delta
		_rot[i] += Vector3(9.0, 5.0, 7.0) * delta
		if _pos[i].y <= _floor[i]:
			_pos[i].y = _floor[i]
			_vel[i] = Vector3(_vel[i].x * 0.4, -_vel[i].y * 0.25, _vel[i].z * 0.4)
			if _vel[i].length() < 0.7:
				_vel[i] = Vector3.ZERO
				_rot[i] = Vector3(PI * 0.5, _rot[i].y, 0.0)
		_mm.set_instance_transform(i, Transform3D(Basis.from_euler(_rot[i]), _pos[i]))
