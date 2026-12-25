extends GutTest
## Problems found by playing the game live (Dec 23): each stays fixed.


func _vehicle_at(yaw: float) -> Array:
	var b := Basis(Vector3.UP, yaw)
	return [{"pos": Vector3(10, 0, 10), "side": b.x, "ahead": b.z, "half": Vector2(0.35, 1.0)}]


func test_nobody_stands_inside_a_vehicle() -> void:
	for yaw: float in [0.0, 0.7, PI * 0.5]:
		var solids := _vehicle_at(yaw)
		var b := Basis(Vector3.UP, yaw)
		var in_rear_wheel: Vector3 = solids[0].pos + b.z * 0.8 + b.x * 0.05
		var out := Crowd.out_of(in_rear_wheel, solids)
		var x := absf((out - solids[0].pos).dot(b.x))
		var z := absf((out - solids[0].pos).dot(b.z))
		assert_true(x >= 0.35 + Crowd.BODY_R - 0.001 or z >= 1.0 + Crowd.BODY_R - 0.001, "pushed clear at yaw %.1f" % yaw)
		assert_lt(out.distance_to(in_rear_wheel), 0.8, "by the nearest way")


func test_somebody_beside_a_vehicle_is_left_alone() -> void:
	var solids := _vehicle_at(0.0)
	var by := Vector3(11.0, 0, 10)
	assert_eq(Crowd.out_of(by, solids), by)
	var on_the_bridge_above := Vector3(10, 6, 10)
	assert_eq(Crowd.out_of(on_the_bridge_above, solids), on_the_bridge_above)


func test_the_marker_diamond_gets_out_of_the_cameras_way() -> void:
	assert_eq(WorldMarker.diamond_size(2.0), 0.0, "standing in the marker")
	assert_eq(WorldMarker.diamond_size(30.0), 1.0, "seen from down the street")


func test_the_race_never_crosses_the_railway() -> void:
	var tried := 0
	for seed_value in 12:
		var at := Places.random_drop(Vector3(1300, 0, 4200), 0.0, 500.0, 6, seed_value)
		var course := StoryMoments.race_course(at, 6, seed_value)
		if not course.clear:
			continue
		tried += 1
		var path := Navigator.find(MapData.get_map(), at, course.to, 6, true)
		assert_false(StoryMoments.uses_crossing(path))
		var m := StoryMoments.make("race", at, 6, seed_value)
		var run: Dictionary = m.steps[2]
		assert_gte(run.time, course.metres / 10.5 + 14.0, "time for the road, not the crow's flight")
	assert_gt(tried, 8, "almost everywhere has a course clear of the trains")


func test_a_route_over_a_crossing_is_seen() -> void:
	var l: TransitNet.Line = TransitNet.get_net().lines[0]
	var p := l.point(float(l.crossings[0].s))
	var across := PackedVector2Array([Vector2(p.x - 40, p.z), Vector2(p.x + 40, p.z)])
	assert_true(StoryMoments.uses_crossing(across))


func test_the_race_clock_waits_at_a_shut_gate() -> void:
	var r := MissionRunner.new()
	r.start({"id": "moment", "steps": [{"type": "run", "need": "any", "text": "go", "pos": Vector3(500, 0, 0), "radius": 5.0, "time": 10.0, "gate_holds_clock": true}]})
	r.gate_shut = true
	r.tick(30.0, Vector3.ZERO, "motorbike")
	assert_eq(r.state, MissionRunner.State.RUNNING)
	r.gate_shut = false
	r.tick(30.0, Vector3.ZERO, "motorbike")
	assert_eq(r.state, MissionRunner.State.FAILED)


func test_the_green_apps_rider_wears_green() -> void:
	var m := StoryMoments.make("race", Vector3(1300, 0, 4200), 6, 3)
	assert_eq(m.who, "Green Rider")
	var top: Color = SceneCast.outfit(m.who).cols[1]
	assert_gt(top.g, top.r * 1.5)


