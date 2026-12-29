extends SceneTree
## How long streets take to build, which the browser does while you play:
##   godot --headless --path . -s res://tools/art/cell_time.gd
## Builds the cells round some busy spots three times and prints the best total.

func _init() -> void:
	var map := MapData.get_map()
	var best := 1e12
	var tris := 0
	for run in 3:
		var t := Time.get_ticks_usec()
		tris = 0
		for p: Vector2 in [Vector2(1340, 4308), Vector2(1771, 4538), Vector2(1865, 4887), Vector2(2763, 1351)]:
			var c := Vector2i(int(p.x / MapData.CELL), int(p.y / MapData.CELL))
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var n := CityCell.generate(c + Vector2i(dx, dz), 71995)
					tris += int(n.get_meta("triangles"))
					n.free()
		best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
	print("CELLS 36 built in %.0f ms, %d triangles" % [best, tris])
	quit()
