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
