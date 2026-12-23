extends RefCounted
## Old textile mill: a long wall of blackened brick right on the street, tall
## segment-arched windows between piers, stone bands, and a saw-tooth
## north-light roof behind. Some keep their tall round chimney, some have a
## glass box built on top, some a big arched gate. With a yard, a high brick
## compound wall stands along the street.

const TOOTH := 3.0      ## height of a roof tooth


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var hw := f.w * 0.5
	var wh: float = s.wh
	var brick: Color = s.brick
	var stone: Color = s.stone
	var walled := f.yard >= 1.2
	var gated := hash(f.bd.seed_v + 63) % 3 == 0
	var gate := -1 if walled or not gated else hash(f.bd.seed_v + 64) % f.bays

	# brick piers between the bays
	det.tile("brick", Vector2(1.6, 1.6))
	for i in f.bays + 1:
		var x := clampf(-hw + i * f.bay_w, -hw + 0.23, hw - 0.23)
		det.box(Vector3(x, (wh + 0.7) * 0.5, 0.11), Vector3(0.45, wh + 0.7, 0.22), Areas.shade(brick, 1.1), Basis.IDENTITY, true)
	det.tile()

	# small shops let into the wall, where the area's signs hit
	var shop := -1
	if not walled and f.bays > 1 and f.chance("sign"):
		shop = f.rng.randi() % f.bays
		if shop == gate:
			shop = (shop + 1) % f.bays
		f.shops(0.75, 0.24, shop, shop + 1)

	var ww := minf(1.45, f.bay_w - 0.8)
	for fl: int in s.rows:
		for i in f.bays:
			if (i == gate and fl < 2) or (i == shop and fl == 0):
				continue
			_tall_window(f, f.bay_x(i), fl * fh + 0.6, ww, stone)

	if gate >= 0:
		_gate(f, f.bay_x(gate), minf(1.2, f.bay_w * 0.5 - 0.25), 2.7, 0.3, stone)
	# rain pipes
	for side: float in [-1.0, 1.0]:
		if f.rng.randf() < 0.6:
			det.box(Vector3(side * (hw - 0.55), wh * 0.5, 0.09), Vector3(0.12, wh, 0.12), Palette.GRILLE)

	if s.glass:
		# mullions on the new top floor, and a rail along the old parapet
		var gw: float = s.gw
		for i in 6:
			det.box(Vector3(-gw * 0.5 + gw * i / 5.0, wh + s.gh * 0.5, s.gz + 0.04), Vector3(0.1, s.gh, 0.06), f.trim)
		det.box(Vector3(0, wh + 1.5, -0.18), Vector3(f.w - 0.2, 0.08, 0.08), Palette.GRILLE)
		f.spots.append({"k": "roof", "h": wh, "w": f.w - 1.0, "d": 1.5, "wall": f.wall})

	if walled:
		# the same gate place compound() is about to pick
		var was := f.rng.state
		var gx := f.rng.randf_range(-0.25, 0.25) * f.w
		f.rng.state = was
		var half := 1.7 if f.w > 11.0 else 1.0
		f.compound(3.0, Areas.shade(brick, 0.92), "brick", 0.6)
		f.ledge(-hw * 0.5 + (gx - half) * 0.5, 3.06, gx - half + hw, 0.14, 0.02, stone)
		det.box(Vector3((-hw + gx - half) * 0.5, 3.06, f.yard - 0.12), Vector3(gx - half + hw, 0.14, 0.34), stone)
		det.box(Vector3((hw + gx + half) * 0.5, 3.06, f.yard - 0.12), Vector3(hw - gx - half, 0.14, 0.34), stone)
		if gated:
			_gate(f, gx, half - 0.22, 3.2, f.yard - 0.2, stone)


static func far(f: Facade) -> void:
	_shape(f)


