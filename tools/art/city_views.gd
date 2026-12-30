extends SceneTree
## Art review renders of the generated city at fixed viewpoints (coast, beach,
## tapri, maidan, rail), with the game's light and grade. Generates the blocks
## around each view directly, so no bake is needed.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/art/city_views.gd -- --out=/tmp/views

const VIEWS := {
	"sea_curve": [Vector3(296, 1.7, 1620), Vector3(270, 1.0, 1520)],
	"promenade_high": [Vector3(330, 14.0, 1460), Vector3(250, 0.0, 1380)],
	"chowpatty": [Vector3(296, 2.2, 1090), Vector3(230, 0.0, 1050)],
	"tapri": [Vector3(645, 1.7, 1401), Vector3(650, 1.1, 1409)],
	"maidan": [Vector3(640, 2.5, 1690), Vector3(655, 0.5, 1610)],
	"rail": [Vector3(1418, 6.0, 1215), Vector3(1450, 1.0, 1270)],
}

var _frame := 0
var _out := "/tmp/views"
var _names: Array = []
var _root: Node3D
var _cam: Camera3D
var _blocks: Node3D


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
	_cam.fov = 60
	_cam.far = cfg.far_plane
	_root.add_child(_cam)


func _show(view: String) -> void:
	if _blocks:
		_blocks.free()
	_blocks = Node3D.new()
	_root.add_child(_blocks)
	var from: Vector3 = VIEWS[view][0]
	var to: Vector3 = VIEWS[view][1]
	var c := CityLayout.block_of(from)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := c + Vector2i(dx, dz)
			if b.x < 0 or b.y < 0 or b.x >= CityLayout.BLOCKS_X or b.y >= CityLayout.BLOCKS_Z:
				continue
			var n := BlockGenerator.generate(b, 71995)
			n.position = CityLayout.block_origin(b)
			_blocks.add_child(n)
	# open sea beyond the map edge, as the game draws it
	var sea := MeshBuilder.new()
	sea.tile("water", Vector2(6, 6))
	sea.quad(-1200, -200, 0, CityLayout.WORLD_Z + 200, BlockGenerator.WATER_Y, Color.WHITE)
	var sm := MeshInstance3D.new()
	sm.mesh = sea.build(WorldMaterials.world())
	_blocks.add_child(sm)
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
