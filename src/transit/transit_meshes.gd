class_name TransitMeshes
extends RefCounted
## Meshes for the public transport network, on the shared city atlas like
## everything else (one material, vertex colours, painted tiles): local
## train cars, bus stop shelters, station platforms with canopies, and level
## crossing barriers. Generic designs only, invented liveries (rename list).
##
## Train cars: origin at rail-top height on the track centre, length along Z,
## front (cab end) at -Z. 20 m body, 3.66 m wide, floor 1.2 m above the rail.
## Ordinary locals have open doorways with no doors: people stand in them.

const CAR_LEN := 20.0
const CAR_W := 3.66
const FLOOR := 1.2
const ROOF := 3.95
const DOORS := [-6.6, 0.0, 6.6]           ## doorway centres along the car
const DOOR_W := 1.3
const CREAM := Color(0.86, 0.82, 0.70)
const GREY := Color(0.30, 0.30, 0.32)
const DARK := Color(0.10, 0.10, 0.11)
const INSIDE := Color(0.20, 0.19, 0.17)
const STEEL := Color(0.55, 0.56, 0.58)
const SKINS := [Color(0.55, 0.40, 0.31), Color(0.45, 0.32, 0.25), Color(0.62, 0.47, 0.37)]
const SHIRTS := [Color(0.85, 0.85, 0.82), Color(0.35, 0.45, 0.65), Color(0.70, 0.30, 0.25), Color(0.30, 0.50, 0.40),
	Color(0.80, 0.70, 0.40), Color(0.55, 0.35, 0.55), Color(0.25, 0.25, 0.28)]
const YELLOW := Color(0.96, 0.80, 0.16)

static var _cache := {}


