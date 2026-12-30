class_name PoliceBooths
extends Node3D
## Small roadside police booths ("chowki"). While Adi is wanted they are on
## his map: reach one unseen and the havaldar takes chai-paani, half of what
## being caught costs, and the police forget him. A crime in front of one is
## a crime in front of a cop.

## Places they stand near; each is moved to a free bit of kerb.
const NEAR := ["adi_chawl", "chowpatty", "sea_flat", "grant_road", "kalbadevi", "market_hall", "azad_maidan",
	"fort_fountain", "nariman_point", "colaba_causeway", "tardeo", "byculla", "haji_ali", "racecourse", "mills"]
const REACH := 4.5               ## m, on foot or from the saddle
const SHOW := 140.0
const BLUE := Color(0.13, 0.22, 0.42)
const CREAM := Color(0.86, 0.80, 0.66)

static var _spots: Array = []     ## [Transform3D], -Z towards the road

var cop: Humanoid                ## stands at whichever booth is nearest
var _at := -1
var _t := 0.0


static func spots() -> Array:
	if _spots.is_empty():
		var map := MapData.get_map()
		for id: String in NEAR:
			var xf: Variant = _free_kerb(map, Places.pos(id))
			if xf != null and _spots.all(func(o: Transform3D) -> bool: return o.origin.distance_to(xf.origin) > 120.0):
				_spots.append(xf)
	return _spots


## The first bit of footpath round `p` with room for a booth at its back,
## clear of junctions, story places and bus stops.
static func _free_kerb(map: MapData, p: Vector3) -> Variant:
	var best: Variant = null
	var best_d := INF
	for e in map.edges_in_rect(Rect2(p.x - 110, p.z - 110, 220, 220)):
		if map.e_rank[e] > 3:
			continue
		var L := map.edge_length(e)
		var s := 16.0
		while s < L - 16.0:
			for side: float in [1.0, -1.0]:
				var q := map.walk_pos(e, side, s, 1.7)
				var d := q.distance_to(p)
				if d > best_d or d < 22.0 or not map.walk_side_ok(e, side):
					continue
				if q.y < MapData.KERB_H * 0.5 or map.in_building(q, 1.1) or not map.off_road(q, 1.6) or map.near_rail(q, 8.0):
					continue
				if Places.SPOTS.keys().any(func(k: String) -> bool: return Places.pos(k).distance_to(q) < 14.0):
					continue
				var c := Vector2i(floori(q.x / MapData.CELL), floori(q.z / MapData.CELL))
				if StreetLife.bus_stops_in_cell(c).any(func(b: Dictionary) -> bool: return b.pos.distance_to(q) < 9.0):
					continue
				var road := map.edge_point(e, s) - q
				road.y = 0.0
				best = Transform3D(Basis.looking_at(road.normalized(), Vector3.UP), Vector3(q.x, MapData.KERB_H, q.z))
				best_d = d
			s += 6.0
	return best


func _ready() -> void:
	name = "PoliceBooths"
	var mesh := _mesh()
	for xf: Transform3D in spots():
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 2.4, 1.3)
		cs.shape = box
		cs.position.y = 1.2
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = SHOW
		b.add_child(mi)
		var sign_t := Label3D.new()
		sign_t.text = "पोलीस चौकी"
		sign_t.font = UiFonts.main()
		sign_t.font_size = 64
		sign_t.pixel_size = 0.0034
		sign_t.outline_size = 0
		sign_t.modulate = Color(0.95, 0.9, 0.78)
		sign_t.position = Vector3(0, 2.42, -1.035)
		sign_t.rotation.y = PI
		sign_t.visibility_range_end = 60.0
		b.add_child(sign_t)
		b.transform = xf
		add_child(b)
	cop = Humanoid.create(0, Combat.cop_outfit(0))
	add_child(cop)
	cop.set_state("loco")
	cop.visible = false


## The nearest booth to `p`: its index, or -1 when none is within `r`.
func nearest(p: Vector3, r: float) -> int:
	var best := -1
	for i in spots().size():
		var d := Vector2(spots()[i].origin.x - p.x, spots()[i].origin.z - p.z).length()
		if d < r:
			r = d
			best = i
	return best


func in_reach(p: Vector3) -> bool:
	return nearest(p + Vector3.ZERO, REACH + 1.5) >= 0


