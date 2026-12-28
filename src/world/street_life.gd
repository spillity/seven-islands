class_name StreetLife
extends RefCounted
## Life and clutter for the real-map city cells (CityCell): people on the
## balconies and galleries of the buildings, chai on the roof, plants, dishes
## and water tanks; Island Bus stop shelters on the big roads with people
## waiting; electric poles with sagging wire bundles on the side streets;
## signals, zebra crossings and stop lines at junctions; handcarts, paan,
## newspaper, chai and fruit stalls, crates, bins and bollards on the
## footpaths; stray dogs; pigeons along the sea wall.
##
## Everything is seeded from the cell, the building or the road edge, never
## from the cell builder's own random stream, so it is deterministic and does
## not move anything the cell already places. People are baked posed bodies
## (StreetPeople), one merged mesh per quadrant.

const KH := MapData.KERB_H
const STOP_GAP := 330.0           ## minimum distance between stops in one direction
const STOP_STEP := 25.0           ## candidate spacing along an edge
const POLE_GAP := 26.0            ## electric poles along the side streets
const PEOPLE_RANGE := 95.0
const STEEL := Color(0.42, 0.45, 0.47)
const STOP_RED := Color(0.78, 0.20, 0.16)
const TERRACOTTA := Color(0.66, 0.34, 0.22)
const WOOD := Color(0.55, 0.40, 0.26)
const DOGS := [Color(0.72, 0.55, 0.36), Color(0.55, 0.38, 0.24), Color(0.22, 0.20, 0.19), Color(0.86, 0.80, 0.70)]
const FRUIT := [Color(0.95, 0.62, 0.12), Color(0.90, 0.80, 0.20), Color(0.32, 0.62, 0.22), Color(0.78, 0.16, 0.14), Color(0.95, 0.85, 0.35)]

## What stands out in front of an open shop, by trade (tiles in the atlas).
## What each trade lays out on the footpath. A trade not listed here (and not
## "garage" or "vegetables") puts nothing out.
const GOODS := {"vegetables": "goods_fruit", "juice": "goods_fruit", "flowers": "goods_flowers", "general": "goods_sacks",
	"sweets": "goods_sweets", "cloth": "goods_cloth", "bags": "goods_bags", "utensils": "goods_steel", "hardware": "goods_steel"}
const BALCONY_KINDS := ["lean_m", "lean_f", "lean_old", "chai_vest", "chai_heavy", "water_aunty", "water_old",
	"laundry_f", "phone_m", "phone_f", "kid_wave", "kid_wave_f", "cross_f", "lean_f"]
const GALLERY_KINDS := ["lean_m", "lean_f", "lean_old", "talk_m", "talk_f", "cross_old", "back_old", "kid_wave",
	"kid_wave_f", "chai_vest", "phone_m", "laundry_f", "water_old"]
const WAIT_STAND := ["phone_m", "phone_f", "cross_f", "cross_old", "back_old", "talk_m"]
const WAIT_SIT := ["sit_m", "sit_f", "sit_old", "sit_phone"]

static var _stops := {}           ## Vector2i cell -> Array of stop dictionaries
static var _stops_built := false
static var _street_mat: ShaderMaterial


## Street furniture boards: art/street_atlas.png (StreetTiles), sign shader.
static func street_material() -> ShaderMaterial:
	if _street_mat == null:
		_street_mat = ShaderMaterial.new()
		_street_mat.shader = load("res://src/art/sign.gdshader")
		_street_mat.set_shader_parameter("atlas", load("res://art/street_atlas.png"))
		_street_mat.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))
		_street_mat.set_shader_parameter("dab", 0.14)
		_street_mat.set_shader_parameter("grid", float(StreetTiles.GRID))
		_street_mat.set_shader_parameter("texel_per_tile", 64.0)
		_street_mat.set_shader_parameter("max_lod", 3.0)
		_street_mat.resource_name = "street_boards"
	return _street_mat


## Board tile from the street atlas on the box's front face; the other faces
## take the atlas's white tile (not tile 0, which is an ad).
static func _board(mb: MeshBuilder, name: String) -> void:
	mb.tile_rect(StreetTiles.RECTS[name], Vector2.ONE, Vector2.ZERO, true, true)
	var w: Vector4i = StreetTiles.RECTS["white"]
	mb._side = Vector2(w.x + 64 * w.z, w.y + 64 * w.w)


static func _rng(a: int, b := 0, c := 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([a, b, c, 7717])
	return r


## Right-handed frame at p with local +Z pointing `out` (away from the road).
static func _frame(out: Vector3, p: Vector3) -> Transform3D:
	out = Vector3(out.x, 0, out.z).normalized()
	return Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), p)


static func _yaw180() -> Basis:
	return Basis(Vector3.UP, PI)


# ------------------------------------------------------------------ bus stops

## Bus stops whose shelter is in cell c (world coordinates), each
## {id, pos: shelter centre on the footpath (y = kerb top), stop: where the bus
## halts at the kerb lane (y 0), dir: unit travel direction, heading: yaw of a
## node facing -Z along dir, e, s, side (walk_pos side of the shelter)}.
## Stops sit on trunk to secondary roads (rank <= 1), at least STOP_GAP apart
## for one direction, on the left kerb (India keeps left), away from junctions.
static func bus_stops_in_cell(c: Vector2i) -> Array:
	if not _stops_built:
		_build_stops()
	return _stops.get(c, [])


static func _build_stops() -> void:
	_stops_built = true
	_stops.clear()
	var map := MapData.get_map()
	var grid := {}                 ## Vector2i(400 m) -> Array of accepted stops
	var gs := STOP_GAP
	var n := 0
	for e in map.edge_count():
		if map.e_rank[e] > 1:
			continue
		var L := map.edge_length(e)
		var ta := map.node_radius(map.e_a[e]) + MapData.FOOT + 8.0 if map.node_degree(map.e_a[e]) > 1 else 10.0
		var tb := map.node_radius(map.e_b[e]) + MapData.FOOT + 8.0 if map.node_degree(map.e_b[e]) > 1 else 10.0
		if L - ta - tb < 4.0:
			continue
		var dirs := [1] if map.e_oneway[e] else [1, -1]
		for dir: int in dirs:
			var s := ta if dir == 1 else L - tb
			while s >= ta - 0.01 and s <= L - tb + 0.01:
				var fr := map.edge_frame(e, s)
				var f: Vector2 = fr[1] * float(dir)
				var side := float(dir)
				var shelter := map.walk_pos(e, side, s, 0.2)
				var travel := Vector3(f.x, 0, f.y)
				var ok := shelter.y > KH * 0.5
				for along: float in [-2.6, 0.0, 2.6]:
					ok = ok and map.off_road(shelter + travel * along, 0.6)
				if ok:
					var gk := Vector2i(floori(shelter.x / gs), floori(shelter.z / gs))
					for dx in range(-1, 2):
						for dz in range(-1, 2):
							for o: Dictionary in grid.get(gk + Vector2i(dx, dz), []):
								if o.pos.distance_to(shelter) < gs and (o.dir as Vector3).dot(travel) > 0.3:
									ok = false
					if ok:
						var lanes := map.e_way[e]
						var st := {"id": "stop_%d" % n, "pos": shelter, "stop": map.lane_point(e, dir, 0, s),
							"dir": travel, "heading": atan2(-travel.x, -travel.z), "e": e, "s": s, "side": side, "lanes": lanes}
						n += 1
						if not grid.has(gk):
							grid[gk] = []
						grid[gk].append(st)
						var cc := Vector2i(floori(shelter.x / MapData.CELL), floori(shelter.z / MapData.CELL))
						if not _stops.has(cc):
							_stops[cc] = []
						_stops[cc].append(st)
				s += STOP_STEP * float(dir)