# ---- the Sonnet playthrough, 24 Dec

func test_a_man_hit_as_he_leaves_the_pool_stays_in_one_piece():
	var floor_ := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position.y = -0.5
	floor_.add_child(cs)
	add_child_autofree(floor_)
	var v := Victim.new()
	v.setup(0)
	add_child_autofree(v)
	v.retire()
	await wait_physics_frames(5)
	v.spawn(Transform3D(Basis.IDENTITY, Vector3(40, 0.05, -40)))
	v.hit(15.0, Vector3(0, 10, -45), "Chest", Vector3(40, 0, -39))
	await wait_physics_frames(8)
	var hips := v.ragdoll.bone("Hips").global_position
	for b in v.ragdoll.bones:
		assert_lt(b.global_position.distance_to(hips), 1.5, b.name)


func test_pause_menu_offers_restart_and_quit_only_in_a_mission():
	var menu := PauseMenu.new()
	menu.cfg = get_node("/root/Config")
	add_child_autofree(menu)
	assert_false(menu.ids().has("restart"))
	assert_false(menu.ids().has("leave"))
	menu.mission = "Monsoon Surge"
	assert_true(menu.ids().has("restart"))
	assert_true(menu.ids().has("leave"))
	menu.can_restart = false
	assert_false(menu.ids().has("restart"))
	assert_eq(menu.items().size(), menu.ids().size())


func test_only_deliveries_blame_a_customer():
	for m in MissionDefs.all():
		for s in m.steps:
			if s.type == "run" and m.id == "a2_extra":
				assert_false(str(s.get("late", "")).contains("customer"), s.text)
				assert_true(s.has("late"), s.text)


func test_the_bus_boards_are_blank_for_the_route_to_write_on():
	var model: Dictionary = VehicleMeshes.load_model("bus")
	for part in model.parts:
		if part.mat != "decal_dark":
			continue
		for i in int(part.v.size() / 3):
			var z := float(part.v[i * 3 + 2])
			var on_front := absf(z + 5.295) < 0.02 and absf(float(part.v[i * 3 + 1]) - 2.45) < 0.12
			assert_false(on_front, "lettering is still baked on the destination board")
			if on_front:
				return


func test_a_scene_survives_the_street_changing_under_it():
	var street := Node3D.new()
	add_child_autofree(street)
	var things: Array[MeshInstance3D] = []
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.position = Vector3(i * 2.0, 2.0, 0.0)
		street.add_child(mi)
		things.append(mi)
	var got: Array = []
	var look := func() -> void:
		got.append(await SightWalls.round(Vector3.ZERO, [street] as Array[Node], 0.000001))
	look.call()
	for mi in things:      # a cell of the city unloads while the walls are being learnt
		mi.free()
	await wait_process_frames(6)
	assert_eq(got.size(), 1)
	if got.size() == 1:
		assert_not_null(got[0])
		got[0].free()


func test_no_boarding_from_the_street_below_a_platform() -> void:
	var tr := Transit.new()
	tr.net = TransitNet.get_net()
	var l: TransitNet.Line = tr.net.lines[0]
	var fr := TransitWorld.line_frame(l, float(l.stations[2].s))
	var p: Vector3 = fr[0] + fr[2] * (TransitNet.PLATFORM_EDGE + TransitNet.PLATFORM_W + 2.0)
	assert_true(tr.platform_at(p).is_empty(), "standing on the pavement")
	p.y = TransitWorld.PLAT_Y
	assert_false(tr.platform_at(p).is_empty(), "standing on the platform")
	tr.free()


func test_a_save_made_against_a_wall_is_kept() -> void:
	# Adi's middle is about 0.3 m from a wall he leans on: that is not indoors
	var map := MapData.get_map()
	assert_false(map.in_building(Vector3(1180.3, 0, 4139.6), 0.1))
