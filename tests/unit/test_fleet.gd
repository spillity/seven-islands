extends GutTest
## The 50-vehicle roster: data, models, driving profiles and the traffic mix.

var floor_body: StaticBody3D


func before_each():
	floor_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 1, 3000)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	add_child_autofree(floor_body)


func test_roster_has_fifty_named_archetypes():
	var ids := VehicleRoster.ids()
	assert_eq(ids.size(), 50)
	var names := {}
	var nums := {}
	for id in ids:
		var e := VehicleRoster.entry(id)
		names[e.name] = true
		nums[int(e.num)] = true
		assert_true(e.has("dims") and e.has("share") and e.has("group") and e.has("plate"), id)
		assert_false(VehicleRoster.palette(id).is_empty(), "%s has a palette" % id)
	assert_eq(names.size(), 50, "names are unique")
	assert_eq(nums.size(), 50, "numbers 1..50 are unique")


func test_no_real_brand_names_ship():
	var banned := ["maruti", "suzuki", "honda", "hyundai", "tata", "mahindra", "toyota", "bajaj", "hero", "tvs",
		"royal enfield", "ola", "uber", "ather", "activa", "pulsar", "splendor", "innova", "fortuner", "creta",
		"nexon", "scorpio", "thar", "swift", "dzire", "wagonr", "alto", "ertiga", "best", "bmw", "mercedes", "audi"]
	for id in VehicleRoster.ids():
		var n := VehicleRoster.name_of(id).to_lower()
		for b in banned:
			assert_false((" " + n + " ").contains(" " + b + " "), "%s name '%s' has '%s'" % [id, n, b])


func test_every_archetype_has_a_model_and_drivable_ones_a_profile():
	for id in VehicleRoster.ids():
		var traffic_model: String = id
		assert_true(VehicleMeshes.has_model(traffic_model), "model for %s" % id)
		if VehicleRoster.drivable(id):
			var p := VehicleProfile.for_kind(id)
			assert_eq(p.kind, id)
			assert_true(VehicleMeshes.has_model(p.mesh), "body %s for %s" % [p.mesh, id])
	var drivable := 0
	for id in VehicleRoster.ids():
		drivable += 1 if VehicleRoster.drivable(id) else 0
	assert_eq(drivable, 44, "all but buses, carts and the container trailer can be driven")


func test_models_stay_in_budget():
	# PC LOD0 budgets from research/vehicles/top50.md section 5
	for id in VehicleRoster.ids():
		var d = VehicleMeshes.load_model(id)
		assert_not_null(d, id)
		var cap := 35000 if VehicleRoster.entry(id).dims.L > 6.0 else 25000
		assert_lt(int(d.tris), cap, "%s traffic model %d tris" % [id, d.tris])


func test_no_autos_in_south_bombay_or_the_island_city():
	for district in ["colaba", "fort", "girgaon", "mill"]:
		for h in [8.0, 13.0, 18.5, 23.0]:
			assert_eq(VehicleRoster.weight("auto", district, h), 0.0, "auto in %s at %d" % [district, h])
	assert_gt(VehicleRoster.weight("auto", "suburbs", 12.0), 0.0, "autos come with the suburbs")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 2000:
		assert_ne(VehicleRoster.pick("fort", 18.5, rng), "auto")


func test_south_bombay_mix_is_taxis_and_cars():
	var m := VehicleRoster.mix("fort", 11.0)
	var taxis: float = m.taxi + m.peeli_gilli + m.thanda_cab + m.bulao_sedan + m.bulao_xl
	assert_between(taxis, 0.18, 0.4, "kaali-peelis and cabs are a big share in Fort")
	assert_gt(m.bada_sahab, VehicleRoster.mix("girgaon", 11.0).bada_sahab, "luxury cars cluster in South Bombay")
	assert_gt(VehicleRoster.mix("girgaon", 15.0).handcart, m.handcart, "handcarts work the markets")


