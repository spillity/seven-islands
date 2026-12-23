class_name VehicleDamage
extends Node3D
## What crashes have done to one vehicle: dents, broken glass and lamps,
## smoke, and how much life the engine has left. It hangs off the body's
## MeshInstance3D, so it works the same on a drivable Vehicle, a traffic car,
## a police jeep or a mission car, and nothing exists until the first knock:
## an undamaged vehicle draws exactly as it always did.
##
## The dents live in the vehicle shaders (dents.gdshaderinc), compiled a
## second time with DAMAGED defined. Big flat panels have no vertices to
## bend, so the body is swapped for a finer copy made on a worker thread
## (cached per body mesh).

const MAX_DENTS := 10
const STEAM := 45.0             ## health below this: white steam
const SMOKE := 20.0             ## below this: dark smoke and soot
const EDGE := 0.26              ## longest edge left in a finer body, metres
const MIN_POWER := 0.55         ## a wrecked engine still limps home: no mission is lost to a dent

static var _shaders := {}       ## Shader -> the same with DAMAGED defined
static var _fine := {}          ## body mesh id -> finer ArrayMesh
static var _jobs := {}          ## body mesh id -> task

var health := 100.0
var dents := PackedVector4Array()    ## xyz where, w radius
var pushes := PackedVector4Array()   ## xyz how far, w severity
var small := false              ## two-wheelers: narrow dents
var _mi: MeshInstance3D
var _base: Mesh
var _mats: Array[ShaderMaterial] = []
var _smoke: CPUParticles3D


## The damage on this body, made on first use.
static func of(mi: MeshInstance3D) -> VehicleDamage:
	var d := existing(mi)
	if d == null:
		d = VehicleDamage.new()
		d.name = "Damage"
		d._mi = mi
		mi.add_child(d)
		d._adopt_mesh()
	return d


static func existing(mi: MeshInstance3D) -> VehicleDamage:
	if mi == null:
		return null
	for c in mi.get_children():
		if c is VehicleDamage and not c.is_queued_for_deletion():
			return c
	return null


## Good as new (a recycled traffic slot, a repair).
static func clean(mi: MeshInstance3D) -> void:
	var d := existing(mi)
	if d == null:
		return
	if mi.mesh == _fine.get(d._base.get_instance_id()):
		mi.mesh = d._base
	for i in mi.get_surface_override_material_count():
		mi.set_surface_override_material(i, null)
	mi.remove_child(d)
	d.queue_free()


## The body mesh inside any vehicle-like body (traffic, police, bus, chase car).
static func body_of(n: Node) -> MeshInstance3D:
	if n is Vehicle:
		return (n as Vehicle).body_mesh
	if n == null:
		return null
	for c in n.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var m := mi.get_active_material(0) as ShaderMaterial
			if m != null and m.shader != null and (m.shader == VehicleMeshes.paint_material().shader or existing(mi) != null):
				return mi
	return null


## A blow of `speed` m/s at `at`, pushing along `dir`, both in world space.
## `spread`: half the width of what it hit, for a wall across the whole nose.
func hit(at: Vector3, dir: Vector3, speed: float, spread := Vector3.ZERO) -> void:
	health = maxf(0.0, health - cost(speed))
	var inv := _mi.global_transform.affine_inverse()
	var box := _base.get_aabb()
	var way := (inv.basis * dir).normalized()
	var side := inv.basis * spread
	var spots := [inv * at]
	if side.length() > 0.45:
		spots = [inv * at - side * 0.7, inv * at + side * 0.7]
	for p: Vector3 in spots:
		p = p.clamp(box.position, box.end)
		_dent(p, way, speed)
	_refresh()


## Health a blow takes: a scrape nothing much, 50 km/h into a wall near half.
static func cost(speed: float) -> float:
	return 1.75 * pow(maxf(speed - 3.0, 0.0), 1.26)


