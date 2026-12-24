extends SceneTree
## Bakes build/people/*.pmesh.gz (looks.py) to art/people/:
##   <name>.res       one surface with levels of detail, for people near Adi
##   <name>_mid.res   the crowd close by
##   <name>_far.res   the crowd further off, and balconies and stalls
## Each piece is simplified by itself, so thin things (brows, straps) last as
## long as they matter, then all are joined into one surface.
##   godot --headless --path . -s res://tools/art/people/bake_looks.gd [-- adi male. ...]

const SRC := "res://build/people/"
const OUT := "res://art/people/"
## Triangles of each level. Coarser and coarser pieces are taken, always the one
## whose shape suffers least, until the level fits.
## (Only for this first level: any coarser and the engine's own simplifying
## tears clothes open. The rest come ready from levels.py.)
const NEAR := 18000           ## street
const NEAR_STORY := 20000     ## Adi and everybody with a close-up
## Metres of error at which the renderer steps down to levels 1, 2 and 3.
const STEP := [0.0045, 0.011, 0.03]
const KEYS := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM0]
## How much sooner a slip shows on some kinds (the last, 32 up, is the face).
const FINE_WEIGHT := {3: 3.0, 4: 2.5, 6: 8.0, 7: 4.0, 8: 5.0, 35: 9.0}


func _init() -> void:
	var only := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(OUT)
	for f in DirAccess.get_files_at(SRC):
		var n := f.trim_suffix(".pmesh.gz")
		if only.is_empty() or Array(only).any(func(w: String) -> bool: return n == w or (w.ends_with(".") and n.begins_with(w))):
			_bake(n)
	quit()


func _bake(n: String) -> void:
	var raw := FileAccess.get_file_as_bytes(SRC + n + ".pmesh.gz")
	var d: Dictionary = JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var im := ImporterMesh.new()
	for p: Dictionary in d.parts:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _arrays(p), [], {}, null, str(int(p.kind) + (32 if p.get("face", false) else 0)))
	im.generate_lods(25.0, 60.0, [])
	var ladder := []                              # per part: [indices, error] from full to coarsest
	for i in im.get_surface_count():
		var l := [[im.get_surface_arrays(i)[Mesh.ARRAY_INDEX], 0.0]]
		for k in im.get_surface_lod_count(i):
			l.append([im.get_surface_lod_indices(i, k), im.get_surface_lod_size(i, k) * float(FINE_WEIGHT.get(int(im.get_surface_name(i)), 1.0))])
		ladder.append(l)
	var pick := func(budget: int) -> Array:       # index list per part
		var at := PackedInt32Array()
		at.resize(ladder.size())
		while true:
			var total := 0
			var best := -1
			var least := INF
			for i in at.size():
				total += ladder[i][at[i]][0].size() / 3
				if at[i] + 1 < ladder[i].size() and ladder[i][at[i] + 1][1] < least:
					least = ladder[i][at[i] + 1][1]
					best = i
			if total <= budget or best < 0:
				break
			at[best] += 1
		return range(at.size()).map(func(i: int) -> PackedInt32Array: return ladder[i][at[i]][0])
	var heads: Array[Vector3] = []
	for h: Array in d.heads:
		heads.append(Vector3(h[0], h[1], h[2]))
	var near := _join(im, [pick.call(NEAR if "." in n else NEAR_STORY)])
	var street := _join(_plain(d.street), [])
	var mid := _join(_plain(d.mid), [])
	var far := _join(_plain(d.far), [])
	# the crowd's lighter copies end the hero's own chain of levels
	var all: Array = near[0]
	var lods := {}
	for k in 3:
		var l: Array = [street, mid, far][k]
		var base: int = all[Mesh.ARRAY_VERTEX].size()
		for key: int in KEYS:
			all[key].append_array(l[0][key])
		var idx := PackedInt32Array()
		for q: int in l[1][0]:
			idx.append(base + q)
		lods[STEP[k]] = idx
	_save(n, all, near[1][0], lods, heads, d.body)
	_save(n + "_mid", _for_crowd(mid[0]), mid[1][0], {}, heads, d.body)
	_save(n + "_far", _for_crowd(far[0]), far[1][0], {}, heads, d.body)
	print("%-28s %6d near  %5d street  %5d mid  %4d far" % [n, near[1][0].size() / 3, street[1][0].size() / 3, mid[1][0].size() / 3, far[1][0].size() / 3])


