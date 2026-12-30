extends SceneTree
## Pictures for checking that each area looks like itself. Two modes:
##
## Streets: for each area, `per` street views from the middle of a road (a
## driver's eye) and one from 14 m up, on the built map with its landmarks.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       -s res://tools/art/area_views.gd -- --out=/tmp/areas --areas=girgaon,fort --per=2
## Buildings: a row of one building type with one area's colours, five
## different seeds and sizes, front view and corner view.
##   ... -- --out=/tmp/areas --type=art_deco --areas=marine_drive
## Props: every tree and stall of AreaProps in two rows.
##   ... -- --out=/tmp/areas --type=props
##   ... --type=sea_fort --size=40,30,2,0       (one building: w, d, floors, yard)
##   ... -- --out=/tmp/areas --at=967,1300,20    (the road nearest a spot: both ways, and from 20 m up)
##   ... -- --out=/tmp/areas --special=theatre   (a one-off building, in place)

var _frame := 0
var _out := "/tmp/areas"
var _areas := PackedStringArray()
var _type := ""
var _per := 2
var _shots: Array = []      # [name, from, to]
var _root: Node3D
var _cam: Camera3D
var _cells: Node3D


class Cfg:
	extends Node
	var shadow_distance := 90.0
	var shadow_splits := 2
	var fog_begin := 160.0
	var far_plane := 420.0


var _size := PackedFloat64Array()
var _spots: Array[PackedFloat64Array] = []
var _stalls := PackedStringArray()      ## --stalls=a,b: close views of these only
var _seed := 40


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--per="):
			_per = int(a.substr(6))
		if a.begins_with("--areas="):
			_areas = a.substr(8).split(",")
		if a.begins_with("--type="):
			_type = a.substr(7)
		if a.begins_with("--size="):
			_size = a.substr(7).split_floats(",")
		if a.begins_with("--at="):
			_spots.append(a.substr(5).split_floats(","))
		if a.begins_with("--stalls="):
			_stalls = a.substr(9).split(",")
		if a.begins_with("--seed="):
			_seed = int(a.substr(7))
		if a.begins_with("--special="):
			_special(a.substr(10))
	if _areas.is_empty():
		_areas = PackedStringArray(Areas.ids())
	DirAccess.make_dir_recursive_absolute(_out)
	_root = Node3D.new()
	get_root().add_child.call_deferred(_root)
	var cfg := Cfg.new()
	_root.add_child(cfg)
	Lighting.golden_hour(_root, cfg)
	_cam = Camera3D.new()
	_cam.fov = 62
	_cam.far = cfg.far_plane
	_root.add_child(_cam)
	for v in _spots:
		_at(v)
	if not _shots.is_empty():
		pass      # --at, --special
	elif _type == "":
		_pick_streets()
	elif _type == "props" and not _stalls.is_empty():
		var w := _stalls.size() * 1.6
		_shots.append(["close_front", Vector3(0, 1.75, w + 1.1), Vector3(0, 1.15, 0), "stalls"])
		_shots.append(["close_corner", Vector3(w + 0.6, 2.2, w * 0.7 + 0.6), Vector3(0, 1.0, 0), "stalls"])
		_shots.append(["close_back", Vector3(-w * 0.6, 2.9, -w - 0.4), Vector3(0, 1.0, 0), "stalls"])
		var first := (_stalls.size() - 1) * 1.6      # the camera's left: the first stall
		for k in _stalls.size():
			var x := -first + k * 3.2
			_shots.append(["close_%s" % _stalls[k], Vector3(x - 0.5, 1.8, 2.6), Vector3(x, 0.95, 0), "stalls"])
		_shots.append(["close_people", Vector3(-w * 0.45, 1.65, w + 0.8), Vector3(0, 1.1, 0), "people"])
	elif _type == "props":
		_shots.append(["props_trees", Vector3(0, 4.5, 26), Vector3(0, 4.5, 0), "trees"])
		_shots.append(["props_stalls", Vector3(0, 4.5, 24), Vector3(0, 1.0, 0), "stalls"])
	elif not _size.is_empty():
		var w := _size[0]
		var h := _size[2] * BlockGenerator.FLOOR_H
		var far := maxf(w * 0.75, h * 0.8) + 9.0
		_shots.append([_type + "_front", Vector3(0, 3, far), Vector3(0, h * 0.42, 0), _areas[0]])
		_shots.append([_type + "_corner", Vector3(-w * 0.8 - 5.0, 1.8, w * 0.3 + 9.0), Vector3(0, h * 0.4, -_size[1] * 0.3), _areas[0]])
		_shots.append([_type + "_high", Vector3(w * 0.9, h + 10.0, far * 0.8), Vector3(0, h * 0.4, -_size[1] * 0.4), _areas[0]])
	else:
		for id in _areas:
			_shots.append(["%s_%s_front" % [_type, id], Vector3(0, 9, 46), Vector3(0, 8, 0), id])
			_shots.append(["%s_%s_corner" % [_type, id], Vector3(-34, 1.7, 13), Vector3(0, 6.5, -1), id])


