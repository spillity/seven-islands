class_name HaulGame
extends MiniGame
## Pull something heavy on a rope: A and D in turn, hand over hand. Too fast
## and the rope burns through his hands; when the water surges, hold SPACE and
## dig in. Step: {what: "fridge"|"auto"|"door"|"cart", seconds, pulls, flood}.

var progress := 0.0
var strain := 0.0
var surge := 0.0                ## > 0 while the water pulls back
var warn := 0.0
var left := 40.0
var _last := 0
var _surge_in := 5.0
var _pull := 0.0
var _adi: Humanoid
var _helper: Humanoid
var _load: Node3D
var _rope: MeshInstance3D
var _water: MeshInstance3D
var _flooded := false
var _bot_t := 0.0
var _rng := RandomNumberGenerator.new()

const FROM_X := -2.6
const TO_X := -0.15


func _begin() -> void:
	progress = 0.0
	strain = 0.0
	surge = 0.0
	warn = 0.0
	_last = 0
	_surge_in = 4.5
	left = step.get("seconds", 40.0)
	_rng.seed = 11
	_adi = stage.person("Adi", Vector3(1.35, 0, 0), PI * 0.5)
	_adi.acting().pose = "carry"
	_helper = stage.person(step.get("who", "Rider"), Vector3(2.15, 0, 0.35), PI * 0.5)
	_helper.acting().pose = "carry"
	_load = Node3D.new()
	stage.add_child(_load)
	match str(step.get("what", "fridge")):
		"fridge":
			stage.box(Vector3(0, 0.72, 0), Vector3(0.66, 1.44, 0.62), Color(0.62, 0.74, 0.76), _load, 0.35)
			stage.box(Vector3(0, 1.02, -0.315), Vector3(0.64, 0.015, 0.02), Color(0.2, 0.22, 0.24), _load)
			stage.box(Vector3(0.24, 0.74, -0.33), Vector3(0.03, 0.36, 0.04), Color(0.85, 0.85, 0.85), _load, 0.2)
			_load.rotation_degrees.z = 9
		"auto", "cart":
			var mi := MeshInstance3D.new()
			mi.mesh = VehicleMeshes.get_mesh("auto" if step.what == "auto" else "tempo", 0)
			mi.rotation.y = -PI * 0.5
			mi.position.x = -mi.mesh.get_aabb().size.z * 0.5
			_load.add_child(mi)
		_:                      # a jammed door with people behind it
			stage.box(Vector3(-0.1, 1.05, 0), Vector3(0.10, 2.1, 1.1), Color(0.35, 0.22, 0.14), _load)
			for i in 3:
				stage.person(["Auntie", "Fruitwala", "Old Lady"][i], Vector3(-3.4 - i * 0.55, 0, 0.35 - i * 0.3), -PI * 0.5)
	_rope = stage.rod(Vector3.ZERO, 0.018, 1.0, Color(0.72, 0.58, 0.36))
	_flooded = city.get("weather") != null and city.weather.flood > 0.1       # the street itself is under water
	if step.get("flood", true) and not _flooded:
		_water = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(26, 26)
		pm.subdivide_width = 1
		_water.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.27, 0.25, 0.19, 0.86)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.12
		_water.material_override = m
		_water.position.y = 0.34
		stage.add_child(_water)
	stage.look(Vector3(-0.2, 1.75, -4.9), Vector3(-0.2, 0.95, 0), 46.0)
	_pose(0.0)


