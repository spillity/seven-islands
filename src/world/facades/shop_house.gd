extends RefCounted
## Plain concrete building with shops below and flats above, the filler of
## most streets: painted boards, caged windows, small balconies, air
## conditioners, a flat roof with tanks. The area's rules decide how much of
## each it gets.


static func build(f: Facade) -> void:
	_shape(f)
	var fh := Facade.FLOOR_H
	f.shops(0.7)
	f.ledge(0, 3.75 if f.ar.get("sign_stack", 0) else 3.68, f.w, 0.14, 0.7, Areas.shade(f.wall, 0.85))
	var win: String = ["win_slide", "win_deco", "win_slide", "win_%d" % (hash(f.bd.seed_v) % 4)][hash(f.bd.seed_v + 2) % 4]
	for fl in range(1, f.floors):
		var y := fl * fh
		for i in f.bays:
			var x := f.bay_x(i)
			var ww := f.bay_w * 0.52
			f.window(win, x, y + 0.85, ww, 1.45)
			f.detail.box(Vector3(x, y + 2.42, 0.25), Vector3(ww + 0.4, 0.08, 0.5), Areas.shade(f.wall, 0.9))
			var r := f.rng.randf()
			if r < float(f.ar.cage):
				f.cage(x, y + 0.7, ww + 0.3, fl)
			elif r < float(f.ar.cage) + float(f.ar.balcony) * 0.5:
				f.balcony(x, y, f.bay_w - 0.3, 1.0, "railing", f.wall, fl)
				f.shade_under(x, y, f.bay_w - 0.2)
			if f.chance("ac"):
				f.ac(x + ww * 0.5 + 0.42, y + 0.6)
	f.stains()
	f.detail.box(Vector3(f.w * 0.5 - 0.2, f.h * 0.5, 0.08), Vector3(0.12, f.h, 0.12), Areas.shade(Palette.GRILLE, 0.8))


static func far(f: Facade) -> void:
	_shape(f)


static func _shape(f: Facade) -> void:
	f.body("bay_plain")
	f.flat_roof(f.h)