static func _shape(f: Facade) -> Dictionary:
	f.set_bays(2.8)
	var hs := hash(f.bd.seed_v + 61)
	var fh := Facade.FLOOR_H
	var m := f.shell
	var hw := f.w * 0.5
	var rows := clampi(f.floors, 2, 3)
	var wh := rows * fh + 0.4
	var soot := 0.74 + 0.26 * float(hs & 0xFF) / 255.0
	var brick := Areas.shade(f.ar.brick, soot)
	var stone := Areas.shade(f.wall, 0.82)
	var chimney := hash(f.bd.seed_v + 62) % 7 == 0
	var glass := not chimney and hash(f.bd.seed_v + 65) % 4 == 0

	m.tile("brick", Vector2(1.6, 1.6))
	m.box(Vector3(0, wh * 0.5, -f.d * 0.5), Vector3(f.w, wh, f.d), brick, Basis.IDENTITY, true)
	# the front wall carries on up as a parapet
	m.box(Vector3(0, wh + 0.35, -0.18), Vector3(f.w, 0.7, 0.36), brick)
	m.tile()
	# stone bands and coping
	m.box(Vector3(0, fh, 0.14), Vector3(f.w, 0.24, 0.28), stone)
	m.box(Vector3(0, wh + 0.76, -0.1), Vector3(f.w, 0.18, 0.66), stone)
	m.box(Vector3(0, wh - 0.15, 0.14), Vector3(f.w, 0.3, 0.28), Areas.shade(stone, 0.9))

	var s := {"wh": wh, "rows": rows, "brick": brick, "stone": stone, "glass": glass}
	var pane := Color(f.wall.r * 0.62, f.wall.g * 0.8, f.wall.b * 0.92)
	if glass:
		# converted: a glass box set back on top
		var gw := f.w - 1.6
		var gz := -1.8
		var gd := f.d + gz - 0.6
		var gh := 3.4 if (hs >> 8) % 2 == 0 else 6.4
		m.tile("curtain", Vector2(gw / maxi(1, roundi(gw / 3.6)), fh), Vector2(gw * 0.5, -0.4))
		m.box(Vector3(0, wh + gh * 0.5, gz - gd * 0.5), Vector3(gw, gh, gd), pane)
		m.tile()
		m.box(Vector3(0, wh + gh + 0.12, gz - gd * 0.5), Vector3(gw + 0.8, 0.24, gd + 0.8), f.trim, Basis.IDENTITY, false, false)
		s.gw = gw
		s.gz = gz
		s.gh = gh
	elif (hs >> 12) % 3 != 0:
		_teeth_across(f, wh, clampi(roundi(f.w / 5.0), 3, 5), pane)
	else:
		_teeth_back(f, wh, clampi(roundi(f.d / 4.2), 3, 4), pane)
	if chimney:
		var side := -1.0 if hs & 256 else 1.0
		_chimney(f, Vector3(side * (hw - minf(2.4, f.w * 0.3)), 0, -f.d * 0.55), brick)
	return s


## Teeth side by side, so the saw shows from the street: a steep glazed face
## and a long slope on each, brick gables front and back.
static func _teeth_across(f: Facade, y: float, n: int, pane: Color) -> void:
	var m := f.shell
	var tw := f.w / n
	var z0 := -0.45
	var z1 := -f.d + 0.1
	var top := y + TOOTH
	for i in n:
		var a := -f.w * 0.5 + i * tw
		var b := a + tw
		var p := a + minf(0.5, tw * 0.2)
		m.tile("curtain", Vector2(2.4, TOOTH), Vector2(0, 0))
		m.face(Vector3(a, y, z1), Vector3(a, y, z0), Vector3(p, top, z0), Vector3(p, top, z1), pane)
		m.tile("metal", Vector2(1.6, 1.6))
		m.face(Vector3(b, y, z0), Vector3(b, y, z1), Vector3(p, top, z1), Vector3(p, top, z0), Areas.shade(f.roof, 1.05))
		m.tile("brick", Vector2(1.6, 1.6))
		m.face(Vector3(a, y, z0), Vector3(b, y, z0), Vector3(p, top, z0), Vector3(p, top, z0), Areas.shade(f.ar.brick, 1.05))
		m.face(Vector3(b, y, z1), Vector3(a, y, z1), Vector3(p, top, z1), Vector3(p, top, z1), f.ar.brick)
		m.tile()
		m.beam(Vector3(p, top, z0 + 0.1), Vector3(b, y + 0.1, z0 + 0.1), 0.18, f.trim)