func _dent(p: Vector3, way: Vector3, speed: float) -> void:
	var r := clampf(0.42 + speed * 0.045, 0.45, 1.15) * (0.55 if small else 1.0)
	var depth := clampf((speed - 2.0) * 0.026, 0.03, 0.4) * (0.4 if small else 1.0)
	var bad := clampf((speed - 2.0) * 0.07, 0.12, 0.95)
	var weakest := 0
	for i in dents.size():
		var d := dents[i]
		if Vector3(d.x, d.y, d.z).distance_to(p) < d.w * 0.45:
			# the same place again: deeper, not another dent
			var was := pushes[i]
			var deep := (Vector3(was.x, was.y, was.z) + way * depth * 0.6).limit_length(0.45 if not small else 0.16)
			pushes[i] = Vector4(deep.x, deep.y, deep.z, minf(1.0, was.w + bad * 0.5))
			dents[i].w = maxf(d.w, r)
			return
		if pushes[i].w < pushes[weakest].w:
			weakest = i
	var push := Vector4(way.x * depth, way.y * depth, way.z * depth, bad)
	if dents.size() < MAX_DENTS:
		dents.append(Vector4(p.x, p.y, p.z, r))
		pushes.append(push)
	elif bad > pushes[weakest].w:
		dents[weakest] = Vector4(p.x, p.y, p.z, r)
		pushes[weakest] = push


## Engine pull left, 1 = all of it.
func power() -> float:
	return lerpf(MIN_POWER, 1.0, clampf(health / 60.0, 0.0, 1.0))


## Copies these dents onto another body of the same model (a traffic car that
## became a real vehicle, or went back).
func copy_to(mi: MeshInstance3D) -> VehicleDamage:
	var d := VehicleDamage.of(mi)
	d.health = health
	d.dents = dents.duplicate()
	d.pushes = pushes.duplicate()
	d.small = small
	d._refresh()
	return d


## The body got another mesh (own wheels instead of modelled ones).
func mesh_changed() -> void:
	_adopt_mesh()
	_refresh()


func _adopt_mesh() -> void:
	_base = _mi.mesh
	_mats.clear()
	for i in _base.get_surface_count():
		var src := _base.surface_get_material(i) as ShaderMaterial
		if src == null or not (src.shader.resource_path.ends_with("vehicle.gdshader") or src.shader.resource_path.ends_with("vehicle_glass.gdshader")):
			continue
		var m := src.duplicate() as ShaderMaterial
		m.shader = damaged_shader(src.shader)
		_mi.set_surface_override_material(i, m)
		_mats.append(m)
	_want_fine()


func _want_fine() -> void:
	var id := _base.get_instance_id()
	if _fine.has(id):
		_wear_fine()
		return
	if _mats.is_empty():
		return                   # a code-built stand-in: smoke and slowdown only
	if not _jobs.has(id):
		var arrays := []
		for i in _base.get_surface_count():
			arrays.append(_base.surface_get_arrays(i))
		var out := []
		_jobs[id] = [WorkerThreadPool.add_task(func() -> void:
			for a: Array in arrays:
				out.append(finer(a))), out, _base]
	set_process(true)


func _wear_fine() -> void:
	_mi.mesh = _fine[_base.get_instance_id()]
	set_process(false)


func _process(_delta: float) -> void:
	var id := _base.get_instance_id()
	if not _fine.has(id):
		if not _jobs.has(id) or not WorkerThreadPool.is_task_completed(_jobs[id][0]):
			return
		_collect(id)
	_wear_fine()


## Never leave a job running: quitting with one unfinished hangs the game.
func _exit_tree() -> void:
	if _base != null and _jobs.has(_base.get_instance_id()):
		_collect(_base.get_instance_id())


static func _collect(id: int) -> void:
	var job: Array = _jobs[id]
	WorkerThreadPool.wait_for_task_completion(job[0])
	_jobs.erase(id)
	var src: Mesh = job[2]
	var mesh := ArrayMesh.new()
	for i in src.get_surface_count():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job[1][i])
		mesh.surface_set_material(i, src.surface_get_material(i))
	mesh.custom_aabb = src.get_aabb().grow(0.15)
	_fine[id] = mesh