static func _box(m: MeshBuilder, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	m.box(c, s, col, b, false, false)


## One local-train car. `cab` 1 puts a driving cab at the front (-Z), -1 at
## the back (+Z), 0 none. `ladies` paints the ladies-compartment stripes.
## `crowd` 0..1 fills the doorways and windows with commuters.
static func train_car(line_color: Color, cab: int, ladies: bool, motor: bool, crowd: float, variant: int) -> ArrayMesh:
	var key := "car_%s_%d_%s_%s_%d_%d" % [line_color.to_html(), cab, ladies, motor, int(crowd * 4), variant % 4]
	if _cache.has(key):
		return _cache[key]
	var m := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var hw := CAR_W * 0.5
	var hl := CAR_LEN * 0.5
	var body_lo := FLOOR - 0.35
	# underframe, equipment boxes, bogies and wheels
	m.tile("metal", Vector2(1, 1))
	_box(m, Vector3(0, body_lo - 0.18, 0), Vector3(CAR_W - 0.5, 0.36, CAR_LEN - 1.0), DARK)
	for z in [-3.5, 0.5, 3.8]:
		_box(m, Vector3(0, body_lo - 0.55, z), Vector3(2.2, 0.55, 1.8 + rng.randf() * 1.2), GREY * 0.7)
	for bz: float in [-7.0, 7.0]:
		_box(m, Vector3(0, 0.55, bz), Vector3(2.4, 0.45, 2.9), DARK)
		for wz: float in [-1.1, 1.1]:
			for wx: float in [-0.84, 0.84]:
				m.tile("wheel", Vector2.ONE, Vector2.ZERO, true, true, "black")
				_box(m, Vector3(wx * 1.12, 0.46, bz + wz), Vector3(0.9, 0.92, 0.14), Color.WHITE, Basis(Vector3.UP, PI * 0.5 * signf(wx)))
		m.tile("metal", Vector2(1, 1))
	# body shell: lower panel, window band, upper panel, roof
	m.tile("panel", Vector2(4.0, 3.0), Vector2(0, FLOOR + 2.0))
	_box(m, Vector3(0, body_lo + 0.55, 0), Vector3(CAR_W, 1.1, CAR_LEN), CREAM)
	_box(m, Vector3(0, FLOOR + 2.25, 0), Vector3(CAR_W, 0.55, CAR_LEN), CREAM * 1.02)
	m.tile()
	_box(m, Vector3(0, body_lo + 1.0, 0), Vector3(CAR_W + 0.02, 0.22, CAR_LEN + 0.02), line_color)       # waist stripe
	_box(m, Vector3(0, FLOOR + 2.46, 0), Vector3(CAR_W + 0.02, 0.12, CAR_LEN + 0.02), line_color * 0.85)  # cant rail stripe
	m.tile("metal", Vector2(2, 2))
	_box(m, Vector3(0, ROOF - 0.2, 0), Vector3(CAR_W - 0.1, 0.22, CAR_LEN), STEEL * 0.9)
	_box(m, Vector3(0, ROOF - 0.04, 0), Vector3(CAR_W - 0.8, 0.14, CAR_LEN - 0.2), STEEL * 0.82)
	for z in range(-8, 9, 4):
		_box(m, Vector3(0, ROOF + 0.06, z), Vector3(0.9, 0.16, 0.9), STEEL * 0.7)      # roof vents
	if motor:
		_box(m, Vector3(0, ROOF + 0.12, -5.0), Vector3(1.2, 0.2, 1.6), GREY)
		m.beam(Vector3(-0.5, ROOF + 0.2, -5.4), Vector3(0.0, ROOF + 1.0, -5.0), 0.06, DARK)
		m.beam(Vector3(0.5, ROOF + 0.2, -5.4), Vector3(0.0, ROOF + 1.0, -5.0), 0.06, DARK)
		_box(m, Vector3(0, ROOF + 1.02, -5.0), Vector3(1.6, 0.05, 0.12), DARK)          # pantograph head
	# both sides: window band with grilles, open doorways
	for side: float in [-1.0, 1.0]:
		var x := side * (hw + 0.01)
		var face := Basis(Vector3.UP, PI * 0.5 * side)
		# window band between doorways
		var spans := [[-hl + (1.6 if cab == 1 else 0.4), DOORS[0] - DOOR_W * 0.5 - 0.3],
			[DOORS[0] + DOOR_W * 0.5 + 0.3, DOORS[1] - DOOR_W * 0.5 - 0.3],
			[DOORS[1] + DOOR_W * 0.5 + 0.3, DOORS[2] - DOOR_W * 0.5 - 0.3],
			[DOORS[2] + DOOR_W * 0.5 + 0.3, hl - (1.6 if cab == -1 else 0.4)]]
		for sp in spans:
			var z0: float = sp[0]
			var z1: float = sp[1]
			var n := maxi(1, int((z1 - z0) / 1.25))
			var wl := (z1 - z0) / n
			for i in n:
				var zc := z0 + wl * (i + 0.5)
				m.tile("glass", Vector2(1.2, 0.8))
				_box(m, Vector3(x, FLOOR + 1.35, zc), Vector3(0.03, 0.95, wl - 0.22), Color(0.42, 0.42, 0.40))
				m.tile()
				for b in 3:
					_box(m, Vector3(x + side * 0.02, FLOOR + 1.35, zc - wl * 0.3 + wl * 0.3 * b), Vector3(0.03, 0.95, 0.03), STEEL * 0.6)
				_box(m, Vector3(x + side * 0.02, FLOOR + 1.35, zc), Vector3(0.03, 0.03, wl - 0.2), STEEL * 0.6)
				# heads at the windows
				if rng.randf() < crowd * 0.8:
					var sk: Color = SKINS[rng.randi() % SKINS.size()]
					_box(m, Vector3(x - side * 0.35, FLOOR + 1.3, zc + rng.randf_range(-0.2, 0.2)), Vector3(0.2, 0.24, 0.2), sk)
					_box(m, Vector3(x - side * 0.4, FLOOR + 1.06, zc), Vector3(0.24, 0.3, 0.42), SHIRTS[rng.randi() % SHIRTS.size()])
		for dz: float in DOORS:
			# doorway: dark opening, steel frame, step, grab poles
			m.tile()
			_box(m, Vector3(x - side * 0.02, FLOOR + 1.0, dz), Vector3(0.06, 2.05, DOOR_W), INSIDE)
			_box(m, Vector3(x, FLOOR + 2.07, dz), Vector3(0.06, 0.1, DOOR_W + 0.16), STEEL)
			_box(m, Vector3(x, FLOOR + 1.0, dz - DOOR_W * 0.5 - 0.05), Vector3(0.07, 2.1, 0.08), STEEL)
			_box(m, Vector3(x, FLOOR + 1.0, dz + DOOR_W * 0.5 + 0.05), Vector3(0.07, 2.1, 0.08), STEEL)
			_box(m, Vector3(x - side * 0.15, FLOOR - 0.03, dz), Vector3(0.3, 0.06, DOOR_W), GREY)
			_box(m, Vector3(x + side * 0.05, FLOOR - 0.45, dz), Vector3(0.12, 0.05, DOOR_W - 0.2), GREY)      # footboard
			_box(m, Vector3(x - side * 0.12, FLOOR + 1.0, dz), Vector3(0.05, 1.9, 0.05), STEEL * 1.2)          # centre pole
			if ladies:
				for k in 4:
					_box(m, Vector3(x + side * 0.005, FLOOR + 0.2 + k * 0.5, dz - DOOR_W * 0.5 - 0.35), Vector3(0.02, 0.22, 0.42),
						Color(0.2, 0.55, 0.25) if k % 2 == 0 else Color(0.8, 0.2, 0.25))
			# commuters standing in (and leaning out of) the doorway
			var n_door := int(roundf(rng.randf() * 3.0 * crowd))
			for k in n_door:
				var sk: Color = SKINS[rng.randi() % SKINS.size()]
				var sh: Color = SHIRTS[rng.randi() % SHIRTS.size()]
				var zz := dz + rng.randf_range(-0.35, 0.35)
				var lean := (0.12 + rng.randf() * 0.18) if k == 0 else -0.1 - k * 0.25
				var px := x + side * lean
				_box(m, Vector3(px - side * 0.05, FLOOR + 0.42, zz), Vector3(0.26, 0.84, 0.3), Color(0.22, 0.22, 0.26))
				_box(m, Vector3(px, FLOOR + 1.12, zz), Vector3(0.3, 0.58, 0.42), sh)
				_box(m, Vector3(px + side * 0.03, FLOOR + 1.55, zz), Vector3(0.2, 0.24, 0.2), sk)
				_box(m, Vector3(px + side * 0.02, FLOOR + 1.69, zz), Vector3(0.21, 0.06, 0.21), Color(0.06, 0.05, 0.05))
				if k == 0:
					m.beam(Vector3(px, FLOOR + 1.3, zz + 0.18), Vector3(x - side * 0.12, FLOOR + 1.8, zz + 0.15), 0.07, sk)
		# car number and coach class panel
		_box(m, Vector3(x + side * 0.01, body_lo + 0.55, -hl + 2.2), Vector3(0.02, 0.18, 0.8), YELLOW if not ladies else Color(0.2, 0.55, 0.25))
	# ends: gangway cover or cab
	for end: float in [-1.0, 1.0]:
		var z := end * (hl + 0.01)
		var is_cab := (cab == 1 and end < 0) or (cab == -1 and end > 0)
		if is_cab:
			var flip := Basis(Vector3.UP, PI) if end < 0 else Basis.IDENTITY
			_box(m, Vector3(0, body_lo + 0.7, z), Vector3(CAR_W, 1.4, 0.04), line_color, flip)
			m.tile("glass", Vector2(1.2, 0.8))
			_box(m, Vector3(-0.85, FLOOR + 1.45, z + end * 0.01), Vector3(1.3, 0.9, 0.04), Color(0.3, 0.32, 0.34), flip)
			_box(m, Vector3(0.85, FLOOR + 1.45, z + end * 0.01), Vector3(1.3, 0.9, 0.04), Color(0.3, 0.32, 0.34), flip)
			m.tile()
			_box(m, Vector3(0, FLOOR + 1.45, z + end * 0.02), Vector3(0.16, 0.9, 0.05), CREAM, flip)
			_box(m, Vector3(0, FLOOR + 2.2, z + end * 0.02), Vector3(1.4, 0.3, 0.05), DARK, flip)                    # destination board
			_box(m, Vector3(0, FLOOR + 2.2, z + end * 0.04), Vector3(1.0, 0.14, 0.02), Color(1.0, 0.55, 0.15), flip)  # lit letters
			for hx: float in [-1.2, 1.2]:
				_box(m, Vector3(hx, body_lo + 0.9, z + end * 0.03), Vector3(0.24, 0.16, 0.04), Color(1.0, 0.97, 0.85), flip)
			_box(m, Vector3(0, ROOF - 0.1, z + end * 0.03), Vector3(0.3, 0.2, 0.06), Color(1.0, 0.97, 0.85), flip)
			_box(m, Vector3(0, body_lo - 0.3, z + end * 0.25), Vector3(2.6, 0.35, 0.5), DARK)                        # cowcatcher
		else:
			_box(m, Vector3(0, FLOOR + 1.0, z), Vector3(1.2, 2.2, 0.3), DARK)
			_box(m, Vector3(0, FLOOR + 1.1, z), Vector3(CAR_W - 0.2, 2.8, 0.04), CREAM * 0.9)
	var mesh := m.build(WorldMaterials.world())
	_cache[key] = mesh
	return mesh


## Bus stop shelter, local: kerb side +Z (the road), along X. Steel frame,
## sloped roof with the operator's colour band, back panel with a painted
## advert, bench, and the route-number flag on a pole at the kerb.
static func shelter(variant: int) -> ArrayMesh:
	var key := "shelter_%d" % (variant % 3)
	if _cache.has(key):
		return _cache[key]
	var m := MeshBuilder.new()
	var red := Color(0.72, 0.14, 0.11)
	var L := 4.2
	m.tile("metal", Vector2(1, 1))
	for x: float in [-L * 0.5 + 0.1, L * 0.5 - 0.1]:
		_box(m, Vector3(x, 1.25, -0.55), Vector3(0.08, 2.5, 0.08), STEEL * 0.8)
		_box(m, Vector3(x, 1.35, 0.35), Vector3(0.08, 2.7, 0.08), STEEL * 0.8)
	m.tile("metal", Vector2(2, 2))
	_box(m, Vector3(0, 2.66, -0.05), Vector3(L + 0.3, 0.08, 1.6), STEEL * 0.95, Basis(Vector3.RIGHT, -0.1))
	m.tile()
	_box(m, Vector3(0, 2.55, 0.74), Vector3(L + 0.3, 0.26, 0.05), red)                                       # fascia
	_box(m, Vector3(0, 2.555, 0.765), Vector3(1.0, 0.16, 0.01), Color(0.95, 0.92, 0.85))                     # SBT plate
	# back panel: advert hoarding
	m.tile("sign_%d" % (variant % 8), Vector2.ONE, Vector2.ZERO, true, true, "metal")
	_box(m, Vector3(0, 1.45, -0.6), Vector3(L - 0.4, 1.5, 0.05), Color.WHITE)
	m.tile()
	_box(m, Vector3(0, 0.35, -0.6), Vector3(L - 0.4, 0.6, 0.04), STEEL * 0.6)
	# bench
	_box(m, Vector3(0, 0.45, -0.3), Vector3(L - 0.8, 0.06, 0.4), Color(0.45, 0.30, 0.18))
	for x: float in [-1.4, 0.0, 1.4]:
		_box(m, Vector3(x, 0.22, -0.3), Vector3(0.06, 0.44, 0.36), STEEL * 0.6)
	# route flag pole at the kerb
	_box(m, Vector3(L * 0.5 + 0.6, 1.5, 0.75), Vector3(0.07, 3.0, 0.07), STEEL)
	_box(m, Vector3(L * 0.5 + 0.6, 2.85, 0.75), Vector3(0.06, 0.5, 0.5), red)
	_box(m, Vector3(L * 0.5 + 0.6, 2.15, 0.75), Vector3(0.05, 0.7, 0.36), Color(0.95, 0.92, 0.85))
	# kerb paint: the yellow box where the bus pulls in
	_box(m, Vector3(0, -0.13, 1.6), Vector3(12.0, 0.01, 0.15), YELLOW)
	var mesh := m.build(WorldMaterials.world())
	_cache[key] = mesh
	return mesh


## Barrier arm for a level crossing, pivot at the origin, arm along +X.
static func barrier_arm(length: float) -> ArrayMesh:
	var key := "arm_%d" % int(length)
	if _cache.has(key):
		return _cache[key]
	var m := MeshBuilder.new()
	var n := maxi(2, int(length / 0.6))
	for i in n:
		var x := length * (i + 0.5) / n
		_box(m, Vector3(x, 0, 0), Vector3(length / n, 0.12, 0.08), Color(0.92, 0.15, 0.12) if i % 2 == 0 else Color(0.95, 0.95, 0.92))
	var mesh := m.build(WorldMaterials.world())
	_cache[key] = mesh
	return mesh
