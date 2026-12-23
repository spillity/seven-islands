class_name TrafficShots
extends Node
## Review renders of street traffic: puts Adi on a main road in each story
## district, lets the roster traffic fill in and drive for a few seconds, and
## saves a kerb-height and a raised view per district.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -- \
##       --new-game --traffic-shots=/tmp/traffic

const SPOTS := [["fort", Vector3(1856, 0, 3652)], ["colaba", Vector3(1700, 0, 4700)],
	["girgaon", Vector3(1300, 0, 2600)], ["mill", Vector3(1500, 0, 1000)]]

var out := "/tmp/traffic"
var world: Node
var _cam: Camera3D
var _i := -1
var _t := 0.0
var _shot := 0
var _road := {}


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 400.0
	add_child(_cam)
	DirAccess.make_dir_recursive_absolute(out)


func _next() -> void:
	_i += 1
	if _i >= SPOTS.size():
		get_tree().quit()
		return
	var map := MapData.get_map()
	var target: Vector3 = SPOTS[_i][1]
	_road = {}
	for r in [40.0, 90.0, 160.0, 260.0]:
		var best := INF
		for e in map.edges_in_rect(Rect2(target.x - r, target.z - r, r * 2, r * 2)):
			if map.e_rank[e] > 1 or map.edge_length(e) < 60.0:
				continue
			var mid := map.edge_point(e, map.edge_length(e) * 0.5)
			var d := mid.distance_to(target)
			if d < best:
				best = d
				var f: Vector2 = map.edge_frame(e, map.edge_length(e) * 0.5)[1]
				_road = {"pos": mid, "dir": Vector3(f.x, 0, f.y)}
		if not _road.is_empty():
			break
	if _road.is_empty():
		_road = {"pos": target, "dir": Vector3.FORWARD}
	var p: Vector3 = _road.pos
	world.player.global_position = p + Vector3(0, 0.5, 0)
	world.traffic.hour = 11.0 if _i % 2 == 0 else 18.5
	world.traffic.focus = p
	world.traffic.view_dir = Vector3.ZERO
	for c in world.traffic.cars:
		world.traffic._spawn(c, 15.0, false)
	_t = 0.0
	_shot = 0


func _process(delta: float) -> void:
	if world == null or world.traffic == null:
		return
	if _i < 0:
		_next()
		return
	_t += delta
	var p: Vector3 = _road.pos
	var d: Vector3 = _road.dir
	var side := Vector3(-d.z, 0, d.x)
	if _shot == 0:
		_cam.global_transform = Transform3D(Basis.looking_at(d * 40.0 - side * 4.0 + Vector3(0, -0.6, 0), Vector3.UP),
			p + side * 7.0 - d * 18.0 + Vector3(0, 1.6, 0))
	else:
		_cam.global_transform = Transform3D(Basis.looking_at(d * 30.0 - side * 9.0 + Vector3(0, -9.0, 0), Vector3.UP),
			p + side * 12.0 - d * 25.0 + Vector3(0, 10.0, 0))
	_cam.current = true
	if _t > 6.0 + _shot * 1.0:
		var name := "%s_%s.png" % [SPOTS[_i][0], "kerb" if _shot == 0 else "high"]
		get_viewport().get_texture().get_image().save_png(out.path_join(name))
		_shot += 1
		if _shot >= 2:
			_next()