func test_heavy_trucks_come_out_at_night():
	assert_eq(VehicleRoster.weight("hathi", "mill", 14.0), 0.0, "no painted trucks by day")
	assert_gt(VehicleRoster.weight("hathi", "mill", 2.0), 0.0)
	assert_gt(VehicleRoster.weight("safai_truck", "girgaon", 7.0), 0.0, "garbage trucks in the morning")
	assert_eq(VehicleRoster.weight("safai_truck", "girgaon", 16.0), 0.0)
	assert_eq(VehicleRoster.weight("godi_trailer", "fort", 2.0), 0.0, "container trailers keep to the dock road")


func test_each_vehicle_drives_differently():
	var tops := {}
	for id in VehicleRoster.ids():
		if VehicleRoster.drivable(id):
			var p := VehicleProfile.for_kind(id)
			tops["%.1f_%.1f_%.0f" % [p.top_speed, p.accel, p.mass]] = id
	assert_eq(tops.size(), 44, "no two drivable profiles share speed, pull and weight")


func test_traffic_kinds_map_to_drivable_profiles():
	assert_eq(VehicleRoster.drive_kind("car"), "hatch")
	assert_eq(VehicleRoster.drive_kind("bike"), "motorbike")
	assert_eq(VehicleRoster.drive_kind("shaan"), "shaan")
	assert_eq(VehicleRoster.drive_kind("hathi"), "hathi")
	assert_eq(VehicleRoster.role("peeli_gilli"), "taxi", "small kaali-peelis run on the meter")
	assert_eq(VehicleRoster.role("bulao_sedan"), "cab", "app cabs are not hailed")


func _drive(id: String, steer: float, seconds: float) -> Vehicle:
	var v := Vehicle.create(id, 0)
	add_child_autofree(v)
	v.place(Vector3(0, 0.3, 0), Vector3(0, 0, -1))
	v.set_occupied(true)
	await wait_physics_frames(30)
	v.input.throttle = 1.0
	v.input.steer = steer
	await wait_physics_frames(int(30 * seconds))
	return v


func test_every_drivable_vehicle_settles_and_goes():
	var row: Array[Vehicle] = []
	for id in VehicleRoster.ids():
		if not VehicleRoster.drivable(id):
			continue
		var v := Vehicle.create(id, 0)
		add_child_autofree(v)
		v.place(Vector3((row.size() - 22) * 15.0, 0.3, 0), Vector3(0, 0, -1))
		v.set_occupied(true)
		row.append(v)
	await wait_physics_frames(40)
	for v in row:
		assert_true(v.is_grounded(), "%s on its wheels" % v.kind)
		assert_gt(v.global_transform.basis.y.y, 0.95, "%s upright" % v.kind)
		v.input.throttle = 1.0
	await wait_physics_frames(30 * 6)
	for i in row.size():
		var v := row[i]
		var top := v.profile.top_speed
		assert_gt(v.speed(), minf(top * 0.4, 4.0), "%s pulls away (%.1f m/s)" % [v.kind, v.speed()])
		assert_lt(v.speed(), top * 1.08, "%s stays under its top speed" % v.kind)
		assert_lt(absf(v.global_position.x - (i - 22) * 15.0), 3.0, "%s runs straight" % v.kind)


func test_heavier_vehicles_are_slower_to_pull_away():
	var bike := await _drive("naag", 0.0, 4.0)
	var truck := await _drive("hathi", 0.0, 4.0)
	assert_gt(bike.speed(), truck.speed() * 1.8, "Naag 250 leaves the Hathi behind")


func test_traffic_slots_wear_roster_vehicles_with_drivers():
	var t := RoadTraffic.new()
	add_child_autofree(t)
	t.hour = 11.0
	t.setup(16, 0, 10, 7, Vector3(1856, 0, 5252))   # Fort
	var seen := {}
	for c in t.cars:
		seen[c.kind] = true
		assert_ne(c.kind, "auto", "no autos in Fort")
		if c.body.visible:
			assert_not_null(c.driver, "%s has someone at the wheel" % c.kind)
	assert_gt(seen.size(), 6, "a mixed street, not one model (%s)" % [seen.keys()])
