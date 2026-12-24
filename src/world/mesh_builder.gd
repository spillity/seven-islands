class_name MeshBuilder
extends RefCounted
## Batches many coloured boxes into one ArrayMesh surface (one draw call).
## Colours go in vertex colours; texture comes from one shared atlas
## (art/city_atlas.png). Set the atlas tile with `tile()` before adding boxes:
## UV holds repeat coordinates, UV2 holds the tile rect, decoded in
## src/art/city.gdshaderinc. Boxes added with no tile use the white tile, so
## they look exactly like the vertex colour.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var folk := []                      ## StreetPeople only: who is where in the batch

var _tile := Vector2(64.0, 64.0)    ## encoded tile rect (see encode_tile); white by default
var _tile_m := Vector2.ONE          ## metres per repeat in world mode
var _uv_off := Vector2.ZERO
var _fit := false                   ## true: one tile stretched over each face
var _front_only := false            ## true: only +Z faces (local) get the tile
var _side := Vector2(64.0, 64.0)    ## tile for the other faces when front_only
const _WHITE := Vector2(64.0, 64.0) ## tile (0,0), size 1x1
static var _PLASTER := encode_tile("plaster")


## Encodes an atlas tile rect into UV2: x = tx + 64 * tw, y = ty + 64 * th.
static func encode_tile(name: String) -> Vector2:
	var r: Vector4i = AtlasTiles.TILES.get(name, Vector4i(0, 0, 1, 1))
	return Vector2(r.x + 64 * r.z, r.y + 64 * r.w)


## Texture for the boxes and quads that follow. `metres` is the size of one
## repeat (world mode) and `offset` shifts it, in metres. `fit` stretches the
## tile over each face instead; `front_only` paints only the local +Z face and
## leaves the other faces white. Call with no name to go back to plain colour.
## `side` names the tile the other faces get when `front_only` (default white).
## Same as tile() but with an explicit rect (in units of another atlas, such
## as the sign atlas) instead of a city atlas tile name.
func tile_rect(r: Vector4i, metres := Vector2.ONE, offset := Vector2.ZERO, fit := false, front_only := false, side := "") -> void:
	tile("", metres, offset, fit, front_only, side)
	_tile = Vector2(r.x + 64 * r.z, r.y + 64 * r.w)


func tile(name := "", metres := Vector2.ONE, offset := Vector2.ZERO, fit := false, front_only := false, side := "") -> void:
	_tile = _WHITE if name == "" else encode_tile(name)
	_tile_m = metres
	_uv_off = offset
	_fit = fit
	_front_only = front_only
	_side = _WHITE if side == "" else encode_tile(side)

const _FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
	[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
]


## Drops the faces nobody can see: flat four-sided faces that look straight into
## a wall of `walls` less than `gap` metres away and lie wholly within it, such
## as the back of a window frame. Both builders in one frame, walls square to it.
func drop_hidden(walls: MeshBuilder, gap := 0.1) -> void:
	# walls by the way they face: +X, -X, +Z, -Z, as [plane, across min, max, low, high]
	var sides: Array = [[], [], [], []]
	for i in range(0, walls.indices.size() - 5, 6):
		var b := walls.indices[i]
		var k := _facing(walls.normals[b])
		if k >= 0 and walls._is_quad(i):
			sides[k].append(walls._extent(b, k))
	var out := PackedInt32Array()
	var i := 0
	while i < indices.size():
		if _is_quad(i):
			var k := _facing(normals[indices[i]])
			if k >= 0 and _covered(_extent(indices[i], k), sides[k ^ 1], gap * (1.0 if k % 2 == 1 else -1.0)):
				i += 6
				continue
			for j in 6:
				out.append(indices[i + j])
			i += 6
		else:
			for j in 3:
				out.append(indices[i + j])
			i += 3
	if out.size() == indices.size():
		return
	# and the corners they leave behind
	var to := PackedInt32Array()
	to.resize(verts.size())
	to.fill(-1)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var a := PackedVector2Array()
	var t := PackedVector2Array()
	for j in out.size():
		var o := out[j]
		if to[o] < 0:
			to[o] = v.size()
			v.append(verts[o])
			n.append(normals[o])
			c.append(colors[o])
			a.append(uvs[o])
			t.append(uv2s[o])
		out[j] = to[o]
	verts = v
	normals = n
	colors = c
	uvs = a
	uv2s = t
	indices = out


static func _facing(n: Vector3) -> int:
	if absf(n.x) > 0.999:
		return 0 if n.x > 0.0 else 1
	if absf(n.z) > 0.999:
		return 2 if n.z > 0.0 else 3
	return -1


## True for the six indices box() and face() write for one upright rectangle.
func _is_quad(i: int) -> bool:
	if i + 5 >= indices.size():
		return false
	var b := indices[i]
	for j in 6:
		if indices[i + j] < b or indices[i + j] > b + 3:
			return false
	if indices[i + 3] != b or b + 3 >= verts.size():
		return false
	# a rectangle: opposite sides equal, and each side level or upright
	var u := verts[b + 1] - verts[b]
	var w := verts[b + 3] - verts[b]
	return (verts[b + 2] - verts[b + 1]).is_equal_approx(w) and (absf(u.y) < 0.001 or absf(w.y) < 0.001) \
		and (absf(u.y) < 0.001 or absf(u.x) + absf(u.z) < 0.001) and (absf(w.y) < 0.001 or absf(w.x) + absf(w.z) < 0.001)