## The road nearest a spot, looking along it both ways, with the skyline.
func _at(v: PackedFloat64Array) -> void:
	var map := MapData.get_map()
	var r := map.nearest_road(Vector3(v[0], 0, v[1]), 150.0)
	var id := map.area_id(v[0], v[1])
	var tag := "at_%d_%d" % [int(v[0]), int(v[1])]
	for k: float in [1.0, -1.0]:
		var to: Vector3 = r.pos + r.dir * k * 45.0
		_shots.append([tag + ("_a" if k > 0.0 else "_b"), r.pos + Vector3(0, 1.9, 0), to + Vector3(0, 4.2, 0), id])
		if v.size() > 2:
			_shots.append([tag + ("_a_high" if k > 0.0 else "_b_high"), r.pos + Vector3(0, v[2], 0), to + Vector3(0, v[2] * 0.6, 0), id])
	var sky := LandmarkLayer.new()
	sky.month = 12
	sky.camera = _cam
	_root.add_child(sky)


## A one-off building where it stands: from across the street, from along the
## street as a driver sees it, and from above.
func _special(style: String) -> void:
	var map := MapData.get_map()
	for b: Array in map.buildings:
		if CityCell.STYLE_NAMES[int(b[6])] != style:
			continue
		var bs := Basis(Vector3.UP, float(b[2]))
		var p := Vector3(b[0], 0, b[1])
		var out := bs.z
		var h := minf(float(b[5]) * BlockGenerator.FLOOR_H, 60.0)
		var w := float(b[3])
		var id := map.area_id(b[0], b[1])
		_shots.append([style + "_front", p + out * 12.0 + Vector3(0, 1.8, 0) - bs.x * 2.0, p + Vector3(0, h * 0.35, 0), id])
		_shots.append([style + "_drive", p + out * 8.0 + bs.x * (w * 0.5 + 24.0) + Vector3(0, 1.8, 0), p + Vector3(0, h * 0.4, 0), id])
		_shots.append([style + "_high", p + out * (18.0 + h * 0.8) + bs.x * (w * 0.4) + Vector3(0, 10.0 + h * 0.5, 0), p + Vector3(0, h * 0.4, -b[4] * 0.4), id])