## Shelter, ad panels, route board, bench and waiting people for every stop
## in the cell. Returns the stop positions (cell space) for clearance checks.
static func build_bus_stops(c: Vector2i, o: Vector3, props: Array[MeshBuilder], boards: Array[MeshBuilder], life: Array[MeshBuilder], solids: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var map := MapData.get_map()
	for st: Dictionary in bus_stops_in_cell(c):
		var p: Vector3 = st.pos - o
		out.append(p)
		var fr := map.edge_frame(st.e, st.s)
		var f: Vector2 = fr[0]
		var away: Vector3 = (st.pos - Vector3(f.x, st.pos.y, f.y))     # road centre -> shelter
		var xf := _frame(away, p)
		var q := CityCell._quad_of(p)
		var rng := _rng(int(st.e), int(st.s), 31)
		_shelter(props[q], boards[q], xf, rng)
		solids.append([Transform3D(xf.basis, xf * Vector3(0, 1.2, 0.72)), Vector3(4.2, 2.4, 0.12)])
		solids.append([Transform3D(xf.basis, xf * Vector3(0, 0.25, 0.36)), Vector3(3.2, 0.5, 0.5)])
		# people waiting: some on the bench, some standing looking up the road
		var sat := 0
		var slots := [-2.6, 2.6, -0.4, 0.7, -1.4, 1.5]
		var stood := 0
		for k in rng.randi_range(1, 4):
			var kind: String
			var lp: Transform3D
			if sat < 3 and rng.randf() < 0.6:
				kind = WAIT_SIT[rng.randi() % WAIT_SIT.size()]
				var hy := StreetPeople.seat_height(kind)
				lp = Transform3D(Basis.IDENTITY, Vector3(-1.1 + sat * 1.05 + rng.randf_range(-0.1, 0.1), 0.5 + 0.07 - hy, 0.32))
				sat += 1
			else:
				kind = WAIT_STAND[rng.randi() % WAIT_STAND.size()]
				var look := Basis(Vector3.UP, rng.randf_range(-0.9, 0.9))
				lp = Transform3D(look, Vector3(slots[stood] + rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.75, -0.4) if absf(slots[stood]) < 2.2 else rng.randf_range(-0.6, 0.4)))
				stood += 1
			var cl := StreetPeople.clothes(kind, rng)
			StreetPeople.add(life[q], kind, xf * lp, cl[0], cl[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
	return out


## Generic Mumbai stop: two steel portal frames, a curved sheet roof with a
## red fascia board, slatted steel bench, perforated back panel, an ad
## lightbox at the end and the route board on a post. Local frame: +X along
## the road, -Z toward the road, origin on the footpath at the shelter centre.
static func _shelter(m: MeshBuilder, b: MeshBuilder, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var lm := MeshBuilder.new()
	var lb := MeshBuilder.new()
	var W := 4.2
	lm.tile("metal", Vector2(0.6, 0.6))
	for x: float in [-W * 0.5 + 0.1, -0.05, W * 0.5 - 0.1]:
		lm.box(Vector3(x, 1.25, 0.72), Vector3(0.09, 2.5, 0.09), STEEL)              # back post
		lm.box(Vector3(x, 1.12, -0.5), Vector3(0.08, 2.24, 0.08), STEEL)              # front post
		lm.box(Vector3(x, 0.06, 0.72), Vector3(0.2, 0.12, 0.2), STEEL * 0.8)
	# curved roof: arc of slats from the back down over the front, gutter edge
	var arc := 8
	for k in arc:
		var a0 := lerpf(0.15, 2.2, float(k) / arc)
		var a1 := lerpf(0.15, 2.2, float(k + 1) / arc)
		var p0 := Vector3(0, 2.18 + sin(a0) * 0.42, 0.86 - (1.0 - cos(a0)) * 0.9)
		var p1 := Vector3(0, 2.18 + sin(a1) * 0.42, 0.86 - (1.0 - cos(a1)) * 0.9)
		var mid := (p0 + p1) * 0.5
		var d := p1 - p0
		var bas := Basis(Vector3.RIGHT, atan2(d.y, -d.z))
		lm.box(mid, Vector3(W + 0.3, 0.04, d.length() + 0.02), Color(0.70, 0.74, 0.76), bas, false, false)
	lm.box(Vector3(0, 2.38, -0.86), Vector3(W + 0.34, 0.08, 0.08), STEEL * 0.7)
	lm.box(Vector3(0, 2.58, 0.9), Vector3(W + 0.34, 0.06, 0.06), STEEL * 0.7)
	# back panel: steel sheet lower, open grille upper
	lm.tile("railing", Vector2(0.4, 0.4))
	lm.box(Vector3(0, 1.55, 0.74), Vector3(W - 0.2, 1.1, 0.03), STEEL * 1.1, Basis.IDENTITY, false, false)
	lm.tile("metal", Vector2(1, 1))
	lm.box(Vector3(0, 0.75, 0.74), Vector3(W - 0.2, 0.5, 0.03), Color(0.30, 0.42, 0.55), Basis.IDENTITY, false, false)
	# bench: three slats on two legs
	for k in 3:
		lm.box(Vector3(0, 0.48, 0.18 + k * 0.13), Vector3(3.2, 0.03, 0.1), STEEL * 1.25)
	lm.box(Vector3(0, 0.72, 0.6), Vector3(3.2, 0.1, 0.03), STEEL * 1.25)
	for x: float in [-1.4, 1.4]:
		lm.box(Vector3(x, 0.24, 0.32), Vector3(0.06, 0.48, 0.4), STEEL * 0.8)
	# ad lightbox frame at the end (both faces carry an ad)
	lm.box(Vector3(W * 0.5 + 0.05, 1.3, 0.05), Vector3(0.14, 2.4, 1.3), Color(0.2, 0.2, 0.22))
	# route post at the near end
	lm.box(Vector3(-W * 0.5 - 0.6, 1.4, -0.55), Vector3(0.07, 2.8, 0.07), STEEL)
	lm.tile()
	# street boards: the stop fascia front and back, ads, route board
	var white := Color(1, 1, 1)
	_board(lb, "stop_%d" % (rng.randi() % 2))
	lb.box(Vector3(0, 2.48, -0.9), Vector3(2.4, 0.6, 0.04), white, _yaw180())
	var ad := rng.randi() % StreetTiles.ADS
	_board(lb, "ad_%d" % ad)
	lb.box(Vector3(W * 0.5 - 0.03, 1.35, 0.05), Vector3(1.1, 1.65, 0.02), white, Basis(Vector3.UP, -PI * 0.5))
	_board(lb, "ad_%d" % ((ad + 3) % StreetTiles.ADS))
	lb.box(Vector3(W * 0.5 + 0.13, 1.35, 0.05), Vector3(1.1, 1.65, 0.02), white, Basis(Vector3.UP, PI * 0.5))
	_board(lb, "ad_%d" % ((ad + 5) % StreetTiles.ADS))
	lb.box(Vector3(-0.9, 1.45, 0.72), Vector3(1.0, 1.5, 0.02), white, _yaw180())
	_board(lb, "routes")
	lb.box(Vector3(-W * 0.5 - 0.6, 2.55, -0.585), Vector3(1.2, 0.3, 0.02), white, _yaw180())
	lb.box(Vector3(-W * 0.5 - 0.6, 2.55, -0.515), Vector3(1.2, 0.3, 0.02), white)
	m.append_transformed(lm, xf)
	b.append_transformed(lb, xf)


# ------------------------------------------------------------------ buildings

## Dresses one building from the spots BlockGenerator._build_building
## recorded: people at railings, plants, clotheslines, roof tanks and dishes,
## a shopkeeper on a stool. Building frame: front face at z 0 facing +Z.
## Returns how many people were added.
static func dress_building(bd: BlockGenerator.Building, spots: Array, seed_v: int, props: MeshBuilder, cuts: MeshBuilder, life: MeshBuilder, budget: int, o := Vector3.ZERO) -> int:
	var rng := _rng(seed_v, 99)
	var map := MapData.get_map()
	var lm := MeshBuilder.new()
	var lc := MeshBuilder.new()
	var people := 0
	# railings first: people up on the balconies and galleries are what
	# make a street look lived in, so they get the building's budget first
	var order := spots.filter(func(x: Dictionary) -> bool: return x.k == "balcony" or x.k == "gallery")
	order.append_array(spots.filter(func(x: Dictionary) -> bool: return x.k != "balcony" and x.k != "gallery"))
	for sp: Dictionary in order:
		match sp.k:
			"balcony":
				var x: float = sp.x
				var y: float = sp.y
				var w: float = sp.w
				if people < budget and rng.randf() < 0.4:
					var kind: String = BALCONY_KINDS[rng.randi() % BALCONY_KINDS.size()]
					var zz := 0.62 if kind.begins_with("lean") else 0.5
					if sp.has("rail"):
						zz += float(sp.rail) - 1.02
					var lp := Transform3D(_yaw180(), Vector3(x + rng.randf_range(-w * 0.2, w * 0.2), y, zz))
					_person(life, kind, bd.xf * lp, rng)
					people += 1
				if sp.has("rail"):
					continue      # a recessed balcony hangs its own washing
				if rng.randf() < 0.25:
					_clothesline(lm, Vector3(x - w * 0.45, y + 1.95, 0.8), Vector3(x + w * 0.45, y + 1.95, 0.8), rng)
				if rng.randf() < 0.3:
					for k in rng.randi_range(1, 2):
						_pot(lm, lc, Vector3(x - w * 0.4 + k * 0.45, y + 0.98, 1.06), rng, 0.8)
				if rng.randf() < 0.15:
					lm.tile("ac", Vector2.ONE, Vector2.ZERO, true, true)
					lm.box(Vector3(x - w * 0.3, y + 0.3, 0.2), Vector3(0.75, 0.5, 0.35), Color(0.95, 0.95, 0.95))
					lm.tile()
			"gallery":
				var y: float = sp.y
				var w: float = sp.w
				var n := mini(rng.randi_range(1, maxi(2, int(w / 4.5))), budget - people) if rng.randf() < 0.8 else 0
				for k in n:
					var kind: String = GALLERY_KINDS[rng.randi() % GALLERY_KINDS.size()]
					var zz := 0.85 if kind.begins_with("lean") else 0.55
					var lp := Transform3D(Basis(Vector3.UP, PI + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-w * 0.42, w * 0.42), y, zz))
					_person(life, kind, bd.xf * lp, rng)
					people += 1
				if rng.randf() < 0.35:
					var px := rng.randf_range(-w * 0.4, w * 0.4)
					for k in rng.randi_range(2, 3):
						_pot(lm, lc, Vector3(px + k * 0.4, y + 0.12, 0.95), rng, 1.0)
				if rng.randf() < 0.3:
					# a plastic chair and a bucket by a door
					var cx := rng.randf_range(-w * 0.4, w * 0.4)
					_chair(lm, Vector3(cx, y, 0.35), Palette.SIGNS[rng.randi() % Palette.SIGNS.size()])
					lm.box(Vector3(cx + 0.7, y + 0.16, 0.3), Vector3(0.3, 0.32, 0.3), Color(0.25, 0.45, 0.8))
			"grille":
				var x: float = sp.x
				var y: float = sp.y
				if rng.randf() < 0.3:
					for k in 1:
						_pot(lm, lc, Vector3(x - 0.3 + k * 0.4, y, 0.5), rng, 0.7)
				if rng.randf() < 0.3:
					lm.tile("laundry_%d" % (rng.randi() % 6), Vector2.ONE, Vector2.ZERO, true)
					lm.box(Vector3(x + rng.randf_range(-0.3, 0.3), y + 0.75, 0.73), Vector3(0.45, 0.6, 0.02), Color(1, 1, 1))
					lm.tile()
			"shop":
				var x: float = sp.x
				# shop fronts open on to the raised footpath, or the road near junctions
				var gy := _street_y(map, bd.xf * Vector3(x, 0, 0.5) + o)
				var trade := String(sp.get("t", ""))
				if sp.open and trade in GOODS:
					_display(lm, Vector3(x, gy, float(sp.get("z", 0.0)) + 0.12), sp.w, GOODS[trade], rng)
				elif sp.open and trade == "garage":
					_tyres(lm, Vector3(x + rng.randf_range(-0.7, 0.7), gy, float(sp.get("z", 0.0)) + 0.45), rng)
				if sp.open and people < budget and rng.randf() < 0.18:
					var kind: String = ["sit_m", "sit_old", "sit_phone"][rng.randi() % 3]
					var sx := x + rng.randf_range(-0.6, 0.6)
					_stool(lm, Vector3(sx, gy, 0.45))
					var hy := StreetPeople.seat_height(kind)
					_person(life, kind, bd.xf * Transform3D(_yaw180(), Vector3(sx, gy + 0.47 + 0.07 - hy, 0.42)), rng)
					people += 1
			"roof":
				var h: float = sp.h
				var w: float = sp.w
				var d: float = sp.d
				if rng.randf() < 0.35:
					_tank(lm, Vector3(rng.randf_range(-w * 0.35, w * 0.35), h, -d * rng.randf_range(0.55, 0.8)), rng.randf_range(0.5, 0.75))
				if rng.randf() < 0.4:
					for k in 1:
						_dish(lm, Vector3(rng.randf_range(-w * 0.4, w * 0.4), h, -0.7 - k * 0.6), rng)
				if rng.randf() < 0.3:
					var ax := rng.randf_range(-w * 0.4, w * 0.4)
					lm.beam(Vector3(ax, h, -1.2), Vector3(ax, h + 3.2, -1.2), 0.04, Palette.POLE)
					for k in 3:
						lm.beam(Vector3(ax - 0.6 + k * 0.1, h + 2.6 + k * 0.25, -1.2), Vector3(ax + 0.6 - k * 0.1, h + 2.6 + k * 0.25, -1.2), 0.025, Palette.POLE)
				if d > 5.0 and rng.randf() < 0.25:
					var lz := -d * rng.randf_range(0.3, 0.6)
					var lx := rng.randf_range(-w * 0.3, 0.0)
					for k in 2:
						lm.beam(Vector3(lx, h, lz - 0.5 + k), Vector3(lx, h + 1.9, lz - 0.5 + k), 0.04, Palette.POLE)
						lm.beam(Vector3(lx + w * 0.3, h, lz - 0.5 + k), Vector3(lx + w * 0.3, h + 1.9, lz - 0.5 + k), 0.04, Palette.POLE)
						_clothesline(lm, Vector3(lx, h + 1.85, lz - 0.5 + k), Vector3(lx + w * 0.3, h + 1.85, lz - 0.5 + k), rng)
					if people < budget and rng.randf() < 0.3:
						var kind: String = ["laundry_f", "chai_vest", "kid_wave", "phone_m", "lean_old"][rng.randi() % 5]
						var lp := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(lx + rng.randf_range(0.3, w * 0.3), h, lz + 0.0))
						_person(life, kind, bd.xf * lp, rng)
						people += 1
				if people < budget and rng.randf() < 0.06:
					# someone at the parapet, looking down at the street
					var lp := Transform3D(_yaw180(), Vector3(rng.randf_range(-w * 0.35, w * 0.35), h, -0.62))
					_person(life, ["lean_m", "lean_old", "chai_heavy"][rng.randi() % 3], bd.xf * lp, rng)
					people += 1
	props.append_transformed(lm, bd.xf)
	cuts.append_transformed(lc, bd.xf)
	return people


## Ground height at a world point by a road: kerb top on the footpath
## (MapData.walk_pos rules), else 0.
static func _street_y(map: MapData, wp: Vector3) -> float:
	var rd := map.nearest_road(wp, 14.0)
	if rd.is_empty():
		return 0.0
	var e: int = rd.e
	if rd.dist > float(map.e_w[e]) * 0.5 + MapData.FOOT + 0.3:
		return 0.0
	var side := 1.0 if (wp - (rd.pos as Vector3)).dot(Vector3((rd.dir as Vector3).z, 0, -(rd.dir as Vector3).x)) > 0.0 else -1.0
	return map.walk_pos(e, side, rd.s, 0.0).y if map.walk_side_ok(e, side) else 0.0


static func _person(life: MeshBuilder, kind: String, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var cl := StreetPeople.clothes(kind, rng)
	StreetPeople.add(life, kind, xf, cl[0], cl[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())


## A sagging line with clothes pegged on it.
static func _clothesline(m: MeshBuilder, a: Vector3, b: Vector3, rng: RandomNumberGenerator) -> void:
	var mid := (a + b) * 0.5 + Vector3(0, -0.12, 0)
	m.tile()
	m.beam(a, mid, 0.015, Palette.WIRE)
	m.beam(mid, b, 0.015, Palette.WIRE)
	var L := a.distance_to(b)
	var n := maxi(1, int(L / 0.55))
	for k in n:
		if rng.randf() < 0.25:
			continue
		var t := (k + 0.5) / n
		var p := a.lerp(b, t) + Vector3(0, -0.12 * (1.0 - absf(t * 2.0 - 1.0)) - 0.02, 0)
		var hgt := rng.randf_range(0.35, 0.8)
		m.tile("laundry_%d" % (rng.randi() % 6), Vector2.ONE, Vector2.ZERO, true)
		var dir := (b - a).normalized()
		m.box(p - Vector3(0, hgt * 0.5, 0), Vector3(0.42, hgt, 0.02), Color(1, 1, 1), Basis(Vector3.UP, atan2(-dir.z, dir.x)))
	m.tile()


## Terracotta pot with a leaf card (tulsi, money plant), on surface y.
static func _pot(m: MeshBuilder, cut: MeshBuilder, p: Vector3, rng: RandomNumberGenerator, s: float) -> void:
	m.tile()
	var col: Color = TERRACOTTA if rng.randf() < 0.7 else Color(0.25, 0.5, 0.3)
	m.box(p + Vector3(0, 0.12 * s, 0), Vector3(0.26, 0.24, 0.26) * s, col * rng.randf_range(0.85, 1.1))
	m.box(p + Vector3(0, 0.245 * s, 0), Vector3(0.3, 0.03, 0.3) * s, col * 0.8)
	cut.tile("leaves_%d" % (rng.randi() % 2), Vector2.ONE, Vector2.ZERO, true)
	var a := rng.randf() * PI
	for k in 2:
		cut.box(p + Vector3(0, 0.5 * s, 0), Vector3(0.55, 0.55, 0.02) * s, Color(1, 1, 1), Basis(Vector3.UP, a + k * PI * 0.5), false, false)
	cut.tile()


static func _chair(m: MeshBuilder, p: Vector3, col: Color) -> void:
	m.box(p + Vector3(0, 0.44, 0), Vector3(0.45, 0.04, 0.42), col)
	m.box(p + Vector3(0, 0.7, -0.2), Vector3(0.45, 0.5, 0.04), col, Basis(Vector3.RIGHT, 0.15))
	for dx: float in [-0.2, 0.2]:
		for dz: float in [-0.18, 0.18]:
			m.box(p + Vector3(dx, 0.21, dz), Vector3(0.04, 0.42, 0.04), col * 0.85)


## Sloping stand of goods in front of an open shop, against the wall at p.
static func _display(m: MeshBuilder, p: Vector3, bay: float, goods: String, rng: RandomNumberGenerator) -> void:
	var w := bay * rng.randf_range(0.42, 0.62)
	var x := p.x + (bay * 0.5 - 0.3 - w * 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
	var lo := p.y + rng.randf_range(0.34, 0.46)
	var hi := lo + 0.46
	var z0 := p.z
	var z1 := p.z + 0.72
	var a := Vector3(x - w * 0.5, lo, z1)
	var b := Vector3(x + w * 0.5, lo, z1)
	var c := Vector3(x + w * 0.5, hi, z0)
	var d := Vector3(x - w * 0.5, hi, z0)
	m.tile(goods, Vector2.ONE, Vector2.ZERO, true)
	m.face(a, b, c, d, Color(1, 1, 1))
	m.tile("bark", Vector2(0.4, 0.4))
	var dark := Color(0.36, 0.36, 0.37)
	var down := func(q: Vector3) -> Vector3: return Vector3(q.x, p.y, q.z)
	m.face(down.call(a), down.call(b), b, a, dark)
	m.face(down.call(b), down.call(c), c, b, dark)
	m.face(down.call(d), down.call(a), a, d, dark)
	m.tile()


## A stack of old tyres outside a garage, and one leaning beside it.
static func _tyres(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator) -> void:
	var black := Color(0.09, 0.09, 0.10)
	var n := rng.randi_range(2, 4)
	for k in n:
		_cyl(m, p + Vector3(0, k * 0.19, 0), 0.31, 0.16, black, 8)
	_cyl(m, p + Vector3(0, n * 0.19, 0), 0.15, 0.01, Color(0.34, 0.33, 0.32), 8)


static func _stool(m: MeshBuilder, p: Vector3) -> void:
	m.box(p + Vector3(0, 0.45, 0), Vector3(0.36, 0.04, 0.36), Color(0.20, 0.42, 0.75))
	m.box(p + Vector3(0, 0.22, 0), Vector3(0.3, 0.44, 0.3), Color(0.18, 0.38, 0.70))


static func _sack(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator) -> void:
	m.tile("cloth", Vector2(0.5, 0.5))
	var c := Color(0.85, 0.78, 0.6) * rng.randf_range(0.85, 1.05)
	m.box(p + Vector3(0, 0.28, 0), Vector3(0.45, 0.56, 0.35), c, Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)))
	m.tile()
	m.box(p + Vector3(0, 0.57, 0), Vector3(0.38, 0.03, 0.28), FRUIT[rng.randi() % FRUIT.size()] * 0.8)


## Wooden crate, optionally full of fruit or vegetables.
static func _crate(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator, full: bool) -> void:
	var bas := Basis(Vector3.UP, rng.randf_range(-0.25, 0.25))
	m.tile("bark", Vector2(0.4, 0.4))
	m.box(p + Vector3(0, 0.17, 0), Vector3(0.6, 0.34, 0.42), WOOD * rng.randf_range(0.9, 1.2), bas)
	m.tile()
	if full:
		var fc: Color = FRUIT[rng.randi() % FRUIT.size()]
		for k in 5:
			m.box(p + bas * Vector3(-0.2 + (k % 3) * 0.2, 0.37, -0.08 + (k / 3) * 0.16), Vector3(0.14, 0.09, 0.14), fc * rng.randf_range(0.85, 1.1), bas)


## Black ribbed plastic water tank on the roof.
static func _tank(m: MeshBuilder, p: Vector3, r: float) -> void:
	_cyl(m, p, r, 1.4, Color(0.10, 0.10, 0.11), 10)
	_cyl(m, p + Vector3(0, 1.4, 0), r * 0.4, 0.12, Color(0.12, 0.12, 0.13), 8)
	for k in 2:
		_cyl(m, p + Vector3(0, 0.4 + k * 0.5, 0), r + 0.02, 0.05, Color(0.16, 0.16, 0.17), 10)
	m.beam(p + Vector3(r, 0.2, 0), p + Vector3(r + 0.6, 0.05, 0.3), 0.05, Color(0.85, 0.85, 0.82))


## Satellite dish on a short mast, turned to the sky.
static func _dish(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator) -> void:
	m.tile()
	m.box(p + Vector3(0, 0.45, 0), Vector3(0.05, 0.9, 0.05), Palette.POLE)
	var bas := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, -0.7)
	var c := p + Vector3(0, 0.95, 0)
	var white := Color(0.92, 0.92, 0.9)
	for k in 3:
		var rr := 0.32 - k * 0.09
		m.box(c + bas * Vector3(0, 0, -k * 0.04), Vector3(rr * 2.0, rr * 2.0 * 0.92, 0.03), white * (1.0 - k * 0.04), bas)
	m.beam(c, c + bas * Vector3(0, -0.05, 0.4), 0.02, Palette.POLE)
	m.box(c + bas * Vector3(0, -0.05, 0.42), Vector3(0.06, 0.06, 0.1), Color(0.3, 0.3, 0.3), bas)


## Upright prism (n sides), base at p; `bas` turns it (a wheel: lying on its side).
static func _cyl(m: MeshBuilder, p: Vector3, r: float, h: float, col: Color, n: int, bas := Basis.IDENTITY, caps := false) -> void:
	var first := m.verts.size()
	var base := m.verts.size()
	var t := m._tile
	for k in n + 1:
		var a := TAU * k / n
		var nrm := Vector3(cos(a), 0, sin(a))
		for y: float in [0.0, h]:
			m.verts.append(p + nrm * r + Vector3(0, y, 0))
			m.normals.append(nrm)
			m.colors.append(col * (0.8 if y == 0.0 else 1.0))
			m.uvs.append(Vector2(float(k) / n, y))
			m.uv2s.append(t)
	for k in n:
		var i := base + k * 2
		m.indices.append_array([i, i + 1, i + 3, i, i + 3, i + 2])
	var top := m.verts.size()
	m.verts.append(p + Vector3(0, h, 0))
	m.normals.append(Vector3.UP)
	m.colors.append(col * 1.1)
	m.uvs.append(Vector2.ZERO)
	m.uv2s.append(t)
	for k in n:
		var a := TAU * k / n
		m.verts.append(p + Vector3(cos(a) * r, h, sin(a) * r))
		m.normals.append(Vector3.UP)
		m.colors.append(col * 1.1)
		m.uvs.append(Vector2.ZERO)
		m.uv2s.append(t)
	for k in n:
		m.indices.append_array([top, top + 1 + (k + 1) % n, top + 1 + k])
	if caps:
		var bot := m.verts.size()
		m.verts.append(p)
		m.normals.append(Vector3.DOWN)
		m.colors.append(col * 0.9)
		m.uvs.append(Vector2.ZERO)
		m.uv2s.append(t)
		for k in n:
			var a := TAU * k / n
			m.verts.append(p + Vector3(cos(a) * r, 0, sin(a) * r))
			m.normals.append(Vector3.DOWN)
			m.colors.append(col * 0.9)
			m.uvs.append(Vector2.ZERO)
			m.uv2s.append(t)
		for k in n:
			m.indices.append_array([bot, bot + 1 + k, bot + 1 + (k + 1) % n])
	if bas != Basis.IDENTITY:
		for i in range(first, m.verts.size()):
			m.verts[i] = p + bas * (m.verts[i] - p)
			m.normals[i] = bas * m.normals[i]


# ------------------------------------------------------------------ streets

## Road-side clutter for the pieces in cell c: electric poles and wires on
## side streets, signals, crossings, stop lines and bollards at junctions,
## stalls, carts, crates, bins, dogs. `busy` holds cell-space points to keep
## clear (lamps, trees, bus stops).
static func build_streets(c: Vector2i, o: Vector3, props: Array[MeshBuilder], cuts: Array[MeshBuilder], boards: Array[MeshBuilder], life: Array[MeshBuilder], ground: MeshBuilder, solids: Array, busy: Array[Vector3]) -> Dictionary:
	var stats := streets_begin(c, o, busy)
	for e in MapData.get_map().edges_in_rect(Rect2(o.x, o.z, MapData.CELL, MapData.CELL).grow(30.0)):
		street_edge(stats, e, c, o, props, cuts, boards, life, solids)
	streets_end(stats, c, o, props, ground, solids)
	return stats


## build_streets in three parts, so that a browser can pause between streets.
static func streets_begin(c: Vector2i, o: Vector3, busy: Array[Vector3]) -> Dictionary:
	var map := MapData.get_map()
	var stats := {"poles": 0, "stalls": 0, "signals": 0, "dogs": 0, "people": 0, "spots": PackedVector3Array(),
		"errands": []}       ## for Footways: stalls people use, things they walk round
	var hash_busy := {}
	for p in busy:
		_mark(hash_busy, p)
		stats.errands.append(["post", p + o])      # lamps and trees
	for bs: Dictionary in bus_stops_in_cell(c):
		var bf := map.edge_frame(bs.e, bs.s)
		var side := signf(Vector2(bs.pos.x - bf[0].x, bs.pos.z - bf[0].y).dot(Vector2(bf[1].y, -bf[1].x)))
		stats.errands.append(["block", bs.e, side, bs.s, 0.55, 2.2])
	stats["busy"] = hash_busy
	stats["hot"] = {}
	return stats


static func street_edge(stats: Dictionary, e: int, c: Vector2i, o: Vector3, props: Array[MeshBuilder], cuts: Array[MeshBuilder], boards: Array[MeshBuilder], life: Array[MeshBuilder], solids: Array) -> void:
	var map := MapData.get_map()
	var cell_rect := Rect2(o.x, o.z, MapData.CELL, MapData.CELL)
	var hash_busy: Dictionary = stats.busy
	var hash_hot: Dictionary = stats.hot
	var L := map.edge_length(e)
	var rank: int = map.e_rank[e]
	var half: float = map.e_w[e] * 0.5
	var ta := map.node_radius(map.e_a[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_a[e]) > 1 else 0.0
	var tb := map.node_radius(map.e_b[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_b[e]) > 1 else 0.0
	var mid := map.edge_point(e, L * 0.5)
	var ar := Areas.at(mid.x, mid.z)
	# electric poles on the side streets, wires to the next pole
	if float(hash(e * 31 + 7) & 0xFF) / 256.0 < float(ar.wires) and rank >= 2 and rank <= 4 and L - ta - tb > 8.0:
		var side := 1.0 if hash(e) % 2 == 0 else -1.0
		var k := 0
		var s := ta + 3.0
		while s < L - tb - 2.0:
			var p := map.walk_pos(e, side, s, -MapData.FOOT * 0.5 + 0.3)
			if cell_rect.has_point(Vector2(p.x, p.z)) and map.off_road(p, 0.2) and not map.near_rail(p, 4.0) and not Areas.is_clear(p.x, p.z, 0.5):
				var nxt := minf(s + POLE_GAP, L - tb - 2.0)
				var pn := map.walk_pos(e, side, nxt, -MapData.FOOT * 0.5 + 0.3) if nxt - s > 6.0 else Vector3.INF
				var opp := map.walk_pos(e, -side, s + 4.0, MapData.FOOT * 0.5) if map.walk_side_ok(e, -side) else Vector3.INF
				_pole(e, k, p - o, pn - o if pn != Vector3.INF else Vector3.INF, opp - o if opp != Vector3.INF else Vector3.INF, props, solids)
				_mark(hash_busy, p - o)
				stats.errands.append(["post", p])
				stats.poles += 1
			s += POLE_GAP
			k += 1
	# stalls, carts, crates, bins and dogs, one roll per 12 m per side;
	# a market street is packed closer
	if rank <= 4 and L - ta - tb > 6.0:
		var dense: float = ar.stalls
		var gap := 12.0 if dense <= 1.2 else 9.6 / dense
		var n := int((L - ta - tb) / gap)
		for k in n:
			var s := ta + (k + 0.5) * (L - ta - tb) / n
			for side: float in [-1.0, 1.0]:
				var rng := _rng(e, k, int(side))
				var roll := rng.randf()
				if roll > minf(0.96, 0.42 * dense):
					continue
				var lat := rng.randf_range(0.1, 0.55)
				var p := map.walk_pos(e, side, s, lat)
				if not cell_rect.has_point(Vector2(p.x, p.z)) or p.y < KH * 0.5:
					continue
				# a dual road's inner kerb has another carriageway right behind
				# it: no cart, stall or crate may stand out on that
				var fd: Vector2 = map.edge_frame(e, s)[1]
				var clear := not map.near_rail(p)
				for along: float in [-1.6, 0.0, 1.6]:
					clear = clear and map.off_road(p + Vector3(fd.x, 0, fd.y) * along, 0.5)
				if not clear:
					continue
				var lp := p - o
				if Areas.is_clear(p.x, p.z, 1.0) or _near(hash_busy, lp, 4.5 if gap > 6.0 else 2.4):
					continue
				stats.spots.append(p)
				var fr := map.edge_frame(e, s)
				var f: Vector2 = fr[1]
				var out := Vector3(f.y, 0, -f.x) * side
				var xf := _frame(out, lp)
				var q := CityCell._quad_of(lp)
				var what := _what(ar.stall_mix, rng)
				if what == "cart":
					_handcart(props[q], xf, rng)
					stats.errands.append(["block", e, side, s, lat, 1.0])
					stats.errands.append(["stall", "stall", p - out * 0.85, out, e, side, s])
					solids.append([Transform3D(xf.basis, xf * Vector3(0, 0.5, 0)), Vector3(1.9, 1.0, 0.9)])
					if rng.randf() < 0.6:
						_vendor(life[q], xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.3, 0, 0.1)), rng)
						stats.people += 1
				elif what == "stall":
					var kind: String = ar.stall_kinds[rng.randi() % ar.stall_kinds.size()]
					if kind == "vada_pav" or kind == "chai":
						# one hot stall every few shops, not a row of them
						if _near(hash_hot, lp, 9.0):
							kind = ar.stall_kinds[0]
						else:
							_mark(hash_hot, lp)
					if kind == "vada_pav":
						# its roof is 2.7 m wide: take the room, or be the small one
						if _near(hash_busy, lp, 3.6):
							kind = "chai"
						else:
							for along: float in [-1.1, 1.1]:
								_mark(hash_busy, lp + xf.basis.x * along)
					var sxf := xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.45 - lat))
					if AreaProps.STALLS.has(kind):
						AreaProps.stall(props[q], boards[q], cuts[q], sxf, kind, rng)
					else:
						_stall(props[q], boards[q], sxf, kind, rng)
					solids.append([Transform3D(xf.basis, xf * Vector3(0, 1.0, 0.45 - lat)), Vector3(2.4 if kind == "vada_pav" else 1.6, 2.0, 1.1)])
					_vendor(life[q], xf * Transform3D(Basis(Vector3.UP, PI), Vector3(rng.randf_range(-0.3, 0.3), 0, 0.95 - lat)), rng, true)
					var by := 0.0            # where a baked customer already stands
					if rng.randf() < 0.55:
						var turned := rng.randf_range(-0.5, 0.5)
						by = rng.randf_range(-0.5, 0.5)
						_customer(life[q], xf * Transform3D(Basis(Vector3.UP, turned), Vector3(by, 0, -0.6 - lat * 0.5)), rng, kind)
						stats.people += 1
					var use := "chai" if kind == "chai" else "stall"
					stats.errands.append(["block", e, side, s, 0.4, 0.8])
					stats.errands.append(["stall", use, p + xf.basis * Vector3(by - 0.75 if by > 0.0 else by + 0.75, 0, -0.55 - lat * 0.5), out, e, side, s])
					stats.people += 1
					stats.stalls += 1
				elif what == "crates":
					for j in rng.randi_range(1, 4):
						var cp := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(0.0, 0.4))
						_crate(props[q], xf * cp, rng, rng.randf() < 0.6)
						if j == 0:
							stats.errands.append(["block", e, side, s, lat + 0.2, 0.9])
						if rng.randf() < 0.3:
							_crate(props[q], xf * (cp + Vector3(0, 0.34, 0)), rng, rng.randf() < 0.7)
				elif what == "bin":
					_bin(props[q], xf * Vector3(0, 0, 0.3), rng)
					stats.errands.append(["block", e, side, s, lat + 0.3, 0.2])
				elif what == "dog":
					_dog(props[q], xf * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-1, 1), 0, 0)), rng)
					stats.dogs += 1
				else:
					# a pile of sacks and a scooter-parked feel: scattered junk
					stats.errands.append(["block", e, side, s, lat + 0.2, 0.8])
					for j in rng.randi_range(1, 3):
						_sack(props[q], xf * Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(0.0, 0.4)), rng)
				_mark(hash_busy, lp)


