extends SceneTree
## Street variety review: N street-level views per district (StreetKit), each
## standing on the footpath of a different street and looking along it, with
## the game's light. One PNG per view, named district_k.png, plus the kit
## signature in the log so a reviewer can match look to rules.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       -s res://tools/art/street_views.gd -- --out=/tmp/streets [--per=4]

var _frame := 0
var _out := "/tmp/streets"
var _per := 4
var _shots: Array = []      # [name, from, to]
var _root: Node3D
var _cam: Camera3D
var _cells: Node3D


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 300.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--per="):
			_per = int(a.substr(6))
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
	_pick_streets()


## Long-enough streets of each district, spread out (fixed seed).
func _pick_streets() -> void:
	var map := MapData.get_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2611
	var by: Dictionary = {}
	for e in map.edge_count():
		if map.edge_length(e) < 60.0:
			continue
		var k := StreetKit.for_edge(map, e)
		var d: String = k.district
		if not by.has(d):
			by[d] = []
		by[d].append(e)
	for d in StreetKit.RULES.keys():
		var list: Array = by.get(d, [])
		for i in mini(_per, list.size()):
			var e: int = list[rng.randi() % list.size()]
			var L := map.edge_length(e)
			var fr := map.edge_frame(e, L * 0.3)
			var p: Vector2 = fr[0]
			var dir: Vector2 = fr[1]
			var side := Vector2(-dir.y, dir.x)
			var half: float = map.e_w[e] * 0.5
			var at := p + side * (half + 1.2)
			if not map.is_land_at(Vector3(at.x, 0, at.y)):
				at = p - side * (half + 1.2)
			var from := Vector3(at.x, 1.65, at.y)
			var ahead := p + dir * 30.0
			var to := Vector3(ahead.x, 1.2, ahead.y)
			_shots.append(["%s_%d" % [d, i], from, to])
			print("%s_%d edge %d %s" % [d, i, e, StreetKit.signature(StreetKit.for_edge(map, e))])


func _show(i: int) -> void:
	var map := MapData.get_map()
	if _cells:
		_cells.free()
	_cells = Node3D.new()
	_root.add_child(_cells)
	var from: Vector3 = _shots[i][1]
	var c := Vector2i(int(from.x / MapData.CELL), int(from.z / MapData.CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := c + Vector2i(dx, dz)
			if b.x < 0 or b.y < 0 or b.x >= map.cells().x or b.y >= map.cells().y:
				continue
			var n := CityCell.generate(b, 71995)
			n.position = CityCell.origin(b)
			_cells.add_child(n)
	var sea := MeshBuilder.new()
	sea.tile("water", Vector2(6, 6))
	sea.quad(-2000, -2000, map.size.x + 2000, map.size.y + 2000, BlockGenerator.WATER_Y, Color.WHITE)
	var sm := MeshInstance3D.new()
	sm.mesh = sea.build(WorldMaterials.world())
	_cells.add_child(sm)
	var to: Vector3 = _shots[i][2]
	_cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	_cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 5) / 8
	if _frame >= 5 and (_frame - 5) % 8 == 0 and i < _shots.size():
		_show(i)
	if _frame >= 5 and (_frame - 5) % 8 == 7 and i < _shots.size():
		get_root().get_texture().get_image().save_png("%s/%s.png" % [_out, _shots[i][0]])
	return _frame > 5 + 8 * _shots.size()
