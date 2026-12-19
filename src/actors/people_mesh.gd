class_name PeopleMesh
extends RefCounted
## Modelled people: the MakeHuman-based bodies (CC0) made by
## tools/art/people/build_people.py, about 3,000 triangles each, skinned to
## Humanoid's 20 bones. This builds one ArrayMesh per outfit: clothes are
## regions of the body (picked by bone weights and height) pushed out a little
## along the normal so they read as cloth, coloured by the outfit's slots and
## textured from the city atlas; hair is the MakeHuman hair cap, a skirt helper
## gives kurtas and sarees, and the eyes are real eyeballs.

const DIR := "res://art/people/"

# slots, as in Humanoid.outfit: 0 skin, 1 top, 2 bottom, 3 hair, 4 shoes, 5 bag
const INFLATE := {1: 0.011, 2: 0.007, 4: 0.012}

static var _data := {}


static func available() -> bool:
	return FileAccess.file_exists(DIR + "male.json") and FileAccess.file_exists(DIR + "female.json")


## `level` "" (full, ~3,000 triangles dressed), "_lite" (~1,300, street
## NPCs) or "_crowd" (~600, background walkers). Falls back to the plain
## male or female body when a body type has no file.
static func data(body: String, level := "") -> Dictionary:
	var key := body + level
	if not _data.has(key):
		var path := DIR + key + ".json"
		if not FileAccess.file_exists(path):
			if level != "" and FileAccess.file_exists(DIR + body + ".json"):
				return data(body)
			return data("female" if body.begins_with("female") else "male", level) if body.contains("_") else {}
		var f := FileAccess.open(path, FileAccess.READ)
		_data[key] = JSON.parse_string(f.get_as_text()) if f else {}
	return _data[key]


## Bone head positions for this body, in Humanoid.BONES order.
static func heads(body: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for h in data(body).heads:
		out.append(Vector3(h[0], h[1], h[2]))
	return out


static func build(sex: String, o: Dictionary) -> ArrayMesh:
	var d := data(sex, {"full": "", "crowd": "_crowd"}.get(o.get("detail", "lite"), "_lite"))
	var hd := heads(sex)
	var cols: Array = o["cols"]
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye_y := (hd[5].y + hd[4].y) * 0.5 + (hd[5].y - hd[4].y) * 0.4
	var eyes: Dictionary = d.parts.eye_l
	if not eyes.is_empty():
		eye_y = eyes.verts.reduce(func(a, v): return a + v[1], 0.0) / eyes.verts.size()
	var waist := hd[1].y + 0.07
	var sleeve: String = o.get("sleeves", "short")
	var kurta: bool = o["kurta"]
	var hem: float = o.get("hem", 0.6)
	var ctx := {"o": o, "cols": cols, "hd": hd, "eye_y": eye_y, "waist": waist, "sleeve": sleeve}
	_emit(st, d.parts.body, ctx, func(p: Vector3, b: int) -> int: return _region(p, b, ctx))
	_emit(st, d.parts.eye_l, ctx, func(_p: Vector3, _b: int) -> int: return 6)
	_emit(st, d.parts.eye_r, ctx, func(_p: Vector3, _b: int) -> int: return 6)
	if o.get("hair_style", "short") != "none":
		_emit_hair(st, d.parts.hair, ctx, sex)
	if kurta:
		_emit_skirt(st, d.parts.skirt, ctx, hem)
	# bags and long braids reuse the lofted helpers, on the same bones
	var bb := BodyBuilder.new(st, cols)
	Humanoid._build_extras(bb, o, hd)
	st.index()
	# automatic LODs (meshoptimizer): a person 15 m away draws a few hundred
	# triangles instead of 3,500, which keeps a busy street in the phone budget
	if o.get("detail", "") == "crowd":
		# the crowd copies the arrays into its own mesh: no LODs, keep colours as built
		var plain := st.commit()
		plain.surface_set_material(0, WorldMaterials.actor())
		return plain
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, WorldMaterials.actor())
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## Region slot for a body vertex: 0 skin, 1 top, 2 bottom, 4 shoes; 7 = face.
static func _region(p: Vector3, bone: int, ctx: Dictionary) -> int:
	var hd: Array = ctx.hd
	var o: Dictionary = ctx.o
	match bone:
		5:
			return 7 if p.z < hd[5].z - 0.04 and p.y < ctx.eye_y + 0.05 and p.y > ctx.eye_y - 0.115 else 0
		4:
			return 1 if p.y < hd[4].y - 0.025 else 0
		3, 2, 6, 10:
			return 1
		1:
			return 1 if p.y > ctx.waist or o["kurta"] else 2
		7, 11:
			if ctx.sleeve == "none":
				return 0
			var mid: float = lerpf(hd[bone + 1].y, hd[bone].y, 0.45)
			return 1 if p.y > mid or ctx.sleeve == "long" else 0
		8, 12:
			return 1 if ctx.sleeve == "long" and p.y > hd[bone + 1].y + 0.03 else 0
		9, 13:
			return 0
		14, 15, 17, 18:
			return 2
		16, 19:
			return 4 if p.y < 0.11 else 2
	return 0


