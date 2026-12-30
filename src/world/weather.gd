class_name Weather
extends Node3D
## Rain over the city: drops, rings on the ground, puddles in the road and a
## grey lid on the dusk. On flood night the road itself goes under.
##
## A mission asks for it with "weather": {rain, flood, dark} on the mission or
## on a step (from that step on). Outside missions July has showers and August
## lighter ones, and the rain sound follows what is on screen.

const SHOWER := 100.0            ## seconds a free-roam shower lasts
const DRY := {7: 170.0, 8: 330.0}
const CHANGE := 0.16             ## how fast it comes and goes, per second
const FLOOD_CHANGE := 0.05       ## metres per second
const PUDDLE_Y := 0.062         ## over the road, its lines and patches; under the kerb
const SUN_WET := 0.10
const AMBIENT_WET := Color(0.66, 0.78, 1.0)
const FOG_WET := Color(0.40, 0.43, 0.51)
const SKY_WET := {"top": Color(0.27, 0.30, 0.40), "upper": Color(0.34, 0.37, 0.46), "mid": Color(0.42, 0.44, 0.51),
	"low": Color(0.50, 0.48, 0.50), "haze": Color(0.40, 0.43, 0.51), "cloud": Color(0.36, 0.38, 0.45)}
const REFLECT := {"env_zenith": "top", "env_mid": "mid", "env_horizon": "low"}

var rain := 0.0                  ## what is falling now, 0..1
var flood := 0.0                 ## metres of water over the road
var dark := 0.0                  ## 0 dusk .. 1 night under cloud
var surge := 0.0                 ## a wave coming through (the rope games)
var month := 6
var _want := {}                  ## what a mission asked for, or {} for the season
var _env: Environment
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var light := Daylight.new()      ## afternoon or dusk
var lane: LaneLight              ## turns the sun at the reel's lane, and holds the city's
var _dusk := {}                  ## everything at dusk
var _dry := {}                   ## and at this hour, without rain
var _shown := -1.0
var _shown_day := -1.0
var _wetness := 0.0              ## puddles stay a while after the rain
var _t := 60.0
var _flash := 0.0
var _next_flash := 9.0
var _drops: MeshInstance3D
var _rings: MeshInstance3D
var _water: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func setup(env: Environment, sun: DirectionalLight3D, month_: int) -> void:
	name = "Weather"
	month = month_
	_env = env
	_sun = sun
	_sky = env.sky.sky_material as ShaderMaterial if env.sky else null
	for k in ["ambient_light_color", "ambient_light_energy", "fog_light_color", "fog_depth_begin", "fog_depth_end"] + Daylight.ENV.keys():
		_dusk[k] = env.get(k)
	for k: String in Daylight.SUN:
		_dusk["sun_" + k] = sun.get(k)
	_dusk["shadow"] = sun.shadow_opacity
	if _sky:
		for k: String in SKY_WET:
			var v: Variant = _sky.get_shader_parameter(k)
			_dusk["sky_" + k] = v if v is Color else _as_color(RenderingServer.shader_get_parameter_default(_sky.shader.get_rid(), k))
	_hour()
	_drops = _sheet("rain", 3400, 11)
	_rings = _sheet("rain_splash", 420, 12)
	_water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(150, 150)
	_water.mesh = pm
	_water.material_override = _material("street_water")
	_place_node(_water)
	_apply()


## Other scenes (the title, the bench) are painted at dusk.
func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("sky_day", 0.0)


static func _as_color(v: Variant) -> Color:
	if v is Color:
		return v
	if v is Vector3:
		return Color(v.x, v.y, v.z)
	return Color(0.8, 0.6, 0.6)