static func streets_end(stats: Dictionary, c: Vector2i, o: Vector3, props: Array[MeshBuilder], ground: MeshBuilder, solids: Array) -> void:
	var map := MapData.get_map()
	var cell_rect := Rect2(o.x, o.z, MapData.CELL, MapData.CELL)
	# junctions: crossings and stop lines on every arm, signals at the big ones
	var seen := {}
	for e in map.edges_in_rect(cell_rect):
		for nd: int in [map.e_a[e], map.e_b[e]]:
			if seen.has(nd):
				continue
			seen[nd] = true
			var np: Vector2 = map.node_pos[nd]
			if not cell_rect.has_point(np) or map.node_degree(nd) < 3:
				continue
			var major := 0
			for ee: int in map.node_edges[nd]:
				if map.e_rank[ee] <= 1:
					major += 1
			var r := map.node_radius(nd)
			for ee: int in map.node_edges[nd]:
				var L := map.edge_length(ee)
				if L < r + 9.0 or map.e_rank[ee] > 3:
					continue
				var from_a: bool = map.e_a[ee] == nd
				var sharp := _sharpest(map, nd, ee)
				if sharp > 0.9:
					continue      # a narrow fork: no room for a crossing
				# pull the crossing back far enough that it clears the
				# neighbouring arm's crossing: half-width / tan(angle / 2)
				var tan_half := sqrt((1.0 - sharp) / (1.0 + sharp))
				var back := maxf(r, (r + 0.5) / maxf(tan_half, 0.05))
				if L < back + 9.0:
					continue
				_crossing(map, ee, from_a, back, o, ground)
				if major >= 2 and map.e_rank[ee] <= 2:
					if _signal(map, ee, from_a, r, o, props, solids):
						stats.signals += 1
				if map.e_rank[ee] <= 1:
					_bollards(map, ee, from_a, nd, o, props)


