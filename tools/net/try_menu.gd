extends SceneTree
## Goes through the first screen by its own buttons, on the live room server:
##   godot --headless --path . -s res://tools/net/try_menu.gd -- --name=open:FILE
##   godot --headless --path . -s res://tools/net/try_menu.gd -- --name=join:FILE
## The first opens a new room and writes its code to FILE; the second waits for
## the code, types it and joins. Each needs its own throwaway HOME. Both print
## "MENU OK" once they stand in the same city, and quit.

var _t := 0.0
var _seen := 0.0
var _did := false
var _who := ""
var _opens := false
var _file := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		# --name is one of the options that leave the first screen showing
		if a.begins_with("--name=open:") or a.begins_with("--name=join:"):
			_opens = a.begins_with("--name=open:")
			_file = a.substr(12)
	change_scene_to_file("res://scenes/title.tscn")


func _process(delta: float) -> bool:
	_t += delta
	if _t > 100.0:
		print("MENU BAD: time is up")
		quit(1)
		return true
	var at := current_scene
	if at == null or _t < 1.0:
		return false
	if at.name == "Title":
		if not _did and (_opens or FileAccess.file_exists(_file)):
			_did = true
			at.choose("online")
			at._name.text = "Opener" if _opens else "Joiner"
			if not _opens:
				at._room.text = FileAccess.get_file_as_string(_file)
			at.choose("open" if _opens else "join")
		elif _did and at._page == "online":
			print("MENU BAD: ", at._said)
			quit(1)
			return true
		return false
	var online: Variant = at.get("online")
	if online == null:
		return false
	if _opens and not FileAccess.file_exists(_file):
		var f := FileAccess.open(_file, FileAccess.WRITE)
		f.store_string(online.link.code)
	# the friend may still be loading the city, so nobody leaves early: the
	# joiner stays 15 s, and the opener until the joiner has gone
	if online.friends.is_empty():
		if _opens and _seen > 10.0:
			print("MENU OK: room %s, saw %s for %d s" % [online.link.code, _who, _seen])
			online.link.leave()
			quit(0)
			return true
		if not _opens and _seen > 0.0:
			print("MENU BAD: lost the opener after %d s" % _seen)
			quit(1)
			return true
		return false
	_seen += delta
	_who = str(online.friends.values().map(func(p: Node) -> String: return p.who))
	if _opens or _seen < 15.0:
		return false
	print("MENU OK: room %s, sees %s" % [online.link.code, _who])
	online.link.leave()
	quit(0)
	return true
