extends SceneTree
## Review renders of damage: rows of vehicles, untouched and after a tap, a
## crash and a wreck. xvfb-run godot --path . -s tools/crash/damage_sheet.gd -- --out=DIR

const KINDS := ["taxi", "hatch", "auto", "pahadi", "scooter", "tempo"]

func _initialize() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	root.size = Vector2i(1600, 700)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.68, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.75, 0.7)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.34, 0.32)
	pm.material = gm
	ground.mesh = pm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 26
	root.add_child(cam)
	for kind: String in KINDS:
		var row: Array[MeshInstance3D] = []
		for i in 4:
			var mi := MeshInstance3D.new()
			mi.mesh = VehicleMeshes.get_mesh(VehicleProfile.for_kind(kind).mesh if kind == "scooter" else kind, 1)
			root.add_child(mi)
			mi.position = Vector3((i - 1.5) * (3.4 if kind != "scooter" else 2.0), 0, 0)
			mi.rotation.y = PI + 0.6 if kind != "scooter" else PI + 1.1
			row.append(mi)
		await process_frame
		var box := row[0].mesh.get_aabb()
		var nose := box.position.z
		var hw := box.size.x * 0.5
		var h := 0.6
		for i in range(1, 4):
			var x := row[i].global_transform
			var d := VehicleDamage.of(row[i])
			d.small = kind == "scooter"
			var sp: float = [0.0, 5.0, 12.0, 21.0][i]
			d.hit(x * Vector3(hw * 0.5, h, nose), x.basis * Vector3(0, 0, 1), sp, x.basis * Vector3(hw * 0.7 if i == 3 else 0.0, 0, 0))
			if i > 1:
				d.hit(x * Vector3(hw, h + 0.1, 0.3), x.basis * Vector3(-1, 0, 0), sp * 0.8)
			if i == 3:
				d.hit(x * Vector3(hw * 0.4, h, nose), x.basis * Vector3(0, 0, 1), 19.0)
				d.hit(x * Vector3(0, 1.3, nose * 0.35), x.basis * Vector3(0, -0.5, 0.5), 12.0)
		var far := (13.5 if box.size.z < 4.6 else 16.0) if kind != "scooter" else 8.0
		cam.position = Vector3(0, 3.2, far)
		cam.look_at(Vector3(0, 0.7, 0))
		for i in 25:
			await process_frame
		root.get_texture().get_image().save_png("%s/damage_%s.png" % [out, kind])
		for mi in row:
			mi.queue_free()
	quit()