static func _emit(st: SurfaceTool, part: Dictionary, ctx: Dictionary, region: Callable) -> void:
	if part.is_empty():
		return
	var o: Dictionary = ctx.o
	var cols: Array = ctx.cols
	var verts: Array = part.verts
	var normals: Array = part.normals
	var bones: Array = part.bones
	var weights: Array = part.weights
	var face_t := MeshBuilder.encode_tile(o["face"].replace("face_", "face2_"))
	var tiles := {
		0: [MeshBuilder.encode_tile("skin"), 0.2],
		1: [MeshBuilder.encode_tile(o["top_tile"]), 0.24],
		2: [MeshBuilder.encode_tile(o["bottom_tile"]), 0.3],
		4: [MeshBuilder.encode_tile("cloth"), 0.2],
	}
	var white_t := MeshBuilder.encode_tile("white")
	var reg := PackedInt32Array()
	reg.resize(verts.size())
	for i in verts.size():
		var v: Array = verts[i]
		reg[i] = region.call(Vector3(v[0], v[1], v[2]), int(bones[i][0]))
	var vrec := func(k: int) -> Array:
		var v: Array = verts[k]
		var n: Array = normals[k]
		var bw := {}
		for j in bones[k].size():
			if float(weights[k][j]) > 0.0:
				bw[int(bones[k][j])] = float(weights[k][j])
		return [Vector3(v[0], v[1], v[2]), Vector3(n[0], n[1], n[2]), bw, float(INFLATE.get(reg[k], 0.0))]
	var put := func(r: int, rec: Array) -> void:
		var p: Vector3 = rec[0]
		var nn: Vector3 = rec[1]
		var col: Color
		var t2: Vector2
		var uv: Vector2
		match r:
			6:   # eyeball: dark iris on the front, sclera around it
				col = Color(0.16, 0.10, 0.07) if nn.z < -0.8 else Color(0.90, 0.87, 0.82)
				t2 = white_t
				uv = Vector2.ZERO
			7:   # painted face, projected from the front
				col = cols[0]
				t2 = face_t
				uv = Vector2(clampf(0.5 - p.x / 0.15, 0.0, 0.999), clampf((ctx.eye_y + 0.05 - p.y) / 0.165, 0.0, 0.999))
			_:
				col = cols[r]
				var tt: Array = tiles.get(r, tiles[0])
				t2 = tt[0]
				uv = Vector2(p.x + p.z, -p.y) / float(tt[1])
				p += nn * float(rec[3])
		col.a = 1.0
		var bi := PackedInt32Array()
		var bwt := PackedFloat32Array()
		var bw: Dictionary = rec[2]
		for bone in bw:
			bi.append(bone)
			bwt.append(bw[bone])
		while bi.size() < 4:
			bi.append(0)
			bwt.append(0.0)
		st.set_color(col)
		st.set_normal(nn)
		st.set_uv(uv)
		st.set_uv2(t2)
		st.set_bones(bi)
		st.set_weights(bwt)
		st.add_vertex(p)
	# Blender CCW -> Godot clockwise front faces
	var tri_out := func(r: int, a: Array, b: Array, c: Array) -> void:
		put.call(r, a)
		put.call(r, c)
		put.call(r, b)
	for tri in part.tris:
		var ra: int = reg[tri[0]]
		var rb: int = reg[tri[1]]
		var rc: int = reg[tri[2]]
		if ra == rb and rb == rc:
			tri_out.call(ra, vrec.call(tri[0]), vrec.call(tri[1]), vrec.call(tri[2]))
			continue
		if ra != rb and rb != rc and ra != rc:
			# three regions meet: majority-free, take the first, keep corners flat
			var recs: Array = [vrec.call(tri[0]), vrec.call(tri[1]), vrec.call(tri[2])]
			for rec in recs:
				rec[3] = 0.0
			tri_out.call(ra, recs[0], recs[1], recs[2])
			continue
		# two regions: cut the triangle along the true boundary so cuffs, hems
		# and collars are clean lines instead of a zig-zag of whole triangles
		var ks: Array = [tri[0], tri[1], tri[2]]
		var lone := 0
		if ra == rb:
			lone = 2
		elif ra == rc:
			lone = 1
		var k0: int = ks[lone]
		var k1: int = ks[(lone + 1) % 3]
		var k2: int = ks[(lone + 2) % 3]
		var r0: int = reg[k0]
		var r1: int = reg[k1]
		var v0: Array = vrec.call(k0)
		var v1: Array = vrec.call(k1)
		var v2: Array = vrec.call(k2)
		var e1 := _cut(v0, v1, r0, region)
		var e2 := _cut(v0, v2, r0, region)
		var edge := maxf(v0[3], v1[3])
		e1[3] = edge
		e2[3] = edge
		tri_out.call(r0, v0, e1, e2)
		tri_out.call(r1, e1, v1, v2)
		tri_out.call(r1, e1, v2, e2)