func _plain(parts: Array) -> ImporterMesh:
	var im := ImporterMesh.new()
	for p: Dictionary in parts:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _arrays(p))
	return im


## All parts in one set of arrays holding only the vertices in use, and the
## joined indices of each level (none given: everything).
func _join(im: ImporterMesh, levels: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var idx := []
	for l in maxi(levels.size(), 1):
		idx.append(PackedInt32Array())
	var base := 0
	for i in im.get_surface_count():
		var a := im.get_surface_arrays(i)
		var lists := levels.map(func(l: Array) -> PackedInt32Array: return l[i]) if levels else [a[Mesh.ARRAY_INDEX]]
		var map := {}
		var keep := PackedInt32Array()
		for l: PackedInt32Array in lists:
			for q in l:
				if not map.has(q):
					map[q] = keep.size()
					keep.append(q)
		for k: int in KEYS:
			var w: int = a[k].size() / a[Mesh.ARRAY_VERTEX].size()
			var o = a[k].duplicate()
			o.resize(keep.size() * w)
			for j in keep.size():
				for x in w:
					o[j * w + x] = a[k][keep[j] * w + x]
			if out[k] == null:
				out[k] = o
			else:
				out[k].append_array(o)
		for l in lists.size():
			for q: int in lists[l]:
				idx[l].append(base + map[q])
		base += keep.size()
	return [out, idx]


## The crowd is posed by its own shader (crowd.gdshader): bones and weights as
## bytes in CUSTOM1 and CUSTOM2, and no jaw.
func _for_crowd(a: Array) -> Array:
	var out := a.duplicate()
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var b := PackedByteArray()
	var w := PackedByteArray()
	b.resize(bones.size())
	w.resize(bones.size())
	for i in range(0, bones.size(), 4):
		var left := 255
		for k in range(3, -1, -1):           # rounded weights still add up to one
			b[i + k] = bones[i + k]
			w[i + k] = left if k == 0 else mini(roundi(weights[i + k] * 255.0), left)
			left -= w[i + k]
	out[Mesh.ARRAY_CUSTOM1] = b
	out[Mesh.ARRAY_CUSTOM2] = w
	out[Mesh.ARRAY_BONES] = null
	out[Mesh.ARRAY_WEIGHTS] = null
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR].duplicate()
	for i in c.size():
		c[i].a = 1.0
	out[Mesh.ARRAY_COLOR] = c
	return out


func _save(n: String, arrays: Array, idx: PackedInt32Array, lods: Dictionary, heads: Array[Vector3], body: String) -> void:
	var out := arrays.duplicate()
	out[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	# a skeleton can't move compressed vertices (they are fractions of the box)
	var flags := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if out[Mesh.ARRAY_CUSTOM1] != null:
		flags |= Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], lods, flags)
	m.surface_set_name(0, "people")
	m.set_meta("heads", heads)
	m.set_meta("body", body)
	ResourceSaver.save(m, OUT + n + ".res", ResourceSaver.FLAG_COMPRESS)


func _arrays(s: Dictionary) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := Marshalls.base64_to_raw(s.v).to_float32_array()
	var n := Marshalls.base64_to_raw(s.n).to_float32_array()
	var u := Marshalls.base64_to_raw(s.uv).to_float32_array()
	var c := Marshalls.base64_to_raw(s.c)
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pu := PackedVector2Array()
	var pc := PackedColorArray()
	var tag := PackedByteArray()
	for i in v.size() / 3:
		pv.append(Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]))
		pn.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
		pu.append(Vector2(u[i * 2], u[i * 2 + 1]))
		pc.append(Color8(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3]))
		tag.append_array([roundi(float(s.slot) / 8.0 * 255.0), roundi(float(s.kind) / 16.0 * 255.0), 0, 0])
	a[Mesh.ARRAY_VERTEX] = pv
	a[Mesh.ARRAY_NORMAL] = pn
	a[Mesh.ARRAY_TEX_UV] = pu
	a[Mesh.ARRAY_COLOR] = pc
	a[Mesh.ARRAY_CUSTOM0] = tag
	a[Mesh.ARRAY_INDEX] = Marshalls.base64_to_raw(s.i).to_int32_array()
	a[Mesh.ARRAY_BONES] = Marshalls.base64_to_raw(s.b).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = Marshalls.base64_to_raw(s.w).to_float32_array()
	return a
