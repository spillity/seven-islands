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
# 5 = scarf and bag strap, 8 = saree pallu, 9 = its zari border, all worn over the top
# (11 forearm, 12 upper sleeve and 13 shin only when sleeves are "zones": the crowd
# colours those per outfit)
const INFLATE := {1: 0.011, 2: 0.007, 4: 0.012, 5: 0.02, 8: 0.021, 9: 0.023,
	11: 0.006, 12: 0.011, 13: 0.007}

static var _data := {}


## Graphics tier, "pc" or "mobile": Config.tier when the autoload is up
## (game), else the platform and a `--tier=` argument (tools run with -s).
static func tier() -> String:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var cfg := (ml as SceneTree).root.get_node_or_null("Config")
		if cfg != null:
			return cfg.tier
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tier="):
			return a.substr(7)
	return "mobile" if OS.has_feature("mobile") else "pc"


## Mesh file level for an outfit detail on this tier (see build_people.py).
## Baked city people (StreetPeople: balconies, stalls) always stay at crowd
## detail: there are up to 140 per cell. Only the moving Crowd walkers, which
## pass right by the player, step up on PC (they set `crowd_masks`).
static func level_for(detail: String, o := {}) -> String:
	var pc := tier() == "pc"
	match detail:
		"full":
			return "_hd" if pc else ""
		"crowd":
			return "" if pc and o.get("crowd_masks", false) else "_crowd"
	return "" if pc else "_lite"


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
			if level == "_hd" and FileAccess.file_exists(DIR + body + ".json"):
				return data(body)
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
	var detail: String = o.get("detail", "lite")
	var d := data(sex, level_for(detail, o))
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
	# realistic skin: the body carries MakeHuman UVs into the shared skin masks
	# (lips, brows, stubble, cavities); the crowd keeps its flat painted look
	var masks: bool = d.parts.body.has("uvs") and (detail != "crowd" or o.get("crowd_masks", false))
	var male := not sex.begins_with("female")
	var beard: float = o.get("beard", (0.75 if sex == "male_old" else 0.4) if male else 0.0)
	var lip: float = o.get("lip", 0.0 if male else 0.3)
	if detail == "full":
		beard *= 0.6     # heroes: a shave a day or two old, not a mask
	var hc: Color = cols[3]
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA8_UNORM)
	st.set_custom(1, Color(hc.r, hc.g, hc.b, beard))
	var ctx := {"o": o, "cols": cols, "hd": hd, "eye_y": eye_y, "waist": waist, "sleeve": sleeve,
		"masks": masks, "lip": lip, "zones": sleeve == "zones"}
	_emit(st, d.parts.body, ctx, func(p: Vector3, b: int) -> int: return _region(p, b, ctx))
	st.set_custom(0, Color(0, 0, 2, 0))
	_emit(st, d.parts.eye_l, ctx, func(_p: Vector3, _b: int) -> int: return 6)
	_emit(st, d.parts.eye_r, ctx, func(_p: Vector3, _b: int) -> int: return 6)
	if o.get("hair_style", "short") != "none":
		if masks:
			# realistic tier: hair grows from the scalp of the body itself, so it
			# hugs the skull with a real hairline; long cuts add the helper below
			_emit_scalp(st, d.parts.body, ctx, sex)
		if not masks or (sex.begins_with("female") and o.get("hair_style", "") != "short"):
			_emit_hair(st, d.parts.hair, ctx, sex)
	if kurta and not ctx.get("zones", false):
		_emit_skirt(st, d.parts.skirt, ctx, hem)
	# bags and long braids reuse the lofted helpers, on the same bones
	st.set_custom(0, Color(0, 0, 0, 0))
	var bb := BodyBuilder.new(st, cols)
	Humanoid._build_extras(bb, o, hd)
	for g: String in o.get("wear", []):
		Wardrobe.add_to(st, bb, g, o, level_for(detail, o), hd)
	st.index()
	# automatic LODs (meshoptimizer): a person 15 m away draws a few hundred
	# triangles instead of 3,500, which keeps a busy street in the phone budget
	if o.get("detail", "") == "crowd":
		# the crowd copies the arrays into its own mesh: no LODs, keep colours as built
		var plain := st.commit()
		plain.surface_set_material(0, WorldMaterials.actor())
		return plain
	var im := ImporterMesh.new()
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, WorldMaterials.people(), "", fmt)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## How far each vertex goes with the jaw, 0..1: all of the lower lip and the
## chin, fading out along the jaw line and to nothing on the neck. MakeHuman's
## face runs down the U axis with the mouth's opening at u = 0.909; the inside
## of the lower lip is its own patch at u 0.82 to 0.86, v below 0.045.
static func _jaw_weights(verts: Array, uv: Array, bones: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(verts.size())
	# mouth height and the lip corners, from the vertices on the opening
	var my := 0.0
	var mz := 0.0
	var n := 0
	for i in verts.size():
		if absf(uv[i][0] - 0.909) < 0.006 and absf(uv[i][1] - 0.483) < 0.012:
			my += verts[i][1]
			mz += verts[i][2]
			n += 1
	if n == 0:
		return out
	my /= n
	mz /= n
	for i in verts.size():
		var b := int(bones[i][0])
		if b != 5 and b != 4:
			continue
		var u: float = uv[i][0]
		var v: float = uv[i][1]
		var inner := u > 0.82 and u < 0.862 and v < 0.05
		var x := absf(float(verts[i][0]))
		var dy: float = my - float(verts[i][1])
		var dz: float = float(verts[i][2]) - mz          # back from the lips
		if inner:
			out[i] = 1.0 - smoothstep(0.018, 0.03, x)
			continue
		if u < 0.909 or v < 0.2 or dy < -0.004:
			continue
		# corners of the mouth stay; the chin moves whole; the cheek line follows less
		var side := 1.0 - smoothstep(0.016 + clampf(dy, 0.0, 0.03) * 1.1, 0.034 + clampf(dy, 0.0, 0.05) * 0.9, x)
		var back := 1.0 - smoothstep(0.03, 0.075, dz)
		var neck := 1.0 - smoothstep(0.055, 0.085, dy)
		out[i] = side * back * neck
	return out


## Region slot for a body vertex: 0 skin, 1 top, 2 bottom, 4 shoes; 7 = face.
static func _region(p: Vector3, bone: int, ctx: Dictionary) -> int:
	var hd: Array = ctx.hd
	var o: Dictionary = ctx.o
	match bone:
		5:
			if ctx.get("masks", false):
				return 0
			return 7 if p.z < hd[5].z - 0.04 and p.y < ctx.eye_y + 0.05 and p.y > ctx.eye_y - 0.115 else 0
		4:
			if o["scarf"] and p.y < hd[4].y + 0.012:
				return 5
			return 1 if p.y < hd[4].y - 0.025 else 0
		3, 2, 6, 10:
			if o["sash"]:
				return _pallu(p, hd, float(ctx.waist))
			if o["scarf"]:
				# round the neck, both ends hanging down the front
				var end: bool = absf(absf(p.x) - 0.062) < 0.03 and p.z < hd[3].z and p.y > hd[3].y - 0.13
				if end or p.y > hd[4].y - 0.05:
					return 5
			if o["tote"] and absf(p.x + 0.118) < 0.013:
				return 5     # bag strap over the shoulder
			return 1
		1:
			if o["sash"] and p.y > ctx.waist - 0.04:
				return _pallu(p, hd, float(ctx.waist))
			return 1 if p.y > ctx.waist or o["kurta"] else 2
		7, 11:
			if ctx.sleeve == "none":
				return 0
			var mid: float = lerpf(hd[bone + 1].y, hd[bone].y, 0.45)
			if ctx.zones:
				return 12 if p.y > mid else 11
			return 1 if p.y > mid or ctx.sleeve == "long" else 0
		8, 12:
			if ctx.zones:
				return 11 if p.y > hd[bone + 1].y + 0.03 else 0
			return 1 if ctx.sleeve == "long" and p.y > hd[bone + 1].y + 0.03 else 0
		9, 13:
			return 0
		14, 17:
			return 2
		15, 18:
			return _shin(ctx) if p.y < hd[bone].y - 0.03 else 2
		16, 19:
			return 4 if p.y < 0.11 else _shin(ctx)
	return 0


static func _shin(ctx: Dictionary) -> int:
	return 13 if ctx.zones else (0 if ctx.o.get("bare_legs", false) else 2)


## The loose end of a saree: a band from the right hip across the chest, over
## the left shoulder and straight down the back.
static func _pallu(p: Vector3, hd: Array, waist: float) -> int:
	var top := Vector2(-0.075, hd[4].y)
	var low := Vector2(0.15, waist - 0.02)
	var off := absf(p.x + 0.075)
	if p.z < hd[3].z:
		var dir := (top - low).normalized()
		off = absf((Vector2(p.x, p.y) - low).cross(dir))
	if off > 0.068:
		return 1
	return 9 if off > 0.053 else 8


static func _emit(st: SurfaceTool, part: Dictionary, ctx: Dictionary, region: Callable) -> void:
	if part.is_empty():
		return
	var o: Dictionary = ctx.o
	var cols: Array = ctx.cols
	var verts: Array = part.verts
	var normals: Array = part.normals
	var bones: Array = part.bones
	var weights: Array = part.weights
	var mh_uv: Array = part.get("uvs", [])
	var smooth: Array = part.get("smooth", [])
	var lip: float = ctx.get("lip", 0.0)
	var face_t := MeshBuilder.encode_tile(o["face"].replace("face_", "face2_"))
	var tiles := {
		0: [MeshBuilder.encode_tile("skin"), 0.2],
		1: [MeshBuilder.encode_tile(o["top_tile"]), 0.24],
		2: [MeshBuilder.encode_tile(o["bottom_tile"]), 0.3],
		4: [MeshBuilder.encode_tile("cloth"), 0.2],
		5: [MeshBuilder.encode_tile("cloth"), 0.2],
		8: [MeshBuilder.encode_tile("cloth"), 0.24],
		9: [MeshBuilder.encode_tile("cloth"), 0.2],
	}
	var white_t := MeshBuilder.encode_tile("white")
	# lower lip and chin follow the jaw (see `jaw` in people.gdshader)
	var jaw := PackedFloat32Array()
	if not mh_uv.is_empty() and o.get("detail", "") == "full":
		jaw = _jaw_weights(verts, mh_uv, bones)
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
		var uvk := Vector2(mh_uv[k][0], 1.0 - float(mh_uv[k][1])) if not mh_uv.is_empty() else Vector2.ZERO
		var p := Vector3(v[0], v[1], v[2])
		var nn := Vector3(n[0], n[1], n[2])
		if not smooth.is_empty() and (reg[k] == 1 or reg[k] == 2 or reg[k] == 5 or (reg[k] >= 8 and reg[k] != 11)):
			# cloth drapes: pull towards the smoothed body, never sink in
			var sp := Vector3(smooth[k][0], smooth[k][1], smooth[k][2])
			var q := p.lerp(sp, 0.7)
			var sink := (q - p).dot(nn)
			if sink < -0.014:
				q += nn * (-0.014 - sink)
			p = q
		return [p, nn, bw, float(INFLATE.get(reg[k], 0.0)), uvk, jaw[k] if not jaw.is_empty() else 0.0]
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
				if r == 8:
					col = (cols[1] as Color).darkened(0.22)
				elif r == 9:
					col = Color(0.80, 0.62, 0.26)
				else:
					col = cols[5 if r == 1 and o.get("coat", false) and _dominant(rec[2]) in [7, 8, 11, 12] else r]
				var tt: Array = tiles.get(r, tiles[0])
				t2 = tt[0]
				uv = Vector2(p.x + p.z, -p.y) / float(tt[1])
				p += nn * float(rec[3])
		col.a = 1.0 - (float(rec[5]) if rec.size() > 5 and r == 0 else 0.0)
		# kind for the people shader: 0 cloth, 1 skin, 2 eye
		var kind := 1.0 if r == 0 or r == 7 else (2.0 if r == 6 else 0.0)
		var muv: Vector2 = rec[4] if rec.size() > 4 else Vector2.ZERO
		st.set_custom(0, Color(muv.x, muv.y, kind, lip))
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
			tri_out.call(ra if ra != 0 else rb, recs[0], recs[1], recs[2])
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
	var ua: Vector2 = a[4] if a.size() > 4 else Vector2.ZERO
	var ub: Vector2 = b[4] if b.size() > 4 else Vector2.ZERO
	return [pa.lerp(b[0], t), na.lerp(b[1], t).normalized(), top, 0.0, ua.lerp(ub, t), 0.0]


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
	st.set_custom(0, Color(0, 0, 3, 0))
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
		# with scalp hair on top, the helper only adds the length below it
		if ctx.get("masks", false) and c.y > float(ctx.eye_y) - 0.01 and c.z < hd[5].z + 0.03:
			return false
		return any_above
	# PC heroes get two extra scissored shells over the solid cap: a soft,
	# uneven silhouette instead of a helmet
	var layers := 3 if o.get("detail", "") == "full" and tier() == "pc" else 1
	# the helper cap's normals are not reliable (some face into the skull):
	# offset along the outward side, measured from the middle of the head
	var head_c := Vector3(0.0, float(ctx.eye_y) + 0.02, hd[5].z + 0.01)
	for layer in layers:
		st.set_custom(0, Color(0, 0, 3, float(layer)))
		for tri in part.tris:
			if not keep_tri.call(tri):
				continue
			for k in _hair_order(part, tri, head_c):
				var v: Array = part.verts[k]
				var n: Array = part.normals[k]
				var nn := _outward(Vector3(n[0], n[1], n[2]), Vector3(v[0], v[1], v[2]), head_c)
				# volume grows towards the crown so a fuller cut reads as hair, not a cap
				var lift := float(o.get("hair_volume", 0.0)) * clampf((v[1] - float(ctx.eye_y)) / 0.12, 0.0, 1.0)
				var p := Vector3(v[0], maxf(v[1], cut), v[2]) + nn * (0.008 + lift + 0.006 * layer)
				st.set_color(col)
				st.set_normal(nn)
				st.set_uv(Vector2(p.x + p.z, -p.y) / 0.08)
				st.set_uv2(t2)
				st.set_bones(PackedInt32Array(part.bones[k]))
				st.set_weights(PackedFloat32Array(part.weights[k]))
				st.add_vertex(p)
	st.set_custom(0, Color(0, 0, 3, 0))
	# the cap is open underneath; draw it from both sides (not in the far crowd)
	if o.get("detail", "") == "crowd":
		return
	for tri in part.tris:
		if not keep_tri.call(tri):
			continue
		var fo := _hair_order(part, tri, head_c)
		for k in [fo[0], fo[2], fo[1]]:
			var v: Array = part.verts[k]
			var n: Array = part.normals[k]
			var nn := -_outward(Vector3(n[0], n[1], n[2]), Vector3(v[0], v[1], v[2]), head_c)
			st.set_color(col * 0.6)
			st.set_normal(nn)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(t2)
			st.set_bones(PackedInt32Array(part.bones[k]))
			st.set_weights(PackedFloat32Array(part.weights[k]))
			st.add_vertex(Vector3(v[0], maxf(v[1], cut), v[2]))


## Short hair as shells over the body's own scalp triangles (PC heroes get
## three: solid plus two scissored for a soft edge). The hairline is a height
## over the brow at the front, dropping to just above the ears at the sides
## and to the nape at the back.
static func _emit_scalp(st: SurfaceTool, part: Dictionary, ctx: Dictionary, sex: String) -> void:
	var hd: Array = ctx.hd
	var o: Dictionary = ctx.o
	var eye_y: float = ctx.eye_y
	var fem := sex.begins_with("female")
	var c := Vector3(0.0, eye_y + 0.02, hd[5].z + 0.01)
	var front_h := eye_y + (0.045 if fem else 0.052)
	var back_h: float = hd[4].y + (0.03 if fem else 0.055)
	var side_h := eye_y + 0.022
	var vol: float = o.get("hair_volume", 0.012)
	var verts: Array = part.verts
	var n := verts.size()
	var scalp := PackedByteArray()
	scalp.resize(n)
	for i in n:
		var b := int(part.bones[i][0])
		if b != 5 and b != 4:
			continue
		var p := Vector3(verts[i][0], verts[i][1], verts[i][2])
		var r := p - c
		var hfb := lerpf(front_h, back_h, smoothstep(-0.07, 0.05, r.z))
		# temples recede a little on men
		if not fem and r.z < -0.04:
			hfb += 0.012 * smoothstep(0.02, 0.05, absf(r.x))
		var sf := smoothstep(0.05, 0.075, absf(r.x)) * smoothstep(-0.07, -0.025, r.z)
		var h := lerpf(hfb, minf(hfb, side_h), sf)
		scalp[i] = 1 if p.y > h else 0
	var col: Color = ctx.cols[3]
	col.a = 1.0
	var t2 := MeshBuilder.encode_tile("hair")
	var layers := 3 if o.get("detail", "") == "full" and tier() == "pc" else 1
	for layer in layers:
		st.set_custom(0, Color(0, 0, 3, float(layer)))
		for tri in part.tris:
			if scalp[tri[0]] == 0 or scalp[tri[1]] == 0 or scalp[tri[2]] == 0:
				continue
			for k in [tri[0], tri[2], tri[1]]:
				var v: Array = verts[k]
				var nn := Vector3(part.normals[k][0], part.normals[k][1], part.normals[k][2])
				var t := 0.004 + vol * smoothstep(eye_y + 0.02, eye_y + 0.12, float(v[1])) + 0.0045 * layer
				var p := Vector3(v[0], v[1], v[2]) + nn * t
				st.set_color(col)
				st.set_normal(nn)
				st.set_uv(Vector2(p.x + p.z, -p.y) / 0.08)
				st.set_uv2(t2)
				st.set_bones(PackedInt32Array(part.bones[k]))
				st.set_weights(PackedFloat32Array(part.weights[k]))
				st.add_vertex(p)
	st.set_custom(0, Color(0, 0, 0, 0))


## Front-face order for a hair-cap triangle: the helper's winding is mixed,
## so pick the order whose face points away from the middle of the head.
static func _hair_order(part: Dictionary, tri: Array, c: Vector3) -> Array:
	var a := Vector3(part.verts[tri[0]][0], part.verts[tri[0]][1], part.verts[tri[0]][2])
	var b := Vector3(part.verts[tri[1]][0], part.verts[tri[1]][1], part.verts[tri[1]][2])
	var d := Vector3(part.verts[tri[2]][0], part.verts[tri[2]][1], part.verts[tri[2]][2])
	# Godot front faces wind clockwise: for order (a, d, b) the cross product
	# of the edges points into the surface
	var g := (d - a).cross(b - a)
	return [tri[0], tri[2], tri[1]] if g.dot((a + b + d) / 3.0 - c) < 0.0 else [tri[0], tri[1], tri[2]]


static func _outward(n: Vector3, p: Vector3, c: Vector3) -> Vector3:
	var out := (p - c).normalized()
	n = n if n.dot(out) >= 0.0 else -n
	return (n + out * 0.5).normalized()


static func _emit_skirt(st: SurfaceTool, part: Dictionary, ctx: Dictionary, hem: float) -> void:
	var o: Dictionary = ctx.o
	var long := hem < 0.4
	var slot: int = o.get("skirt_slot", 2 if long else 1)
	var col: Color = ctx.cols[slot]
	col.a = 1.0
	var t2 := MeshBuilder.encode_tile(o["bottom_tile"] if long else o["top_tile"])
	st.set_custom(0, Color(0, 0, 0, 0))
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