## Splits every edge longer than EDGE until none is left. An edge is judged by
## its length alone, so two triangles that share one always agree and no gap
## opens between them.
static func finer(a: Array) -> Array:
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate()
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR].duplicate()
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV].duplicate()
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2].duplicate()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var lim := EDGE * EDGE
	for pass_i in 6:
		var mid := {}
		var out := PackedInt32Array()
		var split := false
		for t in range(0, idx.size(), 3):
			var v := [idx[t], idx[t + 1], idx[t + 2]]
			var m := [-1, -1, -1]
			var n := 0
			for k in 3:
				var i0: int = v[k]
				var i1: int = v[(k + 1) % 3]
				if pos[i0].distance_squared_to(pos[i1]) <= lim:
					continue
				var key := Vector2i(mini(i0, i1), maxi(i0, i1))
				if not mid.has(key):
					mid[key] = pos.size()
					pos.append((pos[i0] + pos[i1]) * 0.5)
					nor.append((nor[i0] + nor[i1]).normalized())
					col.append(col[i0].lerp(col[i1], 0.5))
					uv.append((uv[i0] + uv[i1]) * 0.5)
					uv2.append((uv2[i0] + uv2[i1]) * 0.5)
				m[k] = mid[key]
				n += 1
			if n == 0:
				out.append_array(PackedInt32Array(v))
				continue
			split = true
			if n == 3:
				out.append_array(PackedInt32Array([v[0], m[0], m[2], m[0], v[1], m[1], m[2], m[1], v[2], m[0], m[1], m[2]]))
			elif n == 1:
				var k := 0 if m[0] >= 0 else (1 if m[1] >= 0 else 2)
				out.append_array(PackedInt32Array([v[k], m[k], v[(k + 2) % 3], m[k], v[(k + 1) % 3], v[(k + 2) % 3]]))
			else:
				# the whole edge is k -> k+1; the other two are split
				var k := 0 if m[0] < 0 else (1 if m[1] < 0 else 2)
				var p1: int = m[(k + 1) % 3]
				var p2: int = m[(k + 2) % 3]
				out.append_array(PackedInt32Array([v[k], v[(k + 1) % 3], p1, v[k], p1, p2, p2, p1, v[(k + 2) % 3]]))
		idx = out
		if not split:
			break
	var res := []
	res.resize(Mesh.ARRAY_MAX)
	res[Mesh.ARRAY_VERTEX] = pos
	res[Mesh.ARRAY_NORMAL] = nor
	res[Mesh.ARRAY_COLOR] = col
	res[Mesh.ARRAY_TEX_UV] = uv
	res[Mesh.ARRAY_TEX_UV2] = uv2
	res[Mesh.ARRAY_INDEX] = idx
	return res


static func damaged_shader(src: Shader) -> Shader:
	if not _shaders.has(src):
		var s := Shader.new()
		s.code = src.code.replace("shader_type spatial;", "shader_type spatial;\n#define DAMAGED")
		_shaders[src] = s
	return _shaders[src]


func _refresh() -> void:
	var box := _base.get_aabb()
	var front := Vector3(box.get_center().x, box.position.y + box.size.y * 0.5, box.position.z + box.size.z * 0.14)
	if small:
		front = box.get_center()
	var d := dents.duplicate()
	var p := pushes.duplicate()
	d.resize(MAX_DENTS)
	p.resize(MAX_DENTS)
	for m in _mats:
		m.set_shader_parameter("dent_count", dents.size())
		m.set_shader_parameter("dents", d)
		m.set_shader_parameter("pushes", p)
		m.set_shader_parameter("soot", clampf((SMOKE + 10.0 - health) / 30.0, 0.0, 1.0))
		m.set_shader_parameter("engine_at", front)
	_set_smoke(front)


func _set_smoke(at: Vector3) -> void:
	if health >= STEAM:
		return
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		_smoke.mesh = CrashFx.puff_mesh()
		_smoke.amount = 14
		_smoke.lifetime = 1.8
		_smoke.local_coords = false
		_smoke.direction = Vector3.UP
		_smoke.spread = 14.0
		_smoke.gravity = Vector3(0.3, 0.9, 0.0)
		_smoke.initial_velocity_min = 0.5
		_smoke.initial_velocity_max = 1.1
		_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_smoke.emission_sphere_radius = 0.15 if small else 0.3
		_smoke.scale_amount_min = 0.7
		_smoke.scale_amount_max = 1.2
		var grow := Curve.new()
		grow.max_value = 3.0
		grow.add_point(Vector2(0, 0.5))
		grow.add_point(Vector2(1, 2.4))
		_smoke.scale_amount_curve = grow
		_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_smoke.visibility_range_end = 90.0
		add_child(_smoke)
	_smoke.position = at + Vector3(0, 0.25, 0)
	var dark := health < SMOKE
	var c := Color(0.13, 0.12, 0.11) if dark else Color(0.9, 0.88, 0.85)
	var fade := Gradient.new()
	fade.set_color(0, Color(c, 0.0))
	fade.set_color(1, Color(c, 0.0))
	fade.add_point(0.15, Color(c, 0.6 if dark else 0.35))
	_smoke.color_ramp = fade
