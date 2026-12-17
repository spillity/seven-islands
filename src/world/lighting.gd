class_name Lighting
extends RefCounted
## Golden-hour light on the low preset: one sun with shadows to 40m in two
## splits, sky ambient, depth fog from 120m, light glow, filmic tonemap.
## No SSAO, SSR, SDFGI or volumetric fog.

static func golden_hour(parent: Node, cfg: Node) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# low sun over the sea in the west
	var to_sun := Vector3(-cos(deg_to_rad(20)), sin(deg_to_rad(20)), 0.35).normalized()
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = cfg.shadow_distance
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if cfg.shadow_splits >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_fade_start = 0.8
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.5
	sun.shadow_opacity = 0.85
	parent.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.42, 0.62)
	sky_mat.sky_horizon_color = Color(0.98, 0.66, 0.46)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.85, 0.6, 0.45)
	sky_mat.ground_bottom_color = Color(0.35, 0.28, 0.24)
	sky_mat.sun_angle_max = 20.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.ambient_light_sky_contribution = 0.8
	env.ambient_light_color = Color(0.85, 0.7, 0.62)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.95, 0.72, 0.55)
	env.fog_light_energy = 1.0
	env.fog_depth_begin = cfg.fog_begin
	env.fog_depth_end = cfg.far_plane
	env.fog_depth_curve = 1.0
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)
	return sun