func _extent(b: int, k: int) -> Array:
	var p := verts[b]
	var q := verts[b + 2]
	if k < 2:
		return [p.x, minf(p.z, q.z), maxf(p.z, q.z), minf(p.y, q.y), maxf(p.y, q.y)]
	return [p.z, minf(p.x, q.x), maxf(p.x, q.x), minf(p.y, q.y), maxf(p.y, q.y)]


## `gap` is signed: how far the face may stand out from the wall, along the wall's own normal.
static func _covered(e: Array, walls: Array, gap: float) -> bool:
	for w: Array in walls:
		var off: float = (e[0] - w[0]) * signf(gap)
		if off > -0.02 and off < absf(gap) and e[1] > w[1] - 0.001 and e[2] < w[2] + 0.001 and e[3] > w[3] - 0.001 and e[4] < w[4] + 0.001:
			return true
	return false


func is_empty() -> bool:
	return verts.is_empty()


func vertex_count() -> int:
	return verts.size()


func triangle_count() -> int:
	return indices.size() / 3


## Axis-aligned box (optionally rotated by `basis`) centred at `center`.
## `shade_ground` darkens the bottom of walls like rain grime.
func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY, shade_ground := false, skip_bottom := true, skip_ends := false) -> void:
	var h := size * 0.5
	for f in _FACES:
		var n: Vector3 = f[0]
		if skip_ends and absf(n.z) > 0.5:
			continue
		if skip_bottom and n.y < -0.5:
			continue
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var base := verts.size()
		var c := n * h
		var du := u * h
		var dv := v * h
		var face_shade := 1.0 if n.y > 0.5 else (0.92 if absf(n.x) > 0.5 else 1.0)
		var painted := not (_front_only and n.z < 0.5)
		var t2 := _tile if painted else _side
		if _front_only and n.y > 0.5 and _side != _WHITE:
			t2 = _PLASTER      # a roof, not a wall with windows
		var vertical := absf(n.y) < 0.5
		var hax := Vector3.UP.cross(n) if vertical else Vector3.RIGHT
		var ext_h := absf(hax.dot(size))
		var ext_v := size.y if vertical else size.z
		for corner in [-du - dv, -du + dv, du + dv, du - dv]:
			var local: Vector3 = c + corner
			var p: Vector3 = center + basis * local
			var st: Vector2
			if _fit:
				st = Vector2(hax.dot(local) / maxf(ext_h, 0.001) + 0.5,
					(-local.y / maxf(ext_v, 0.001) + 0.5) if vertical else (local.z / maxf(ext_v, 0.001) + 0.5))
			else:
				var pl := center + local
				st = Vector2(hax.dot(pl), -pl.y if vertical else pl.z)
				st = (st + _uv_off) / _tile_m
			uvs.append(st)
			uv2s.append(t2)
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
	# the ends of a rod under 8 cm are too small to see
	box((a + b) * 0.5, Vector3(thickness, thickness, len), color, Basis(x, y, z), false, false, thickness < 0.08)


## Any flat four-sided face, corners in order around it, seen from the side
## where they run anticlockwise. The tile runs along a->b, its bottom on a->b.
## `both` adds the back of the face too.
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, both := false) -> void:
	var n := (b - a).cross(d - a)
	if n.length_squared() < 1e-9:
		n = (c - b).cross(d - b)
	n = n.normalized()
	var u := (b - a).normalized() if a.distance_squared_to(b) > 1e-9 else (c - d).normalized()
	var v := n.cross(u)
	for s: float in ([1.0, -1.0] if both else [1.0]):
		var base := verts.size()
		for p: Vector3 in [a, b, c, d]:
			verts.append(p)
			normals.append(n * s)
			var r := p - a
			uvs.append(Vector2(u.dot(r) + _uv_off.x, -v.dot(r) + _uv_off.y) / _tile_m)
			uv2s.append(_tile)
			colors.append(Color(color.r, color.g, color.b))
		if s > 0.0:
			indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
		else:
			indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## Flat ground quad (top face only).
func quad(x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	var base := verts.size()
	for p in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
		var st := (Vector2(p.x, p.z) + _uv_off) / _tile_m
		if _fit:
			st = Vector2(0.0 if p.x == x0 else 1.0, 0.0 if p.z == z0 else 1.0)
		uvs.append(st)
		uv2s.append(_tile)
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
	uvs.append_array(other.uvs)
	uv2s.append_array(other.uv2s)
	for i in other.indices:
		indices.append(i + base)


func append_transformed(other: MeshBuilder, xf: Transform3D) -> void:
	var base := verts.size()
	for p in other.verts:
		verts.append(xf * p)
	for n in other.normals:
		normals.append((xf.basis * n).normalized())
	colors.append_array(other.colors)
	uvs.append_array(other.uvs)
	uv2s.append_array(other.uv2s)
	for i in other.indices:
		indices.append(i + base)


func to_arrays() -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = indices
	return arr


func build(material: Material = null, mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	# no attribute compression: UV2 carries tile ids larger than 1
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, to_arrays())
	if material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh
