extends SceneTree
## Review renders for combat (research/weapons build step 2): Adi's aim
## poses with each gun, then rows of people taking scripted hits (walking,
## running, a shotgun blast, a headshot, a leg hit stumble, a downed
## writhe) photographed mid-fall and after they land.
##   xvfb-run godot --path . --rendering-driver opengl3 -s res://tools/combat/fall_views.gd -- --out=DIR

var out := "user://fall_views"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _scene() -> Node3D:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.85, 0.66, 0.5)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.55, 0.5)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-28), deg_to_rad(-40), 0)
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	w.add_child(sun)
	var f := StaticBody3D.new()
	f.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 1, 80)
	cs.shape = bs
	cs.position.y = -0.5
	f.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.45, 0.4)
	pm.material = mat
	mi.mesh = pm
	f.add_child(mi)
	w.add_child(f)
	return w


func _cam(w: Node3D, pos: Vector3, look: Vector3, fov := 50.0) -> Camera3D:
	var c := Camera3D.new()
	w.add_child(c)
	c.fov = fov
	c.global_position = pos
	c.look_at(look, Vector3.UP)
	c.current = true
	return c


func _shot(name_: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name_ + ".png"))
	print("shot ", name_)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var w := _scene()
	# --- aim poses ---
	var i := 0
	for gun in WeaponDefs.ORDER:
		var h := Humanoid.create_adi()
		w.add_child(h)
		h.position = Vector3(i * 1.6 - 2.4, 0, 0)
		h.rotation.y = deg_to_rad(-60)
		h.set_aim("aim_two" if WeaponDefs.get_def(gun).hold == "two" else "aim")
		GunMesh.attach(h, gun)
		i += 1
	for st in ["cower", "crouch", "strike"]:
		var h := Humanoid.create(i)
		w.add_child(h)
		h.position = Vector3(i * 1.6 - 2.4, 0, 0)
		h.set_state(st)
		i += 1
	var c := _cam(w, Vector3(2.5, 1.6, 6.5), Vector3(2.5, 1.0, 0))
	for k in 40:
		await process_frame
	await _shot("00_aim_poses")
	c.global_position = Vector3(-2.4 + 2.2, 1.5, -1.6)
	c.look_at(Vector3(-2.4, 1.3, 0), Vector3.UP)
	await _shot("01_aim_closeup")
	w.queue_free()
	await process_frame
	# --- falls: one row per case, cases are [label, velocity, impulse, bone, mode]
	var cases := [
		["walk_shot_front", Vector3(0, 0, 1.4), Vector3(0, 0, -30), "Chest", "fall"],
		["run_shot_back", Vector3(0, 0, 4.5), Vector3(0, 0, 25), "Chest", "fall"],
		["shotgun_close", Vector3(0, 0, 1.0), Vector3(0, 8, -75), "Chest", "fall"],
		["headshot", Vector3.ZERO, Vector3(-18, 0, 0), "Head", "fall"],
		["leg_hit_stumble", Vector3(0, 0, 1.4), Vector3(12, 0, 0), "L_UpperLeg", "stumble"],
		["side_shot", Vector3(0, 0, 1.4), Vector3(35, 0, 0), "Spine", "fall"],
	]
	w = _scene()
	var people: Array[Victim] = []
	for k in cases.size():
		var v := Victim.new()
		v.setup(k * 4 + 1)
		w.add_child(v)
		v.spawn(Transform3D(Basis(Vector3.UP, PI), Vector3(k * 2.2 - 5.5, 0.02, 0)))
		v.body.set_speed(1.4 if cases[k][1].length() < 3 else 4.5)
		people.append(v)
	c = _cam(w, Vector3(0, 2.6, 9.0), Vector3(0, 0.6, 0), 55.0)
	for k in 30:
		await physics_frame
	await _shot("10_before")
	for k in cases.size():
		var cs: Array = cases[k]
		var v := people[k]
		if cs[4] == "stumble":
			v.ragdoll.stumble(cs[2], cs[3])
		else:
			v.velocity = cs[1]
			v.hit(200.0 if cs[0] != "walk_shot_front" else 80.0, cs[2], cs[3])
	for k in 5:
		await physics_frame
	await _shot("11_impact")
	for k in 10:
		await physics_frame
	await _shot("12_falling")
	for k in 60:
		await physics_frame
	await _shot("13_landed")
	c.global_position = Vector3(-4.0, 1.4, 3.5)
	c.look_at(Vector3(-4.5, 0.2, -0.5), Vector3.UP)
	await _shot("14_landed_close")
	for v in people:
		if v.life == Victim.Life.DEAD:
			v.ragdoll.freeze()
	await _shot("15_frozen_close")
	quit()