## Point on edge a-b where the region stops being `ra`, by bisection.
static func _cut(a: Array, b: Array, ra: int, region: Callable) -> Array:
	var lo := 0.0
	var hi := 1.0
	for _i in 6:
		var t := (lo + hi) * 0.5
		var m := _mix(a, b, t)
		if region.call(m[0], _dominant(m[2])) == ra:
			lo = t
		else:
			hi = t
	return _mix(a, b, (lo + hi) * 0.5)


static func _mix(a: Array, b: Array, t: float) -> Array:
	var bw := {}
	for bone in a[2]:
		bw[bone] = float(a[2][bone]) * (1.0 - t)
	for bone in b[2]:
		bw[bone] = float(bw.get(bone, 0.0)) + float(b[2][bone]) * t
	# keep the four heaviest bones
	var keys := bw.keys()
	keys.sort_custom(func(x, y): return bw[x] > bw[y])
	var top := {}
	var sum := 0.0
	for i in mini(4, keys.size()):
		top[keys[i]] = bw[keys[i]]
		sum += bw[keys[i]]
	for bone in top:
		top[bone] /= maxf(sum, 1e-6)
	var pa: Vector3 = a[0]
	var na: Vector3 = a[1]
	return [pa.lerp(b[0], t), na.lerp(b[1], t).normalized(), top, 0.0]


static func _dominant(bw: Dictionary) -> int:
	var best := 0
	var bwv := -1.0
	for bone in bw:
		if bw[bone] > bwv:
			bwv = bw[bone]
			best = bone
	return best


