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
