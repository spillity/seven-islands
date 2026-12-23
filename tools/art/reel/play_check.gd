extends SceneTree
## Runs the real game with Adi walked into the painted lane and saves frames:
##   ... -s res://tools/art/reel/play_check.gd -- --new-game --out=/tmp/play
## --stop=N does one stop only; --no-lane hides the lane to show what it costs.
## Prints draws, triangles and any missing piece. Never touches the story.

const STOPS := [Vector3(5, 0.4, 20), Vector3(3.5, 0.4, 1.5), Vector3(1.5, 0.4, -9.5)]
const YAWS := [0.1, 0.35, 0.0]

var _out := "/tmp/play"
var _f := 0
var _i := -1
var _last := STOPS.size() - 1
var _w: Node
var _all := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--stop="):
			_i = int(a.substr(7)) - 1
			_last = _i + 1
	DirAccess.make_dir_recursive_absolute(_out)
	change_scene_to_file.call_deferred("res://scenes/game.tscn")


func _process(_d: float) -> bool:
	_all += 1
	if _all > 900:
		print("gave up: the game never started")
		return true
	if _w == null:
		_w = current_scene
		return false
	if _w.get("player") == null or _w.get("cam") == null or _w.get("reel_site") == null:
		return false
	_f += 1
	if OS.get_cmdline_user_args().has("--no-lane") and _w.reel_site.lane != null:
		_w.reel_site.lane.visible = false
	if _f % 24 == 6:
		_i += 1
		if _i > _last:
			return true
		var t := ReelSite.site_transform()
		_w._teleport(t * (STOPS[_i] as Vector3))
		_w.cam.yaw = ReelSite.YAW + YAWS[_i]
		_w.cam.snap()
	if _f > 24 and _f % 24 == 5:
		get_root().get_texture().get_image().save_png("%s/%d.png" % [_out, _i])
		var p: Vector3 = ReelSite.site_transform().affine_inverse() * _w.player.global_position
		print("stop %d at %s draws %d tris %d lane %s" % [_i, p, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), _w.reel_site.lane != null])
	return false
