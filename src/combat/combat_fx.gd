class_name CombatFx
extends Node3D
## Cheap combat effects, all pooled: muzzle flashes (a billboard star plus a
## short omni light), dust puffs where bullets hit walls, and blood: a
## small splat on the ground under a hit and a slowly spreading pool
## under a body. Blood is low (research/weapons: no gore, no dismemberment)
## and can be switched off (Combat.blood). The Compatibility renderer has
## no decals, so splats are flat alpha quads just above the ground.

var blood := true
var max_blood := 64
var _blood: Array[MeshInstance3D] = []
var _blood_i := 0
var _pools: Array = []             ## [{mi, grow_t, size}]
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _flash_t := 0.0
var _puffs: Array[MeshInstance3D] = []
var _puff_t := PackedFloat32Array()
var _puff_i := 0
var _rng := RandomNumberGenerator.new()
const TRACERS := 28
const TRACER_SPEED := 230.0        ## m/s: quick, but the eye can follow it
var _tracers: Array[MeshInstance3D] = []
var _tracer_way: Array = []        ## [from, dir, metres, flown, size], or null
var _tracer_i := 0


func _ready() -> void:
	name = "CombatFx"
	_rng.seed = 909
	var star := QuadMesh.new()
	star.size = Vector2(0.32, 0.32)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_texture = _star_texture()
	fm.albedo_color = Color(1.0, 0.8, 0.45)
	star.material = fm
	_flash = MeshInstance3D.new()
	_flash.mesh = star
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.75, 0.45)
	_flash_light.omni_range = 6.0
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	add_child(_flash_light)
	var puff := QuadMesh.new()
	puff.size = Vector2(0.35, 0.35)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.albedo_texture = _soft_texture()
	pm.albedo_color = Color(0.72, 0.64, 0.55, 0.8)
	puff.material = pm
	for i in 16:
		var mi := MeshInstance3D.new()
		mi.mesh = puff
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_puffs.append(mi)
	_puff_t.resize(16)
	var streak := _streak_mesh()
	for i in TRACERS:
		var mi := MeshInstance3D.new()
		mi.mesh = streak
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_tracers.append(mi)
		_tracer_way.append(null)