## Teeth one behind another, ridges along the street, glass facing it.
static func _teeth_back(f: Facade, y: float, n: int, pane: Color) -> void:
	var m := f.shell
	var hw := f.w * 0.5
	var run := (f.d - 0.7) / n
	var top := y + TOOTH
	for i in n:
		var z0 := -0.6 - i * run
		var z1 := z0 - run
		var p := z0 - 0.4
		m.tile("curtain", Vector2(2.4, TOOTH))
		m.face(Vector3(-hw, y, z0), Vector3(hw, y, z0), Vector3(hw, top, p), Vector3(-hw, top, p), pane)
		m.tile("roof_tile", Vector2(2.4, 2.4))
		m.face(Vector3(hw, y, z1), Vector3(-hw, y, z1), Vector3(-hw, top, p), Vector3(hw, top, p), f.roof)
		m.tile("brick", Vector2(1.6, 1.6))
		m.face(Vector3(hw, y, z0), Vector3(hw, y, z1), Vector3(hw, top, p), Vector3(hw, top, p), f.ar.brick)
		m.face(Vector3(-hw, y, z1), Vector3(-hw, y, z0), Vector3(-hw, top, p), Vector3(-hw, top, p), f.ar.brick)
		m.tile()
		m.beam(Vector3(-hw + 0.1, top, p), Vector3(hw - 0.1, top, p), 0.2, f.trim)


## Tapered round brick chimney, 28 m, banded, with a dark cap.
static func _chimney(f: Facade, at: Vector3, brick: Color) -> void:
	var m := f.shell
	var k := minf(1.0, f.w / 10.0)
	var dark := Areas.shade(brick, 0.45)
	for i in 4:
		var r := (1.55 - i * 0.22) * k
		m.tile("brick", Vector2(1.0 / 6.0, 1.6))
		StreetLife._cyl(m, at + Vector3(0, i * 7.0, 0), r, 7.0, Areas.shade(brick, 1.12), 8)
		m.tile()
		if i > 0:
			StreetLife._cyl(m, at + Vector3(0, i * 7.0 - 0.25, 0), r + 0.3 * k, 0.5, dark if i == 2 else Areas.shade(f.wall, 0.8), 8)
	StreetLife._cyl(m, at + Vector3(0, 27.4, 0), 1.2 * k, 1.3, dark, 8)


## A tall window with a stone sill and a shallow segment arch over it.
static func _tall_window(f: Facade, x: float, y: float, width: float, stone: Color) -> void:
	var det := f.detail
	var top := y + 2.15
	f.window("win_arch", x, y, width, 2.15, Areas.shade(f.wall, 0.62))
	det.box(Vector3(x, y - 0.06, 0.09), Vector3(width + 0.24, 0.12, 0.18), stone)
	var a := width * 0.5 + 0.12
	var pts: Array[Vector2] = [Vector2(-a, -0.22), Vector2(-a * 0.45, 0.04), Vector2(a * 0.45, 0.04), Vector2(a, -0.22)]
	for i in 3:
		var p := pts[i]
		var q := pts[i + 1]
		det.face(Vector3(x + p.x, top + p.y, 0.075), Vector3(x + q.x, top + q.y, 0.075),
			Vector3(x + q.x, top + q.y + 0.3, 0.075), Vector3(x + p.x, top + p.y + 0.3, 0.075), stone)


## Big double door at z under a round stone arch, `half` wide each way.
static func _gate(f: Facade, x: float, half: float, spring: float, z: float, stone: Color) -> void:
	var det := f.detail
	var wood := Areas.shade(f.wood, 0.85)
	det.box(Vector3(x, spring * 0.5, z), Vector3(half * 2.0, spring, 0.08), wood)
	det.box(Vector3(x, spring * 0.5, z + 0.05), Vector3(0.1, spring, 0.04), Areas.shade(wood, 0.5))
	for y: float in [0.6, spring - 0.5]:
		det.box(Vector3(x, y, z + 0.05), Vector3(half * 1.9, 0.12, 0.03), Palette.GRILLE)
	for side: float in [-1.0, 1.0]:
		det.box(Vector3(x + side * (half + 0.13), spring * 0.5, z + 0.06), Vector3(0.26, spring, 0.2), stone)
	var mid := Vector3(x, spring, z + 0.16)
	var prev := Vector3(-1, 0, 0)
	for k in range(1, 8):
		var t := PI - PI * k / 7.0
		var p := Vector3(cos(t), sin(t), 0)
		# the dark fan light, then the ring of stones round it
		det.face(mid + prev * half, mid + p * half, mid + p * (half + 0.34), mid + prev * (half + 0.34), stone, true)
		det.face(mid, mid + p * half, mid + prev * half, mid + prev * half, Areas.shade(wood, 0.55), true)
		prev = p
