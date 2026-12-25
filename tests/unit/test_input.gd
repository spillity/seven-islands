extends GutTest

func test_config_parses_fallbacks():
	var cfg: Node = load("res://src/core/game_config.gd").new()
	cfg.parse_args(PackedStringArray(["--scenario=2", "--fallback=3", "--duration=60"]))
	assert_eq(cfg.scenario, 2)
	assert_eq(cfg.duration, 60.0)
	assert_eq(cfg.shadow_distance, 25.0)
	assert_eq(cfg.render_scale, 0.6)
	assert_eq(cfg.smart_npcs, 10)
	assert_eq(cfg.camera_mode, "shoulder")
	cfg.free()


func test_bot_produces_forward_walk_input():
	var p := Player.new()
	add_child_autofree(p)
	p.global_position = BotRoutes.walk_start()
	var b := Bot.new(1, 10.0)
	var inp := PlayerInput.new()
	b.step(1.0 / 30.0, inp, p, null, null)
	assert_gt(inp.move.length(), 0.5)
	assert_true(inp.sprint)


func test_pc_presets_are_sharper_than_the_phone_and_fit_the_window():
	var cfg: Node = load("res://src/core/game_config.gd").new()
	cfg.set_quality("medium")
	assert_eq(cfg.render_scale, 1.0)
	assert_gt(cfg.shadow_distance, 40.0)
	assert_eq(cfg.fit_scale(Vector2i(1920, 1080), cfg.PRESETS.medium.pixels), 1.0, "1080p is full resolution")
	assert_almost_eq(cfg.fit_scale(Vector2i(3840, 2160), cfg.PRESETS.medium.pixels), 0.5, 0.01, "4K is scaled down")
	for q in cfg.QUALITIES:
		assert_gt(cfg.PRESETS[q].fps, 30, "%s is not capped at the phone's 30 fps" % q)
	cfg.free()


func test_a_computer_gets_no_touch_buttons_unless_asked():
	var cfg: Node = load("res://src/core/game_config.gd").new()
	assert_false(cfg.is_touch())
	cfg.parse_args(PackedStringArray(["--touch"]))
	assert_true(cfg.is_touch())
	cfg.free()
	assert_false(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse"))


func test_pause_menu_pauses_and_resumes():
	var pm := PauseMenu.new()
	pm.cfg = load("res://src/core/game_config.gd").new()
	pm.cfg.set_quality("low")
	add_child_autofree(pm)
	pm.open()
	assert_true(get_tree().paused)
	assert_eq(pm.items().size(), 5)
	pm.close()
	assert_false(get_tree().paused)
	pm.cfg.free()


func test_the_gas_and_the_wheel_do_not_weaken_each_other():
	KeyBot.hold_keys("", "WD")
	Input.flush_buffered_events()
	var inp := PlayerInput.new()
	InputSetup.read_desktop(inp)
	assert_eq(inp.throttle, 1.0)
	assert_eq(inp.steer, 1.0)
	assert_lt(inp.move.length(), 1.01, "walking diagonally is no faster")
	KeyBot.hold_keys("WD", "")
	Input.flush_buffered_events()
