extends SceneTree
## Review renders of the landmarks in place on the real-street map: the city
## cells round each one, the LandmarkLayer (near nodes, the sea-front
## modules and skyline stand-ins) and the game's light at the game's far
## plane. Two shots per landmark (street level from its front, and high),
## plus skyline views.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/art/landmark_views.gd -- --out=/tmp/lmv [--only=id,id] [--skyline]

const SKYLINE := {
	"skyline_sea_link": [Vector3(620, 3.0, 300), Vector3(880, 40, -1450)],
	"skyline_island": [Vector3(1990, 4.0, 4365), Vector3(3600, 25, 5300)],
	"skyline_fort_from_oval": [Vector3(1674, 1.7, 4080), Vector3(1900, 30, 3330)],
	"skyline_marine_drive": [Vector3(1330, 1.7, 3700), Vector3(1380, 10, 3100)],
}

var _frame := 0
var _out := "/tmp/landmark_views"
var _shots: Array = []      ## [name, from, to]
var _root: Node3D
var _cam: Camera3D
var _cells: Node3D
var _layer: LandmarkLayer
var _have := {}


class Cfg:
	extends Node
	var shadow_distance := 60.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 250.0


func _init() -> void:
	var only: Array = []
	var skyline := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
		if a == "--skyline":
			skyline = true
	for s in Landmarks.placed():
		if s.placement != "map" or (not only.is_empty() and not only.has(s.id)):
			continue
		var inf := Landmarks.info(s.id)
		var xf := Transform3D(Basis(Vector3.UP, float(s.yaw)), s.pos)
		var mn := Vector3(inf.min[0], inf.min[1], inf.min[2])
		var mx := Vector3(inf.max[0], inf.max[1], inf.max[2])
		var size := mx - mn
		var r := maxf(size.x, size.z) * 0.5
		var h := minf(size.y, 70.0)
		var ctr := xf * Vector3((mn.x + mx.x) * 0.5, 0, (mn.z + mx.z) * 0.5)
		var d := maxf(r * 1.1, h * 1.1) + 14.0
		var front := xf * Vector3((mn.x + mx.x) * 0.5 - d * 0.2, 3.5, mx.z + d * 0.55)
		# stand on the street in front, so no generated block is in the way
		var rd := MapData.get_map().nearest_road(front, 80.0)
		if not rd.is_empty():
			front = Vector3(rd.pos.x, 3.5, rd.pos.z)
		_shots.append([s.id + "_street", front, ctr + Vector3(0, h * 0.4, 0)])
		var high := xf * Vector3((mn.x + mx.x) * 0.5 + d * 0.9, h + 30.0, mx.z + d * 1.1)
		_shots.append([s.id + "_high", high, ctr + Vector3(0, h * 0.2, 0)])
	if skyline or not only.is_empty() and only.has("skyline"):
		for k in SKYLINE:
			_shots.append([k, SKYLINE[k][0], SKYLINE[k][1]])
	DirAccess.make_dir_recursive_absolute(_out)
	_root = Node3D.new()
	get_root().add_child.call_deferred(_root)
	var cfg := Cfg.new()
	_root.add_child(cfg)
	Lighting.golden_hour(_root, cfg)
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = cfg.far_plane
	_root.add_child(_cam)
	_cells = Node3D.new()
	_root.add_child(_cells)
	var map := MapData.get_map()
	var sea := MeshBuilder.new()
	sea.tile("water", Vector2(6, 6))
	sea.quad(-3000, -3000, map.size.x + 3000, map.size.y + 3000, BlockGenerator.WATER_Y, Color.WHITE)
	var sm := MeshInstance3D.new()
	sm.mesh = sea.build(WorldMaterials.world())
	_root.add_child(sm)
	_layer = LandmarkLayer.new()
	_layer.month = 12
	_layer.camera = _cam
	_root.add_child(_layer)


func _show(i: int) -> void:
	var from: Vector3 = _shots[i][1]
	var to: Vector3 = _shots[i][2]
	var map := MapData.get_map()
	var c := Vector2i(int(from.x / MapData.CELL), int(from.z / MapData.CELL))
	var t := Vector2i(int(to.x / MapData.CELL), int(to.z / MapData.CELL))
	var want := {}
	for cc in [c, t if from.distance_to(to) < 300 else c]:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var b: Vector2i = cc + Vector2i(dx, dz)
				if b.x >= 0 and b.y >= 0 and b.x < map.cells().x and b.y < map.cells().y:
					want[b] = true
	for b in _have.keys():
		if not want.has(b):
			_have[b].free()
			_have.erase(b)
	for b in want:
		if not _have.has(b):
			var n := CityCell.generate(b, 71995)
			n.position = CityCell.origin(b)
			_cells.add_child(n)
			_have[b] = n
	_layer.update_focus(from)
	_cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	_cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 5) / 8
	if _frame >= 5 and (_frame - 5) % 8 == 0 and i < _shots.size():
		_show(i)
	if _frame >= 5 and (_frame - 5) % 8 == 7 and i < _shots.size():
		get_root().get_texture().get_image().save_png("%s/%s.png" % [_out, _shots[i][0]])
		print("%s: %d near, %d skyline" % [_shots[i][0], _layer.loaded_ids().size(), _layer.proxy_count()])
	return _frame > 5 + 8 * _shots.size()
