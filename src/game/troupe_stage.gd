class_name TroupeStage
extends ParadeStage
## People playing together on the spot, under a rhythm step with
## "parade": {kind: "troupe"|"wash", at, who}. "troupe": drummers in a half
## ring round Adi and a street full of people watching. "wash": the line of
## stones at the open-air laundry. The camera walks round them.

const RING := 2.3

var _home := Transform3D.IDENTITY
var _cloths: Array = []          ## wash: [node, washer index]


## `home` faces the open side, where the camera has room.
func gather(kind_: String, home: Transform3D, who: Array) -> void:
	kind = kind_
	name = "Troupe"
	_home = home
	for i in who.size():
		var h := _dressed(who[i], i)
		h.set_shadows(true)
		add_child(h)
		_people.append(h)
		if kind == "wash":
			h.position = Vector3((i - (who.size() - 1) * 0.5) * 1.75, 0, 0.35)
			_stone(h.position, i)
		else:
			_dhol(h)
			# Adi in the middle, the others round behind him
			var others := maxi(1, who.size() - 1)
			var a := lerpf(-1.25, 1.25, float(i - 1) / maxf(1.0, others - 1)) if i > 0 else 0.0
			h.position = Vector3(sin(a) * RING, 0, cos(a) * RING - 0.6) if i > 0 else Vector3(0, 0, -0.5)
			h.rotation.y = -a * 0.35 if i > 0 else 0.0
	if kind == "wash":
		_lines()
	else:
		_watchers()
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 400.0
	camera.fov = 52.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.86, 0.72)
	fill.light_energy = 0.6
	fill.light_specular = 0.0
	fill.omni_range = 8.0
	camera.add_child(fill)


## A pathak drummer in white with a saffron scarf, or a man from the washing
## line in a vest and lungi; anyone the story knows comes as themselves.
func _dressed(who: String, i: int) -> Humanoid:
	var o := {}
	var skin: Color = [SceneCast.S2, SceneCast.S1, SceneCast.S4, SceneCast.S3][i % 4]
	var build: String = ["male", "male_strong", "male_thin"][i % 3]
	if who.begins_with("Drummer"):
		var white := Color(0.95, 0.92, 0.84)
		o = Humanoid.outfit(skin, white, white, {"body": build, "kurta": true, "hem": 0.5, "scarf": true, "beard": 0.3 * (i % 3)})
		o["cols"][5] = Color(0.95, 0.52, 0.12)
	elif who.begins_with("Washer"):
		o = Humanoid.outfit(skin, Color(0.90, 0.89, 0.85), [Color(0.52, 0.22, 0.20), Color(0.24, 0.42, 0.34)][i % 2],
			{"body": build, "sleeves": "none", "bottom_tile": "plaid", "kurta": true, "hem": 0.5, "face": "face_mo"})
	else:
		return SceneCast.create(who)
	o["detail"] = "full"
	return Humanoid.create(0, o)


func position_now() -> Vector3:
	return _home.origin


