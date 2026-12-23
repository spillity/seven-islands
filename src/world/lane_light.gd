class_name LaneLight
extends RefCounted
## Light for the painted look: a low warm sun that only reaches the upper
## walls, soft violet shade in the street, a violet-to-peach painted sky, and a
## grade that keeps blacks brown. Same node set as Lighting.golden_hour.

const TO_SUN := Vector3(0.62, 0.36, 0.70)


static func apply(parent: Node, shadow_distance := 70.0) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(-TO_SUN.normalized(), Vector3.UP)
	sun.light_color = Color(1.0, 0.70, 0.46)
	sun.light_energy = 0.74
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = shadow_distance
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 2.5
	sun.shadow_blur = 1.6
	parent.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/art/painted_sky.gdshader")
	sm.set_shader_parameter("strokes", load(PaintedMesh.DIR + "strokes.png"))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.90, 0.80)
	env.ambient_light_energy = 0.92
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_brightness = 0.97
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.78, 0.50, 0.50)
	env.fog_depth_begin = 30.0
	env.fog_depth_end = 330.0
	env.fog_depth_curve = 0.9
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)
	return sun
