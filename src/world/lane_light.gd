class_name LaneLight
extends RefCounted
## Light for the painted look: a low warm sun that only reaches the upper
## walls, soft violet shade in the street and a violet-to-peach painted sky.
## Lighting.golden_hour puts it over the whole city.

const TO_SUN := Vector3(0.62, 0.36, 0.70)


const SUN := {"light_color": Color(1.0, 0.70, 0.46), "light_energy": 0.74, "shadow_bias": 0.12, "shadow_normal_bias": 2.5,
	"shadow_blur": 1.6, "shadow_opacity": 1.0}
const ENV := {"ambient_light_color": Color(0.90, 0.85, 1.0), "ambient_light_energy": 0.96, "tonemap_exposure": 1.0,
	"adjustment_contrast": 1.05, "adjustment_brightness": 0.98, "adjustment_saturation": 1.0,
	"fog_light_color": Color(0.70, 0.48, 0.62), "fog_light_energy": 1.0, "fog_depth_begin": 30.0, "fog_depth_end": 330.0,
	"fog_depth_curve": 0.9, "fog_sun_scatter": 0.0, "glow_intensity": 0.35, "glow_strength": 1.0, "glow_bloom": 0.02, "glow_hdr_threshold": 0.95}

var _sun: DirectionalLight3D
var _q0: Quaternion
var _q1: Quaternion
var _dusk_q: Quaternion          ## the city's sun at dusk
var _day := 0.0
var _k := 0.0


## The whole city has this light; the lane only turns the sun to the reel's side.
func _init(sun: DirectionalLight3D, turn := Basis.IDENTITY) -> void:
	_sun = sun
	_q0 = sun.basis.get_rotation_quaternion()
	_dusk_q = _q0
	_q1 = (turn * Basis.looking_at(-TO_SUN.normalized(), Vector3.UP)).get_rotation_quaternion()


## 0 is the city's sun, 1 the reel's.
func blend(k: float) -> void:
	if is_equal_approx(k, _k):
		return
	_k = k
	_turn()


## 1 in the afternoon, 0 at dusk. The lane's own sun belongs to the dusk.
func set_hour(day: float) -> void:
	_day = day
	_q0 = _dusk_q.slerp(Basis.looking_at(-Daylight.TO_SUN.normalized(), Vector3.UP).get_rotation_quaternion(), day)
	_turn()


func _turn() -> void:
	_sun.basis = Basis(_q0.slerp(_q1, _k * (1.0 - _day)))


static func painted_sky() -> Sky:
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/art/painted_sky.gdshader")
	sm.set_shader_parameter("strokes", load(PaintedMesh.DIR + "strokes.png"))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	return sky


## The painted light on its own, for scenes that have none.
static func apply(parent: Node, shadow_distance := 70.0) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(-TO_SUN.normalized(), Vector3.UP)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = shadow_distance
	for k: String in SUN:
		sun.set(k, SUN[k])
	parent.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = painted_sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	for k: String in ENV:
		env.set(k, ENV[k])
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)
	return sun
