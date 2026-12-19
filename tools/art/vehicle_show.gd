extends SceneTree
## Vehicle review renders: every modelled kind from the front three-quarter,
## the side, the rear three-quarter and a close look through the windows,
## under the game's golden-hour light. One PNG per view.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       -s res://tools/art/vehicle_show.gd -- --out=/tmp/vs [--kinds=taxi_body,auto]

var _frame := 0
var _out := "/tmp/vehicle_show"
var _shots: Array = []        # [name, Transform3D]
var _cam: Camera3D

## Game kind -> profile that places its separate wheels (none: wheels in the mesh).
const PROFILES := {"taxi_body": "taxi", "hatch_body": "hatch", "motorbike_body": "motorbike",
	"scooter_body": "scooter", "tempo_body": "tempo"}
const KINDS := ["taxi_body", "taxi", "car", "hatch_body", "bus", "auto", "police_jeep", "police_jeep_body",
	"scooter_body", "motorbike_body", "bike", "tempo_body", "wheel", "wheel_steel", "wheel_spoke"]


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 250.0


func _init() -> void:
	var kinds: Array = KINDS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--kinds="):
			kinds = a.substr(8).split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	var cfg := Cfg.new()
	root.add_child(cfg)
	Lighting.golden_hour(root, cfg)
	var g := MeshBuilder.new()
	g.tile("paving", Vector2(2, 2))
	g.quad(-40, -400, 40, 40, 0.0, Palette.FOOTPATH)
	var gm := MeshInstance3D.new()
	gm.mesh = g.build(WorldMaterials.world())
	root.add_child(gm)
	for i in kinds.size():
		var kind: String = kinds[i]
		var at := Vector3(0, 0, -i * 30.0)
		var v := Node3D.new()
		v.position = at
		root.add_child(v)
		var mi := MeshInstance3D.new()
		mi.mesh = VehicleMeshes.get_mesh(kind, 0)
		v.add_child(mi)
		if kind.begins_with("wheel"):
			mi.scale = Vector3(0.22, 0.32, 0.32)
			mi.position.y = 0.32
		if PROFILES.has(kind):
			var prof: VehicleProfile = load("res://data/vehicles/%s.tres" % PROFILES[kind])
			for ax in prof.axles:
				for side: float in ([0.0] if prof.two_wheeler else [-1.0, 1.0]):
					var wh := MeshInstance3D.new()
					wh.mesh = VehicleMeshes.get_mesh(VehicleMeshes.wheel_kind(PROFILES[kind]))
					wh.scale = Vector3(0.12 if prof.two_wheeler else 0.22, prof.wheel_r, prof.wheel_r)
					wh.position = Vector3(ax.x * side, prof.wheel_r, ax.y)
					v.add_child(wh)
		var aabb: AABB = mi.mesh.get_aabb() if not kind.begins_with("wheel") else AABB(Vector3(-0.2, 0, -0.4), Vector3(0.4, 0.7, 0.8))
		var c := at + aabb.get_center()
		var d := maxf(aabb.size.z, aabb.size.y * 1.2) * 1.25 + 1.0
		var h := c.y + aabb.size.y * 0.25
		# the sun is low in the west (-x): look from that side
		_shots.append([kind + "_front", _look(c + Vector3(-d * 0.65, h * 0.4, -d * 0.85), c)])
		_shots.append([kind + "_side", _look(c + Vector3(-d * 1.05, 0.0, 0.0), c)])
		_shots.append([kind + "_rear", _look(c + Vector3(-d * 0.7, h * 0.45, d * 0.8), c)])
		_shots.append([kind + "_close", _look(c + Vector3(-d * 0.42, aabb.size.y * 0.55, -d * 0.18), c + Vector3(0, aabb.size.y * 0.1, 0))])
		_shots.append([kind + "_right", _look(c + Vector3(d * 0.75, h * 0.5, -d * 0.55), c)])
	_cam = Camera3D.new()
	_cam.fov = 40
	root.add_child(_cam)


func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from, Vector3.UP), from)


func _process(_d: float) -> bool:
	_frame += 1
	var i := (_frame - 10) / 4
	if _frame >= 10 and (_frame - 10) % 4 == 0 and i < _shots.size():
		_cam.global_transform = _shots[i][1]
		_cam.current = true
	if _frame >= 10 and (_frame - 10) % 4 == 3 and i < _shots.size():
		get_root().get_texture().get_image().save_png("%s/%s.png" % [_out, _shots[i][0]])
	return _frame > 10 + 4 * _shots.size()
