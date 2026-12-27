extends SceneTree
## Packs the sounds the Web preset leaves out into sound.pck:
##   godot --headless --path . -s res://tools/web/sound_pack.gd -- /tmp/web/sound.pck
## Run after --import. The folders must match the preset's exclude filter.

const DIRS := ["voice", "human", "barks", "amb", "real", "music"]


func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var pck := PCKPacker.new()
	assert(pck.pck_start(out) == OK)
	var n := 0
	for d: String in DIRS:
		var dir := "res://art/audio/" + d
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".ogg.import") or (d == "music" and not f.begins_with("radio_")):
				continue
			var cf := ConfigFile.new()
			assert(cf.load(dir + "/" + f) == OK)
			var made := str(cf.get_value("remap", "path"))
			pck.add_file(dir + "/" + f, ProjectSettings.globalize_path(dir + "/" + f))
			pck.add_file(made, ProjectSettings.globalize_path(made))
			n += 1
	pck.flush()
	print("sound.pck: %d sounds" % n)
	quit()
