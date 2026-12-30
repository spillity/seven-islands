extends SceneTree
## Renders the lane from the reel's own camera for side-by-side checks.
##   xvfb-run -a -s "-screen 0 1200x2400x24" godot --path . --rendering-driver opengl3 \
##       --resolution 720x1404 -s res://tools/art/reel/reel_shot.gd -- --out=/tmp/reel.png [--t=1.0]

var _f := 0
var _out := "/tmp/reel.png"
var _wait := 14


func _init() -> void:
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	get_root().msaa_3d = Viewport.MSAA_4X
	get_root().scaling_3d_scale = 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	LaneLight.apply(root)
	root.add_child(ReelLane.new())
	var cam := ReelLane.reel_camera()
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	_f += 1
	if _f < _wait:
		return false
	get_root().get_texture().get_image().save_png(_out)
	print("draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	return true