## One key of a {name: weight} table.
static func _what(mix: Dictionary, rng: RandomNumberGenerator) -> String:
	var sum := 0.0
	for k: String in mix:
		sum += mix[k]
	var r := rng.randf() * sum
	for k: String in mix:
		r -= mix[k]
		if r < 0.0:
			return k
	return mix.keys()[0]


## Largest cosine between edge e's direction out of node nd and any other arm.
## (A crossing on each arm spans the carriageway, so two arms closer than
## 90 degrees need their crossings pulled back from the node.)
static func _sharpest(map: MapData, nd: int, e: int) -> float:
	var d := _arm_dir(map, nd, e)
	var best := -1.0
	for o: int in map.node_edges[nd]:
		if o != e:
			best = maxf(best, d.dot(_arm_dir(map, nd, o)))
	return best


static func _arm_dir(map: MapData, nd: int, e: int) -> Vector2:
	var L := map.edge_length(e)
	var s := minf(8.0, L * 0.5)
	var p: Vector2 = map.edge_frame(e, s if map.e_a[e] == nd else L - s)[0]
	return (p - map.node_pos[nd]).normalized()


static func _mark(h: Dictionary, p: Vector3) -> void:
	var k := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
	if not h.has(k):
		h[k] = []
	h[k].append(p)


