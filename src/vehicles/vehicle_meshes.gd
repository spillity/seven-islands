class_name VehicleMeshes
extends RefCounted
## Vehicle bodies, one merged mesh each, on the shared city atlas: painted
## panels with road dirt along the bottom, tinted glass, painted grilles and
## tail lights, chrome bumpers. Fronts face -Z, origin on the ground.
## Generic shapes only: no real makes, logos or liveries (rename list).
##
## Kinds: taxi, taxi_body, car, hatch_body, bus, bike, auto,
## scooter_body, motorbike_body, tempo_body. "_body" meshes leave the wheels
## (and rider) out for vehicles that animate their own.

static var _cache := {}


## Modelled kinds (tools/art/vehicles/build_vehicles.py) by game kind.
const MODELLED := {
	"taxi": "taxi", "taxi_body": "taxi_body", "car": "hatch", "hatch_body": "hatch_body",
	"bus": "bus", "auto": "auto", "auto_body": "auto_body", "police_jeep": "police_jeep",
	"police_jeep_body": "police_jeep_body", "bike": "motorbike", "motorbike_body": "motorbike_body",
	"scooter_body": "scooter_body", "tempo_body": "tempo_body", "wheel": "wheel",
	"wheel_steel": "wheel_steel", "wheel_spoke": "wheel_spoke",
}
const MODEL_DIR := "res://art/vehicles/"
const SCOOTER_COLS := [Color(0.86, 0.84, 0.8), Color(0.24, 0.42, 0.66), Color(0.72, 0.14, 0.12),
	Color(0.32, 0.56, 0.48), Color(0.9, 0.74, 0.2), Color(0.16, 0.16, 0.18)]
const TEMPO_COLS := [Color(0.22, 0.42, 0.62), Color(0.86, 0.84, 0.8), Color(0.3, 0.5, 0.32)]


## The separate wheel model a drivable kind spins: pressed steel with a
## hubcap for the taxi and the tempo, wire spokes for the motorbike, alloy
## for the rest.
static func wheel_kind(vehicle_kind: String) -> String:
	var rw := str(VehicleRoster.entry(vehicle_kind).get("wheel", ""))
	if rw != "":
		return rw
	match vehicle_kind:
		"taxi", "tempo": return "wheel_steel"
		"motorbike": return "wheel_spoke"
	return "wheel"


static func get_mesh(kind: String, variant := 0) -> ArrayMesh:
	var key := "%s_%d" % [kind, variant]
	if not _cache.has(key):
		if kind == "team_bus":       # the city single-decker, two windows shorter
			_cache[key] = shorten(get_mesh("sbt_single", variant), TEAM_BUS_CUT)
			return _cache[key]
		var modelled := _modelled(kind, variant)
		if modelled != null:
			_cache[key] = modelled
			return modelled
		var mb := MeshBuilder.new()
		match kind:
			"taxi": _taxi(mb, false)
			"taxi_body": _taxi(mb, true)
			"car": _car(mb, variant, false)
			"hatch_body": _car(mb, variant, true)
			"bus": _bus(mb, variant)
			"bike": _bike(mb, variant, true, false)
			"motorbike_body": _bike(mb, variant, false, true)
			"scooter_body": _scooter(mb, variant)
			"auto": _auto(mb, variant)
			"tempo_body": _tempo(mb, variant)
		_cache[key] = mb.build(WorldMaterials.world())
	return _cache[key]


const TEAM_BUS_CUT := 2.8           ## metres taken out of the middle

