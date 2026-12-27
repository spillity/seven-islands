extends SceneTree
## Review pictures of the guns: every one from the side, and in Adi's hands.
##   xvfb-run godot --path . --rendering-driver opengl3 -s res://tools/combat/gun_views.gd -- --out=DIR

var out := "user://gun_views"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name_: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(name_ + ".png"))


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.80, 0.68, 0.54)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.70, 0.62, 0.56)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(40), 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.5
	w.add_child(sun)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.current = true
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0
	cam.position = Vector3(5, 0, 0)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	var guns := Node3D.new()
	w.add_child(guns)
	var i := 0
	for gun: String in WeaponDefs.ORDER:
		var mi := MeshInstance3D.new()
		mi.mesh = GunMesh.get_mesh(gun)
		guns.add_child(mi)
		mi.position = Vector3(0, 0.75 - (i % 6) * 0.3, 0.75 - (i / 6) * 1.5)
		print("%-11s %d triangles" % [gun, mi.mesh.get_faces().size() / 3])
		var ball := MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		ball.mesh.radius = 0.008
		ball.mesh.height = 0.016
		mi.add_child(ball)
		ball.position = GunMesh.muzzle(gun)
		i += 1
	await _shot("side")
	guns.queue_free()
	i = 0
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40
	for gun: String in WeaponDefs.ORDER:
		var h := Humanoid.create_adi()
		w.add_child(h)
		h.position = Vector3((i % 6) * 1.25 - 3.1, 0, 0 if i < 6 else -3.0)
		h.rotation.y = deg_to_rad(-65)
		h.set_aim(GunMesh.hold(gun))
		GunMesh.attach(h, gun)
		i += 1
	cam.position = Vector3(0, 1.9, 6.2)
	cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
	for k in 40:
		await process_frame
	await _shot("held")
	for h in w.get_children():
		if h is Humanoid:
			h.rotation.y = 0.0
	cam.position = Vector3(0.7, 1.9, 3.8)
	cam.look_at(Vector3(0, 1.3, -1), Vector3.UP)
	await _shot("held_behind")
	quit()
