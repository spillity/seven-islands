class_name AutoGround
extends RefCounted
## What stands on the Oval maidan for auto football: chalk, boards, two goals
## an auto fits into, strings of flags, and the roofs that tell the sides apart.

const POLE := Color(0.72, 0.56, 0.32)

static var _roofs := {}


## Everything under `on`; returns the boards, which are solid.
static func build(on: Node3D) -> StaticBody3D:
	var h := AutoFootball.HALF
	var mouth := AutoFootball.MOUTH
	var deep := 3.4
	var m := MeshBuilder.new()
	for s: float in [-1.0, 1.0]:
		GroundSet.line(m, Vector3(-h.x, 0, s * h.y), Vector3(h.x, 0, s * h.y), 0.18)
		GroundSet.line(m, Vector3(s * h.x, 0, -h.y), Vector3(s * h.x, 0, h.y), 0.18)
		GroundSet.line(m, Vector3(-9, 0, s * (h.y - 8.0)), Vector3(9, 0, s * (h.y - 8.0)), 0.18)
		for x: float in [-9.0, 9.0]:
			GroundSet.line(m, Vector3(x, 0, s * h.y), Vector3(x, 0, s * (h.y - 8.0)), 0.18)
	GroundSet.line(m, Vector3(-h.x, 0, 0), Vector3(h.x, 0, 0), 0.18)
	GroundSet.ring(m, Vector3.ZERO, 6.0, 0.0, TAU, 0.18)
	# grass worn to earth by the wheels
	for c: Vector3 in [Vector3(0, 0, 3.0 - h.y), Vector3(0, 0, h.y - 3.0), Vector3.ZERO]:
		for i in 22:
			var a := i * TAU / 22.0
			var b := (i + 1) * TAU / 22.0
			var ra := 3.6 + 0.6 * sin(i * 2.3)
			var rb := 3.6 + 0.6 * sin(((i + 1) % 22) * 2.3)
			m.face(c + Vector3(0, 0.006, 0), c + Vector3(cos(a) * ra * 1.4, 0.006, sin(a) * ra * 0.7), c + Vector3(cos(b) * rb * 1.4, 0.006, sin(b) * rb * 0.7), c + Vector3(0, 0.006, 0), Color(0.62, 0.48, 0.32))
	_put(on, m, false)

	var g := MeshBuilder.new()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cols := [GroundMatch.TEAM_COLOURS[0], GroundSet.CHALK, GroundMatch.TEAM_COLOURS[1], Color(0.98, 0.80, 0.25)]
	var k := 0
	for s: float in [-1.0, 1.0]:
		var many := roundi(h.y * 0.5)
		var long := h.y * 2.0 / many
		for j in many:
			_board(g, Vector3(s * (h.x + 0.1), 0.5, -h.y + (j + 0.5) * long), Vector3(0.12, 1.0, long - 0.08), cols[k % 4])
			k += 1
		_solid(body, Vector3(s * (h.x + 0.5), 1.5, 0), Vector3(1.0, 3.0, h.y * 2.0 + 2.0))
		var side := (h.x - mouth.x)
		for e: float in [-1.0, 1.0]:
			for j in 4:
				var l := side / 4.0
				_board(g, Vector3(e * (mouth.x + l * (j + 0.5)), 0.5, s * (h.y + 0.1)), Vector3(l - 0.08, 1.0, 0.12), cols[(k + j) % 4])
			_solid(body, Vector3(e * (mouth.x + side * 0.5 + 0.1), 1.5, s * (h.y + 0.5)), Vector3(side, 3.0, 1.0))
			_solid(body, Vector3(e * (mouth.x + 0.3), 1.5, s * (h.y + deep * 0.5)), Vector3(0.4, 3.0, deep))
		_solid(body, Vector3(0, 1.5, s * (h.y + deep + 0.4)), Vector3(mouth.x * 2.0 + 1.0, 3.0, 0.8))
		GroundSet.goal(g, s, mouth, h.y, deep)
		GroundSet.net(on, s, mouth, h.y, deep)
		# poles, and flags from one to the next
		for i in 5:
			g.beam(Vector3(s * (h.x + 0.5), 0, (i - 2) * h.y * 0.5), Vector3(s * (h.x + 0.5), 5.2, (i - 2) * h.y * 0.5), 0.14, POLE)
			if i < 4:
				PartyFx.bunting(on, Vector3(s * (h.x + 0.5), 5.1, (i - 2) * h.y * 0.5), Vector3(s * (h.x + 0.5), 5.1, (i - 1) * h.y * 0.5), 0.7)
	_put(on, g, true)
	on.add_child(body)
	return body


static func _put(on: Node3D, m: MeshBuilder, shadows: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(GroundSet.paint())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(mi)


static func _board(m: MeshBuilder, c: Vector3, size: Vector3, col: Color) -> void:
	m.box(c, size, col.darkened(0.08))
	m.box(c + Vector3(0, size.y * 0.5, 0), Vector3(size.x + 0.05, 0.08, size.z + 0.05), Color(0.30, 0.22, 0.15))


static func _solid(body: StaticBody3D, c: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = c
	body.add_child(cs)


## A sheet over the hood in the team's colour, with a fringe and a pennant.
static func roof(t: int) -> ArrayMesh:
	if _roofs.has(t):
		return _roofs[t]
	var col: Color = [Color(0.10, 0.60, 0.58), Color(0.88, 0.27, 0.04)][t]     # an auto's own hood is yellow: well away from it
	var m := MeshBuilder.new()
	m.box(Vector3(0, 1.80, 0.18), Vector3(1.24, 0.05, 1.75), col)
	m.box(Vector3(0, 1.832, 0.18), Vector3(0.34, 0.02, 1.76), GroundSet.CHALK)
	for s: float in [-1.0, 1.0]:
		for i in 7:
			m.box(Vector3(s * 0.62, 1.73, -0.60 + i * 0.26), Vector3(0.03, 0.14 if i % 2 == 0 else 0.09, 0.2), RaceProps.MARIGOLD[i % 2])
	m.beam(Vector3(-0.5, 1.8, 0.95), Vector3(-0.5, 2.75, 0.95), 0.04, POLE)
	m.face(Vector3(-0.5, 2.72, 0.95), Vector3(-0.5, 2.72, 0.95), Vector3(-0.5, 2.54, 1.6), Vector3(-0.5, 2.34, 0.95), col)
	_roofs[t] = m.build(GroundSet.paint())
	return _roofs[t]


static func confetti() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 90
	p.lifetime = 2.8
	p.direction = Vector3.UP
	p.spread = 45.0
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 13.0
	p.gravity = Vector3(0, -7, 0)
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	var bit := QuadMesh.new()
	bit.size = Vector2(0.24, 0.15)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	bit.material = mat
	p.mesh = bit
	return p
