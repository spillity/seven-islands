extends SceneTree
## Turnaround of the painted cast: front, side and face close-up per person.
##   ... -s res://tools/art/reel/cast_show.gd -- --names=adi,friend --out=/tmp/cast.png
var _f := 0
var _out := "/tmp/cast.png"


func _init() -> void:
	var names := PackedStringArray(["adi", "friend", "cook"])
	var face := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--names="):
			names = a.substr(8).split(",")
		if a == "--face":
			face = true
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	get_root().msaa_3d = Viewport.MSAA_4X
	get_root().scaling_3d_scale = 1.0
	var sun := LaneLight.apply(root)
	sun.light_energy = 0.0 if "--shade" in OS.get_cmdline_user_args() else sun.light_energy
	var n := names.size()
	var gap := 0.42 if face else 0.95
	for i in n:
		for k in 2:
			var h := PaintedPerson.create(names[i])
			root.add_child(h)
			h.position = Vector3((i * 2 + k - n + 0.5) * gap, 0, 0)
			h.rotation.y = PI + [0.35, -1.1][k]
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.45 if face else 1.95
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.position = Vector3(0, 1.60 if face else 0.90, 5)
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	_f += 1
	if _f < 12:
		return false
	get_root().get_texture().get_image().save_png(_out)
	return true
