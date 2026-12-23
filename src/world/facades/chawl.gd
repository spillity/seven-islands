extends RefCounted
## The old city chawl: shops at street level, an open timber corridor along
## every floor above with washing and people, tall louvred doors behind it,
## and a Mangalore-tile roof with deep eaves. (The reel-look thread will add
## its hand-painted chawl beside this one.)

const OUT := 1.25       ## corridor depth


static func build(f: Facade) -> void:
	f.set_bays(3.0)
	var tiled := _shape(f)
	var fh := Facade.FLOOR_H
	# stair passage somewhere along the shops
	var door := hash(f.bd.seed_v + 3) % f.bays if f.bays > 2 else -1
	if door >= 0:
		f.shops(0.65, 0.0, 0, door)
		f.shops(0.65, 0.0, door + 1)
		f.entrance(f.bay_x(door), 1.5)
	else:
		f.shops(0.65)
	for fl in range(1, f.floors):
		var y := fl * fh
		f.gallery(y, OUT, f.wood, fl)
		for i in f.bays:
			var r := f.rng.randf()
			var tint := Areas.shade(f.wood, 1.9) if r < 0.6 else Areas.shade(f.trim, 0.95)
			f.window("win_louvre", f.bay_x(i) - f.bay_w * 0.18, y + 0.16, 1.05, 2.3, tint)
			f.window("win_%d" % (f.rng.randi() % 4), f.bay_x(i) + f.bay_w * 0.24, y + 1.05, 0.95, 1.2)
	# brackets under the first corridor, over the shop boards
	for i in f.bays + 1:
		var x := clampf(-f.w * 0.5 + i * f.bay_w, -f.w * 0.5 + 0.1, f.w * 0.5 - 0.1)
		f.detail.beam(Vector3(x, fh - 0.75, 0.02), Vector3(x, fh, OUT - 0.15), 0.11, f.wood)
	f.stains()
	if not tiled and f.rng.randf() < 0.5:
		f.detail.box(Vector3(f.w * 0.5 - 0.15, f.h * 0.5, 0.08), Vector3(0.12, f.h, 0.12), Areas.shade(Palette.GRILLE, 0.9))


static func far(f: Facade) -> void:
	f.set_bays(3.0)
	_shape(f)


static func _shape(f: Facade) -> bool:
	f.body("bay_louvre")
	# four in five keep the tiled roof, the rest were redone flat
	var tiled := hash(f.bd.seed_v + 9) % 5 != 0
	if tiled:
		f.tiled_roof(f.h, OUT + 0.35, 0.42)
		# a blue tarpaulin patch where the tiles leak
		if hash(f.bd.seed_v + 11) % 5 == 0:
			var x := -f.w * 0.2
			var e := OUT + 0.35
			f.shell.tile("tarp", Vector2(1.5, 1.5))
			f.shell.face(Vector3(x - 1.6, f.h + 0.36, e - 0.9), Vector3(x + 1.6, f.h + 0.36, e - 0.9), Vector3(x + 1.6, f.h + 1.52, e - 3.7), Vector3(x - 1.6, f.h + 1.52, e - 3.7), Palette.TARP)
			f.shell.tile()
	else:
		f.flat_roof(f.h)
		f.shell.tile("plaster", Vector2(2, 2))
		f.shell.box(Vector3(0, f.h + 0.08, OUT * 0.5), Vector3(f.w, 0.16, OUT), Areas.shade(f.wall, 0.84))
		f.shell.tile()
	return tiled