static func _near(h: Dictionary, p: Vector3, r: float) -> bool:
	var k := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector3 in h.get(k + Vector2i(dx, dz), []):
				if Vector2(q.x - p.x, q.z - p.z).length() < r:
					return true
	return false


## Concrete electric pole with a cross arm, insulators, sometimes a
## transformer drum, a bundle of sagging wires to the next pole and a few
## across the street to the houses opposite.
static func _pole(e: int, k: int, p: Vector3, nxt: Vector3, opp: Vector3, props: Array[MeshBuilder], solids: Array) -> void:
	var rng := _rng(e, k, 5)
	var q := CityCell._quad_of(p)
	var m := props[q]
	var hgt := rng.randf_range(7.2, 8.2)
	var top := p + Vector3(0, hgt, 0)
	var dir := (nxt - p).normalized() if nxt != Vector3.INF else Vector3.RIGHT
	var arm := Vector3(-dir.z, 0, dir.x)
	m.tile("plaster", Vector2(1, 2))
	m.box(p + Vector3(0, hgt * 0.5, 0), Vector3(0.2, hgt, 0.2), Color(0.70, 0.68, 0.64), Basis(Vector3.UP, atan2(dir.x, dir.z)))
	m.tile()
	m.box(p + Vector3(0, 0.6, 0), Vector3(0.22, 1.2, 0.22), Color(0.95, 0.95, 0.9) if k % 2 == 0 else Color(0.15, 0.15, 0.15), Basis(Vector3.UP, atan2(dir.x, dir.z)))
	m.beam(top - Vector3(0, 0.3, 0) - arm * 0.8, top - Vector3(0, 0.3, 0) + arm * 0.8, 0.08, Palette.POLE)
	for j in 4:
		m.box(top - Vector3(0, 0.18, 0) + arm * (-0.7 + j * 0.47), Vector3(0.07, 0.16, 0.07), Color(0.85, 0.85, 0.82))
	if rng.randf() < 0.18:
		_cyl(m, p + Vector3(0, hgt - 2.6, 0) - arm * 0.35, 0.28, 0.9, Color(0.35, 0.40, 0.36), 8)
		m.box(p + Vector3(0, hgt - 3.0, 0), Vector3(0.6, 0.1, 0.6), Palette.POLE)
	# a junction box and a tangle of loose cable coiled on the pole
	if rng.randf() < 0.5:
		m.box(p + Vector3(0, 2.2, 0) + arm * 0.14, Vector3(0.3, 0.4, 0.12), Color(0.55, 0.56, 0.5), Basis(Vector3.UP, atan2(arm.x, arm.z)))
	for j in rng.randi_range(2, 4):
		var a := TAU * j / 3.0
		m.beam(p + Vector3(cos(a) * 0.13, hgt - 1.5 - j * 0.3, sin(a) * 0.13), p + Vector3(cos(a + 2.0) * 0.13, hgt - 1.2 - j * 0.3, sin(a + 2.0) * 0.13), 0.03, Palette.WIRE)
	solids.append([Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 0)), Vector3(0.3, 3.0, 0.3)])
	if nxt != Vector3.INF:
		var ntop := nxt + Vector3(0, hgt, 0)
		for j in rng.randi_range(3, 6):
			var off := arm * (-0.7 + (j % 4) * 0.47) - Vector3(0, 0.3 + (j / 4) * 0.5, 0)
			_wire(m, top + off, ntop + off + Vector3(0, rng.randf_range(-0.3, 0.3), 0), rng.randf_range(0.5, 1.4))
	if opp != Vector3.INF and rng.randf() < 0.55:
		for j in rng.randi_range(1, 3):
			var b := opp + Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(4.5, 6.5), 0)
			_wire(m, top - Vector3(0, 0.4 + j * 0.2, 0), b, rng.randf_range(0.6, 1.6))


