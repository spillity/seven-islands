extends SceneTree
## Art review renders: people and vehicles lined up under the game's own
## golden-hour light and grade. Writes PNGs for review.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/art/showcase.gd -- --out=/tmp/showcase

var _frame := 0
var _out := "/tmp/showcase"
var _cams: Array[Transform3D] = []
var _cam: Camera3D
var _people: Array = []


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 250.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	if "--no-lod" in OS.get_cmdline_user_args():
		get_root().mesh_lod_threshold = 0.0
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	var cfg := Cfg.new()
	root.add_child(cfg)
	Lighting.golden_hour(root, cfg)
	var g := MeshBuilder.new()
	g.tile("paving", Vector2(2, 2))
	g.quad(-20, -20, 20, 20, 0.0, Palette.FOOTPATH)
	var gm := MeshInstance3D.new()
	gm.mesh = g.build(WorldMaterials.world())
	root.add_child(gm)
	# a wall behind them
	var w := MeshBuilder.new()
	w.tile("wall_1", Vector2(3.6, 3.2), Vector2(9, 0), false, true, "side_0")
	w.box(Vector3(0, 4.8, -4), Vector3(18, 9.6, 1), Palette.WALLS[0], Basis.IDENTITY, true)
	var wm := MeshInstance3D.new()
	wm.mesh = w.build(WorldMaterials.world())
	root.add_child(wm)
	var people: Array = [Humanoid.create_adi(), Humanoid.create(0, Humanoid.friend_outfit())]
	for giver in ["Aai", "Pandu-kaka", "Tanvi", "Bhau", "ZipZap"]:
		people.append(Humanoid.create(0, Humanoid.giver_outfit(giver)))
	for v in 4:
		people.append(Humanoid.create(v))
	for i in people.size():
		var h: Humanoid = people[i]
		root.add_child(h)
		h.position = Vector3(-5.5 + i * 0.85, 0, 0)
		h.rotation.y = PI   # face the camera (+Z)
	# background crowd bodies (MultiMesh, vertex-shader walk), one of each build
	for k in Crowd.BODIES.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = Crowd.build_mesh(Crowd.BODIES[k], Wardrobe.of(Crowd.BODIES[k])[0].id)
		mm.instance_count = 2
		for j in 2:
			mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, PI), Vector3(-5.0 + (k * 2 + j) * 0.75, 0, 5.6)))
			mm.set_instance_color(j, Color.WHITE)
			mm.set_instance_custom_data(j, Color(0.3 * j, 33.0 * j, (k + j * 3) % 8 + 8 * ((k * 3 + j) % 8), 1.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		root.add_child(mmi)
	# street people: twelve variants, each with its own build, clothes and habit
	for v in 12:
		var h := Humanoid.create(v)
		root.add_child(h)
		h.position = Vector3(-5.2 + v * 0.8, 0, 3.6)
		h.rotation.y = PI + (0.4 if v % 3 == 0 else -0.25 if v % 3 == 1 else 0.0)
	var kinds := ["taxi", "car", "auto", "tempo_body", "scooter_body", "bike", "bus"]
	for i in kinds.size():
		var mi := MeshInstance3D.new()
		mi.mesh = VehicleMeshes.get_mesh(kinds[i], i)
		mi.position = Vector3(-9 + i * 3.2, 0, 8) if kinds[i] != "bus" else Vector3(4, 0, 1)
		mi.rotation.y = 2.5
		root.add_child(mi)
	_cam = Camera3D.new()
	_cam.fov = 40
	root.add_child(_cam)
	_cams = [
		_look(Vector3(-1.0, 1.2, 7.5), Vector3(-1.0, 1.0, 0)),
		_look(Vector3(-4.6, 1.6, 2.0), Vector3(-4.6, 1.45, 0)),
		_look(Vector3(-2, 3.5, 17.0), Vector3(-2, 0.8, 8)),
		_look(Vector3(3.5, 1.3, 3.0), Vector3(0.5, 1.0, 0)),
		_look(Vector3(-0.4, 1.7, 11.6), Vector3(-2.6, 0.8, 8.0)),   # auto close-up
	]
	_people = people
	# pose line-up: Adi riding, driving, sitting, waving, talking
	var poses := ["ride", "drive", "sit", "wave", "talk"]
	for i in poses.size():
		var a := Humanoid.create_adi() if i % 2 == 0 else Humanoid.create(0, Humanoid.friend_outfit())
		root.add_child(a)
		a.position = Vector3(-14.0 + i * 1.3, 0.45 if poses[i] in ["ride", "drive", "sit"] else 0.0, 3.0)
		a.rotation.y = PI * 0.8
		a.set_state(poses[i])
	_cams.append(_look(Vector3(-11.4, 1.3, 7.5), Vector3(-11.4, 0.9, 3.0)))
	# Adi in every drivable vehicle, placed the way Player does it
	var rides := ["scooter", "motorbike", "auto", "taxi", "police_jeep"]
	var ride_pose := {"scooter": "ride", "motorbike": "ride_bike", "auto": "ride"}
	for i in rides.size():
		var prof: VehicleProfile = load("res://data/vehicles/%s.tres" % rides[i])
		var rh := float(Vehicle.RIDE_HEIGHT.get(rides[i], 0.2))
		var v := Node3D.new()   # the rigid body's origin, riding above the road
		v.position = Vector3(-14.0 + [0.0, 2.2, 5.0, 9.5, 14.5][i], rh, -6.0 if i < 2 else 13.0)
		v.rotation.y = -PI * 0.6
		root.add_child(v)
		var shell := MeshInstance3D.new()
		shell.mesh = VehicleMeshes.get_mesh(prof.mesh, 0)
		shell.position.y = -rh
		v.add_child(shell)
		if not prof.mesh_has_wheels:
			for ax in prof.axles:
				for side: float in ([0.0] if prof.two_wheeler else [-1.0, 1.0]):
					var wh := MeshInstance3D.new()
					wh.mesh = VehicleMeshes.get_mesh(VehicleMeshes.wheel_kind(rides[i]))
					wh.scale = Vector3(0.12 if prof.two_wheeler else 0.22, prof.wheel_r, prof.wheel_r)
					wh.position = Vector3(ax.x * side, prof.wheel_r - rh, ax.y)
					v.add_child(wh)
		var a := Humanoid.create_adi()
		v.add_child(a)
		a.position = prof.seat - Vector3(0, a.seat_height(), 0)
		a.set_state(ride_pose.get(rides[i], "drive"))
	_cams.append(_look(Vector3(-12.9, 1.4, -2.2), Vector3(-12.9, 0.7, -6.0)))
	_cams.append(_look(Vector3(-1.5, 2.6, 19.5), Vector3(-2.5, 0.9, 13.0)))   # auto, taxi, jeep with Adi
	_cams.append(_look(Vector3(-7.0, 1.5, 16.5), Vector3(-9.0, 1.0, 13.0)))   # Adi driving the auto
	_cams.append(_look(Vector3(-0.8, 1.3, 7.6), Vector3(-0.8, 0.9, 5.6)))   # crowd bodies
	_cams.append(_look(Vector3(-0.8, 1.3, 7.4), Vector3(-0.8, 0.95, 4.4)))   # street people
	# close-ups for skin, hair and cloth review
	_cams.append(_look(Vector3(-5.45, 1.62, 0.95), Vector3(-5.5, 1.58, 0)))    # Adi's face
	_cams.append(_look(Vector3(-6.2, 1.8, -0.8), Vector3(-5.5, 1.55, 0)))      # Adi's hair from behind
	_cams.append(_look(Vector3(-4.6, 1.5, 0.9), Vector3(-4.65, 1.47, 0)))      # friend's face
	_cams.append(_look(Vector3(-2.1, 1.45, 3.2), Vector3(-2.1, 1.25, 0)))      # mission givers


func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from, Vector3.UP), from)


func _process(_d: float) -> bool:
	_frame += 1
	# the last four walk on the spot so the joints can be checked mid-stride
	for i in range(7, _people.size()):
		_people[i].set_speed(1.4)
	var i := (_frame - 10) / 6
	if _frame >= 10 and (_frame - 10) % 6 == 0 and i < _cams.size():
		_cam.global_transform = _cams[i]
		_cam.current = true
	if _frame >= 10 and (_frame - 10) % 6 == 5 and i < _cams.size():
		get_root().get_texture().get_image().save_png("%s/show_%d.png" % [_out, i])
	return _frame > 10 + 6 * _cams.size()
