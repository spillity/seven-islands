extends SceneTree
## Turnaround of the game's people under the city's light.
##   ... -s res://tools/art/people/looks_show.gd -- --names=adi,juhi --out=/tmp/a.png [--face] [--level=_mid] [--views=0.4,-1.2]
## With --states=ride,sit,wave,w:adi_run (poses, or w:<walk>) they are posed as the game does, one view each.

var _f := 0
var _out := "/tmp/looks.png"
var _dist := 0.0
var _zoom := 1.0


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 250.0


func _init() -> void:
	var names := PackedStringArray(["adi", "juhi"])
	var face := false
	var level := ""
	var views := PackedFloat64Array([0.45, -1.15])
	var jaws := PackedFloat64Array()
	var states := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--names="):
			names = a.substr(8).split(",")
		elif a == "--face":
			face = true
		elif a.begins_with("--zoom="):
			_zoom = float(a.substr(7))
		elif a.begins_with("--dist="):         # seen by the game's own kind of camera, this far off
			_dist = float(a.substr(7))
		elif a.begins_with("--level="):
			level = a.substr(8)
		elif a.begins_with("--views="):
			views = a.substr(8).split_floats(",")
		elif a.begins_with("--jaws="):         # how far each mouth is open, one view each
			jaws = a.substr(7).split_floats(",")
		elif a.begins_with("--states="):
			states = a.substr(9).split(",")
	if jaws:
		var yaw := views[0]
		views.resize(jaws.size())
		views.fill(yaw)
	if states:
		var yaw := views[0]
		views.resize(states.size())
		views.fill(yaw)
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	get_root().msaa_3d = Viewport.MSAA_4X
	Lighting.golden_hour(root, Cfg.new())
	var g := MeshBuilder.new()
	g.tile("paving", Vector2(2, 2))
	g.quad(-20, -20, 20, 20, 0.0, Palette.FOOTPATH)
	var gm := MeshInstance3D.new()
	gm.mesh = g.build(WorldMaterials.world())
	root.add_child(gm)
	var n := names.size()
	var k := views.size()
	var gap := (0.42 if face else 0.86) / _zoom
	for i in n:
		for j in k:
			var o := _outfit(names[i])
			if states:
				var h := Humanoid.create(0, o)
				root.add_child(h)
				h.position = Vector3((i * k + j - (n * k - 1) * 0.5) * gap, 0, 0)
				h.rotation.y = PI + views[j]
				h.set_shadows(true)
				if states[j].begins_with("w:"):
					h.set_walk(states[j].substr(2))
					h.set_speed(h.walk_pace())
				elif states[j].begins_with("aim"):
					h.set_aim(states[j])
				else:
					h.set_state(states[j])
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = load("res://art/people/%s%s.res" % [names[i], level])
			PeopleLooks.dye(mi, o)
			if jaws:
				mi.set_instance_shader_parameter("jaw", Vector3(0.0, -0.013, 0.004) * jaws[j])
			root.add_child(mi)
			mi.position = Vector3((i * k + j - (n * k - 1) * 0.5) * gap, 0, 0)
			if face:
				mi.position.y = 1.62 - (mi.mesh.get_meta("heads")[5] as Vector3).y - 0.07
			mi.rotation.y = PI + views[j]
			if _dist <= 0.0:
				mi.lod_bias = 100.0             # the full model, however small the picture
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = (0.42 if face else 1.98) / _zoom
	cam.position = Vector3(0, (1.60 if _zoom < 3.0 else 1.555) if face else 0.92, 5)
	if _dist > 0.0:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 65.0
		cam.position = Vector3(0, 1.6, _dist)
	root.add_child(cam)
	cam.current = true


## The colours the game would give them.
func _outfit(n: String) -> Dictionary:
	match n:
		"adi":
			return Humanoid.adi_outfit()
		"juhi":
			return Humanoid.friend_outfit()
	var rng := RandomNumberGenerator.new()
	rng.seed = n.hash()
	if "." in n:
		return Wardrobe.dressed(n.get_slice(".", 0), n.get_slice(".", 1), rng)
	for who: String in PeopleLooks.STORY:
		if PeopleLooks.STORY[who] == n:
			return Humanoid.giver_outfit(who)
	return Humanoid.street_outfit(1, rng)


func _process(_d: float) -> bool:
	_f += 1
	if _f < 8:
		return false
	get_root().get_texture().get_image().save_png(_out)
	return true