## Catenary-ish sagging wire from a to b, in four straight pieces.
static func _wire(m: MeshBuilder, a: Vector3, b: Vector3, sag: float) -> void:
	var prev := a
	for i in range(1, 5):
		var t := i / 4.0
		var pt := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		m.beam(prev, pt, 0.028, Palette.WIRE)
		prev = pt


## Road paint at a spot, a little worn, as the centre dashes are.
static func _worn_paint(at: Vector2) -> Color:
	return Palette.MARKING.darkened(clampf(0.14 + 0.6 * CityCell._tone.get_noise_2d(at.x * 9.0, at.y * 9.0), 0.02, 0.34))


## Zebra crossing and stop line on edge e where it leaves the junction.
static func _crossing(map: MapData, e: int, from_a: bool, r: float, o: Vector3, g: MeshBuilder) -> void:
	var L := map.edge_length(e)
	var half: float = map.e_w[e] * 0.5
	var s0 := r + 0.9
	var s1 := r + 3.6
	var sa := s0 if from_a else L - s1
	var sb := s1 if from_a else L - s0
	var fa := map.edge_frame(e, sa)
	var fb := map.edge_frame(e, sb)
	var pa: Vector2 = fa[0]
	var pb: Vector2 = fb[0]
	var la := Vector2(fa[1].y, -fa[1].x)
	var lb := Vector2(fb[1].y, -fb[1].x)
	var stripes := int((half * 2.0 - 0.6) / 0.9)
	var y := CityCell.DASH_Y
	for k in stripes:
		var u0 := -half + 0.45 + k * 0.9
		var u1 := u0 + 0.5
		var A := pa + la * u0
		var B := pa + la * u1
		var C2 := pb + lb * u1
		var D := pb + lb * u0
		var mid := (A + C2) * 0.5
		if map.on_other_road(mid.x, mid.y, e):
			continue
		CityCell._flat(g, [Vector3(A.x, y, A.y) - o, Vector3(B.x, y, B.y) - o, Vector3(C2.x, y, C2.y) - o, Vector3(D.x, y, D.y) - o], _worn_paint(mid))
	# stop line across the approach lanes (left of the incoming traffic)
	var ss := r + 4.6 if from_a else L - r - 4.6
	var fs := map.edge_frame(e, ss)
	var ps: Vector2 = fs[0]
	var fwd: Vector2 = fs[1] * (1.0 if from_a else -1.0)   # away from the node
	var lin := Vector2(-fwd.y, fwd.x)      # left of travel toward the node
	var w0 := 0.0 if not map.e_oneway[e] else -half
	if map.e_oneway[e] and from_a:
		return                              # one-way leaving the node: no stop line
	var A2 := ps + lin * w0 - fwd * 0.2
	var B2 := ps + lin * (half - 0.2) - fwd * 0.2
	var C3 := B2 + fwd * 0.4
	var D2 := A2 + fwd * 0.4
	CityCell._flat(g, [Vector3(A2.x, y, A2.y) - o, Vector3(B2.x, y, B2.y) - o, Vector3(C3.x, y, C3.y) - o, Vector3(D2.x, y, D2.y) - o], _worn_paint((A2 + C3) * 0.5))


## Signal pole on the kerb of the lanes coming into the junction, its three
## lamp head facing the oncoming traffic, and a pedestrian head.
static func _signal(map: MapData, e: int, from_a: bool, r: float, o: Vector3, props: Array[MeshBuilder], solids: Array) -> bool:
	if map.e_oneway[e] and from_a:
		return false
	var L := map.edge_length(e)
	var s := r + MapData.FOOT + 1.4 if from_a else L - r - MapData.FOOT - 1.4
	var fr := map.edge_frame(e, s)
	var fwd: Vector2 = fr[1] * (1.0 if from_a else -1.0)     # away from the node
	var lin := Vector2(-fwd.y, fwd.x)                         # left of incoming travel
	var half: float = map.e_w[e] * 0.5
	var p2: Vector2 = fr[0] + lin * (half + 0.45)
	var p := Vector3(p2.x, KH, p2.y)
	if not map.off_road(p, 0.1):
		return false
	p -= o
	var q := CityCell._quad_of(p)
	var m := props[q]
	var face := Vector3(fwd.x, 0, fwd.y)                     # lamps look at oncoming traffic
	var xf := _frame(face, p)
	var lm := MeshBuilder.new()
	lm.box(Vector3(0, 2.0, 0), Vector3(0.14, 4.0, 0.14), Color(0.9, 0.9, 0.88))
	for k in 6:
		lm.box(Vector3(0, 0.3 + k * 0.6, 0), Vector3(0.15, 0.3, 0.15), Color(0.12, 0.12, 0.12))
	lm.box(Vector3(0, 3.75, 0.12), Vector3(0.36, 1.0, 0.24), Color(0.12, 0.12, 0.13))
	lm.box(Vector3(0, 3.75, 0.0), Vector3(0.5, 1.15, 0.03), Color(0.95, 0.85, 0.25))
	var lit := absi(hash(e)) % 3
	var cols := [Color(0.95, 0.15, 0.1), Color(1.0, 0.7, 0.1), Color(0.15, 0.9, 0.35)]
	for k in 3:
		var c: Color = cols[k] if k == lit else cols[k] * 0.28
		lm.box(Vector3(0, 4.07 - k * 0.32, 0.25), Vector3(0.22, 0.22, 0.03), c)
		lm.box(Vector3(0, 4.19 - k * 0.32, 0.31), Vector3(0.26, 0.03, 0.12), Color(0.1, 0.1, 0.1))
	# pedestrian head facing across the road
	lm.box(Vector3(0.0, 2.6, 0.0), Vector3(0.28, 0.5, 0.2), Color(0.12, 0.12, 0.13), Basis(Vector3.UP, PI * 0.5))
	lm.box(Vector3(-0.11, 2.72, 0.0), Vector3(0.03, 0.16, 0.14), Color(0.9, 0.2, 0.12) if lit == 2 else Color(0.3, 0.1, 0.08))
	lm.box(Vector3(-0.11, 2.5, 0.0), Vector3(0.03, 0.16, 0.14), Color(0.2, 0.9, 0.4) if lit == 0 else Color(0.08, 0.25, 0.12))
	m.append_transformed(lm, xf)
	solids.append([Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 0)), Vector3(0.25, 3.0, 0.25)])
	return true


