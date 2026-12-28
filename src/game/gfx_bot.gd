class_name GfxBot
extends Node
## Pictures and costs of the real game at fixed spots, for judging a change to
## the look against the build before it:
##   godot --path . -- --new-game --gfx-bot=DIR [--gfx-spots=girgaon,fort] [--gfx-dusk]
## Writes DIR/<spot>.jpg (what the player sees) and DIR/costs.json (triangles,
## draw calls, texture and buffer memory at each). `soft_ms` is the time to draw
## one frame in software: only good for comparing two builds on an idle machine,
## as a hint of per-pixel cost, never as a frame rate.

## name -> [where Adi stands, turned half round to look the other way]
const SPOTS := {
	"girgaon": [Vector2(1340, 4308), false], "marine_drive": [Vector2(852, 4099), false],
	"kalbadevi": [Vector2(1771, 4538), false], "bhendi_bazaar": [Vector2(2282, 4067), false],
	"fort": [Vector2(1865, 4887), false], "colaba": [Vector2(1615, 6471), false],
	"causeway": [Vector2(1729, 6058), false], "nariman_point": [Vector2(1558, 5891), false],
	"tardeo": [Vector2(1200, 3730), false], "byculla": [Vector2(1668, 3444), true],
	"lower_parel": [Vector2(2346, 1459), false], "worli_seaface": [Vector2(1169, 792), false],
	"dadar": [Vector2(2763, 1351), false], "bazaar": [Vector2(1723, 4390), false],
}
const SETTLE := 45          ## physics ticks for people and traffic to fill in
const TIMED := 6            ## frames drawn after those, for soft_ms
const DRAWN := 8            ## frames really drawn before the picture

var game: Node
var _out: String
var _names: Array = []
var _i := -1
var _ticks := 0
var _costs := {}
var _drawn := 0
var _from := 0
var _at := Vector3.ZERO       ## where he was put for this spot


func _init(g: Node, out: String) -> void:
	game = g
	name = "GfxBot"
	_out = out
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_names = SPOTS.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfx-spots="):
			_names = Array(a.substr(12).split(","))
	DirAccess.make_dir_recursive_absolute(_out)
	game.cfg.auto_picture = false
	if OS.get_cmdline_user_args().has("--gfx-dusk"):
		game.weather.light.ask("dusk", true)
	# a new game is June, when only Girgaon is open: elsewhere there is no street
	# to stand on, and he is "rescued" back home
	for d: Dictionary in MapData.get_map().districts:
		d.month = 0
	_next()


func _next() -> void:
	_i += 1
	_ticks = 0
	_drawn = 0
	if _i >= _names.size():
		var f := FileAccess.open(_out.path_join("costs.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(_costs, "\t"))
		f.close()
		print("GFX DONE")
		game.quit_game(0)
		return
	var spot: Array = SPOTS[_names[_i]]
	var p := Vector3(spot[0].x, 0, spot[0].y)
	var map := MapData.get_map()
	var road := map.nearest_road(p, 80.0)
	if not road.is_empty():
		p = map.walk_pos(road.e, 1.0, road.s, 0.0)
		var d: Vector3 = road.dir * (-1.0 if spot[1] else 1.0)
		game.cam.yaw = atan2(-d.x, -d.z)
	_at = p
	game._teleport(p + Vector3(0, 0.2, 0))
	game.cam.pitch = 0.0
	game.cam.snap()


func _physics_process(_delta: float) -> void:
	if _i < _names.size():
		_ticks += 1
		if game.dialogue.is_open():
			game.dialogue.advance()


func _process(_delta: float) -> void:
	if _i >= _names.size():
		return
	# drawing only when a picture is due saves most of the run on a software renderer
	RenderingServer.render_loop_enabled = _ticks >= SETTLE
	if _ticks < SETTLE + DRAWN:
		return
	_drawn += 1
	if _drawn == 1:
		_from = Time.get_ticks_usec()
	if _drawn <= TIMED:
		return
	var spot: String = _names[_i]
	var gone: float = Vector2(game.player.global_position.x - _at.x, game.player.global_position.z - _at.z).length()
	if gone > 10.0:          # a picture of somewhere else must not pass for this spot
		push_error("GFX %s: Adi is %.0f m from the spot, not pictured" % [spot, gone])
		_next()
		return
	get_viewport().get_texture().get_image().save_jpg(_out.path_join(spot + ".jpg"), 0.9)
	_costs[spot] = {
		"soft_ms": snappedf((Time.get_ticks_usec() - _from) / 1000.0 / TIMED, 1.0),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"texture_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buffer_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, 0.1),
	}
	print("GFX %s %s" % [spot, JSON.stringify(_costs[spot])])
	_next()
