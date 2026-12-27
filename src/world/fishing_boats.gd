class_name FishingBoats
extends Node3D
## A few small wooden boats at anchor in the bay off the Sea Curve, each with
## a man or two fishing over the side. Scenery only: the shore walls keep
## everyone on land. One hull mesh per paint colour and one mesh of people and
## rods per boat, no shadows, gone past the draw distance, so it costs a browser
## next to nothing.

## [metres along the sea front's run of modules, 0..1; metres off the wall]
const SPOTS := [[0.03, 20.0], [0.12, 34.0], [0.21, 17.0], [0.34, 26.0], [0.47, 19.0], [0.66, 24.0]]
const PAINT := [Color(0.20, 0.42, 0.66), Color(0.72, 0.22, 0.16), Color(0.18, 0.50, 0.36)]
const WOOD := Color(0.50, 0.34, 0.22)
const TRIM := Color(0.93, 0.86, 0.66)
const RANGE := 260.0
const WATER_Y := BlockGenerator.WATER_Y

var boats: Array[Node3D] = []
var _t := 0.0


func _ready() -> void:
	name = "FishingBoats"
	var path: Array = Landmarks.site("sea_curve").path
	var map := MapData.get_map()
	var hulls: Array[ArrayMesh] = []
	for c: Color in PAINT:
		hulls.append(_hull(c))
	var rng := RandomNumberGenerator.new()
	rng.seed = 71995
	for k in SPOTS.size():
		var at: Array = path[int(float(SPOTS[k][0]) * (path.size() - 1))]
		var out := Basis(Vector3.UP, float(at[2])).z            # toward the sea
		var off := float(SPOTS[k][1])
		var p := Vector3(at[0], WATER_Y, at[1]) + out * off
		while off < 80.0 and not _open_water(map, p):
			off += 4.0
			p = Vector3(at[0], WATER_Y, at[1]) + out * off
		if not _open_water(map, p):
			continue
		var boat := Node3D.new()
		boat.name = "Boat%d" % k
		# lying roughly along the shore, the fishing side out to sea
		boat.transform = Transform3D(Basis(Vector3.UP, float(at[2]) + rng.randf_range(-0.5, 0.5)), p)
		var hull := MeshInstance3D.new()
		hull.mesh = hulls[k % hulls.size()]
		hull.visibility_range_end = RANGE
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boat.add_child(hull)
		_crew(boat, 1 + (k % 2), rng)
		add_child(boat)
		boats.append(boat)


static func _open_water(map: MapData, p: Vector3) -> bool:
	if map.is_land_at(p):
		return false
	for i in 8:
		if map.is_land_at(p + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * 8.0):
			return false
	return true


## The boat lies along x, its bow at +x; the fishers face +z.
func _crew(boat: Node3D, n: int, rng: RandomNumberGenerator) -> void:
	var people := MeshBuilder.new()
	var rods := MeshBuilder.new()
	for i in n:
		var kind := "fish_sit" if i == 0 else "fish_stand"
		var x := -1.3 if i == 0 else 1.2
		# on the gunwale bench, or standing on the boards
		var y := 0.55 - StreetPeople.seat_height(kind) if i == 0 else 0.14
		var xf := Transform3D(Basis(Vector3.UP, PI), Vector3(x, y, 0.0))   # people face -z
		var cl := StreetPeople.clothes(kind, rng)
		StreetPeople.add(people, kind, xf, cl[0], cl[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
		var hand := Vector3(x + 0.1, 0.95 if i == 0 else 1.2, 0.45)
		var tip := hand + Vector3(0.2, 0.9, 1.9)
		rods.beam(hand, tip, 0.05, Color(0.30, 0.22, 0.14))
		rods.beam(tip, Vector3(tip.x + 0.1, 0.0, tip.z + 0.7), 0.015, Color(0.92, 0.92, 0.9))   # the line
	var folk := StreetPeople.make_node(people, "Crew", RANGE)
	if folk != null:
		boat.add_child(folk)
	var mi := MeshInstance3D.new()
	mi.name = "Rods"
	mi.mesh = rods.build(WorldMaterials.world())
	mi.visibility_range_end = RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boat.add_child(mi)


static func _hull(paint: Color) -> ArrayMesh:
	var m := MeshBuilder.new()
	m.tile("wood", Vector2(1.5, 1.5))
	# stations from stern to bow: x, half width at the gunwale, gunwale height
	var st := [[-3.0, 0.55, 0.62], [-2.0, 0.95, 0.48], [0.0, 1.05, 0.42], [2.0, 0.85, 0.52], [3.6, 0.04, 0.95]]
	for i in st.size() - 1:
		var x0: float = st[i][0]
		var x1: float = st[i + 1][0]
		var w0: float = st[i][1]
		var w1: float = st[i + 1][1]
		var h0: float = st[i][2]
		var h1: float = st[i + 1][2]
		for s: float in [-1.0, 1.0]:
			var lo0 := Vector3(x0, -0.2, s * w0 * 0.6)
			var lo1 := Vector3(x1, -0.2, s * w1 * 0.6)
			var hi0 := Vector3(x0, h0, s * w0)
			var hi1 := Vector3(x1, h1, s * w1)
			m.face(lo0, lo1, hi1, hi0, paint, true)
			m.beam(hi0, hi1, 0.13, TRIM)
		m.face(Vector3(x0, 0.14, -w0 * 0.8), Vector3(x1, 0.14, -w1 * 0.8), Vector3(x1, 0.14, w1 * 0.8), Vector3(x0, 0.14, w0 * 0.8), WOOD, true)
	m.face(Vector3(-3.0, -0.2, -0.33), Vector3(-3.0, -0.2, 0.33), Vector3(-3.0, 0.62, 0.55), Vector3(-3.0, 0.62, -0.55), paint, true)
	m.box(Vector3(-1.3, 0.47, -0.1), Vector3(0.5, 0.08, 1.3), WOOD)           # the bench
	m.box(Vector3(0.1, 0.3, -0.35), Vector3(0.7, 0.32, 0.5), Color(0.20, 0.45, 0.55))   # the catch basket
	m.beam(Vector3(2.4, 0.4, 0), Vector3(2.4, 2.1, 0), 0.07, WOOD)            # a pole and its flag
	m.face(Vector3(2.4, 2.1, 0), Vector3(1.6, 1.92, 0), Vector3(1.6, 1.92, 0), Vector3(2.4, 1.72, 0), Color(0.95, 0.55, 0.15), true)
	m.tile()
	return m.build(WorldMaterials.world())


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for i in boats.size():
		var b := boats[i]
		if b.position.distance_squared_to(cam.global_position) > RANGE * RANGE:
			continue
		var ph := _t * 0.9 + i * 1.7
		b.position.y = WATER_Y + sin(ph) * 0.06
		b.rotation.z = sin(ph * 0.8) * 0.02
		b.rotation.x = sin(ph * 1.1 + 1.0) * 0.035