## Yellow-and-black bollards where the footpath ends at the junction.
static func _bollards(map: MapData, e: int, from_a: bool, nd: int, o: Vector3, props: Array[MeshBuilder]) -> void:
	var L := map.edge_length(e)
	var t := map.node_radius(nd) + MapData.FOOT + 0.6
	var s := t + 0.25 if from_a else L - t - 0.25
	for side: float in [-1.0, 1.0]:
		if not map.walk_side_ok(e, side):
			continue
		for k in 2:
			var p := map.walk_pos(e, side, s, -0.8 + k * 1.4)
			if p.y < KH * 0.5 or not map.off_road(p, 0.1):
				continue
			p -= o
			var m := props[CityCell._quad_of(p)]
			m.box(p + Vector3(0, 0.35, 0), Vector3(0.16, 0.7, 0.16), Color(0.12, 0.12, 0.12))
			m.box(p + Vector3(0, 0.45, 0), Vector3(0.17, 0.14, 0.17), Color(0.95, 0.8, 0.15))
			m.box(p + Vector3(0, 0.66, 0), Vector3(0.17, 0.08, 0.17), Color(0.95, 0.8, 0.15))


## Wooden handcart on two cycle wheels heaped with fruit or vegetables.
static func _handcart(m: MeshBuilder, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var l := MeshBuilder.new()
	l.tile("bark", Vector2(0.5, 0.5))
	l.box(Vector3(0, 0.82, 0), Vector3(1.8, 0.08, 0.85), WOOD)
	for x: float in [-0.9, 0.9]:
		l.box(Vector3(x, 0.9, 0), Vector3(0.05, 0.14, 0.85), WOOD * 0.85)
	l.tile()
	l.beam(Vector3(-0.9, 0.8, 0.3), Vector3(-1.5, 0.95, 0.3), 0.05, WOOD * 0.8)
	l.beam(Vector3(-0.9, 0.8, -0.3), Vector3(-1.5, 0.95, -0.3), 0.05, WOOD * 0.8)
	l.box(Vector3(0.8, 0.4, 0.0), Vector3(0.06, 0.8, 0.06), WOOD * 0.7)
	for z: float in [-0.48, 0.48]:
		var wb := Basis(Vector3.RIGHT, PI * 0.5 * signf(z))
		_cyl(l, Vector3(0.1, 0.36, z), 0.36, 0.05, Color(0.12, 0.12, 0.12), 14, wb, true)
		_cyl(l, Vector3(0.1, 0.36, z * 1.02), 0.27, 0.06, Color(0.55, 0.55, 0.55), 10, wb, true)
		_cyl(l, Vector3(0.1, 0.36, z * 1.04), 0.06, 0.07, Color(0.3, 0.3, 0.3), 6, wb)
	l.beam(Vector3(0.1, 0.36, -0.5), Vector3(0.1, 0.36, 0.5), 0.04, Palette.POLE)
	# the heap: rows of fruit, a different colour per row
	var kind := rng.randi() % FRUIT.size()
	for row in 4:
		var fc: Color = FRUIT[(kind + row * 2) % FRUIT.size()]
		for i in 7:
			l.box(Vector3(-0.75 + i * 0.25, 0.93 + (1.5 - absf(row - 1.5)) * 0.05, -0.3 + row * 0.2), Vector3(0.2, 0.14, 0.18), fc * rng.randf_range(0.82, 1.12))
	if rng.randf() < 0.5:
		# a scale and a tarp umbrella
		l.box(Vector3(0.6, 1.1, 0.3), Vector3(0.25, 0.05, 0.25), Color(0.75, 0.7, 0.3))
		l.beam(Vector3(0.0, 0.9, 0.38), Vector3(0.0, 2.2, 0.38), 0.035, Palette.POLE)
		l.tile("tarp", Vector2(1.2, 1.2))
		l.box(Vector3(0.0, 2.2, 0.2), Vector3(1.7, 0.04, 1.4), Palette.SIGNS[rng.randi() % Palette.SIGNS.size()] * 1.1, Basis(Vector3.RIGHT, -0.32), false, false)
		l.tile()
	m.append_transformed(l, xf)


## Footpath kiosk: paan, newspapers, chai or fruit. Frame: front (-Z) to the road.
static func _stall(m: MeshBuilder, b: MeshBuilder, xf: Transform3D, kind: String, rng: RandomNumberGenerator) -> void:
	var l := MeshBuilder.new()
	var lb := MeshBuilder.new()
	var body := Color(0.35, 0.55, 0.62) if kind == "paan" else (Color(0.8, 0.75, 0.6) if kind == "news" else WOOD)
	l.tile("metal", Vector2(1, 1))
	l.box(Vector3(0, 0.5, 0), Vector3(1.5, 1.0, 1.0), body)
	l.box(Vector3(0, 1.9, 0.45), Vector3(1.5, 1.8, 0.08), body * 0.85)
	for x: float in [-0.72, 0.72]:
		l.box(Vector3(x, 1.5, -0.4), Vector3(0.06, 1.0, 0.06), Palette.POLE)
	l.tile("tarp", Vector2(1.2, 1.2))
	var roof: Color = (Palette.TARP if rng.randf() < 0.5 else Palette.SIGNS[rng.randi() % Palette.SIGNS.size()]) * 1.1
	l.box(Vector3(0, 2.15, -0.2), Vector3(1.9, 0.05, 1.7), roof, Basis(Vector3.RIGHT, 0.3), false, false)
	AreaProps.scallops(l, -0.95, 0.95, 2.42, -1.02, roof * 0.85, 7)
	l.tile()
	l.box(Vector3(0, 1.02, -0.05), Vector3(1.45, 0.04, 0.9), Color(0.85, 0.85, 0.82))
	match kind:
		"paan":
			for i in 5:
				l.box(Vector3(-0.55 + i * 0.27, 1.1, -0.2), Vector3(0.2, 0.12, 0.2), [Color(0.85, 0.75, 0.5), Color(0.75, 0.2, 0.25), Color(0.3, 0.6, 0.3), Color(0.9, 0.9, 0.8), Color(0.6, 0.4, 0.2)][i])
			for i in 6:
				l.box(Vector3(-0.6 + i * 0.24, 1.9, 0.38), Vector3(0.16, 0.05, 0.1), Palette.SIGNS[i % Palette.SIGNS.size()])
				l.beam(Vector3(-0.6 + i * 0.24, 2.1, 0.38), Vector3(-0.6 + i * 0.24, 1.25, 0.37), 0.04, Palette.SIGNS[(i + 2) % Palette.SIGNS.size()])
		"news":
			_board(lb, "news")
			lb.box(Vector3(0, 1.55, 0.4), Vector3(1.4, 0.7, 0.04), Color(1, 1, 1), _yaw180())
			for i in 6:
				l.box(Vector3(-0.6 + i * 0.24, 1.07, -0.2), Vector3(0.22, 0.05, 0.3), Color(0.92, 0.9, 0.84) * rng.randf_range(0.85, 1.0))
		"chai":
			_cyl(l, Vector3(-0.4, 1.04, -0.1), 0.14, 0.3, Color(0.75, 0.72, 0.65), 8)
			l.box(Vector3(-0.4, 1.06, -0.1), Vector3(0.3, 0.04, 0.3), Color(0.15, 0.15, 0.15))
			for i in 6:
				l.box(Vector3(0.0 + i * 0.1, 1.08, -0.25), Vector3(0.05, 0.07, 0.05), Color(0.92, 0.88, 0.78))
			_cyl(l, Vector3(0.5, 1.04, 0.1), 0.12, 0.28, Color(0.85, 0.75, 0.3), 8)
		"fruit":
			for row in 3:
				for i in 6:
					l.box(Vector3(-0.6 + i * 0.24, 1.1 + row * 0.07, -0.3 + row * 0.22), Vector3(0.18, 0.12, 0.18), FRUIT[(row + i / 3) % FRUIT.size()] * rng.randf_range(0.85, 1.1))
			for i in 3:
				l.box(Vector3(-0.5 + i * 0.5, 1.8, -0.5), Vector3(0.08, 0.35, 0.08), Color(0.95, 0.85, 0.3))   # hanging bananas
	if kind != "news":
		_board(lb, kind)
		lb.box(Vector3(0, 2.45, -0.78), Vector3(1.8, 0.45, 0.04), Color(1, 1, 1), _yaw180())
	m.append_transformed(l, xf)
	b.append_transformed(lb, xf)


static func _vendor(life: MeshBuilder, xf: Transform3D, rng: RandomNumberGenerator, stall := false) -> void:
	var kinds := ["cross_old", "talk_m", "phone_m", "chai_vest", "back_old"] if stall else ["cross_old", "talk_m", "back_old", "lean_old"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	if kind.begins_with("lean"):
		kind = "cross_old"
	_person(life, kind, xf, rng)


static func _customer(life: MeshBuilder, xf: Transform3D, rng: RandomNumberGenerator, stall: String) -> void:
	var kinds := ["chai_heavy", "chai_vest", "talk_m"] if stall == "chai" else ["talk_f", "talk_m", "phone_f", "cross_f", "phone_m"]
	_person(life, kinds[rng.randi() % kinds.size()], xf, rng)


static func _bin(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator) -> void:
	var col := Color(0.2, 0.55, 0.3) if rng.randf() < 0.5 else Color(0.2, 0.4, 0.75)
	_cyl(m, p, 0.3, 0.85, col, 10)
	_cyl(m, p + Vector3(0, 0.85, 0), 0.32, 0.06, col * 0.8, 10)
	if rng.randf() < 0.5:
		m.box(p + Vector3(0.45, 0.12, 0.1), Vector3(0.35, 0.24, 0.3), Color(0.1, 0.1, 0.1), Basis(Vector3.UP, rng.randf()))
		m.box(p + Vector3(0.3, 0.05, -0.3), Vector3(0.2, 0.1, 0.25), Color(0.85, 0.85, 0.8), Basis(Vector3.UP, rng.randf()))


## Indie street dog: lying curled up most of the time, sometimes standing.
## Rounded all over (lofted eight-sided shapes): it is seen close up.
static func _dog(m: MeshBuilder, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var l := MeshBuilder.new()
	var c: Color = DOGS[rng.randi() % DOGS.size()] * rng.randf_range(0.9, 1.08)
	c.a = 1.0
	var pale := c.lerp(Color(0.95, 0.9, 0.82), 0.45)
	var dark := c * 0.7
	dark.a = 1.0
	if rng.randf() < 0.65:
		# flat on its side of the road: haunches, chest, chin on its paws
		_loft(l, [[Vector3(0, 0.11, 0.36), 0.07, 0.08], [Vector3(0, 0.15, 0.24), 0.17, 0.14], [Vector3(0, 0.13, 0.02), 0.15, 0.12],
			[Vector3(0, 0.15, -0.2), 0.16, 0.14], [Vector3(0, 0.14, -0.33), 0.09, 0.1]], c)
		_loft(l, [[Vector3(0.02, 0.19, -0.28), 0.08, 0.08], [Vector3(0.06, 0.14, -0.42), 0.075, 0.07]], c)
		_loft(l, [[Vector3(0.06, 0.15, -0.38), 0.07, 0.07], [Vector3(0.06, 0.14, -0.47), 0.1, 0.09], [Vector3(0.06, 0.11, -0.55), 0.055, 0.05],
			[Vector3(0.06, 0.09, -0.65), 0.038, 0.035]], c)
		_loft(l, [[Vector3(0.06, 0.09, -0.64), 0.03, 0.028], [Vector3(0.06, 0.09, -0.68), 0.016, 0.016]], dark)
		for x: float in [-0.04, 0.13]:
			_loft(l, [[Vector3(x, 0.045, -0.24), 0.045, 0.045], [Vector3(x, 0.04, -0.46), 0.032, 0.032], [Vector3(x, 0.032, -0.57), 0.04, 0.028]], pale)
		for x: float in [-0.01, 0.13]:          # ears
			_loft(l, [[Vector3(x, 0.19, -0.44), 0.035, 0.018], [Vector3(x + (x - 0.06) * 0.35, 0.29, -0.43), 0.006, 0.006]], dark)
		# hind leg folded along the flank, tail round to it
		_loft(l, [[Vector3(-0.1, 0.13, 0.26), 0.08, 0.09], [Vector3(-0.17, 0.055, 0.08), 0.05, 0.045], [Vector3(-0.19, 0.03, -0.07), 0.035, 0.028]], c)
		_loft(l, [[Vector3(0.02, 0.09, 0.36), 0.04, 0.04], [Vector3(-0.17, 0.04, 0.34), 0.03, 0.03], [Vector3(-0.26, 0.03, 0.14), 0.012, 0.012]], c)
	else:
		# standing: deep chest, tucked waist
		_loft(l, [[Vector3(0, 0.47, 0.33), 0.06, 0.07], [Vector3(0, 0.47, 0.24), 0.11, 0.13], [Vector3(0, 0.47, 0.05), 0.09, 0.1],
			[Vector3(0, 0.45, -0.16), 0.13, 0.15], [Vector3(0, 0.46, -0.28), 0.08, 0.11]], c)
		_loft(l, [[Vector3(0, 0.47, -0.22), 0.08, 0.09], [Vector3(0, 0.63, -0.35), 0.06, 0.065]], c)
		_loft(l, [[Vector3(0, 0.66, -0.31), 0.055, 0.055], [Vector3(0, 0.66, -0.39), 0.088, 0.085], [Vector3(0, 0.63, -0.47), 0.05, 0.048],
			[Vector3(0, 0.615, -0.56), 0.033, 0.032]], c)
		_loft(l, [[Vector3(0, 0.615, -0.55), 0.027, 0.026], [Vector3(0, 0.615, -0.59), 0.015, 0.015]], dark)
		for x: float in [-0.055, 0.055]:        # ears
			_loft(l, [[Vector3(x, 0.72, -0.37), 0.035, 0.018], [Vector3(x * 1.55, 0.83, -0.36), 0.006, 0.006]], dark)
		for x: float in [-0.075, 0.075]:
			# front legs straight, back legs with the hock behind
			_loft(l, [[Vector3(x, 0.43, -0.19), 0.045, 0.055], [Vector3(x, 0.2, -0.2), 0.027, 0.03], [Vector3(x, 0.035, -0.21), 0.024, 0.026]], c)
			_loft(l, [[Vector3(x, 0.46, 0.22), 0.055, 0.085], [Vector3(x, 0.29, 0.19), 0.03, 0.045], [Vector3(x, 0.17, 0.29), 0.024, 0.028],
				[Vector3(x, 0.035, 0.26), 0.023, 0.025]], c)
			for z: float in [-0.23, 0.24]:
				_loft(l, [[Vector3(x, 0.04, z + 0.035), 0.022, 0.022], [Vector3(x, 0.025, z), 0.036, 0.025], [Vector3(x, 0.02, z - 0.04), 0.022, 0.018]], pale)
		_loft(l, [[Vector3(0, 0.5, 0.3), 0.035, 0.035], [Vector3(0, 0.66, 0.43), 0.027, 0.027], [Vector3(0, 0.77, 0.38), 0.01, 0.01]], c)
	m.append_transformed(l, xf)


## A rounded shape through cross-sections [centre, half width, half height],
## closed at both ends.
static func _loft(m: MeshBuilder, rows: Array, col: Color, sides := 8) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in rows.size():
		var along: Vector3 = (rows[mini(i + 1, rows.size() - 1)][0] - rows[maxi(i - 1, 0)][0]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.BACK).normalized()
		var up := side.cross(along).normalized()
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			ring.append(rows[i][0] + side * cos(a) * float(rows[i][1]) + up * sin(a) * float(rows[i][2]))
		rings.append(ring)
	for i in rows.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			m.face(rings[i][k], rings[i + 1][k], rings[i + 1][j], rings[i][j], col)
	for end: int in [0, rows.size() - 1]:
		var other := 1 if end == 0 else end - 1
		var tip: Vector3 = rows[end][0] + (rows[end][0] - rows[other][0]).normalized() * minf(rows[end][1], rows[end][2]) * 0.6
		for k in sides:
			var j := (k + 1) % sides
			if end == 0:
				m.face(tip, tip, rings[end][k], rings[end][j], col)
			else:
				m.face(tip, tip, rings[end][j], rings[end][k], col)


## Flocks of pigeons on the promenade and the parapet of the sea wall.
## `walls`: [point, toward-sea unit] in cell space.
static func build_pigeons(c: Vector2i, walls: Array, props: Array[MeshBuilder]) -> int:
	var n := 0
	var rng := _rng(c.x, c.y, 77)
	var last := Vector3.INF
	for wv: Array in walls:
		var p: Vector3 = wv[0]
		var out: Vector3 = wv[1]
		if rng.randf() > 0.12 or (last != Vector3.INF and last.distance_to(p) < 25.0):
			continue
		last = p
		var m := props[CityCell._quad_of(p)]
		var flock := rng.randi_range(10, 28)
		for k in flock:
			var on_wall := rng.randf() < 0.3
			var q: Vector3
			if on_wall:
				q = p - out * 0.3 + Vector3(out.z, 0, -out.x) * rng.randf_range(-1.2, 1.2) + Vector3(0, 0.9, 0)
			else:
				q = p - out * rng.randf_range(1.0, 4.0) + Vector3(out.z, 0, -out.x) * rng.randf_range(-3.0, 3.0) + Vector3(0, KH, 0)
			_pigeon(m, q, rng.randf() * TAU, rng)
			n += 1
	return n


static func _pigeon(m: MeshBuilder, p: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var bas := Basis(Vector3.UP, yaw)
	var g := Color(0.48, 0.50, 0.56) * rng.randf_range(0.8, 1.15)
	if rng.randf() < 0.12:
		g = Color(0.85, 0.85, 0.85)
	var peck := rng.randf() < 0.4
	m.box(p + bas * Vector3(0, 0.1, 0), Vector3(0.12, 0.11, 0.22), g, bas)
	m.box(p + bas * Vector3(0, 0.12, 0.14), Vector3(0.08, 0.03, 0.12), g * 0.7, bas)
	m.box(p + bas * (Vector3(0, 0.07, -0.14) if peck else Vector3(0, 0.19, -0.1)), Vector3(0.07, 0.07, 0.08), Color(0.32, 0.38, 0.40) if g.r < 0.7 else g, bas)
	m.box(p + bas * Vector3(0, 0.02, 0), Vector3(0.03, 0.05, 0.03), Color(0.8, 0.35, 0.3), bas)
