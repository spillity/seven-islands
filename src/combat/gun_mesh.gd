class_name GunMesh
extends RefCounted
## Low-poly guns built from boxes (about 60-120 triangles each), vertex
## coloured: blued steel, worn wood, the katta's rough welded pipe. Held in
## the right hand through a BoneAttachment3D. Gun space: barrel along -Z,
## top +Y, grip at the origin.

static var _meshes := {}
static var _mat: StandardMaterial3D

const STEEL := Color(0.16, 0.16, 0.17)
const WORN := Color(0.30, 0.29, 0.28)
const WOOD := Color(0.42, 0.25, 0.13)
const RUST := Color(0.36, 0.24, 0.17)


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.55
		_mat.metallic = 0.35
	return _mat


static func get_mesh(gun: String) -> ArrayMesh:
	if _meshes.has(gun):
		return _meshes[gun]
	var m := MeshBuilder.new()
	match gun:
		"katta":
			# pipe barrel, flat welded frame, wrapped wooden grip, crude hammer
			m.box(Vector3(0, 0.035, -0.12), Vector3(0.026, 0.026, 0.2), RUST)
			m.box(Vector3(0, 0.03, -0.02), Vector3(0.03, 0.04, 0.08), WORN)
			m.box(Vector3(0, -0.03, 0.01), Vector3(0.028, 0.1, 0.035), WOOD, Basis(Vector3.RIGHT, 0.3))
			m.box(Vector3(0, 0.06, 0.02), Vector3(0.01, 0.025, 0.02), STEEL)
			m.box(Vector3(0, 0.0, -0.035), Vector3(0.006, 0.025, 0.03), STEEL)
		"revolver":
			m.box(Vector3(0, 0.04, -0.12), Vector3(0.018, 0.02, 0.15), STEEL)
			m.box(Vector3(0, 0.035, -0.035), Vector3(0.036, 0.036, 0.045), WORN)   # cylinder
			m.box(Vector3(0, 0.04, 0.0), Vector3(0.024, 0.032, 0.04), STEEL)
			m.box(Vector3(0, -0.02, 0.025), Vector3(0.026, 0.085, 0.032), WOOD, Basis(Vector3.RIGHT, 0.35))
			m.box(Vector3(0, 0.054, -0.19), Vector3(0.004, 0.008, 0.006), STEEL)
		"pistol":
			m.box(Vector3(0, 0.04, -0.06), Vector3(0.026, 0.03, 0.17), STEEL)        # slide
			m.box(Vector3(0, 0.017, -0.05), Vector3(0.024, 0.016, 0.13), WORN)       # frame
			m.box(Vector3(0, -0.03, 0.005), Vector3(0.026, 0.09, 0.04), STEEL, Basis(Vector3.RIGHT, 0.2))
			m.box(Vector3(0, 0.0, -0.035), Vector3(0.006, 0.02, 0.03), STEEL)
		"donali":
			for x: float in [-0.013, 0.013]:
				m.box(Vector3(x, 0.03, -0.42), Vector3(0.024, 0.024, 0.62), STEEL)
			m.box(Vector3(0, 0.03, -0.08), Vector3(0.05, 0.04, 0.08), WORN)         # action
			m.box(Vector3(0, 0.012, -0.22), Vector3(0.045, 0.03, 0.2), WOOD)        # fore-end
			m.box(Vector3(0, -0.01, 0.12), Vector3(0.04, 0.07, 0.3), WOOD, Basis(Vector3.RIGHT, -0.12))  # stock
	var mesh := m.build(material())
	_meshes[gun] = mesh
	return mesh


## Muzzle in gun space.
static func muzzle(gun: String) -> Vector3:
	match gun:
		"donali": return Vector3(0, 0.03, -0.74)
		"katta": return Vector3(0, 0.035, -0.22)
		"revolver": return Vector3(0, 0.04, -0.2)
	return Vector3(0, 0.04, -0.15)


## Puts the gun in `h`'s right hand; returns the attachment node.
static func attach(h: Humanoid, gun: String) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.name = "Gun"
	ba.bone_name = "R_Hand"
	h.skeleton.add_child(ba)
	var mi := MeshInstance3D.new()
	mi.name = "GunMesh"
	mi.mesh = get_mesh(gun)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# hand -Y runs down the fingers: barrel out along it, grip in the palm
	mi.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.075, -0.02))
	ba.add_child(mi)
	ba.set_meta("gun", gun)
	return ba