func _tick(delta: float) -> void:
	left -= delta
	_pull = maxf(0.0, _pull - delta * 3.5)
	strain = maxf(0.0, strain - delta * 0.42)
	if step.get("flood", true) or step.get("what", "") == "auto":
		if surge > 0.0:
			surge -= delta
			if not held.has(KEY_SPACE):
				progress = maxf(0.0, progress - delta * 0.16)
				stage.shake(0.5)
		elif warn > 0.0:
			warn -= delta
			if warn <= 0.0:
				surge = 1.7
				sound("splash_big")
		else:
			_surge_in -= delta
			if _surge_in <= 0.0:
				warn = 0.8
				_surge_in = _rng.randf_range(4.0, 6.5)
				sound("whoosh")
	_pose(delta)
	if progress >= 1.0:
		end(1.0, "AND... OUT!", TEAL.lightened(0.3))
	elif left <= 0.0:
		end(minf(progress, 0.5), "TOO SLOW", RED)


func _key(k: int, down: bool) -> void:
	if not down or not (k == KEY_A or k == KEY_D):
		return
	if surge > 0.0:
		strain += 0.2                 # fighting the water only costs grip
	elif k == _last:
		return
	else:
		_last = k
		progress = minf(1.0, progress + 1.0 / float(step.get("pulls", 34)))
		strain += 0.115
		_pull = 1.0
		sound("footstep_wet_%d" % (1 + _rng.randi() % 4), 2.0)
	if strain >= 1.0:
		strain = 0.45
		progress = maxf(0.0, progress - 0.14)
		stage.shake(1.2)
		shout("ROPE BURN! Slower", RED, 0.9)
		sound("ui_back")


func _pose(_delta: float) -> void:
	var afloat := _water != null or _flooded
	var hold := surge > 0.0 and held.has(KEY_SPACE)
	var lean_back := 0.16 + 0.20 * _pull + (0.22 if hold else 0.0)
	_adi.lean(lean_back, 0.0)
	_helper.lean(lean_back * 0.8, 0.0)
	_load.position = Vector3(lerpf(FROM_X, TO_X, progress), (0.06 if afloat else 0.0) + sin(t * 2.2) * (0.03 if afloat else 0.0), 0)
	var a := _adi.position + Vector3(0.35, 1.05, 0)
	var b := _load.position + Vector3(0.36, 0.9, 0)
	var d := a - b
	_rope.position = (a + b) * 0.5
	_rope.basis = Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.IDENTITY.scaled(Vector3(1, d.length(), 1))
	var swell := sin(t * 1.3) * 0.02 + (0.16 if surge > 0.0 else 0.05 if warn > 0.0 else 0.0)
	if _water:
		_water.position.y = 0.34 + swell
	elif _flooded:
		city.weather.surge = swell


func _auto(delta: float) -> void:
	if surge > 0.0 or warn > 0.0:
		held[KEY_SPACE] = true
		return
	held.erase(KEY_SPACE)
	_bot_t -= delta
	if _bot_t <= 0.0 and strain < 0.8:
		_bot_t = 0.2
		_key(KEY_D if _last == KEY_A else KEY_A, true)


func _touch_key(p: Vector2) -> int:
	if surge > 0.0 or warn > 0.0:
		return KEY_SPACE
	return super(p)


func _paint(vs: Vector2, u: float) -> void:
	var c := Vector2(vs.x * 0.5, vs.y - 58 * u)
	var digging := surge > 0.0 or warn > 0.0
	cap(c - Vector2(330 * u, 0), "A", not digging and _last != KEY_A)
	cap(c - Vector2(270 * u, 0), "D", not digging and _last != KEY_D)
	bar(c + Vector2(20 * u, 0), Vector2(440, 16) * u, progress, TEAL, "")
	cap(c + Vector2(330 * u, 0), "SPACE", digging, 110.0)
	bar(c - Vector2(0, 52 * u), Vector2(260, 9) * u, strain, RED if strain > 0.7 else ORANGE, "grip")
	if digging:
		put(Vector2(vs.x * 0.5, vs.y * 0.27), "HOLD ON!" if surge > 0.0 else "It's pulling back...", 44.0 if surge > 0.0 else 30.0, ORANGE)
	put(Vector2(vs.x * 0.5, 84 * u), "%d s" % maxi(0, int(ceil(left))), 20.0, CREAM if left > 10.0 else RED)
