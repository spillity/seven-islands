class_name SceneProps
extends RefCounted
## Small things people hold in scenes, built in code. The origin is the wrist,
## -Y runs down the hand to the fingers, -Z is forward.

const PALM := Vector3(0.0, -0.09, -0.035)


const NAMES := ["phone", "chai", "corn", "cash", "paper", "ledger", "box", "velvet", "helmet", "clipboard", "walkie", "lathi", "umbrella", "sticks", "dabba"]


static func names() -> Array:
	return NAMES


static func make(what: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Prop_" + what
	match what:
		"phone":
			_box(n, PALM + Vector3(0, -0.02, -0.01), Vector3(0.072, 0.15, 0.010), Color(0.05, 0.05, 0.06), 0.3)
			_box(n, PALM + Vector3(0, -0.02, -0.0035), Vector3(0.064, 0.138, 0.010), Color(0.55, 0.72, 0.85), 0.2, 0.7)
			n.get_child(1).name = "Screen"
		"chai":      # a cutting glass
			_rod(n, PALM + Vector3(0, -0.01, -0.02), 0.026, 0.021, 0.075, Color(0.62, 0.34, 0.16), 0.15, Vector3(-90, 0, 0))
		"corn":      # bhutta
			_rod(n, PALM + Vector3(0, 0.0, -0.06), 0.022, 0.014, 0.17, Color(0.93, 0.68, 0.16), 0.7, Vector3(-60, 0, 0))
			_rod(n, PALM + Vector3(0, -0.02, 0.03), 0.018, 0.024, 0.08, Color(0.45, 0.58, 0.24), 0.9, Vector3(-60, 0, 0))
		"cash":
			_box(n, PALM + Vector3(0, -0.05, -0.01), Vector3(0.07, 0.15, 0.012), Color(0.62, 0.52, 0.66), 0.9)
			_box(n, PALM + Vector3(0.004, -0.055, -0.016), Vector3(0.07, 0.15, 0.004), Color(0.74, 0.66, 0.50), 0.9)
		"paper":
			_box(n, PALM + Vector3(0, -0.09, -0.01), Vector3(0.15, 0.21, 0.003), Color(0.94, 0.92, 0.86), 0.9)
		"ledger":
			_box(n, PALM + Vector3(0, -0.08, -0.02), Vector3(0.17, 0.24, 0.045), Color(0.62, 0.07, 0.09), 0.6)
			_box(n, PALM + Vector3(0.006, -0.08, -0.02), Vector3(0.166, 0.23, 0.036), Color(0.92, 0.88, 0.78), 0.9)
		"box":
			_box(n, PALM + Vector3(0, -0.04, -0.08), Vector3(0.26, 0.18, 0.2), Color(0.66, 0.48, 0.30), 0.9)
		"velvet":
			_box(n, PALM + Vector3(0, -0.03, -0.03), Vector3(0.12, 0.05, 0.1), Color(0.40, 0.05, 0.14), 0.9)
		"helmet":
			_ball(n, Vector3(0.0, -0.22, 0.0), Vector3(0.23, 0.24, 0.27), Color(0.42, 0.07, 0.07), 0.6)
			_ball(n, Vector3(0.0, -0.215, -0.022), Vector3(0.215, 0.13, 0.25), Color(0.05, 0.05, 0.07), 0.3)   # visor
			_box(n, Vector3(0.0, -0.33, 0.01), Vector3(0.17, 0.03, 0.19), Color(0.05, 0.05, 0.06), 0.9)        # open underneath
		"clipboard":
			_box(n, PALM + Vector3(0, -0.10, -0.01), Vector3(0.20, 0.28, 0.008), Color(0.42, 0.28, 0.18), 0.8)
			_box(n, PALM + Vector3(0, -0.105, -0.016), Vector3(0.18, 0.25, 0.004), Color(0.95, 0.94, 0.90), 0.9)
		"walkie":
			_box(n, PALM + Vector3(0, -0.03, -0.02), Vector3(0.055, 0.13, 0.032), Color(0.08, 0.08, 0.09), 0.5)
			_rod(n, PALM + Vector3(0.015, -0.13, -0.02), 0.005, 0.005, 0.09, Color(0.05, 0.05, 0.05), 0.5, Vector3.ZERO)
		"lathi":
			_rod(n, Vector3(0, -0.45, -0.02), 0.014, 0.014, 1.0, Color(0.62, 0.42, 0.22), 0.7, Vector3.ZERO)
		"umbrella":   # open, held up
			_rod(n, PALM + Vector3(0, 0.0, -0.42), 0.008, 0.008, 0.85, Color(0.2, 0.2, 0.22), 0.4, Vector3(-90, 0, 0))
			_rod(n, PALM + Vector3(0, 0.0, -0.90), 0.56, 0.04, 0.20, Color(0.10, 0.12, 0.30), 0.7, Vector3(90, 0, 0))
		"sticks":     # dhol sticks
			_rod(n, PALM + Vector3(0, -0.02, -0.10), 0.009, 0.007, 0.34, Color(0.78, 0.60, 0.36), 0.7, Vector3(-70, 0, 0))
		"dabba":      # steel tiffin
			_rod(n, PALM + Vector3(0, -0.12, 0.02), 0.06, 0.06, 0.15, Color(0.78, 0.79, 0.80), 0.2, Vector3.ZERO)
		_:
			push_warning("SceneProps: no prop called " + what)
	return n


static func _mat(c: Color, rough: float, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _add(n: Node3D, mesh: Mesh, at: Vector3, rot: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees = rot
	n.add_child(mi)


static func _box(n: Node3D, at: Vector3, size: Vector3, c: Color, rough: float, glow := 0.0) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(n, b, at, Vector3.ZERO, _mat(c, rough, glow))


static func _rod(n: Node3D, at: Vector3, r_top: float, r_bottom: float, h: float, c: Color, rough: float, rot: Vector3) -> void:
	var b := CylinderMesh.new()
	b.top_radius = r_top
	b.bottom_radius = r_bottom
	b.height = h
	b.radial_segments = 16
	_add(n, b, at, rot, _mat(c, rough))


static func _ball(n: Node3D, at: Vector3, size: Vector3, c: Color, rough: float) -> void:
	var b := SphereMesh.new()
	b.radius = 0.5
	b.height = 1.0
	b.radial_segments = 20
	b.rings = 10
	_add(n, b, at, Vector3.ZERO, _mat(c, rough))
	(n.get_child(n.get_child_count() - 1) as Node3D).scale = size
