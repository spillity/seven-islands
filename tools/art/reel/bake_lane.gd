extends SceneTree
## Bakes build/lane/*.pmesh.gz (from build_lane.py and cast.py) to light
## art/lane/*.res meshes: each surface starts from the coarsest level of detail
## that stays within its error, with the coarser levels kept for distance.
## Every model also gets a <name>_shadow.res: one coarse surface that casts its
## shadow in a single draw. Crowd people are merged into one surface too, and
## every person gets a <name>_far.res: a light one-surface body for distance.
##   godot --headless --path . -s res://tools/art/reel/bake_lane.gd [-- adi stall ...]

const SRC := "res://build/lane/"
## Largest shape error of the nearest level, relative to the model's size.
const ERROR := {"": 0.0135, "crowd": 0.08, "hair": 0.011, "brow": 0.0008, "strap": 0.004, "crowd_hair": 0.03}
const SHADOW_ERROR := 0.10
## Metres of the grid that people are welded to: far crowds and shadows.
const FAR_CELL := 0.11
const SHADOW_CELL := 0.035
const MID_CELL := 0.02           ## the main cast from PaintedPerson.FAR_M on
const CROWD_CELL := 0.03        ## crowd bodies between PaintedPerson.CROWD_MID_M and CROWD_FAR_M
const NO_SHADOW := ["leaf", "eye", "glow_tube", "glow_fire", "oil"]


func _init() -> void:
	var only := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(PaintedMesh.DIR + "cast")
	for sub: String in ["", "cast/"]:
		for f in DirAccess.get_files_at(SRC + sub):
			var n := f.get_slice(".", 0)
			if f.ends_with(".pmesh.gz") and (only.is_empty() or n in only):
				_bake(sub, n)
	quit()


func _bake(sub: String, n: String) -> void:
	var raw := FileAccess.get_file_as_bytes(SRC + sub + n + ".pmesh.gz")
	var d: Dictionary = JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var im := ImporterMesh.new()
	for s: Dictionary in d.surfaces:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _arrays(s), [], {}, null, s.mat)
	im.generate_lods(25.0, 60.0, [])
	var out := ImporterMesh.new()
	var tris := 0
	var crowd := n.begins_with("crowd")
	var parts := []
	var full := []
	var mids := []
	var shade := []
	for i in im.get_surface_count():
		var mat := im.get_surface_name(i)
		var a := im.get_surface_arrays(i)
		var err: float = (ERROR.crowd_hair if mat == "hair" else ERROR.crowd) if n.begins_with("crowd") else ERROR.get(mat, ERROR[""])
		if mat not in NO_SHADOW:
			var far := a.duplicate()
			for k in im.get_surface_lod_count(i):
				if im.get_surface_lod_size(i, k) <= SHADOW_ERROR:
					far[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(i, k)
			shade.append(_compact(far))
		if sub != "":
			var base := -1
			for k in im.get_surface_lod_count(i):
				if im.get_surface_lod_size(i, k) <= err:
					base = k
			if base >= 0:
				a[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(i, base)
		if OS.has_environment("LODS"):
			for k in im.get_surface_lod_count(i):
				print("   ", mat, " ", im.get_surface_lod_indices(i, k).size() / 3, " ", im.get_surface_lod_size(i, k))
		a = _compact(a)
		tris += a[Mesh.ARRAY_INDEX].size() / 3
		if sub != "" and mat != "eye":
			parts.append(_cluster(a, FAR_CELL if crowd else MID_CELL))      # by material, so colours stay apart
		if crowd:
			full.append(a)
			mids.append(_cluster(a, CROWD_CELL))
		else:
			out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, mat)
	if crowd:
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, _join(full), [], {}, null, "paint")
	out.generate_lods(25.0, 60.0, [])
	var mesh := out.get_mesh()
	for i in mesh.get_surface_count():
		mesh.surface_set_name(i, out.get_surface_name(i))
	if d.meta.has("heads"):
		var h: Array[Vector3] = []
		for p: Array in d.meta.heads:
			h.append(Vector3(p[0], p[1], p[2]))
		mesh.set_meta("heads", h)
	if sub != "":
		var fm := ArrayMesh.new()
		fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _join(parts))
		fm.surface_set_name(0, "paint")
		ResourceSaver.save(fm, PaintedMesh.DIR + sub + n + "_far.res", ResourceSaver.FLAG_COMPRESS)
	if crowd:
		var mm := ArrayMesh.new()
		mm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _join(mids))
		mm.surface_set_name(0, "paint")
		ResourceSaver.save(mm, PaintedMesh.DIR + sub + n + "_mid.res", ResourceSaver.FLAG_COMPRESS)
	var path := PaintedMesh.DIR + sub + n + ".res"
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	if not shade.is_empty() and not crowd:
		var j := _join(shade)
		if sub != "":
			j = _cluster(j, SHADOW_CELL)
		for k: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
			j[k] = null
		var sm := ArrayMesh.new()
		sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, j)
		sm.surface_set_name(0, "shadow")
		ResourceSaver.save(sm, PaintedMesh.DIR + sub + n + "_shadow.res", ResourceSaver.FLAG_COMPRESS)
	print("%-10s %6d triangles  %5d KB" % [n, tris, FileAccess.get_file_as_bytes(path).size() / 1024])