## The best streets of an area: long, with the most buildings of the area on
## them, far enough apart to show different places.
func _pick_streets() -> void:
	var map := MapData.get_map()
	var count := {}
	for b: Array in map.buildings:
		var id := map.area_id(b[0], b[1])
		if not _areas.has(id):
			continue
		var c := Vector2i(int(b[0] / 40.0), int(b[1] / 40.0))
		if not count.has(id):
			count[id] = {}
		count[id][c] = count[id].get(c, 0) + 1
	var score := {}
	for e in map.edge_count():
		var L := map.edge_length(e)
		if L < 55.0 or map.e_rank[e] > 3:
			continue
		var m := map.edge_point(e, L * 0.5)
		var id := map.area_id(m.x, m.z)
		if not _areas.has(id):
			continue
		var n := 0.0
		var c := Vector2i(int(m.x / 40.0), int(m.z / 40.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				n += count.get(id, {}).get(c + Vector2i(dx, dz), 0)
		n += 12.0 if map.e_rank[e] <= 1 else 0.0
		if not score.has(id):
			score[id] = []
		score[id].append([n + minf(L, 120.0) * 0.05, e, m])
	for id: String in _areas:
		var list: Array = score.get(id, [])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var taken: Array[Vector3] = []
		for it: Array in list:
			if taken.size() >= _per:
				break
			var near := false
			for t in taken:
				near = near or t.distance_to(it[2]) < 160.0
			if near:
				continue
			taken.append(it[2])
			var e: int = it[1]
			var fr := map.edge_frame(e, map.edge_length(e) * 0.12)
			var p: Vector2 = fr[0]
			var q: Vector2 = map.edge_frame(e, minf(map.edge_length(e), map.edge_length(e) * 0.12 + 45.0))[0]
			_shots.append(["%s_%d" % [id, taken.size() - 1], Vector3(p.x, 1.9, p.y), Vector3(q.x, 4.2, q.y), id])
			if taken.size() == 1:
				_shots.append(["%s_high" % id, Vector3(p.x, 15, p.y), Vector3(q.x, 5.0, q.y), id])


func _show(i: int) -> void:
	if _cells:
		_cells.free()
	_cells = Node3D.new()
	_root.add_child(_cells)
	var from: Vector3 = _shots[i][1]
	var to: Vector3 = _shots[i][2]
	if _type == "props":
		_props(_shots[i][3])
	elif _type != "":
		_lineup(_shots[i][3])
	else:
		var map := MapData.get_map()
		var c := Vector2i(int(from.x / MapData.CELL), int(from.z / MapData.CELL))
		var tris := 0
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var b := c + Vector2i(dx, dz)
				if b.x < 0 or b.y < 0 or b.x >= map.cells().x or b.y >= map.cells().y:
					continue
				var n := CityCell.generate(b, 71995)
				n.position = CityCell.origin(b)
				_cells.add_child(n)
				tris += int(n.get_meta("triangles"))
		print("%s from %s, 3x3 cells: %d triangles" % [_shots[i][0], from, tris])
		var sea := MeshBuilder.new()
		sea.tile("water", Vector2(6, 6))
		sea.quad(-2000, -2000, map.size.x + 2000, map.size.y + 2000, BlockGenerator.WATER_Y, Color.WHITE)
		_add(sea, WorldMaterials.world())
	_cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	_cam.current = true


func _props(what: String) -> void:
	var ap: GDScript = load("res://src/world/area_props.gd")
	var g := MeshBuilder.new()
	g.tile("asphalt", Vector2(4, 4))
	g.quad(-80, -60, 80, 80, -0.02, Color(0.55, 0.54, 0.54))
	_add(g, WorldMaterials.world())
	var kinds: Array = ap.TREES if what == "trees" else (Array(_stalls) if not _stalls.is_empty() else ap.STALLS)
	for k in kinds.size():
		var m := MeshBuilder.new()
		var cu := MeshBuilder.new()
		var bo := MeshBuilder.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed + k
		if what == "trees":
			ap.tree(m, cu, Vector3((k - (kinds.size() - 1) * 0.5) * 11.0, 0, 0), 1.0, kinds[k], rng)
		else:
			# a stall's customers stand on its -Z side: turn it to the camera
			var at := Vector3((k - (kinds.size() - 1) * 0.5) * 3.2, 0, 0)
			ap.stall(m, bo, cu, Transform3D(Basis(Vector3.UP, PI), at), kinds[k], rng)
			if what == "people":
				# seller and buyer where StreetLife.build_streets puts them
				var life := MeshBuilder.new()
				StreetLife._person(life, "chai_vest", Transform3D(Basis.IDENTITY, at + Vector3(0.2, 0, -0.5)), rng)
				StreetLife._person(life, "talk_f", Transform3D(Basis(Vector3.UP, PI), at + Vector3(-0.45, 0, 0.85)), rng)
				_add(life, WorldMaterials.people())
		print("%s: %d + %d triangles" % [kinds[k], m.triangle_count(), cu.triangle_count()])
		_add(m, WorldMaterials.world())
		_add(cu, WorldMaterials.cutout())
		_add(bo, StreetLife.street_material())


func _lineup(id: String) -> void:
	var ar := Areas.rules(id)
	var g := MeshBuilder.new()
	g.tile("asphalt", Vector2(4, 4))
	g.quad(-80, -60, 80, 80, -0.02, Color(0.55, 0.54, 0.54))
	_add(g, WorldMaterials.world())
	var x := -48.0
	for k in (5 if _size.is_empty() else 1):
		var bd := BlockGenerator.Building.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + k * 77
		bd.seed_v = 1000 + k * 977
		bd.style = _type
		bd.width = rng.randf_range(ar.w[0], ar.w[1])
		bd.depth = rng.randf_range(ar.d[0], ar.d[1])
		var fl: Array = ar.floors.get(_type, [2, 4])
		bd.floors = rng.randi_range(int(fl[0]), int(fl[1]))
		bd.yard = float(ar.compound.get(_type, 0.0))
		if not _size.is_empty():
			bd.width = _size[0]
			bd.depth = _size[1]
			bd.floors = int(_size[2])
			bd.yard = _size[3]
			x = -bd.width * 0.5
		bd.xf = Transform3D(Basis.IDENTITY, Vector3(x + bd.width * 0.5, 0, -bd.yard))
		x += bd.width
		var s := MeshBuilder.new()
		var d := MeshBuilder.new()
		var cu := MeshBuilder.new()
		var bo := MeshBuilder.new()
		var fr := MeshBuilder.new()
		Facades.build(bd, ar, rng, s, d, cu, bo, fr, [])
		var far := MeshBuilder.new()
		Facades.far(bd, ar, far)
		print("%s %d: %.0f x %.0f m, %d floors, shell %d detail %d cut %d boards %d, far %d triangles" % [_type, k, bd.width, bd.depth, bd.floors,
			s.triangle_count(), d.triangle_count(), cu.triangle_count(), bo.triangle_count(), far.triangle_count()])
		for part: Array in [[s, WorldMaterials.world()], [d, WorldMaterials.world()], [cu, WorldMaterials.cutout()], [bo, WorldMaterials.signs()], [fr, WorldMaterials.shops()]]:
			_add(part[0], part[1], bd.xf)


func _add(m: MeshBuilder, mat: Material, xf := Transform3D.IDENTITY) -> void:
	if m.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(mat)
	mi.transform = xf
	_cells.add_child(mi)


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 5) / 5
	if _frame >= 5 and (_frame - 5) % 5 == 0 and i < _shots.size():
		_show(i)
	if _frame >= 5 and (_frame - 5) % 5 == 4 and i < _shots.size():
		print("%s frame: %d triangles, %d draw calls" % [_shots[i][0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		get_root().get_texture().get_image().save_jpg("%s/%s.jpg" % [_out, _shots[i][0]], 0.88)
	return _frame > 5 + 5 * _shots.size()
