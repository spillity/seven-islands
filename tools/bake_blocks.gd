extends SceneTree
## Bakes every land block to res://world/blocks as compressed scenes.
## Run: godot --headless --path . -s res://tools/bake_blocks.gd [-- --only=2_3]

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://world/blocks"))
	var total := 0
	var t_all := Time.get_ticks_msec()
	for z in CityLayout.BLOCKS_Z:
		for x in CityLayout.BLOCKS_X:
			var b := Vector2i(x, z)
			if not MapLayout.block_loadable(b, 12):
				continue
			if only != "" and BlockCoords.block_id(b) != only:
				continue
			var t0 := Time.get_ticks_msec()
			var node := BlockGenerator.generate(b, 71995)
			_own(node, node)
			var ps := PackedScene.new()
			var err := ps.pack(node)
			if err != OK:
				push_error("pack failed %s" % b)
				quit(1)
				return
			var path := "res://world/blocks/block_%s.scn" % BlockCoords.block_id(b)
			err = ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
			var far := BlockGenerator.generate_far_mesh(b, 71995)
			var far_path := "res://world/blocks/far_%s.res" % BlockCoords.block_id(b)
			ResourceSaver.save(far, far_path, ResourceSaver.FLAG_COMPRESS)
			var size := FileAccess.get_file_as_bytes(path).size() + FileAccess.get_file_as_bytes(far_path).size()
			total += size
			print("block %s: %d buildings, %d tris, %d KB, %d ms" % [BlockCoords.block_id(b), node.get_meta("buildings"), node.get_meta("triangles"), size / 1024, Time.get_ticks_msec() - t0])
			node.free()
	print("baked %.1f MB in %.1f s" % [total / 1048576.0, (Time.get_ticks_msec() - t_all) / 1000.0])
	quit(0)


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)