## Two crossed strips along -Z, a metre long, that fade towards the tail.
static func _streak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head := Color(1.0, 0.92, 0.65, 1.0)
	var tail := Color(1.0, 0.6, 0.2, 0.0)
	for side: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		var w := side * 0.022
		for v: Array in [[w * 0.2, tail], [-w * 0.2, tail], [-w - Vector3(0, 0, 1), head], [w * 0.2, tail], [-w - Vector3(0, 0, 1), head], [w - Vector3(0, 0, 1), head]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	st.set_material(m)
	return st.commit()


## A bullet on its way from the muzzle to where it ended.
func tracer(from: Vector3, to: Vector3, size := 1.0) -> void:
	var far := from.distance_to(to)
	if far < 1.5:
		return
	var i := _tracer_i
	_tracer_i = (_tracer_i + 1) % TRACERS
	_tracer_way[i] = [from, (to - from) / far, far, 0.0, size]
	_place_tracer(i)
	_tracers[i].visible = true


func _place_tracer(i: int) -> void:
	var w: Array = _tracer_way[i]
	var long := minf(9.0, w[2] * 0.6)
	var tail := maxf(0.0, w[3] - long * 0.4)
	var tip := minf(w[2], tail + long)
	var b := Basis.looking_at(w[1], Vector3.UP if absf(w[1].y) < 0.98 else Vector3.RIGHT)
	_tracers[i].global_transform = Transform3D(b.scaled_local(Vector3(w[4], w[4], maxf(tip - tail, 0.05))), w[0] + w[1] * tail)


func muzzle_flash(at: Vector3, size := 1.0) -> void:
	_flash.global_position = at
	_flash.rotation.z = _rng.randf() * TAU
	_flash.scale = Vector3.ONE * _rng.randf_range(1.4, 2.0) * size
	_flash.visible = true
	_flash_light.global_position = at
	_flash_light.light_energy = 2.5
	_flash_t = 0.06


func dust(at: Vector3) -> void:
	var mi := _puffs[_puff_i]
	_puff_t[_puff_i] = 0.45
	_puff_i = (_puff_i + 1) % _puffs.size()
	mi.global_position = at
	mi.scale = Vector3.ONE * 0.5
	mi.visible = true


## A splat on the ground at `at` (y is the ground height there).
func splat(at: Vector3, size := 0.35) -> void:
	if not blood:
		return
	var mi := _quad(size)
	mi.global_position = at + Vector3(0, 0.025, 0)
	mi.rotation.y = _rng.randf() * TAU


## A pool that spreads under a body lying at `at` over ~8 s.
func pool(at: Vector3) -> void:
	if not blood:
		return
	var mi := _quad(0.2)
	mi.global_position = at + Vector3(0, 0.02, 0)
	mi.rotation.y = _rng.randf() * TAU
	_pools.append({"mi": mi, "t": 0.0, "size": _rng.randf_range(0.9, 1.3)})


## Hide all blood now (the setting was switched off).
func clear_blood() -> void:
	for mi in _blood:
		mi.visible = false
	_pools.clear()


func _quad(size: float) -> MeshInstance3D:
	var mi: MeshInstance3D
	if _blood.size() < max_blood:
		mi = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2.ONE
		q.material = _blood_material()
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_blood.append(mi)
	else:
		mi = _blood[_blood_i]
		_blood_i = (_blood_i + 1) % _blood.size()
		_pools = _pools.filter(func(p): return p.mi != mi)
	mi.visible = true
	mi.scale = Vector3(size, 1, size)
	return mi


func _process(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
			_flash_light.light_energy = 0.0
	for i in TRACERS:
		if _tracer_way[i] != null:
			_tracer_way[i][3] += TRACER_SPEED * delta
			if _tracer_way[i][3] > _tracer_way[i][2]:
				_tracer_way[i] = null
				_tracers[i].visible = false
			else:
				_place_tracer(i)
	for i in _puffs.size():
		if _puff_t[i] > 0.0:
			_puff_t[i] -= delta
			var mi := _puffs[i]
			mi.scale = Vector3.ONE * (0.5 + (0.45 - _puff_t[i]) * 2.5)
			mi.global_position.y += delta * 0.4
			if _puff_t[i] <= 0.0:
				mi.visible = false
	for p in _pools:
		p.t += delta
		var k := clampf(p.t / 8.0, 0.0, 1.0)
		var s: float = lerpf(0.2, p.size, sqrt(k))
		p.mi.scale = Vector3(s, 1, s * 0.8)
	_pools = _pools.filter(func(p): return p.t < 8.0)


static var _blood_mat: StandardMaterial3D


static func _blood_material() -> StandardMaterial3D:
	if _blood_mat == null:
		_blood_mat = StandardMaterial3D.new()
		_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blood_mat.albedo_texture = _soft_texture(true)
		_blood_mat.albedo_color = Color(0.32, 0.03, 0.03, 0.85)
		_blood_mat.roughness = 0.25
		_blood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _blood_mat


## Radial soft blob (blood: a lumpy edge so it doesn't read as a disc).
static func _soft_texture(lumpy := false) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lumps: Array[float] = []
	for k in 7:
		lumps.append(rng.randf_range(0.75, 1.0))
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var r := d.length()
			if lumpy:
				var a := fposmod(atan2(d.y, d.x) / TAU, 1.0) * 7.0
				var i0 := int(a) % 7
				r /= lerpf(lumps[i0], lumps[(i0 + 1) % 7], a - floorf(a))
			var al := clampf((1.0 - r) * (3.0 if lumpy else 1.5), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, al))
	return ImageTexture.create_from_image(img)


static func _star_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var r := d.length()
			var ang := atan2(d.y, d.x)
			var spikes := pow(absf(cos(ang * 2.5)), 6.0) * 0.6
			var al := clampf(1.0 - r / (0.35 + spikes), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, al * al))
	return ImageTexture.create_from_image(img)
