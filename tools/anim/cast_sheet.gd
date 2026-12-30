extends SceneTree
## Contact sheet of the story's cast (SceneCast): full figure and face.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1800x1000 \
##     -s res://tools/anim/cast_sheet.gd -- --out=/tmp/cast.png [--who=Aai,Raju] [--face]

var _out := "/tmp/cast.png"
var _frame := 0


func _init() -> void:
	var who := ["Adi", "Aai", "Tanvi", "Juhi", "Pinto", "Raju", "Bhau", "Pandu-kaka", "Uncle", "Salim-chacha", "Havaldar Shinde", "Rhea",
		"Mehta-sir", "Casting guy", "Builder's son", "Jeweller", "Ramesh", "Peon", "Spot boy", "Banker", "Foreigner Aunty", "Old Lady",
		"Auntie", "Fruitwala", "Watchman", "Official", "Rider"]
	var face := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): _out = a.substr(6)
		if a.begins_with("--who="): who = Array(a.substr(6).split(","))
		if a == "--face": face = true
	_build.call_deferred(who, face)


func _build(who: Array, face: bool) -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1.4, 1.4, 1.45)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 215, 0)
	root.add_child(sun)
	var cols := mini(6 if face else 9, who.size())
	var rows := ceili(who.size() / float(cols))
	var cell := Vector2(0.62, 0.62) if face else Vector2(0.95, 2.05)
	for i in who.size():
		var h := SceneCast.create(who[i])
		root.add_child(h)
		var hd := Humanoid.rest_heads(h.body_type)
		var at := Vector3(((i % cols) - (cols - 1) * 0.5) * cell.x, -(i / cols) * cell.y, (i / cols) * (0.8 if face else 0.0))
		h.position = at - Vector3(0, hd[5].y - 0.07 if face else 0.0, 0)
		h.rotation_degrees.y = 180.0 + 22.0
		var l := Label3D.new()
		l.text = who[i]
		l.pixel_size = 0.0006 if face else 0.0025
		l.position = at + Vector3(0, -0.13 if face else -0.08, 0.3)
		l.outline_size = 8
		root.add_child(l)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = rows * cell.y + 0.05
	cam.position = Vector3(0, -(rows - 1) * cell.y * 0.5 + (0.12 if face else 0.9), 6)
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < 12:
		return false
	get_root().get_texture().get_image().save_png(_out)
	return true
