extends SceneTree
## Review renders of each landmark alone on a paved lot, in the game's
## golden-hour light and grade: a three-quarter front view and a street-level
## view, both framed from the model's bounds. Also writes a contact sheet.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/art/landmark_show.gd -- --out=/tmp/lm [--only=id,id]

var _out := "/tmp/landmarks"
var _ids: Array = []
var _shots: Array = []      ## [id, view]
var _root: Node3D
var _cam: Camera3D
var _cur: Node3D
var _frame := 0


class Cfg:
	extends Node
	var shadow_distance := 120.0
	var shadow_splits := 2
	var fog_begin := 400.0
	var far_plane := 900.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--only="):
			_ids = Array(a.substr(7).split(","))
	if _ids.is_empty():
		var idx = JSON.parse_string(FileAccess.get_file_as_string(Landmarks.INDEX_JSON))
		_ids = idx.keys()
	for id in _ids:
		_shots.append([id, "three_quarter"])
		_shots.append([id, "street"])
	DirAccess.make_dir_recursive_absolute(_out)
	_root = Node3D.new()
	get_root().add_child.call_deferred(_root)
	var cfg := Cfg.new()
	_root.add_child(cfg)
	Lighting.golden_hour(_root, cfg)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 1200)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.47, 0.38)
	g.material_override = gm
	g.position.y = -0.03
	_root.add_child(g)
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 900
	_root.add_child(_cam)


func _show(id: String, view: String) -> void:
	if _cur:
		_cur.free()
	_cur = Landmarks.make_node(id, false)
	_root.add_child(_cur)
	var inf := Landmarks.info(id)
	var mn := Vector3(inf.min[0], inf.min[1], inf.min[2])
	var mx := Vector3(inf.max[0], inf.max[1], inf.max[2])
	var size := mx - mn
	var ctr := (mn + mx) * 0.5
	var r := maxf(size.x, maxf(size.y * 1.2, size.z)) * 0.5
	var from: Vector3
	var to: Vector3
	if view == "three_quarter":
		var d := r * 2.3 + 6.0
		from = ctr + Vector3(d * 0.62, r * 0.75 + 4.0, d * 0.78)
		to = ctr + Vector3(0, -size.y * 0.1, 0)
	else:
		var d := r * 1.7 + 8.0
		from = Vector3(ctr.x - d * 0.25, 1.6, mx.z + d)
		to = Vector3(ctr.x, minf(size.y * 0.42, 30.0), ctr.z)
	_cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	_cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 5) / 6
	if _frame >= 5 and (_frame - 5) % 6 == 0 and i < _shots.size():
		_show(_shots[i][0], _shots[i][1])
	if _frame >= 5 and (_frame - 5) % 6 == 5 and i < _shots.size():
		get_root().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, _shots[i][0], _shots[i][1]])
	return _frame > 5 + 6 * _shots.size()
