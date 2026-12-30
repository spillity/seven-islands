class_name Landmarks
extends RefCounted
## The 38 Mumbai landmarks: where they stand on the half-scale map, their
## invented names, districts, tiers and safe zones.
##
## Models: art/landmarks/<id>.glb (tools/art/landmarks/build_landmarks.py,
## Blender kit, baked AO), with tris, bounds and collision boxes in
## art/landmarks/index.json. Sites: data/landmarks/sites.json
## (tools/landmarks/place_landmarks.py: OSM position, turned to face its
## street or the sea, nudged off the carriageway). Real names stay in the
## tools; the game shows only `name`.
##
## Zones (research/landmarks/landmarks.md, section 1.4):
##   "memorial" 26/11 sites: no scripted combat, weapons holster.
##   "sacred"   temples, dargahs, churches, mosques: no weapons, calm NPCs.
##   "private"  private homes: never named, never a mission target.

const SITES_JSON := "res://data/landmarks/sites.json"
const INDEX_JSON := "res://art/landmarks/index.json"
const MODEL_DIR := "res://art/landmarks/"

enum Zone { NONE, MEMORIAL, SACRED, PRIVATE }
const ZONE_NAMES := {"": Zone.NONE, "memorial": Zone.MEMORIAL, "sacred": Zone.SACRED, "private": Zone.PRIVATE}

static var _sites: Array[Dictionary] = []
static var _by_id := {}
static var _index := {}
static var _materials := {}


static func _load() -> void:
	_load_index()
	if not _sites.is_empty() or not FileAccess.file_exists(SITES_JSON):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SITES_JSON))
	for s: Dictionary in d.sites:
		s.pos = Vector3(float(s.x), float(s.y), float(s.z))
		s.zone_kind = ZONE_NAMES.get(String(s.get("zone", "")), Zone.NONE)
		_sites.append(s)
		_by_id[s.id] = s


## Every site, in district order (June first).
static func all() -> Array[Dictionary]:
	_load()
	return _sites


static func site(id: String) -> Dictionary:
	_load()
	return _by_id.get(id, {})


static func info(id: String) -> Dictionary:
	_load_index()
	return _index.get(id, {})


static func _load_index() -> void:
	if _index.is_empty():
		_index = JSON.parse_string(FileAccess.get_file_as_string(INDEX_JSON))


## Sites placed on the playable map (later districts are skyline only or
## wait for their district).
static func placed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in all():
		if s.placement != "later":
			out.append(s)
	return out


## Sites whose district is open by `month` (skyline pieces always are).
static func open_by(month: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in placed():
		if s.placement == "skyline" or int(s.month) <= month:
			out.append(s)
	return out


## The safe zone at a world point: Zone.NONE outside every zone, else the
## strictest one the point is in (memorial > sacred > private).
static func zone_at(p: Vector3) -> int:
	var best := Zone.NONE
	for s in placed():
		if s.zone_kind == Zone.NONE:
			continue
		for c: Array in s.zones:
			if Vector2(p.x - float(c[0]), p.z - float(c[1])).length() <= float(c[2]) and (best == Zone.NONE or s.zone_kind < best):
				best = s.zone_kind
	return best


## Weapons must holster here (26/11 memorials and sacred sites).
static func weapons_holstered_at(p: Vector3) -> bool:
	var z := zone_at(p)
	return z == Zone.MEMORIAL or z == Zone.SACRED


## No scripted combat, chases with guns or mission fights may be set here.
static func no_combat_at(p: Vector3) -> bool:
	return zone_at(p) != Zone.NONE


## The landmark whose zone or footprint is nearest, within `r` metres.
static func nearest(p: Vector3, r := 200.0) -> Dictionary:
	var best := {}
	var bd := r
	for s in placed():
		var d := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if d < bd:
			bd = d
			best = s
	return best


## Rotated rects [centre (x, z), half size, yaw] that each site clears of the
## generated street-front buildings, so a landmark never sits inside one.
static func clear_rects() -> Array:
	var out := []
	for s in placed():
		if s.placement == "skyline":
			continue
		for r: Array in s.clear:
			out.append(r)
	return out


static func clears_point(x: float, z: float, pad := 0.0) -> bool:
	for r: Array in _clear_cache():
		var c := Vector2(float(r[0]), float(r[1]))
		var h := Vector2(float(r[2]) + pad, float(r[3]) + pad)
		var yaw := float(r[4])
		var q := (Vector2(x, z) - c).rotated(yaw)
		if absf(q.x) <= h.x and absf(q.y) <= h.y:
			return true
	return false


static var _clears: Array = []


static func _clear_cache() -> Array:
	if _clears.is_empty():
		_clears = clear_rects()
		if _clears.is_empty():
			_clears = [[-1e6, -1e6, 0.0, 0.0, 0.0]]
	return _clears


# ------------------------------------------------------------------ nodes

static func material(kind: String) -> Material:
	if _materials.has(kind):
		return _materials[kind]
	var m := ShaderMaterial.new()
	match kind:
		"glow":
			m.shader = load("res://src/art/landmark_glow.gdshader")
		"glass":
			m.shader = load("res://src/art/landmark_glass.gdshader")
		_:
			m.shader = load("res://src/art/landmark.gdshader")
			m.set_shader_parameter("grain", load("res://art/landmarks/paint_grain.png"))
	m.resource_name = "landmark_" + kind
	_materials[kind] = m
	return m


## One material for every skyline stand-in (haze and scale per instance).
static var _skyline: ShaderMaterial


static func skyline_material() -> ShaderMaterial:
	if _skyline == null:
		_skyline = ShaderMaterial.new()
		_skyline.shader = load("res://src/art/landmark_skyline.gdshader")
		_skyline.set_shader_parameter("grain", load("res://art/landmarks/paint_grain.png"))
		_skyline.resource_name = "landmark_skyline"
	return _skyline


## The landmark's mesh with the landmark materials (shared, cached).
static var _meshes := {}


static func mesh(id: String) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var ps: PackedScene = load(MODEL_DIR + id + ".glb")
	var mesh_out: Mesh = null
	if ps != null:
		var n := ps.instantiate()
		var mi := _find_mesh(n)
		if mi != null:
			mesh_out = mi.mesh
			for i in mesh_out.get_surface_count():
				var mat := mesh_out.surface_get_material(i)
				var nm := mat.resource_name if mat != null else "lm"
				mesh_out.surface_set_material(i, material(nm if nm in ["glow", "glass"] else "lm"))
		n.free()
	_meshes[id] = mesh_out
	return mesh_out


static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null


## A ready landmark: the mesh plus its collision boxes, origin on the lot.
static func make_node(id: String, with_collision := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Landmark_" + id
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh(id)
	root.add_child(mi)
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Body"
		for b: Array in info(id).get("solids", []):
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(b[1][0], b[1][1], b[1][2]).max(Vector3(0.05, 0.05, 0.05))
			cs.shape = sh
			cs.transform = Transform3D(Basis(Vector3.UP, float(b[2])), Vector3(b[0][0], b[0][1], b[0][2]))
			body.add_child(cs)
		root.add_child(body)
	return root