func _slab(at_: Vector3, size: Vector3, col: Color, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	mi.position = at_
	parent.add_child(mi)
	return mi


## One washing stone: a trough of grey water, the slanted slab, wet cloth.
func _stone(at_: Vector3, i: int) -> void:
	var c := Color(0.46, 0.43, 0.41)
	var z := at_.z - 0.72
	_slab(Vector3(at_.x, 0.30, z), Vector3(1.45, 0.60, 0.70), c)
	_slab(Vector3(at_.x, 0.605, z), Vector3(1.25, 0.02, 0.50), Color(0.44, 0.52, 0.56))
	_slab(Vector3(at_.x, 0.70, z - 0.10), Vector3(0.62, 0.10, 0.50), c.lightened(0.1)).rotation_degrees.x = 14
	var cols := [Color(0.95, 0.94, 0.90), Color(0.93, 0.90, 0.84), Color(0.86, 0.30, 0.24), Color(0.95, 0.94, 0.90), Color(0.24, 0.50, 0.66)]
	_cloths.append([_slab(Vector3(at_.x, 0.9, z), Vector3(0.34, 0.10, 0.42), cols[i % cols.size()]), i])
	_slab(Vector3(at_.x + 0.62, 0.16, at_.z + 0.25), Vector3(0.36, 0.30, 0.36), cols[(i + 2) % cols.size()])


## Washing lines behind, full of the city's shirts.
func _lines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var cols := [Color(0.96, 0.95, 0.92), Color(0.96, 0.95, 0.92), Color(0.95, 0.62, 0.20), Color(0.30, 0.52, 0.72), Color(0.84, 0.28, 0.30), Color(0.40, 0.60, 0.44)]
	for row in 2:
		var z := 2.3 + row * 1.2
		for x: float in [-5.2, 5.2]:
			_slab(Vector3(x, 1.25, z), Vector3(0.09, 2.5, 0.09), Color(0.36, 0.25, 0.18))
		_slab(Vector3(0, 2.42, z), Vector3(10.4, 0.015, 0.015), Color(0.85, 0.82, 0.76))
		var x2 := -4.9
		while x2 < 4.9:
			var w := rng.randf_range(0.45, 0.95)
			var h := rng.randf_range(0.7, 1.15)
			_slab(Vector3(x2 + w * 0.5, 2.42 - h * 0.5, z), Vector3(w, h, 0.02), cols[rng.randi() % cols.size()])
			x2 += w + 0.09


## The street stops to look: three deep, wherever there is ground to stand on.
func _watchers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var map := MapData.get_map()
	var kinds := ["phone_m", "kid_wave", "phone_f", "kid_wave_f", "talk_m", "phone_m", "talk_f", "cross_old"]
	for row in 3:
		var r := 4.4 + row * 0.75
		var n := 15 + row * 3
		var mb := MeshBuilder.new()
		var some := false
		for i in n:
			var a := lerpf(-2.0, 2.0, (i + rng.randf_range(-0.25, 0.25)) / (n - 1.0))
			var p := Vector3(sin(a) * r, 0, cos(a) * r)
			var w := _home * p
			if map.in_building(w, 0.5) or not map.is_land_at(w):
				continue
			var k: String = kinds[rng.randi() % kinds.size()]
			var grown := 1.52 if StreetPeople.KIDS.has(k) and rng.randf() < 0.7 else 1.0
			p.y = 0.0 if map.off_road(w, 0.0) else -MapData.KERB_H
			var xf := Transform3D(Basis(Vector3.UP, a + rng.randf_range(-0.2, 0.2)).scaled(Vector3.ONE * grown), p)
			var c := StreetPeople.clothes(k, rng)
			StreetPeople.add(mb, k, xf, c[0], c[1], StreetPeople.SKIN_TONES[rng.randi() % 4], rng.randf())
			some = true
		if some:
			var node := StreetPeople.make_node(mb, "Watching", 90.0)
			add_child(node)
			_crowds.append([node, 0.0, row * 0.31])


func _process(delta: float) -> void:
	t += delta
	global_transform = _home
	var beat := t * bpm / 60.0
	for c in _crowds:
		c[0].position.y = c[1] + absf(sin((beat * 0.5 + c[2]) * PI)) * lerpf(0.0, 0.16, energy)
	for i in _people.size():
		var h := _people[i]
		var up := int(beat * 2.0 + (i % 2 if kind != "wash" else 0)) % 2 == 0
		h.acting().pose = "drum_a" if up else "drum_b"
		if kind != "wash":
			h.position.y = absf(sin((beat * 0.5 + i * 0.13) * PI)) * 0.06 * energy
	for c in _cloths:
		var f := fmod(beat, 2.0)
		c[0].position.y = 0.78 + maxf(0.0, sin(f * PI)) * 0.55     # up on one beat, down on the stone on the next
		c[0].rotation.x = sin(f * PI) * 0.7
	var u := fmod(t, SHOT_S) / SHOT_S
	var from: Vector3
	var to := Vector3(0, 1.15, 0.6)
	match int(t / SHOT_S) % 4:
		0:
			from = Vector3(-0.8 + u * 0.8, 1.55, -4.0 + u * 0.4)
		1:
			from = Vector3(2.9 - u * 0.7, 1.35, -2.5)
			to = Vector3(-0.3, 1.15, 0.5)
		2:
			from = Vector3(-2.6, 0.75 + u * 0.3, -2.6 - u * 0.5)
			to = Vector3(0.2, 1.2, 0.3)
		_:
			from = Vector3(1.6 - u * 1.2, 2.9, -4.2)
	camera.position = from
	camera.look_at_from_position(_home * from, _home * to, Vector3.UP)
