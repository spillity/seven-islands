class_name VehicleMeshes
extends RefCounted
## Greybox vehicle bodies, one merged mesh each. Fronts face -Z.
## Generic shapes only: no real makes, logos or liveries (rename list).

static var _cache := {}


static func get_mesh(kind: String, variant := 0) -> ArrayMesh:
	var key := "%s_%d" % [kind, variant]
	if not _cache.has(key):
		var mb := MeshBuilder.new()
		match kind:
			"taxi": _taxi(mb, false)
			"taxi_body": _taxi(mb, true)
			"car": _car(mb, variant)
			"bus": _bus(mb, variant)
			"bike": _bike(mb, variant)
			"auto": _auto(mb, variant)
		_cache[key] = mb.build(WorldMaterials.world())
	return _cache[key]


## Size (x width, y height, z length) for collision boxes.
static func size_of(kind: String) -> Vector3:
	match kind:
		"bus": return Vector3(2.5, 3.0, 10.5)
		"bike": return Vector3(0.7, 1.4, 1.9)
		"auto": return Vector3(1.4, 1.8, 2.7)
		_: return Vector3(1.7, 1.5, 4.0)


const WHEEL := Color(0.08, 0.08, 0.08)
const GLASS := Color(0.15, 0.2, 0.24)
const CAR_COLS := [Color(0.85, 0.85, 0.85), Color(0.6, 0.6, 0.62), Color(0.15, 0.15, 0.17), Color(0.55, 0.1, 0.1), Color(0.2, 0.3, 0.55), Color(0.9, 0.9, 0.88)]


## Black-and-yellow Mumbai cab look on a generic rounded 1960s sedan shape.
## body_only leaves the wheels out (the player taxi animates its own).
static func _taxi(m: MeshBuilder, body_only: bool) -> void:
	var black := Color(0.06, 0.06, 0.06)
	var yellow := Color(0.96, 0.78, 0.05)
	m.box(Vector3(0, 0.55, 0), Vector3(1.6, 0.5, 4.1), black)
	m.box(Vector3(0, 0.62, -1.75), Vector3(1.5, 0.3, 0.7), black)
	m.box(Vector3(0, 0.95, 0.1), Vector3(1.5, 0.35, 2.2), yellow)
	m.box(Vector3(0, 1.3, 0.15), Vector3(1.38, 0.38, 1.9), yellow)
	m.box(Vector3(0, 1.3, 0.15), Vector3(1.40, 0.3, 1.6), GLASS)
	m.box(Vector3(0, 1.53, 0.15), Vector3(1.36, 0.06, 1.8), yellow)
	m.box(Vector3(0, 1.62, 0.3), Vector3(0.5, 0.14, 0.2), Color(0.95, 0.95, 0.9))   # roof sign
	m.box(Vector3(0, 0.55, -2.07), Vector3(1.5, 0.12, 0.06), Color(0.8, 0.8, 0.78)) # bumper
	m.box(Vector3(0, 0.55, 2.07), Vector3(1.5, 0.12, 0.06), Color(0.8, 0.8, 0.78))
	for x in [-0.55, 0.55]:
		m.box(Vector3(x, 0.68, -2.06), Vector3(0.22, 0.18, 0.05), Color(1, 0.95, 0.75))
	if not body_only:
		_wheels(m, 0.72, 1.3, 0.32)


static func _car(m: MeshBuilder, v: int) -> void:
	var c: Color = CAR_COLS[v % CAR_COLS.size()]
	m.box(Vector3(0, 0.6, 0), Vector3(1.7, 0.6, 4.0), c)
	m.box(Vector3(0, 1.15, 0.2), Vector3(1.55, 0.5, 2.1), c * 0.95)
	m.box(Vector3(0, 1.15, 0.2), Vector3(1.57, 0.38, 1.8), GLASS)
	_wheels(m, 0.75, 1.3, 0.32)


## Generic red double-length city bus (no operator name).
static func _bus(m: MeshBuilder, v: int) -> void:
	var red := Color(0.72, 0.1, 0.08) if v % 2 == 0 else Color(0.85, 0.35, 0.1)
	m.box(Vector3(0, 1.6, 0), Vector3(2.5, 2.6, 10.5), red)
	m.box(Vector3(0, 2.1, 0), Vector3(2.52, 0.9, 9.6), GLASS)
	m.box(Vector3(0, 2.95, 0), Vector3(2.4, 0.1, 10.3), Color(0.9, 0.9, 0.88))
	m.box(Vector3(0, 0.8, 0), Vector3(2.52, 0.25, 10.4), Color(0.95, 0.85, 0.75))
	m.box(Vector3(0, 2.75, -5.26), Vector3(1.6, 0.3, 0.05), Color(0.1, 0.1, 0.1))
	_wheels(m, 1.1, 3.6, 0.5)


static func _bike(m: MeshBuilder, v: int) -> void:
	var c: Color = CAR_COLS[(v + 2) % CAR_COLS.size()]
	m.box(Vector3(0, 0.35, 0.7), Vector3(0.12, 0.6, 0.6), WHEEL)
	m.box(Vector3(0, 0.35, -0.7), Vector3(0.12, 0.6, 0.6), WHEEL)
	m.box(Vector3(0, 0.65, 0), Vector3(0.3, 0.35, 1.2), c)
	m.box(Vector3(0, 0.9, -0.55), Vector3(0.7, 0.05, 0.05), WHEEL)
	# rider
	m.box(Vector3(0, 1.1, 0.1), Vector3(0.38, 0.55, 0.25), Humanoid.TOPS[v % Humanoid.TOPS.size()])
	m.box(Vector3(0, 1.5, 0.0), Vector3(0.24, 0.26, 0.26), Color(0.1, 0.1, 0.1))


## Three-wheeler: green lower body, yellow canopy.
static func _auto(m: MeshBuilder, _v: int) -> void:
	var green := Color(0.1, 0.42, 0.22)
	var yellow := Color(0.98, 0.8, 0.1)
	m.box(Vector3(0, 0.55, 0.2), Vector3(1.35, 0.6, 1.9), green)
	m.box(Vector3(0, 0.6, -1.0), Vector3(0.6, 0.7, 0.6), green)
	m.box(Vector3(0, 1.45, 0.15), Vector3(1.4, 0.08, 2.2), yellow)
	m.box(Vector3(0, 1.15, 1.2), Vector3(1.35, 0.62, 0.1), yellow)
	for x in [-0.64, 0.64]:
		m.box(Vector3(x, 1.15, 0.2), Vector3(0.05, 0.6, 0.05), WHEEL)
	m.box(Vector3(0, 1.1, -0.85), Vector3(1.2, 0.6, 0.05), GLASS)
	m.box(Vector3(0, 0.25, -1.2), Vector3(0.14, 0.45, 0.45), WHEEL)
	for x in [-0.62, 0.62]:
		m.box(Vector3(x, 0.25, 0.75), Vector3(0.14, 0.45, 0.45), WHEEL)


static func _wheels(m: MeshBuilder, half_track: float, half_base: float, r: float) -> void:
	for x in [-half_track, half_track]:
		for z in [-half_base, half_base]:
			m.box(Vector3(x, r, z), Vector3(0.22, r * 2.0, r * 2.0), WHEEL)
