class_name MeshBuilder
extends RefCounted
## Batches many coloured boxes into one ArrayMesh surface (one draw call).
## Colours go in vertex colours, so the whole city shares one material.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()

const _FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
	[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
]


func is_empty() -> bool:
	return verts.is_empty()


func vertex_count() -> int:
	return verts.size()


func triangle_count() -> int:
	return indices.size() / 3


## Axis-aligned box (optionally rotated by `basis`) centred at `center`.
## `shade_ground` darkens the bottom of walls like rain grime.
func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY, shade_ground := false, skip_bottom := true) -> void:
	var h := size * 0.5
	for f in _FACES:
		var n: Vector3 = f[0]
		if skip_bottom and n.y < -0.5:
			continue
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var base := verts.size()
		var c := n * h
		var du := u * h
		var dv := v * h
		var face_shade := 1.0 if n.y > 0.5 else (0.92 if absf(n.x) > 0.5 else 1.0)
		for corner in [-du - dv, -du + dv, du + dv, du - dv]:
			var local: Vector3 = c + corner
			var p: Vector3 = center + basis * local
			verts.append(p)
			normals.append((basis * n).normalized())
			var col := color * face_shade
			if shade_ground and n.y < 0.5:
				var g := clampf((p.y) / 5.0, 0.0, 1.0)
				col = col * lerpf(0.72, 1.0, g)
			col.a = 1.0
			colors.append(col)
		# winding: Godot uses clockwise front faces
		indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


## Thin box between two points, e.g. a wire bundle or railing.
func beam(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.001:
		return
	var z := d / len
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	box((a + b) * 0.5, Vector3(thickness, thickness, len), color, Basis(x, y, z), false, false)


## Flat ground quad (top face only).
func quad(x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	var base := verts.size()
	for p in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
		verts.append(p)
		normals.append(Vector3.UP)
		colors.append(color)
	indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


func append(other: MeshBuilder, offset := Vector3.ZERO) -> void:
	var base := verts.size()
	for p in other.verts:
		verts.append(p + offset)
	normals.append_array(other.normals)
	colors.append_array(other.colors)
	for i in other.indices:
		indices.append(i + base)


func append_transformed(other: MeshBuilder, xf: Transform3D) -> void:
	var base := verts.size()
	for p in other.verts:
		verts.append(xf * p)
	for n in other.normals:
		normals.append((xf.basis * n).normalized())
	colors.append_array(other.colors)
	for i in other.indices:
		indices.append(i + base)


func to_arrays() -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = indices
	return arr


func build(material: Material = null, mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, to_arrays(), [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	if material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh
