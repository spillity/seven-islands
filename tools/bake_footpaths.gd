extends SceneTree
## Measures every footpath of the map once (Footways._measure) and writes
## data/map/footpaths.bin, which the game reads at the start. Run it again
## after the map changes, about 15 seconds:
##   godot --headless -s res://tools/bake_footpaths.gd


func _initialize() -> void:
	Footways.reset()
	var keys := PackedInt32Array()
	var oks := PackedByteArray()
	var spans := PackedVector2Array()
	var sizes := PackedInt32Array()
	var rooms := PackedByteArray()
	for e in MapData.get_map().e_len.size():
		for side: float in [1.0, -1.0]:
			var k := Footways.key(e, side)
			keys.append(k)
			oks.append(int(Footways.ok(e, side)))
			spans.append(Footways._span.get(k, Vector2.INF))
			var room: PackedFloat32Array = Footways._room.get(k, PackedFloat32Array())
			sizes.append(room.size())
			for r in room:
				var at := 0
				while not is_equal_approx(Footways.ROOMS[at], r):
					at += 1
				rooms.append(at)
	var f := FileAccess.open_compressed(Footways.BAKED, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var([Footways.map_mark(), keys, oks, spans, sizes, rooms])
	f.close()
	print("footpaths.bin: %d paths, %d fit to walk" % [keys.size(), oks.count(1)])
	quit()
