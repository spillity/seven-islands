extends GutTest
## Crash physics and damage: momentum, spin, dents, falling bikes.

func before_each():
	var pad := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 2, 3000)
	cs.shape = box
	cs.position.y = -1.0
	pad.add_child(cs)
	add_child_autofree(pad)


func _on(kind: String, at := Vector3.ZERO, way := Vector3.FORWARD) -> Vehicle:
	var v := Vehicle.create(kind)
	add_child_autofree(v)
	v.place(at + Vector3(0, 0.3, 0), way)
	v.set_occupied(true)
	return v


func _wall(z: float) -> void:
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 4, 1)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(0, 2, z - 0.5)
	add_child_autofree(wall)


func test_exchange_keeps_momentum_and_spins_an_off_centre_hit():
	var box := Vector3(1.6, 1, 4)
	var res := CrashMath.exchange(1000, CrashMath.yaw_inertia(1000, box), Vector3(0, 0, -15), 0.0, Vector3(0, 0, -2),
		1500, CrashMath.yaw_inertia(1500, box), Vector3.ZERO, 0.0, Vector3(0.6, 0, 2), Vector3(0, 0, 1))
	var p: Vector3 = res[0] * 1000.0 + res[2] * 1500.0
	assert_almost_eq(p.z, -15000.0, 1.0, "momentum kept")
	assert_lt(res[2].z, -4.0, "the car in front is shoved on")
	assert_gt(res[2].z, -15.0)
	assert_gt(absf(res[3]), 0.5, "and spins")
	assert_eq(res[1], 0.0, "a square hit does not spin the one behind")
	var apart := CrashMath.exchange(1000, 900, Vector3(0, 0, 5), 0.0, Vector3.ZERO, 1000, 900, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3(0, 0, 1))
	assert_eq(apart[0], Vector3(0, 0, 5), "moving apart: nothing happens")


func test_a_truck_shoves_a_hatchback_further_than_the_other_way_round():
	var gone := []
	var x := 0.0
	for pair: Array in [["hathi", "hatch"], ["hatch", "hathi"]]:
		var parked := _on(pair[1], Vector3(x, 0, -14))
		parked.set_occupied(false)
		var v := _on(pair[0], Vector3(x, 0, 0))
		await wait_physics_frames(45)
		assert_true(parked.freeze, "parked")
		var was := parked.global_position
		v.linear_velocity = Vector3(0, 0, -12)
		await wait_physics_frames(75)
		gone.append(was.distance_to(parked.global_position))
		assert_gt(parked.global_transform.basis.y.y, 0.8, "still on its wheels")
		assert_not_null(VehicleDamage.existing(parked.body_mesh), "dented")
		x += 60.0
	assert_gt(gone[0], gone[1] * 2.0, "%.1f m against %.1f m" % gone)


func test_hard_hits_do_more_damage_and_an_untouched_car_has_none():
	_wall(-14)
	var row: Array[Vehicle] = []
	for i in 3:
		row.append(_on("taxi", Vector3(i * 12.0, 0, 0)))
	await wait_physics_frames(30)
	assert_null(VehicleDamage.existing(row[0].body_mesh))
	assert_eq(row[0].body_mesh.get_surface_override_material(0), null, "draws with the shared paint")
	for i in 2:
		row[i].linear_velocity = Vector3(0, 0, [-7.0, -18.0][i])
	await wait_physics_frames(150)
	var a := VehicleDamage.existing(row[0].body_mesh)
	var b := VehicleDamage.existing(row[1].body_mesh)
	assert_not_null(a)
	assert_not_null(b)
	assert_null(VehicleDamage.existing(row[2].body_mesh), "nobody touched this one")
	if a and b:
		gut.p("health after 25 km/h: %.0f, after 65 km/h: %.0f" % [a.health, b.health])
		assert_gt(a.health, 85.0)
		assert_between(b.health, 20.0, 75.0)
		assert_lt(row[1].power(), 1.01)
		var d := b.dents[0]
		assert_lt(d.z, -1.0, "the nose took it")
		assert_gt(b.pushes[0].z, 0.2, "pushed back toward the cabin")
	row[1].repair()
	assert_null(VehicleDamage.existing(row[1].body_mesh), "repaired")


func test_a_wreck_still_drives():
	var v := _on("hatch")
	await wait_physics_frames(30)
	for i in 12:
		v.mark(v.global_position + Vector3(0, 0.5, -1.8), Vector3.BACK, 20.0)
	assert_eq(VehicleDamage.of(v.body_mesh).health, 0.0)
	assert_lte(VehicleDamage.of(v.body_mesh).dents.size(), VehicleDamage.MAX_DENTS)
	v.input.throttle = 1.0
	await wait_physics_frames(150)
	assert_gt(v.speed() * 3.6, 25.0, "limps, does not strand a mission")


