extends Node
## Global settings and command-line options (autoload "Config").
##
## Command-line options come after `--` on the Godot command line, e.g.
##   godot --path . -- --scenario=2 --bench-out=/tmp/run --duration=60
## On Android the Test Lab plugin fills the same fields.

const WORLD_BLOCKS := 7          ## world is WORLD_BLOCKS x WORLD_BLOCKS blocks
const BLOCK_SIZE := 200.0        ## metres per block side
const WORLD_SEED := 7_1995       ## base seed for the greybox city

## Low preset, the one that must pass on a 4GB phone.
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


func _init() -> void:
	parse_args(OS.get_cmdline_user_args())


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
			"--render-scale": render_scale = float(val)
			"--shadow-distance": shadow_distance = float(val)
			"--shadow-splits": shadow_splits = int(val)
			"--far": far_plane = float(val)
			"--no-occlusion": occlusion = false
			"--fallback": apply_fallback(int(val))


## Fallback steps from the benchmark plan, applied cumulatively (1..5).
func apply_fallback(level: int) -> void:
	if level >= 1:
		shadow_distance = 25.0
		shadow_splits = 1
	if level >= 2:
		render_scale = 0.6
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
	return show_touch or DisplayServer.is_touchscreen_available()