## One surface out of several.
func _join(list: Array) -> Array:
	var out: Array = list[0].duplicate(true)
	for p in range(1, list.size()):
		var base: int = out[Mesh.ARRAY_VERTEX].size()
		for k in Mesh.ARRAY_MAX:
			if out[k] == null:
				continue
			if k == Mesh.ARRAY_INDEX:
				var idx: PackedInt32Array = list[p][k].duplicate()
				for q in idx.size():
					idx[q] += base
				out[k].append_array(idx)
			else:
				out[k].append_array(list[p][k])
	return out


## The same shape with every vertex in a `cell` metre cube merged into one.
func _cluster(a: Array, cell: float) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var map := {}
	var of := PackedInt32Array()
	var first := PackedInt32Array()
	for i in v.size():
		var k := Vector3i((v[i] / cell).round())
		if not map.has(k):
			map[k] = first.size()
			first.append(i)
		of.append(map[k])
	var n := first.size()
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var cnt := PackedFloat32Array()
	pos.resize(n)
	nor.resize(n)
	col.resize(n)
	cnt.resize(n)
	col.fill(Color(0, 0, 0, 0))
	for i in v.size():
		var k := of[i]
		pos[k] += v[i]
		nor[k] += a[Mesh.ARRAY_NORMAL][i]
		col[k] += a[Mesh.ARRAY_COLOR][i]
		cnt[k] += 1.0
	for k in n:
		pos[k] /= cnt[k]
		nor[k] = nor[k].normalized() if nor[k].length() > 0.01 else Vector3.UP
		col[k] = col[k] / cnt[k]
	var src: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var idx := PackedInt32Array()
	var seen := {}
	for t in range(0, src.size(), 3):
		var q := Vector3i(of[src[t]], of[src[t + 1]], of[src[t + 2]])
		if q.x == q.y or q.y == q.z or q.x == q.z:
			continue
		var m := mini(q.x, mini(q.y, q.z))
		var key := q if m == q.x else (Vector3i(q.y, q.z, q.x) if m == q.y else Vector3i(q.z, q.x, q.y))
		if seen.has(key):
			continue
		seen[key] = true
		idx.append_array([q.x, q.y, q.z])
	var out := a.duplicate()
	for k: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if a[k] == null:
			continue
		var w: int = a[k].size() / v.size()
		var o = a[k].duplicate()
		o.resize(n * w)
		for i in n:
			for j in w:
				o[i * w + j] = a[k][first[i] * w + j]
		out[k] = o
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nor
	out[Mesh.ARRAY_COLOR] = col
	out[Mesh.ARRAY_INDEX] = idx
	return out


## Drops the vertices the chosen level no longer uses.
func _compact(a: Array) -> Array:
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()      # packed arrays are shared
	var map := {}
	var keep := PackedInt32Array()
	for q in idx.size():
		if not map.has(idx[q]):
			map[idx[q]] = keep.size()
			keep.append(idx[q])
		idx[q] = map[idx[q]]
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	for k in Mesh.ARRAY_MAX:
		if a[k] == null or k == Mesh.ARRAY_INDEX:
			continue
		var w: int = a[k].size() / n
		var o = a[k].duplicate()
		o.resize(keep.size() * w)
		for i in keep.size():
			for j in w:
				o[i * w + j] = a[k][keep[i] * w + j]
		a[k] = o
	a[Mesh.ARRAY_INDEX] = idx
	return a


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
	for i in v.size() / 3:
		pv.append(Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]))
		pn.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
		pu.append(Vector2(u[i * 2], u[i * 2 + 1]))
		pc.append(Color8(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3]))
	a[Mesh.ARRAY_VERTEX] = pv
	a[Mesh.ARRAY_NORMAL] = pn
	a[Mesh.ARRAY_TEX_UV] = pu
	a[Mesh.ARRAY_COLOR] = pc
	a[Mesh.ARRAY_INDEX] = Marshalls.base64_to_raw(s.i).to_int32_array()
	if s.has("b"):
		a[Mesh.ARRAY_BONES] = Marshalls.base64_to_raw(s.b).to_int32_array()
		a[Mesh.ARRAY_WEIGHTS] = Marshalls.base64_to_raw(s.w).to_float32_array()
	return a
