extends Node
## Global settings and command-line options (autoload "Config").
##
## Command-line options come after `--` on the Godot command line, e.g.
##   godot --path . -- --scenario=2 --bench-out=/tmp/run --duration=60
## On Android the Test Lab plugin fills the same fields.

const WORLD_BLOCKS := 7          ## world is WORLD_BLOCKS x WORLD_BLOCKS blocks
const BLOCK_SIZE := 200.0        ## metres per block side
const WORLD_SEED := 7_1995       ## base seed for the greybox city

## Phone preset, the one that must pass on a 4GB phone. On a computer
## PRESETS below replace the picture settings.
var shadow_distance := 40.0
var shadow_splits := 2
var render_scale := 0.7
var smart_npcs := 20
var crowd_size := 150
var far_plane := 250.0
var fog_begin := 120.0
var camera_mode := "shoulder"     ## "shoulder" or "raised"
var occlusion := true
var traffic_cars := 15
var traffic_buses := 2
var traffic_small := 10           ## bikes and autos

## Graphics tier: "pc" (Forward+ class detail: hero people at full
## MakeHuman detail, denser streets) or "mobile" (the 4 GB phone budget).
## Defaults from the platform; `--tier=mobile` previews the phone tier on PC.
var tier := "mobile" if OS.has_feature("mobile") else "pc"

## Bench / bot options.
var scenario := 0                 ## 0 = free play, 1 walk, 2 drive, 3 soak, 4 headroom
var duration := -1.0              ## seconds; -1 = scenario default
var bench_out := ""               ## output folder for csv/json/png; empty = user://bench
var show_touch := false           ## force the touch UI on desktop
var block_source := "baked"       ## "baked" loads res://world/blocks, "generate" builds in a thread
var screenshots := true
var start_block := Vector2i(1, 1)


## Desktop graphics presets (the pause menu switches them, saved in
## user://settings.cfg). `pixels` caps how many pixels the 3D view renders:
## a 1080p window is full resolution on Medium, and a 4K or Retina screen is
## scaled down to the cap instead of melting a laptop. UI is always sharp.
const PRESETS := {
	"low": {"pixels": 1280 * 720, "msaa": Viewport.MSAA_DISABLED, "fxaa": true, "shadow_distance": 40.0, "shadow_size": 1024, "fps": 60},
	"medium": {"pixels": 1920 * 1080, "msaa": Viewport.MSAA_2X, "fxaa": false, "shadow_distance": 70.0, "shadow_size": 2048, "fps": 60},
	"high": {"pixels": 2560 * 1600, "msaa": Viewport.MSAA_4X, "fxaa": false, "shadow_distance": 90.0, "shadow_size": 4096, "fps": 60},
}
const QUALITIES := ["low", "medium", "high"]
const STEERING := {"soft": 0.8, "normal": 1.0, "strong": 1.25}
const SETTINGS := "user://settings.cfg"

var quality := ""                 ## "" = the phone preset (phones, --tier=mobile, bench routes)
var auto_picture := false          ## Graphics: Auto, see AutoPicture
var sharp := 1.0                   ## share of the full resolution Auto allows itself
var steering := "normal"          ## how hard the vehicle Adi drives turns, see STEERING
var fullscreen := false
var player_name := ""             ## Online: what friends see
var player_look := 0              ## and who (Online.LOOKS)
var _fixed_scale := false         ## --render-scale given: don't fit to the window


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	parse_args(args)
	if tier == "pc" and scenario == 0:
		_load_settings()
		parse_args(args)          # options on the command line beat the preset


func _ready() -> void:
	if quality == "":
		return
	Engine.max_fps = PRESETS[quality].fps
	# the touch controls can be tried with a mouse, but only when asked for:
	# otherwise every click would also be a finger
	Input.emulate_touch_from_mouse = show_touch


func _load_settings() -> void:
	var cf := ConfigFile.new()
	var ok := cf.load(SETTINGS) == OK
	var q := str(cf.get_value("graphics", "quality", "")) if ok else ""
	fullscreen = bool(cf.get_value("graphics", "fullscreen", false)) if ok else false
	player_name = NetPack.clean_name(str(cf.get_value("online", "name", "")))
	player_look = int(cf.get_value("online", "look", 0))
	# a computer left on its own setting goes over to Auto
	auto_picture = bool(cf.get_value("graphics", "auto", not QUALITIES.has(q) or q == default_quality()))
	set_steering(str(cf.get_value("driving", "steering", "normal")))
	set_quality(q if QUALITIES.has(q) and not auto_picture else default_quality())


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "auto", auto_picture)
	cf.set_value("driving", "steering", steering)
	cf.set_value("graphics", "fullscreen", fullscreen)
	cf.set_value("online", "name", player_name)
	cf.set_value("online", "look", player_look)
	cf.save(SETTINGS)


