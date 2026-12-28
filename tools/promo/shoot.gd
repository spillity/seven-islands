extends SceneTree
## Films one promo shot (see director.gd):
##   godot --path . -s tools/promo/shoot.gd -- --new-game --shot=NAME
## Online shots (on_*) also want --online-host=PORT --net-bot=ROLE,1.
var _wait := false


func _initialize() -> void:
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--online-host")):
		_wait = true          # the title screen opens the room, then loads the city
		change_scene_to_file.call_deferred("res://scenes/title.tscn")
		return
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	_direct(game)


func _process(_delta: float) -> bool:
	if _wait and current_scene != null and current_scene.scene_file_path.ends_with("game.tscn") and current_scene.is_node_ready():
		_wait = false
		_direct(current_scene)
	return false


func _direct(game: Node) -> void:
	var d: Node = load("res://tools/promo/director.gd").new()
	d.name = "TryBot"          # the game leaves the controls alone while this is here
	d.game = game
	game.add_child(d)
