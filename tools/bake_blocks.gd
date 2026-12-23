extends SceneTree
## Bakes every land block to res://world/blocks as compressed scenes.
## With --cells, bakes the real-street map's cells to res://world/cells
## instead (the game uses those; the bench uses the grid blocks).
## Run: godot --headless --path . -s res://tools/bake_blocks.gd [-- --cells] [--only=2_3] [--month=6]
## Faster: run --part=0/4 to --part=3/4 side by side, then --stamp.

func _init() -> void:
	var only := ""
	var cells := false
	var month := 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		elif a == "--cells":
			cells = true
		elif a.begins_with("--month="):
			month = int(a.substr(8))
		elif a == "--stamp":
			_stamp("res://world/cells")
			quit(0)
			return
	if cells:
		_bake_cells(only, month)
		return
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


func _bake_cells(only: String, month: int) -> void:
	var dir := "res://world/cells"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var map := MapData.get_map()
	var n := map.cells()
	var total := 0
	var count := 0
	var nth := -1
	var part := Vector2i(0, 1)          # --part=1/4: every fourth cell, so four processes can share a bake
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			var bits := a.trim_prefix("--part=").split("/")
			part = Vector2i(int(bits[0]), maxi(1, int(bits[1])))
	var t_all := Time.get_ticks_msec()
	for z in n.y:
		for x in n.x:
			var b := Vector2i(x, z)
			if map.cell_land(b) <= 0.0:
				continue
			if only != "" and BlockCoords.block_id(b) != only:
				continue
			var open := false
			for zz: float in [z * MapData.CELL + 1.0, (z + 0.5) * MapData.CELL, (z + 1) * MapData.CELL - 1.0]:
				open = open or map.district_open(Vector3(0, 0, zz), month)
			if not open:
				continue
			nth += 1
			if nth % part.y != part.x:
				continue
			var node := CityCell.generate(b, 71995)
			_own(node, node)
			var ps := PackedScene.new()
			ps.pack(node)
			var path := "%s/block_%s.scn" % [dir, BlockCoords.block_id(b)]
			ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
			var far_path := "%s/far_%s.res" % [dir, BlockCoords.block_id(b)]
			ResourceSaver.save(CityCell.generate_far_mesh(b, 71995), far_path, ResourceSaver.FLAG_COMPRESS)
			total += FileAccess.get_file_as_bytes(path).size() + FileAccess.get_file_as_bytes(far_path).size()
			count += 1
			node.free()
	if only == "" and part.y == 1:
		_stamp(dir)
	print("baked %d cells, %.1f MB in %.1f s" % [count, total / 1048576.0, (Time.get_ticks_msec() - t_all) / 1000.0])
	quit(0)


## Marks the baked cells as matching the map. After a bake in parts, run once with --stamp.
func _stamp(dir: String) -> void:
	var stamp := Resource.new()
	stamp.set_meta("map", FileAccess.get_md5(MapData.MAP_JSON))
	ResourceSaver.save(stamp, dir + "/stamp.res")


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)