func _material(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/art/%s.gdshader" % shader)
	return m


func _place_node(n: MeshInstance3D) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.visible = false
	add_child(n)


## `count` quads scattered in a unit box; the shader puts them in the world.
func _sheet(shader: String, count: int, seed_: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for i in count:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		var c := Color(float(i) / count, rng.randf(), 0.0)
		for q in 4:
			v.append(p)
			uv.append(Vector2(q % 2, q / 2))
			col.append(c)
		var b := i * 4
		idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.custom_aabb = AABB(Vector3(-20000, -100, -20000), Vector3(40000, 400, 40000))
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = _material(shader)
	_place_node(n)
	return n


## A mission's weather. `now` skips the build-up (a scene cuts straight in).
func ask(w: Dictionary, now := false) -> void:
	now = now or _want.is_empty()          # a retry starts in the thick of it
	_want = w
	if now and not w.is_empty():
		rain = float(w.get("rain", 0.0))
		flood = float(w.get("flood", 0.0))
		dark = float(w.get("dark", 0.0))
		_wetness = maxf(_wetness, rain)


## Back to whatever the month brings.
func release() -> void:
	_want = {}
	_t = minf(_t, 25.0)


func _process(delta: float) -> void:
	var to_rain := 0.0
	if not _want.is_empty():
		to_rain = float(_want.get("rain", 0.0))
	elif DRY.has(month):
		_t -= delta
		if _t < -SHOWER:
			_t = float(DRY[month]) * _rng.randf_range(0.7, 1.3)
		if _t < 0.0:
			to_rain = 0.8 if month == 7 else 0.45
	rain = move_toward(rain, to_rain, CHANGE * delta)
	flood = move_toward(flood, float(_want.get("flood", 0.0)), FLOOD_CHANGE * delta)
	dark = move_toward(dark, float(_want.get("dark", 0.0)), CHANGE * delta)
	_wetness = maxf(rain, move_toward(_wetness, 0.0, delta / 60.0))
	light.tick(delta)
	_flash = maxf(0.0, _flash - delta * 3.5)
	if rain > 0.85 and dark > 0.2:
		_next_flash -= delta
		if _next_flash <= 0.0:
			_next_flash = _rng.randf_range(7.0, 20.0)
			_flash = 1.0
	_apply()


func _apply() -> void:
	var wet := rain > 0.01
	_drops.visible = wet
	_rings.visible = wet
	_water.visible = flood > 0.02 or _wetness > 0.05
	# in steps too small to see: every one redraws the sky's reflections
	if absf(light.share - _shown_day) > 0.008 or light.share != _shown_day and fmod(light.share, 1.0) == 0.0:
		_hour()
		_shown = -1.0
	if not _water.visible and _shown == 0.0:
		return
	var level := maxf(PUDDLE_Y, flood + surge * minf(1.0, flood * 5.0))
	if wet:
		(_drops.material_override as ShaderMaterial).set_shader_parameter("amount", rain)
		(_drops.material_override as ShaderMaterial).set_shader_parameter("floor_y", level)
		(_rings.material_override as ShaderMaterial).set_shader_parameter("amount", rain)
		(_rings.material_override as ShaderMaterial).set_shader_parameter("ground", level + 0.015)
	if _water.visible:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam:
			_water.global_position = Vector3(cam.global_position.x, level, cam.global_position.z)
		var wm := _water.material_override as ShaderMaterial
		wm.set_shader_parameter("rain", rain)
		wm.set_shader_parameter("murk", smoothstep(0.08, 0.3, flood))
		wm.set_shader_parameter("cover", 1.0 if flood > 0.08 else 0.52 * _wetness)
	# the light only when it changes: a new sky colour redraws the reflections
	var k := clampf(rain * 1.25, 0.0, 1.0)
	var shown := k + dark * 2.0 + _flash * 4.0
	if absf(shown - _shown) < 0.012 and not (shown == 0.0 and _shown != 0.0):
		return
	_shown = shown
	_light(k)


## The dry colours of this hour, and the sun where it now stands.
func _hour() -> void:
	var d := light.share
	_shown_day = d
	_dry = _dusk.duplicate()
	for k: String in Daylight.ENV:
		_dry[k] = lerp(_dusk[k], Daylight.ENV[k], d)
		_env.set(k, _dry[k])
	for k: String in Daylight.SUN:
		_dry["sun_" + k] = lerp(_dusk["sun_" + k], Daylight.SUN[k], d)
		_sun.set(k, _dry["sun_" + k])
	if lane != null:
		lane.set_hour(d)


func _light(k: float) -> void:
	var night := 1.0 - 0.52 * dark
	_sun.light_energy = lerpf(_dry.sun_light_energy, SUN_WET, k) * night + _flash * 0.5
	_sun.shadow_opacity = lerpf(_dry.shadow, 0.45, k)
	_env.ambient_light_color = (_dry.ambient_light_color as Color).lerp(AMBIENT_WET, k)
	_env.ambient_light_energy = lerpf(_dry.ambient_light_energy, 0.86, k) * night + _flash * 0.8
	_env.fog_light_color = _shade((_dry.fog_light_color as Color).lerp(FOG_WET, k), night)
	_env.fog_depth_begin = lerpf(_dry.fog_depth_begin, 12.0, k)
	_env.fog_depth_end = lerpf(_dry.fog_depth_end, minf(260.0, _dry.fog_depth_end), k)
	# under a rain cloud there is no afternoon
	var clear := light.share * (1.0 - k)
	RenderingServer.global_shader_parameter_set("sky_day", clear)
	if _sky == null:
		return
	_sky.set_shader_parameter("day", clear)
	_sky.set_shader_parameter("to_sun", _sun.basis.z)
	var wm := _water.material_override as ShaderMaterial
	var sea := SeaFront.water()
	sea.set_shader_parameter("to_sun", _sun.basis.z)
	sea.set_shader_parameter("wet", k)
	sea.set_shader_parameter("light", night)
	for s: String in SKY_WET:
		var c := _shade((_dry["sky_" + s] as Color).lerp(SKY_WET[s], k), night)
		_sky.set_shader_parameter(s, c)
		for r: String in REFLECT:
			if REFLECT[r] == s:
				wm.set_shader_parameter(r, c)
				sea.set_shader_parameter(r, c)


static func _shade(c: Color, by: float) -> Color:
	return Color(c.r * by, c.g * by, c.b * minf(1.0, by * 1.12))
