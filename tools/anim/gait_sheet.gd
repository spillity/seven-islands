extends SceneTree
## Movement review: draws one walk or habit per row, a frame per column, or a
## row of people walking on the spot for a clip. Writes PNGs.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x900 \
##     -s res://tools/anim/gait_sheet.gd -- --out=/tmp/sheet --body=male --styles=easy,phone [--yaw=90]

var _out := "/tmp/sheet"
var _frame := 0


func _init() -> void:
	var body := "male"
	var styles := ["easy"]
	var yaw := 90.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): _out = a.substr(6)
		if a.begins_with("--body="): body = a.substr(7)
		if a.begins_with("--styles="): styles = a.substr(9).split(",")
		if a.begins_with("--yaw="): yaw = float(a.substr(6))
	DirAccess.make_dir_recursive_absolute(_out)
	_build.call_deferred(body, styles, yaw)


func _build(body: String, styles: Array, yaw: float) -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 40, 0)
	root.add_child(sun)
	var cols := 8
	for r in styles.size():
		var st: String = styles[r]
		var prop: String = Gait.idle(st).prop if Gait.IDLES.has(st) else Gait.style(st).prop
		var o := Humanoid.outfit(Humanoid.SKINS[0], Humanoid.TOPS[r % 8], Humanoid.BOTTOMS[r % 2], {"body": body, "prop": prop,
			"face": "face_f" if body.begins_with("female") else "face_m", "kurta": body.begins_with("female"), "bun": body.begins_with("female")})
		if st.begins_with("adi"):
			o = Humanoid.adi_outfit()
		var heads := Humanoid.rest_heads(body)
		for c in cols:
			var h := Humanoid.create(0, o)
			root.add_child(h)
			h.anim_tree.active = false
			h.position = Vector3((c - 3.5) * 1.25, -r * 2.1, 0)
			h.rotation_degrees.y = yaw
			var p := Gait.pose(c / float(cols), st, heads)
			for b in p:
				if b == "_pos":
					h.skeleton.set_bone_pose_position(1, heads[1] + p[b])
				else:
					h.skeleton.set_bone_pose_rotation(h.skeleton.find_bone(b), p[b])
		var g := MeshInstance3D.new()
		g.mesh = BoxMesh.new()
		(g.mesh as BoxMesh).size = Vector3(11, 0.02, 0.9)
		g.position = Vector3(0, -r * 2.1 - 0.01, 0)
		root.add_child(g)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(styles.size() * 2.1, 5.9)
	cam.position = Vector3(0, 0.95 - (styles.size() - 1) * 1.05 + 0.35, 12)
	cam.rotation_degrees.x = -2
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 5:
		get_root().get_texture().get_image().save_png(_out + ".png")
	return _frame > 5