func update(delta: float, focus: Vector3) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var i := nearest(focus, SHOW)
	if i == _at:
		return
	_at = i
	cop.visible = i >= 0
	if i >= 0:
		var xf: Transform3D = spots()[i]
		cop.global_transform = Transform3D(xf.basis, xf * Vector3(1.15, 0, -0.45))
		cop.reset_physics_interpolation()


## Is a havaldar at a booth looking at `p`?
func watching(p: Vector3) -> bool:
	return _at >= 0 and cop.global_position.distance_to(p) < 28.0


## A blue and cream cabin: half-height panels, open window with a ledge, tin
## roof with an overhang, sandbags and a barrier leaning on the side.
static func _mesh() -> ArrayMesh:
	var m := MeshBuilder.new()
	m.tile("plaster", Vector2(1.2, 1.2))
	m.box(Vector3(0, 0.08, 0), Vector3(1.7, 0.16, 1.5), Color(0.5, 0.48, 0.45))
	m.tile("metal", Vector2(0.8, 0.8))
	m.box(Vector3(0, 0.62, -0.6), Vector3(1.5, 0.95, 0.06), BLUE)
	m.box(Vector3(0, 0.62, 0.6), Vector3(1.5, 0.95, 0.06), BLUE)
	m.box(Vector3(-0.72, 0.62, 0), Vector3(0.06, 0.95, 1.2), BLUE)
	m.box(Vector3(0.72, 0.62, 0), Vector3(0.06, 0.95, 1.2), BLUE)
	for y: float in [1.12, 2.02]:       # cream bands under and over the windows
		m.box(Vector3(0, y, -0.61), Vector3(1.54, 0.1, 0.08), CREAM)
		m.box(Vector3(0, y, 0.61), Vector3(1.54, 0.1, 0.08), CREAM)
		m.box(Vector3(-0.73, y, 0), Vector3(0.08, 0.1, 1.24), CREAM)
		m.box(Vector3(0.73, y, 0), Vector3(0.08, 0.1, 1.24), CREAM)
	for x: float in [-0.71, 0.71]:
		for z: float in [-0.59, 0.59]:
			m.box(Vector3(x, 1.57, z), Vector3(0.09, 0.9, 0.09), CREAM * 0.92)
	m.box(Vector3(0, 1.57, 0.6), Vector3(1.36, 0.84, 0.04), Color(0.16, 0.19, 0.2))     # glass at the back
	m.box(Vector3(-0.71, 1.57, 0), Vector3(0.04, 0.84, 1.1), Color(0.18, 0.21, 0.22))
	m.box(Vector3(0, 1.19, -0.7), Vector3(1.4, 0.05, 0.3), Color(0.42, 0.3, 0.2))        # ledge
	m.box(Vector3(0.3, 1.27, -0.68), Vector3(0.07, 0.11, 0.07), Color(0.75, 0.6, 0.42)) # his cutting chai
	m.box(Vector3(-0.3, 1.24, -0.68), Vector3(0.3, 0.05, 0.2), Color(0.55, 0.16, 0.12)) # the challan book
	m.box(Vector3(0, 2.42, -1.0), Vector3(1.7, 0.4, 0.05), BLUE)                        # name board
	var tilt := Basis(Vector3.RIGHT, 0.09)
	m.box(Vector3(0, 2.2, 0), Vector3(1.9, 0.07, 1.9), Color(0.55, 0.42, 0.34), tilt)
	m.box(Vector3(0, 2.26, 0), Vector3(1.2, 0.05, 1.86), Color(0.48, 0.36, 0.3), tilt)
	for k in 3:                         # a red and white barrier plank, parked
		m.box(Vector3(-0.98, 0.35 + k * 0.42, 0.05), Vector3(0.05, 0.4, 0.9), Color(0.7, 0.16, 0.12) if k % 2 == 0 else CREAM, Basis(Vector3.FORWARD, 0.14))
	m.tile("tarp", Vector2(0.6, 0.6))
	for k in 5:
		m.box(Vector3(-0.55 + (k % 3) * 0.44 + (0.2 if k > 2 else 0.0), 0.27 + (0.2 if k > 2 else 0.0), -0.85), Vector3(0.42, 0.2, 0.26),
			Color(0.6, 0.52, 0.38) * (0.92 + 0.05 * (k % 3)), Basis(Vector3.UP, 0.08 * (k - 2)))
	return m.build(WorldMaterials.world())
