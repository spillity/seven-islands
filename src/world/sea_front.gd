class_name SeaFront
extends RefCounted
## The promenade edge along a coast road: one low, broad parapet that follows
## the road's curve, tetrapods piled between it and the water, and people
## sitting on it looking at the sea. CityCell finds the edge while it lays the
## footpaths; areas.json `sea_wall` says which areas have it.
##
## A segment is [a, b, out]: two points on the promenade's edge in cell space
## (footpath height) and the direction to the sea.

const H := 0.55                 ## parapet height, a comfortable seat
const DEPTH := 0.85
const CONCRETE := Color(0.86, 0.84, 0.78)
const ROCK := Color(0.66, 0.65, 0.62)
const SIT := ["sit_m", "sit_f", "sit_old", "sit_phone", "sit_f", "sit_m"]
const FLAT_SEAT := 0.07         ## how deep a sitter sinks on to a seat, as at the bus stops

static var _water: ShaderMaterial


## The open sea's material (src/art/sea.gdshader); Weather keeps it to the hour.
static func water() -> ShaderMaterial:
	if _water == null:
		_water = ShaderMaterial.new()
		_water.shader = load("res://src/art/sea.gdshader")
		_water.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))
	return _water


## One sheet of sea under the whole of a map `size` metres across.
static func ocean(size: Vector2) -> MeshInstance3D:
	var m := MeshBuilder.new()
	m.quad(-3000, -3000, size.x + 3000, size.y + 3000, BlockGenerator.WATER_Y, Color.WHITE)
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = m.build(water())
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sea


static func build(segs: Array, o: Vector3, props: Array[MeshBuilder], life: Array[MeshBuilder], solids: Array) -> int:
	var sat := 0
	for s: Array in segs:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var out: Vector3 = s[2]
		var len := a.distance_to(b)
		if len < 0.2:
			continue
		var mid := (a + b) * 0.5
		var m := props[CityCell._quad_of(mid)]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i((mid + o) * 10.0))
		var dir := (b - a) / len
		var bas := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
		var c := mid - out * DEPTH * 0.5
		m.tile("concrete_foot", Vector2(2, 2))
		m.box(c + Vector3(0, H * 0.5 - 0.45, 0), Vector3(len + 0.06, H + 0.9, DEPTH), CONCRETE, bas)   # down to the shelf
		m.tile()
		solids.append([Transform3D(bas, c + Vector3(0, 0.6, 0)), Vector3(len, 1.5, DEPTH)])
		# two uneven rows of tetrapods down to the water
		for k in maxi(1, roundi(len / 1.25)):
			var t := (k + rng.randf_range(0.2, 0.8)) / maxf(1.0, len / 1.25)
			_tetrapod(m, a.lerp(b, t) + out * rng.randf_range(0.9, 1.6) + Vector3(0, rng.randf_range(-0.9, -0.5), 0), rng.randf_range(0.8, 1.05), rng)
			if rng.randf() < 0.75:
				_tetrapod(m, a.lerp(b, t) + out * rng.randf_range(2.4, 3.6) + Vector3(0, rng.randf_range(-1.6, -1.2), 0), rng.randf_range(0.85, 1.1), rng)
		# couples, friends and old men, in twos and threes
		if len > 1.6 and rng.randf() < 0.3:
			var n := 1 + (1 if len > 1.8 else 0)
			for k in n:
				var kind: String = SIT[rng.randi() % SIT.size()]
				var hy := StreetPeople.seat_height(kind)
				var face := Basis.looking_at(out, Vector3.UP)
				var p := c + dir * ((k - (n - 1) * 0.5) * 0.75 + rng.randf_range(-0.1, 0.1)) + out * 0.2
				var cl := StreetPeople.clothes(kind, rng)
				StreetPeople.add(life[CityCell._quad_of(p)], kind, Transform3D(face, p + Vector3(0, H + FLAT_SEAT - hy, 0)), cl[0], cl[1],
					StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
				sat += 1
	return sat


## Four blunt concrete legs out from one centre.
static func _tetrapod(m: MeshBuilder, p: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
	# the lower, outer ones are wet and dark from the tide
	var col := Areas.shade(ROCK, rng.randf_range(0.82, 1.08) * clampf(1.3 + p.y * 0.38, 0.6, 1.05))
	m.tile("plaster", Vector2(1, 1))
	for leg: Vector3 in [Vector3(0, 1, 0), Vector3(0.94, -0.33, 0), Vector3(-0.47, -0.33, 0.82), Vector3(-0.47, -0.33, -0.82)]:
		m.beam(p, p + b * leg * r, 0.42 * r, col)
	m.tile()
