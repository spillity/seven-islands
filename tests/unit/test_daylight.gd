extends GutTest
## Afternoon and dusk: the clock, what missions ask for, and rain over both.


func test_the_clock_goes_round_without_a_jump() -> void:
	var length := Daylight.AFTERNOON + Daylight.DUSK + 2.0 * Daylight.TURN
	assert_eq(Daylight.share_at(10.0), 1.0)
	assert_eq(Daylight.share_at(Daylight.AFTERNOON + Daylight.TURN + 5.0), 0.0)
	var was := Daylight.share_at(0.0)
	for i in int(length) * 2:
		var now := Daylight.share_at(float(i))
		assert_lt(absf(now - was), 0.03)
		was = now


func test_a_mission_gets_its_light_and_the_clock_waits() -> void:
	var d := Daylight.new()
	d.ask("dusk", true)
	assert_eq(d.share, 0.0)
	d.tick(100.0)
	assert_eq(d.clock, 0.0)
	d.ask("")
	for i in 60:
		d.tick(1.0)
	assert_eq(d.share, 1.0, "back to the afternoon")


func test_missions_only_ask_for_light_there_is() -> void:
	var dusk := 0
	for m in MissionDefs.all():
		assert_has(["", "day", "dusk"], m.get("light", ""), m.id)
		dusk += int(m.get("light", "") == "dusk")
	assert_between(dusk, 8, 16)


func _city() -> Array:
	var root := Node3D.new()
	add_child_autofree(root)
	var sun := LaneLight.apply(root)
	var w := Weather.new()
	root.add_child(w)
	var env := (root.get_node("WorldEnvironment") as WorldEnvironment).environment
	w.setup(env, sun, 6)
	return [w, env, sun]


func test_dusk_is_exactly_the_painted_one() -> void:
	var c := _city()
	c[0].light.ask("dusk", true)
	c[0]._process(0.03)
	assert_almost_eq(c[2].light_energy, float(LaneLight.SUN.light_energy), 0.001)
	assert_true((c[1].ambient_light_color as Color).is_equal_approx(LaneLight.ENV.ambient_light_color))
	assert_almost_eq(c[1].adjustment_contrast, float(LaneLight.ENV.adjustment_contrast), 0.001)


func test_rain_darkens_the_afternoon_too() -> void:
	var c := _city()
	c[0].light.ask("day", true)
	c[0]._process(0.03)
	assert_almost_eq(c[2].light_energy, float(Daylight.SUN.light_energy), 0.001)
	assert_gt((c[1].sky.sky_material as ShaderMaterial).get_shader_parameter("day"), 0.99)
	c[0].ask({"rain": 1.0}, true)
	c[0]._process(0.03)
	assert_almost_eq(c[2].light_energy, Weather.SUN_WET, 0.01)
	assert_almost_eq(float((c[1].sky.sky_material as ShaderMaterial).get_shader_parameter("day")), 0.0, 0.01)
