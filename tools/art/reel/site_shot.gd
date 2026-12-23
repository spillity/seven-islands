extends SceneTree
## Renders the reel lane where it stands in the map, with the city round it.
##   ... -s res://tools/art/reel/site_shot.gd -- --out=/tmp/site [--only=reel,street]
## Views: [eye, look at, fov], lane space; "reel" is the reel's own camera.

const VIEWS := {
	"reel": [],
	"street": [Vector3(4, 1.9, 13), Vector3(0, 2.6, -8), 60.0],
	"walk": [Vector3(3.2, 1.8, -1.5), Vector3(-2, 2.6, -14), 60.0],
	"back": [Vector3(2, 1.8, -22), Vector3(0, 2.2, 0), 60.0],
	"high": [Vector3(-34, 40, 40), Vector3(4, 0, -22), 50.0],
	"far": [Vector3(6, 1.8, 40), Vector3(4, 2, 0), 60.0],
}

var _f := 7
var _out := "/tmp/site"
var _names: Array = VIEWS.keys()
var _root := Node3D.new()
var _cam: Camera3D
var _site: ReelSite


class Cfg:
	extends Node
	var shadow_distance := 60.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 300.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--only="):
			_names = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().add_child.call_deferred(_root)
	get_root().msaa_3d = Viewport.MSAA_4X
	var sun := Lighting.golden_hour(_root, Cfg.new())
	var c := Vector2i((Vector2(ReelSite.ORIGIN.x, ReelSite.ORIGIN.z) / MapData.CELL).floor())
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var cell := CityCell.generate(c + Vector2i(dx, dz), 71995)
			cell.position = CityCell.origin(c + Vector2i(dx, dz))
			_root.add_child(cell)
	_site = ReelSite.new()
	_root.add_child(_site)
	_site.use_light(sun, (_root.get_node("WorldEnvironment") as WorldEnvironment).environment, (_root.get_node("Grade/GradeRect") as ColorRect).material)


func _process(_d: float) -> bool:
	_f += 1
	var i := _f / 8 - 1
	if i >= _names.size():
		return true
	if _f % 8 == 0:
		if _cam:
			_cam.queue_free()
		var v: Array = VIEWS[_names[i]]
		_cam = ReelLane.reel_camera() if v.is_empty() else Camera3D.new()
		_root.add_child(_cam)
		if v.is_empty():
			_cam.transform = ReelSite.site_transform() * _cam.transform
		else:
			_cam.fov = v[2]
			_cam.look_at_from_position(ReelSite.site_transform() * (v[0] as Vector3), ReelSite.site_transform() * (v[1] as Vector3))
			_cam.far = 300.0
		_cam.current = true
		_site.update_focus(_cam.global_position)
	if _f % 8 == 7:
		get_root().get_texture().get_image().save_png("%s/%s.png" % [_out, _names[i]])
		print("%s draws %d tris %d" % [_names[i], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	return false
