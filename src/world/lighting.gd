class_name Lighting
extends RefCounted
## Golden-hour light on the low preset: one sun with shadows to 40m in two
## splits, painted sky, flat warm fill, depth haze, glow, filmic tonemap,
## then the master grade.
## No SSAO, SSR, SDFGI or volumetric fog.

static func golden_hour(parent: Node, cfg: Node) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# low sun over the sea in the west
	var to_sun := Vector3(-cos(deg_to_rad(30)), sin(deg_to_rad(30)), 0.45).normalized()
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = Color(1.0, 0.74, 0.48)
	sun.light_energy = 2.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = cfg.shadow_distance
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if cfg.shadow_splits >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_fade_start = 0.8
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.5
	sun.shadow_opacity = 0.85
	parent.add_child(sun)

	# painted sky (gradient, quantised cloud streaks, sun halo), background only
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://src/art/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# flat warm-violet fill: shadows stay warm brown like the reference
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.48, 0.62)
	env.ambient_light_energy = 0.95
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.3
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.92, 0.64, 0.62)
	env.fog_light_energy = 1.0
	env.fog_depth_begin = cfg.fog_begin * 0.8
	env.fog_depth_end = cfg.far_plane
	env.fog_depth_curve = 2.2
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 0.9
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.85
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)
	add_grade(parent)
	return sun


## Master grade: one full-screen pass over the 3D view, under all UI
## (art bible, "Colour and grade").
static func add_grade(parent: Node) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Grade"
	layer.layer = -100
	var rect := ColorRect.new()
	rect.name = "GradeRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://src/art/grade.gdshader")
	rect.material = m
	layer.add_child(rect)
	parent.add_child(layer)
	return layer