func test_a_knocked_bike_lies_down_until_someone_gets_on():
	var bike := _on("scooter", Vector3(0, 0, -12), Vector3.RIGHT)
	bike.set_occupied(false)
	var car := _on("hatch")
	await wait_physics_frames(45)
	car.linear_velocity = Vector3(0, 0, -11)
	await wait_physics_frames(150)
	assert_true(bike.fallen, "over it goes")
	assert_lt(bike.global_transform.basis.y.y, 0.5, "on its side")
	assert_true(bike.freeze, "and lies still")
	assert_between(bike.global_position.y, -0.3, 1.2)
	bike.set_occupied(true)
	await wait_physics_frames(30)
	assert_gt(bike.global_transform.basis.y.y, 0.95, "picked up")
	bike.input.throttle = 1.0
	await wait_physics_frames(60)
	assert_gt(bike.speed(), 3.0, "and rides")


func test_finer_body_has_no_long_edges_and_the_same_surface():
	var m := VehicleMeshes.get_mesh("hatch", 0)
	var a := m.surface_get_arrays(0)
	var t := Time.get_ticks_msec()
	var f := VehicleDamage.finer(a)
	gut.p("finer: %d -> %d vertices in %d ms" % [a[0].size(), f[0].size(), Time.get_ticks_msec() - t])
	assert_almost_eq(_area(f), _area(a), 0.01 * _area(a))
	var worst := 0.0
	var idx: PackedInt32Array = f[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		worst = maxf(worst, f[0][idx[i]].distance_to(f[0][idx[i + 1]]))
	assert_lt(worst, VehicleDamage.EDGE + 0.01)
	assert_lt(f[0].size(), 40000)


func _area(a: Array) -> float:
	var s := 0.0
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		s += (a[0][idx[i + 1]] - a[0][idx[i]]).cross(a[0][idx[i + 2]] - a[0][idx[i]]).length() * 0.5
	return s


func test_ramming_side_on_slides_the_car_it_hits():
	var hit := _on("hatch", Vector3(0, 0, -14), Vector3.RIGHT)
	var ram := _on("pahadi")
	await wait_physics_frames(30)
	ram.linear_velocity = Vector3(0, 0, -14)
	var was := hit.global_position
	await wait_physics_frames(60)
	assert_gt(was.distance_to(hit.global_position), 2.0, "shoved sideways")
	assert_not_null(VehicleDamage.existing(hit.body_mesh))
	assert_not_null(VehicleDamage.existing(ram.body_mesh))


## A car on rails, swapped for a loose one at the moment it is hit (what
## Crashes does with traffic).
func test_a_car_on_rails_comes_loose_and_nobody_somersaults():
	var kinds := [["taxi", "hatch", 17.0, 0.5], ["pahadi", "taxi", 20.0, 0.0], ["hatch", "auto", 15.0, -0.5], ["tempo", "shaan", 14.0, 0.8]]
	for row: Array in kinds:
		var rail := AnimatableBody3D.new()
		rail.collision_layer = 2
		rail.collision_mask = 0
		var size := VehicleMeshes.size_of(row[1])
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		rail.add_child(cs)
		rail.position = Vector3(0, 0, -16)
		add_child_autofree(rail)
		var v := _on(row[0], Vector3(row[3], 0, 0))
		var loose := []
		v.stand_in = func(_me: Vehicle, other: Node, _c: float) -> Vehicle:
			var o := Vehicle.create(row[1])
			add_child_autofree(o)
			o.global_transform = Transform3D(Basis.IDENTITY, other.global_position + Vector3(0, o.ride_height(), 0))
			other.position.y = -500
			loose.append(o)
			return o
		await wait_physics_frames(20)
		v.linear_velocity = Vector3(0, 0, -float(row[2]))
		var tilt := 1.0
		var tilt_o := 1.0
		var back := 0.0
		for i in 75:
			await wait_physics_frames(1)
			tilt = minf(tilt, v.global_transform.basis.y.y)
			back = maxf(back, v.linear_velocity.z)
			if not loose.is_empty():
				tilt_o = minf(tilt_o, loose[0].global_transform.basis.y.y)
		assert_eq(loose.size(), 1, "%s into %s: knocked loose once" % [row[0], row[1]])
		assert_gt(tilt, 0.85, "%s stays on its wheels" % row[0])
		assert_gt(tilt_o, 0.7 if row[1] != "auto" else -1.0, "%s too" % row[1])
		assert_lt(back, 3.0, "%s does not bounce back" % row[0])
		v.global_position.x += 200.0
		loose[0].global_position.x -= 200.0


class Street extends Node3D:
	var combat: Combat


## A rider knocked off a bike in traffic lands in the road, dressed as before.
func test_a_rider_thrown_off_keeps_their_clothes():
	var street := Street.new()
	add_child_autofree(street)
	street.combat = Combat.new()
	street.combat.world = street
	street.combat.process_mode = Node.PROCESS_MODE_DISABLED
	street.add_child(street.combat)
	var body := Victim.new()
	body.setup(0)
	street.combat.add_child(body)
	body.retire()
	street.combat.pool.append(body)
	var crashes := Crashes.new()
	crashes.world = street
	autofree(crashes)
	var w := Crashes.Wreck.new()
	w.v = _on("scooter")
	w.driver = Humanoid.create(10)
	w.v.add_child(w.driver)
	var look: Dictionary = w.driver.outfit_worn.duplicate()
	crashes._put_out(w, true, Vector3(2, 3, 0), 5.0)
	assert_null(w.driver, "nobody left on the bike")
	assert_true(body.in_use, "they are in the road")
	assert_eq(body.body.outfit_worn, look, "in the same clothes")