## Apple Silicon handles High; an unknown PC starts on Medium.
static func default_quality() -> String:
	return "high" if OS.get_name() == "macOS" else "medium"


## The next choice on the pause menu: Auto, then the presets.
func next_graphics() -> void:
	sharp = 1.0
	var i := QUALITIES.find(quality)
	if auto_picture:
		auto_picture = false
		set_quality(QUALITIES[0])
	elif i == QUALITIES.size() - 1:
		auto_picture = true
		set_quality(default_quality())
	else:
		set_quality(QUALITIES[i + 1])


func graphics_label() -> String:
	return "Auto" if auto_picture else quality.capitalize()


func set_steering(s: String) -> void:
	steering = s if STEERING.has(s) else "normal"
	Vehicle.steer_strength = STEERING[steering]


func next_steering() -> void:
	var all := STEERING.keys()
	set_steering(all[(all.find(steering) + 1) % all.size()])


func set_quality(q: String) -> void:
	quality = q
	shadow_distance = PRESETS[q].shadow_distance
	render_scale = 1.0


## Puts the current preset on a viewport and the shadow map. Call again
## when the window changes size or the preset changes.
func apply_graphics(vp: Viewport) -> void:
	if quality == "":
		vp.scaling_3d_scale = render_scale
		return
	var p: Dictionary = PRESETS[quality]
	vp.scaling_3d_scale = render_scale if _fixed_scale else fit_scale(vp.get_window().size, p.pixels) * sharp
	vp.msaa_3d = p.msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_HARD if quality == "low" else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	Engine.max_fps = p.fps


## 3D render scale that keeps `size` within `pixels`, never above 1.
static func fit_scale(size: Vector2i, pixels: int) -> float:
	return clampf(sqrt(float(pixels) / maxf(1.0, float(size.x) * size.y)), 0.4, 1.0)


func parse_args(args: PackedStringArray) -> void:
	for a in args:
		var key := a
		var val := ""
		var eq := a.find("=")
		if eq >= 0:
			key = a.substr(0, eq)
			val = a.substr(eq + 1)
		match key:
			"--scenario": scenario = int(val)
			"--tier": tier = val
			"--duration": duration = float(val)
			"--bench-out": bench_out = val
			"--touch": show_touch = true
			"--generate": block_source = "generate"
			"--no-shots": screenshots = false
			"--camera": camera_mode = val
			"--npcs": smart_npcs = int(val)
			"--crowd": crowd_size = int(val)
			"--render-scale":
				render_scale = float(val)
				_fixed_scale = true
			"--quality":
				if QUALITIES.has(val) and tier == "pc":
					auto_picture = false
					set_quality(val)
			"--shadow-distance": shadow_distance = float(val)
			"--shadow-splits": shadow_splits = int(val)
			"--far": far_plane = float(val)
			"--no-occlusion": occlusion = false
			"--fallback": apply_fallback(int(val))


## Walkers on the real map: a computer can fill a Mumbai street.
func street_crowd() -> int:
	return int(crowd_size * {"low": 1.3, "medium": 1.9, "high": 1.9}.get(quality, 1.0))


## Fallback steps from the benchmark plan, applied cumulatively (1..5).
func apply_fallback(level: int) -> void:
	if level >= 1:
		shadow_distance = 25.0
		shadow_splits = 1
	if level >= 2:
		render_scale = 0.6
		_fixed_scale = true
	if level >= 3:
		smart_npcs = 10
		crowd_size = 80
	if level >= 4:
		far_plane = 180.0
		fog_begin = 90.0
	if level >= 5:
		camera_mode = "raised"


func world_size() -> float:
	return WORLD_BLOCKS * BLOCK_SIZE


func is_touch() -> bool:
	# not is_touchscreen_available(): plenty of laptops have a touch screen
	return show_touch or OS.has_feature("mobile")
