extends SceneTree
## Review renders of the real-street map (MapData + CityCell) at fixed places,
## with the game's light. Generates the cells around each view directly.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/map_views.gd -- --out=/tmp/views
## View: [anchor id, eye offset from the anchor's street point, look offset].

const VIEWS := {
	"marine_drive": ["sea_curve", Vector3(10, 1.6, 30), Vector3(-20, 1.0, -60)],
	"marine_drive_high": ["marine_drive_mid", Vector3(60, 35, 60), Vector3(-60, 0, -80)],
	"chowpatty": ["chowpatty", Vector3(20, 2.0, 25), Vector3(-30, 0.5, -20)],
	"girgaon_lane": ["girgaon_chawls", Vector3(0, 1.6, 0), Vector3(0, 1.5, -40)],
	"girgaon_high": ["girgaon_chawls", Vector3(50, 40, 60), Vector3(-30, 0, -30)],
	"fort": ["fort_fountain", Vector3(0, 1.7, 10), Vector3(0, 2.0, -40)],
	"terminus": ["the_terminus", Vector3(-30, 1.7, 30), Vector3(10, 4.0, -10)],
	"colaba": ["colaba_causeway", Vector3(0, 1.7, 0), Vector3(0, 1.5, -40)],
	"mills": ["mills", Vector3(0, 1.7, 0), Vector3(30, 1.5, -30)],
}

var _frame := 0
var _out := "/tmp/views"
var _names: Array = []
var _root: Node3D
var _cam: Camera3D
var _cells: Node3D
var _t := {}


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 300.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--only="):
			_names = a.substr(7).split(",")
	if _names.is_empty():
		_names = VIEWS.keys()
	DirAccess.make_dir_recursive_absolute(_out)
	_root = Node3D.new()
	get_root().add_child.call_deferred(_root)
	var cfg := Cfg.new()
	_root.add_child(cfg)
	Lighting.golden_hour(_root, cfg)
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = cfg.far_plane
	_root.add_child(_cam)


func _show(view: String) -> void:
	var map := MapData.get_map()
	if _cells:
		_cells.free()
	_cells = Node3D.new()
	_root.add_child(_cells)
	var v: Array = VIEWS[view]
	var base := map.anchor_on_street(v[0])
	var from: Vector3 = base + v[1]
	var to: Vector3 = base + v[2]
	var c := Vector2i(int(from.x / MapData.CELL), int(from.z / MapData.CELL))
	var t0 := Time.get_ticks_msec()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := c + Vector2i(dx, dz)
			var n := CityCell.generate(b, 71995)
			n.position = CityCell.origin(b)
			_cells.add_child(n)
	print("%s: 9 cells in %d ms" % [view, Time.get_ticks_msec() - t0])
	var sea := MeshBuilder.new()
	sea.tile("water", Vector2(6, 6))
	sea.quad(-2000, -2000, map.size.x + 2000, map.size.y + 2000, BlockGenerator.WATER_Y, Color.WHITE)
	var sm := MeshInstance3D.new()
	sm.mesh = sea.build(WorldMaterials.world())
	_cells.add_child(sm)
	_cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	_cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 5) / 8
	if _frame >= 5 and (_frame - 5) % 8 == 0 and i < _names.size():
		_show(_names[i])
	if _frame >= 5 and (_frame - 5) % 8 == 7 and i < _names.size():
		get_root().get_texture().get_image().save_png("%s/%s.png" % [_out, _names[i]])
	return _frame > 5 + 8 * _names.size()