static func _emit_hair(st: SurfaceTool, part: Dictionary, ctx: Dictionary, sex: String) -> void:
	var hd: Array = ctx.hd
	var o: Dictionary = ctx.o
	var long: bool = sex.begins_with("female") and o.get("hair_style", "") != "short"
	var cut: float = hd[4].y + (0.02 if long else 0.1)   # short hair stops at the nape
	var col: Color = ctx.cols[3]
	col.a = 1.0
	var t2 := MeshBuilder.encode_tile("hair")
	# men show the forehead (side-swept cut); women keep a soft fringe
	var fringe := 0.04 if long else 0.085
	var keep_tri := func(tri: Array) -> bool:
		var c := Vector3.ZERO
		var any_above := false
		for k in tri:
			var v: Array = part.verts[k]
			c += Vector3(v[0], v[1], v[2]) / 3.0
			if v[1] > cut:
				any_above = true
		# no fringe over the face: nothing in front of the head below the brow
		if c.z < hd[5].z - 0.02 and c.y < float(ctx.eye_y) + fringe:
			return false
		return any_above
	for tri in part.tris:
		if not keep_tri.call(tri):
			continue
		for k in [tri[0], tri[2], tri[1]]:
			var v: Array = part.verts[k]
			var n: Array = part.normals[k]
			var nn := Vector3(n[0], n[1], n[2])
			# volume grows towards the crown so a fuller cut reads as hair, not a cap
			var lift := float(o.get("hair_volume", 0.0)) * clampf((v[1] - float(ctx.eye_y)) / 0.12, 0.0, 1.0)
			var p := Vector3(v[0], maxf(v[1], cut), v[2]) + nn * (0.004 + lift)
			st.set_color(col)
			st.set_normal(nn)
			st.set_uv(Vector2(p.x + p.z, -p.y) / 0.08)
			st.set_uv2(t2)
			st.set_bones(PackedInt32Array(part.bones[k]))
			st.set_weights(PackedFloat32Array(part.weights[k]))
			st.add_vertex(p)
	# the cap is open underneath; draw it from both sides (not in the far crowd)
	if o.get("detail", "") == "crowd":
		return
	for tri in part.tris:
		if not keep_tri.call(tri):
			continue
		for k in [tri[0], tri[1], tri[2]]:
			var v: Array = part.verts[k]
			var n: Array = part.normals[k]
			var nn := -Vector3(n[0], n[1], n[2])
			st.set_color(col * 0.6)
			st.set_normal(nn)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(t2)
			st.set_bones(PackedInt32Array(part.bones[k]))
			st.set_weights(PackedFloat32Array(part.weights[k]))
			st.add_vertex(Vector3(v[0], maxf(v[1], cut), v[2]))


static func _emit_skirt(st: SurfaceTool, part: Dictionary, ctx: Dictionary, hem: float) -> void:
	var o: Dictionary = ctx.o
	var long := hem < 0.4
	var slot := 2 if long else 1
	var col: Color = ctx.cols[slot]
	col.a = 1.0
	var t2 := MeshBuilder.encode_tile(o["bottom_tile"] if long else o["top_tile"])
	for side: float in ([1.0] if o.get("detail", "") == "crowd" else [1.0, -1.0]):
		for tri in part.tris:
			var keep := false
			for k in tri:
				if part.verts[k][1] > hem:
					keep = true
			if not keep:
				continue
			var order := [tri[0], tri[2], tri[1]] if side > 0.0 else [tri[0], tri[1], tri[2]]
			for k in order:
				var v: Array = part.verts[k]
				var n: Array = part.normals[k]
				var nn := Vector3(n[0], n[1], n[2]) * side
				var p := Vector3(v[0], maxf(v[1], hem), v[2])
				st.set_color(col if side > 0.0 else col * 0.55)
				st.set_normal(nn)
				st.set_uv(Vector2(p.x + p.z, -p.y) / 0.24)
				st.set_uv2(t2)
				st.set_bones(PackedInt32Array(part.bones[k]))
				st.set_weights(PackedFloat32Array(part.weights[k]))
				st.add_vertex(p + nn * 0.014)