## A mesh with `cut` metres of its middle folded away (wheels and ends keep
## their shape).
static func shorten(src: ArrayMesh, cut: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for k in src.get_surface_count():
		var arr := src.surface_get_arrays(k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i].z = signf(v[i].z) * maxf(absf(v[i].z) - cut * 0.5, 0.0)
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(k, src.surface_get_material(k))
	return out


## Roster vehicles coloured by the hand-tuned table below (they predate the roster).
const HAND_COLOURED := ["taxi", "hatch", "bus", "auto", "police_jeep", "scooter", "motorbike", "tempo"]


const GETAWAY_RED := 99   ## variant: the chai mission's red getaway car

## Colour of one material of a modelled vehicle, per kind and variant.
static func _colour(kind: String, mat: String, v: int) -> Color:
	if v == GETAWAY_RED and (mat == "paint" or mat == "paint2"):
		return Color(0.82, 0.05, 0.04)
	var owner := VehicleRoster.owner_of(kind)
	if owner != "" and not HAND_COLOURED.has(owner):
		return _roster_colour(owner, mat, v)
	match mat:
		"paint":
			match kind:
				"taxi", "taxi_body": return Color(0.10, 0.10, 0.11)
				"bus": return Color(0.74, 0.13, 0.10)
				"police_jeep", "police_jeep_body": return Color(0.90, 0.90, 0.88) if v % 2 == 0 else Color(0.14, 0.2, 0.36)
				"auto", "auto_body": return Color(0.13, 0.42, 0.22)
				"scooter", "scooter_body", "motorbike", "motorbike_body", "bike": return SCOOTER_COLS[v % SCOOTER_COLS.size()]
				"tempo", "tempo_body": return TEMPO_COLS[v % TEMPO_COLS.size()]
				_: return CAR_COLS[v % CAR_COLS.size()]
		"paint2":
			match kind:
				"taxi", "taxi_body", "auto", "auto_body": return Color(0.98, 0.76, 0.10)
				"tempo", "tempo_body": return Color(0.36, 0.30, 0.22)
				"bus": return Color(0.95, 0.88, 0.70)
				"police_jeep", "police_jeep_body": return Color(0.16, 0.26, 0.6) if v % 2 == 0 else Color(0.9, 0.9, 0.88)
				_: return Color(0.85, 0.85, 0.82)
		"canopy": return Palette.TARP if kind in ["tempo", "tempo_body"] else Color(0.07, 0.07, 0.08)
		"glass": return Color(0.42, 0.52, 0.58)
		"chrome": return CHROME
		"light": return Color(1.0, 0.97, 0.86)
		"tail": return Color(0.78, 0.08, 0.06)
		"indicator": return Color(1.0, 0.56, 0.1)
		"reflector": return Color(0.85, 0.12, 0.06)
		"seat":
			match kind:
				"taxi", "taxi_body": return Color(0.22, 0.13, 0.10)
				"bus": return Color(0.22, 0.36, 0.52)
				_: return Color(0.14, 0.10, 0.08)
		"interior":
			match kind:
				"taxi", "taxi_body": return Color(0.62, 0.52, 0.40)
				"bus": return Color(0.78, 0.76, 0.66)
				"police_jeep", "police_jeep_body", "tempo", "tempo_body": return Color(0.30, 0.30, 0.28)
				_: return Color(0.46, 0.44, 0.42)
		"dash": return Color(0.16, 0.15, 0.15)
		"trim": return Color(0.22, 0.22, 0.23)
		"seam": return Color(0.03, 0.03, 0.035)
		"rubber": return Color(0.05, 0.05, 0.05)
		"tyre": return Color(0.07, 0.07, 0.07)
		"rim":
			match kind:
				"taxi", "taxi_body", "auto", "auto_body", "tempo", "tempo_body": return Color(0.12, 0.12, 0.12)
				"bus": return Color(0.64, 0.12, 0.10)
				"police_jeep", "police_jeep_body": return Color(0.86, 0.86, 0.84)
				_: return Color(0.62, 0.62, 0.64)
		"metal": return Color(0.46, 0.46, 0.48)
		"plate": return Color(0.98, 0.82, 0.2) if kind in ["taxi", "taxi_body", "auto", "auto_body", "tempo", "tempo_body", "bus"] else Color(0.93, 0.92, 0.88)
		"decal_dark": return Color(0.04, 0.04, 0.05)
		"decal_white": return Color(0.95, 0.94, 0.9)
		"decal_red": return Color(0.8, 0.1, 0.08)
		"decal_yellow": return Color(0.98, 0.8, 0.12)
		"decal_blue": return Color(0.12, 0.3, 0.7)
		"garland": return Color(1.0, 0.55, 0.06)
		"charm": return Color(0.86, 0.16, 0.12)
		"wood": return Color(0.5, 0.34, 0.2)
		"rope": return Color(0.78, 0.68, 0.48)
		"cng": return Color(0.9, 0.9, 0.86)
	return Color(0.10, 0.10, 0.10)   # dark trim


## Colours for the roster's newer vehicles: paint from the archetype's
## palette, the second paint per livery, plates by registration type.
static func _roster_colour(id: String, mat: String, v: int) -> Color:
	var e := VehicleRoster.entry(id)
	var p := VehicleRoster.paint(id, v)
	match mat:
		"paint": return p
		"paint2":
			var p2 = e.get("paint2", null)
			if p2 is Array:
				var c: Array = p2[posmod(v, p2.size())] if p2[0] is Array else p2
				return Color(c[0], c[1], c[2])
			if VehicleRoster.role(id) == "taxi" and e.paint == "kaali_peeli":
				return Color(0.98, 0.76, 0.10)
			# two-tone roofs: dark over light paint, white over dark
			return Color(0.08, 0.08, 0.09) if p.get_luminance() > 0.45 else Color(0.9, 0.9, 0.88)
		"plate": return VehicleRoster.plate_colour(id)
		"glass":
			return Color(0.2, 0.25, 0.28) if e.get("tint", false) else Color(0.42, 0.52, 0.58)
		"canopy":
			var cc = e.get("canopy", null)
			return Color(cc[0], cc[1], cc[2]) if cc is Array else Color(0.07, 0.07, 0.08)
		"seat":
			match VehicleRoster.role(id):
				"luxury": return Color(0.62, 0.5, 0.38)
				"bus": return Color(0.22, 0.36, 0.52)
				"taxi", "cab": return Color(0.12, 0.1, 0.09)
		"interior":
			match VehicleRoster.role(id):
				"luxury": return Color(0.7, 0.62, 0.52)
				"bus": return Color(0.78, 0.76, 0.66)
				"goods", "truck": return Color(0.3, 0.3, 0.28)
		"rim":
			match str(e.get("wheel", "wheel")):
				"wheel_steel": return Color(0.14, 0.14, 0.15)
				"wheel_spoke": return Color(0.7, 0.7, 0.72)
			return Color(0.62, 0.62, 0.64)
		"wood":
			var wc = e.get("wood", null)
			return Color(wc[0], wc[1], wc[2]) if wc is Array else Color(0.5, 0.34, 0.2)
	return _colour("hatch", mat, v)


## Surface finish of a material: x roughness, y metallic, z emission, w rim.
static func _finish(mat: String) -> Vector4:
	match mat:
		"paint", "paint2": return Vector4(0.3, 0.0, 0.0, 0.25)
		"chrome": return Vector4(0.14, 1.0, 0.0, 0.0)
		"rim", "metal", "cng": return Vector4(0.35, 0.55, 0.0, 0.0)
		"light": return Vector4(0.1, 0.0, 0.35, 0.0)
		"tail", "indicator", "reflector": return Vector4(0.12, 0.0, 0.25, 0.0)
		"seat": return Vector4(0.45, 0.0, 0.0, 0.15)
		"plate", "decal_white", "decal_red", "decal_yellow", "decal_blue": return Vector4(0.4, 0.0, 0.0, 0.1)
		"tyre", "rubber", "seam", "rope", "canopy": return Vector4(0.92, 0.0, 0.0, 0.1)
	return Vector4(0.7, 0.0, 0.0, 0.1)


static var _paint_mat: ShaderMaterial
static var _glass_mat: ShaderMaterial


## The shared bodywork material (VehicleDamage tells vehicles by it).
static func paint_material() -> ShaderMaterial:
	_materials()
	return _paint_mat


static func _materials() -> void:
	if _paint_mat == null:
		_paint_mat = ShaderMaterial.new()
		_paint_mat.shader = load("res://src/art/vehicle.gdshader")
		_paint_mat.resource_name = "vehicle_paint"
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = load("res://src/art/vehicle_glass.gdshader")
		_glass_mat.resource_name = "vehicle_glass"
		_glass_mat.render_priority = 1


## Loads a Blender-modelled vehicle (smooth shapes, baked AO in the vertex
## colour), or null when the model file is missing. Surface 0 is the opaque
## body, surface 1 (when there is glass) the see-through windows.
static func _modelled(kind: String, v: int) -> ArrayMesh:
	if not MODELLED.has(kind) and VehicleRoster.owner_of(kind) == "":
		return null
	var d = load_model(MODELLED.get(kind, kind))
	if d == null:
		return null
	_materials()
	var tools := {}
	for part in d.parts:
		var mat: String = part.mat
		var glass := mat == "glass"
		if not tools.has(glass):
			var t := SurfaceTool.new()
			t.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[glass] = [t, 0]
		var st: SurfaceTool = tools[glass][0]
		var base: int = tools[glass][1]
		var col := _colour(kind, mat, v)
		var fin := _finish(mat)
		var emissive := fin.z > 0.0
		var pv: Array = part.v
		var pn: Array = part.n
		var ao: Array = part.ao
		for k in ao.size():
			var p := Vector3(pv[k * 3], pv[k * 3 + 1], pv[k * 3 + 2])
			var occ := lerpf(0.75, 1.0, float(ao[k])) if emissive else lerpf(0.3, 1.0, float(ao[k]))
			var c := col * occ
			c.a = 0.72 if glass and kind == "bus" else 1.0    # opacity of the glass; 1 = the usual
			st.set_color(c)
			st.set_normal(Vector3(pn[k * 3], pn[k * 3 + 1], pn[k * 3 + 2]))
			st.set_uv(Vector2(fin.x, fin.y))
			st.set_uv2(Vector2(fin.z, fin.w))
			st.add_vertex(p)
		for i in part.i:
			st.add_index(base + int(i))
		tools[glass][1] = base + ao.size()
	var mesh := ArrayMesh.new()
	for glass: bool in [false, true]:
		if tools.has(glass):
			tools[glass][0].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _glass_mat if glass else _paint_mat)
	return mesh


## A model's parts as written by build_vehicles.py: art/vehicles/<name>.json.gz
## (gzip, the default) or a plain .json. Null when there is none.
static func load_model(model: String) -> Variant:
	var gz := MODEL_DIR + model + ".json.gz"
	var text := ""
	if FileAccess.file_exists(gz):
		var raw := FileAccess.get_file_as_bytes(gz)
		text = raw.decompress_dynamic(64 * 1024 * 1024, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	elif FileAccess.file_exists(MODEL_DIR + model + ".json"):
		text = FileAccess.get_file_as_string(MODEL_DIR + model + ".json")
	else:
		return null
	return JSON.parse_string(text)


## True when a model file exists for this kind (modelled, not code-built).
static func has_model(kind: String) -> bool:
	var m: String = MODELLED.get(kind, kind)
	return FileAccess.file_exists(MODEL_DIR + m + ".json.gz") or FileAccess.file_exists(MODEL_DIR + m + ".json")


## Size (x width, y height, z length) for collision boxes.
static func size_of(kind: String) -> Vector3:
	var owner := VehicleRoster.owner_of(kind)
	if owner != "" and not HAND_COLOURED.has(owner):
		return VehicleRoster.size_of(owner)
	match kind:
		"bus": return Vector3(2.5, 4.3, 10.5)
		"bike", "motorbike", "motorbike_body": return Vector3(0.7, 1.4, 1.9)
		"scooter", "scooter_body": return Vector3(0.7, 1.3, 1.7)
		"auto": return Vector3(1.4, 1.8, 2.7)
		"tempo", "tempo_body": return Vector3(1.7, 2.3, 4.4)
		"hatch_body": return Vector3(1.65, 1.5, 3.7)
		_: return Vector3(1.7, 1.5, 4.0)


const WHEEL := Color(0.08, 0.08, 0.08)
const WHITE := Color(1, 1, 1)
const CHROME := Color(0.82, 0.80, 0.76)
const CAR_COLS := [Color(0.88, 0.87, 0.84), Color(0.62, 0.62, 0.64), Color(0.2, 0.2, 0.22), Color(0.6, 0.14, 0.12),
	Color(0.24, 0.34, 0.58), Color(0.82, 0.8, 0.72)]
const FLIP := Basis(Vector3.UP, PI)            ## MeshBuilder paints +Z; flip to paint the -Z front


static func _panel(m: MeshBuilder, c: Vector3, s: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	m.tile("panel", Vector2(maxf(s.x, s.z), s.y), Vector2(0, c.y + s.y * 0.5))
	m.box(c, s, col, basis, false, false)


static func _glass(m: MeshBuilder, c: Vector3, s: Vector3) -> void:
	m.tile("glass", Vector2(1.2, 0.8), Vector2(0, c.y + s.y * 0.5))
	m.box(c, s, WHITE, Basis.IDENTITY, false, false)


static func _chrome(m: MeshBuilder, c: Vector3, s: Vector3) -> void:
	m.tile("metal", Vector2(0.5, 0.5))
	m.box(c, s, CHROME, Basis.IDENTITY, false, false)


## Painted grille + headlights on the -Z face, tail lights on the +Z face.
static func _plates(m: MeshBuilder, half_w: float, y: float, h: float, z_front: float, z_rear: float) -> void:
	m.tile("car_front", Vector2.ONE, Vector2.ZERO, true, true, "black")
	m.box(Vector3(0, y, z_front - 0.01), Vector3(half_w * 2.0, h, 0.02), WHITE, FLIP, false, false)
	m.tile("car_rear", Vector2.ONE, Vector2.ZERO, true, true, "black")
	m.box(Vector3(0, y, z_rear + 0.01), Vector3(half_w * 2.0, h, 0.02), WHITE, Basis.IDENTITY, false, false)


static func _wheels(m: MeshBuilder, half_track: float, half_base: float, r: float, w := 0.22) -> void:
	for x: float in [-half_track, half_track]:
		var side := Basis(Vector3.UP, PI * 0.5 * signf(x))   # paint the outward face
		for z: float in [-half_base, half_base]:
			m.tile("wheel", Vector2.ONE, Vector2.ZERO, true, true, "black")
			m.box(Vector3(x, r, z), Vector3(r * 2.0, r * 2.0, w), WHITE, side, false, false)


## Black-and-yellow cab on a generic rounded 1960s sedan shape, invented make.
static func _taxi(m: MeshBuilder, body_only: bool) -> void:
	var black := Color(0.12, 0.12, 0.12)
	var yellow := Color(0.96, 0.72, 0.06)
	_panel(m, Vector3(0, 0.58, 0), Vector3(1.6, 0.5, 4.0), black)
	_panel(m, Vector3(0, 0.88, -1.45), Vector3(1.52, 0.14, 1.1), black)            # bonnet
	_panel(m, Vector3(0, 0.88, 1.55), Vector3(1.52, 0.12, 0.9), black)             # boot
	_panel(m, Vector3(0, 0.95, 0.1), Vector3(1.54, 0.26, 2.0), yellow)
	_panel(m, Vector3(0, 1.28, 0.12), Vector3(1.4, 0.42, 1.9), yellow)
	_glass(m, Vector3(0, 1.28, 0.12), Vector3(1.42, 0.3, 1.66))
	_glass(m, Vector3(0, 1.27, 0.12), Vector3(1.3, 0.32, 1.94))
	_panel(m, Vector3(0, 1.52, 0.12), Vector3(1.36, 0.07, 1.78), yellow)           # roof
	m.tile()
	m.box(Vector3(0, 1.61, 0.3), Vector3(0.5, 0.13, 0.2), Color(0.95, 0.95, 0.9))  # roof sign
	_plates(m, 0.72, 0.62, 0.34, -2.0, 2.0)
	_chrome(m, Vector3(0, 0.42, -2.07), Vector3(1.62, 0.12, 0.1))
	_chrome(m, Vector3(0, 0.42, 2.07), Vector3(1.62, 0.12, 0.1))
	if not body_only:
		_wheels(m, 0.72, 1.3, 0.32)


## Small hatchback or sedan in a common city colour.
static func _car(m: MeshBuilder, v: int, body_only: bool) -> void:
	var c: Color = CAR_COLS[v % CAR_COLS.size()]
	var hatch := body_only or v % 2 == 1
	var length := 3.7 if hatch else 4.1
	var cz := 0.25 if hatch else 0.15
	_panel(m, Vector3(0, 0.6, 0), Vector3(1.66, 0.58, length), c)
	_panel(m, Vector3(0, 1.15, cz), Vector3(1.5, 0.5, 2.1 if hatch else 2.0), c * 0.97)
	_glass(m, Vector3(0, 1.15, cz), Vector3(1.52, 0.34, 1.8))
	_glass(m, Vector3(0, 1.14, cz), Vector3(1.4, 0.36, 2.14 if hatch else 2.04))
	_plates(m, 0.76, 0.65, 0.36, -length * 0.5, length * 0.5)
	_chrome(m, Vector3(0, 0.36, -length * 0.5 - 0.04), Vector3(1.66, 0.12, 0.08))
	_chrome(m, Vector3(0, 0.36, length * 0.5 + 0.04), Vector3(1.66, 0.12, 0.08))
	if not body_only:
		_wheels(m, 0.75, length * 0.33, 0.31)


## Red double-decker with an invented operator (ride-only in the game).
static func _bus(m: MeshBuilder, v: int) -> void:
	var red := Color(0.78, 0.16, 0.12) if v % 2 == 0 else Color(0.84, 0.3, 0.12)
	m.tile("bus_side", Vector2(3.0, 3.8), Vector2(0, 4.15))
	m.box(Vector3(0, 2.25, 0), Vector3(2.5, 3.8, 10.5), red * 1.25, Basis.IDENTITY, false, false)
	m.tile("glass", Vector2(1.2, 0.8))
	m.box(Vector3(0, 3.35, -5.26), Vector3(2.3, 0.9, 0.04), WHITE, Basis.IDENTITY, false, false)
	m.box(Vector3(0, 1.75, -5.26), Vector3(2.3, 1.0, 0.04), WHITE, Basis.IDENTITY, false, false)
	m.tile("plaster", Vector2(1, 1))
	m.box(Vector3(0, 4.2, 0), Vector3(2.4, 0.1, 10.3), Color(0.92, 0.9, 0.86))
	m.box(Vector3(0, 2.62, 0), Vector3(2.54, 0.14, 10.52), Color(0.95, 0.86, 0.68))
	m.tile()
	m.box(Vector3(0, 0.98, -5.27), Vector3(1.6, 0.25, 0.04), Color(0.95, 0.9, 0.7))   # destination board
	_wheels(m, 1.12, 3.6, 0.5, 0.3)


## Two-wheeler. `with_rider` adds a seated traffic rider.
static func _bike(m: MeshBuilder, v: int, with_rider: bool, body_only: bool) -> void:
	var c: Color = CAR_COLS[(v + 2) % CAR_COLS.size()]
	if not body_only:
		for z: float in [0.65, -0.65]:
			m.tile("wheel", Vector2.ONE, Vector2.ZERO, true, true, "black")
			m.box(Vector3(0, 0.32, z), Vector3(0.64, 0.64, 0.1), WHITE, Basis(Vector3.UP, PI * 0.5), false, false)
	_panel(m, Vector3(0, 0.62, -0.05), Vector3(0.28, 0.3, 1.0), c)
	_panel(m, Vector3(0, 0.82, 0.25), Vector3(0.3, 0.12, 0.6), Color(0.12, 0.12, 0.12))   # seat
	_chrome(m, Vector3(0, 0.45, 0.1), Vector3(0.22, 0.2, 0.5))                              # engine
	_chrome(m, Vector3(0, 0.98, -0.6), Vector3(0.72, 0.04, 0.04))                           # handlebar
	m.tile()
	m.box(Vector3(0, 0.88, -0.62), Vector3(0.16, 0.14, 0.08), Color(1, 0.95, 0.75))
	if with_rider:
		m.tile("cloth", Vector2(0.3, 0.3))
		m.box(Vector3(0, 1.15, 0.15), Vector3(0.38, 0.55, 0.24), Humanoid.TOPS[v % Humanoid.TOPS.size()])
		m.box(Vector3(0, 0.88, -0.05), Vector3(0.36, 0.16, 0.5), Humanoid.BOTTOMS[v % Humanoid.BOTTOMS.size()])
		m.tile()
		m.box(Vector3(0, 1.55, 0.08), Vector3(0.25, 0.27, 0.27), Color(0.12, 0.12, 0.13))   # helmet


## Step-through scooter with a front apron.
static func _scooter(m: MeshBuilder, v: int) -> void:
	var c: Color = CAR_COLS[(v + 3) % CAR_COLS.size()]
	_panel(m, Vector3(0, 0.55, 0.35), Vector3(0.36, 0.42, 0.8), c)                          # rear body
	_panel(m, Vector3(0, 0.3, -0.15), Vector3(0.34, 0.08, 0.6), Color(0.15, 0.15, 0.15))    # floor
	_panel(m, Vector3(0, 0.7, -0.55), Vector3(0.38, 0.7, 0.1), c)                           # apron
	_panel(m, Vector3(0, 0.82, 0.38), Vector3(0.3, 0.1, 0.62), Color(0.12, 0.12, 0.12))     # seat
	_chrome(m, Vector3(0, 1.08, -0.55), Vector3(0.62, 0.05, 0.05))
	m.tile()
	m.box(Vector3(0, 1.0, -0.62), Vector3(0.14, 0.12, 0.06), Color(1, 0.95, 0.75))


## Three-wheeler: green lower body, yellow canopy.
static func _auto(m: MeshBuilder, _v: int) -> void:
	var green := Color(0.16, 0.44, 0.24)
	var yellow := Color(0.98, 0.78, 0.12)
	_panel(m, Vector3(0, 0.55, 0.2), Vector3(1.35, 0.6, 1.9), green)
	_panel(m, Vector3(0, 0.6, -1.0), Vector3(0.6, 0.7, 0.6), green)
	m.tile("tarp", Vector2(1.0, 1.0))
	m.box(Vector3(0, 1.48, 0.15), Vector3(1.42, 0.1, 2.2), yellow)
	m.box(Vector3(0, 1.15, 1.2), Vector3(1.35, 0.62, 0.1), yellow * 0.9)
	m.tile()
	for x: float in [-0.64, 0.64]:
		m.box(Vector3(x, 1.15, 0.2), Vector3(0.05, 0.6, 0.05), WHEEL)
	_glass(m, Vector3(0, 1.1, -0.85), Vector3(1.2, 0.6, 0.05))
	m.tile("wheel", Vector2.ONE, Vector2.ZERO, true, true, "black")
	m.box(Vector3(0, 0.25, -1.2), Vector3(0.5, 0.5, 0.14), WHITE, Basis(Vector3.UP, PI * 0.5), false, false)
	for x: float in [-0.62, 0.62]:
		m.box(Vector3(x, 0.25, 0.75), Vector3(0.5, 0.5, 0.14), WHITE, Basis(Vector3.UP, PI * 0.5 * signf(x)), false, false)


## Small delivery tempo: cab up front, tarp-covered cargo bed behind.
static func _tempo(m: MeshBuilder, v: int) -> void:
	var cab: Color = [Color(0.22, 0.42, 0.62), Color(0.86, 0.84, 0.8), Color(0.3, 0.5, 0.32)][v % 3]
	_panel(m, Vector3(0, 0.55, 0), Vector3(1.7, 0.3, 4.3), Color(0.2, 0.2, 0.2))            # chassis
	_panel(m, Vector3(0, 1.25, -1.55), Vector3(1.66, 1.2, 1.2), cab)
	_glass(m, Vector3(0, 1.5, -2.16), Vector3(1.5, 0.55, 0.04))
	_glass(m, Vector3(0, 1.5, -1.55), Vector3(1.68, 0.5, 0.9))
	_panel(m, Vector3(0, 0.95, 0.65), Vector3(1.7, 0.5, 3.0), cab * 0.9)                     # bed sides
	m.tile("tarp", Vector2(1.2, 1.2))
	m.box(Vector3(0, 1.6, 0.65), Vector3(1.6, 0.9, 2.9), Palette.TARP * 1.2)
	m.tile("car_front", Vector2.ONE, Vector2.ZERO, true, true, "black")
	m.box(Vector3(0, 0.85, -2.16), Vector3(1.5, 0.4, 0.02), WHITE, FLIP, false, false)
	_wheels(m, 0.75, 1.4, 0.34)
