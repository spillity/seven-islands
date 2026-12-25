extends GutTest
## Realism pass: people detail per tier, skin masks, vehicle look, street kits.

func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n


func test_every_look_has_three_levels_on_its_body():
	var looks := {}
	for who: String in PeopleLooks.STORY:
		looks[PeopleLooks.STORY[who]] = true
	for body: String in Wardrobe.OUTFITS:
		for o: Dictionary in Wardrobe.of(body):
			looks["%s.%s" % [body, o.id]] = true
	for look: String in looks:
		var near := PeopleLooks.mesh(look)
		var mid := PeopleLooks.mesh(look, "_mid")
		var far := PeopleLooks.mesh(look, "_far")
		assert_between(_tris(near), 9000, 21000, look)
		assert_lt(_tris(mid), 4600, look)
		assert_lt(_tris(far), 1100, look)
		# walks, seats and the crowd's poses are made for a body: every look must share its joints
		var body := PeopleLooks.body_of(look)
		var joints := Humanoid.rest_heads(body)
		for m: ArrayMesh in [near, mid, far]:
			assert_eq(str(m.get_meta("body")), body, look)
			var h: Array = m.get_meta("heads")
			for i in joints.size():
				assert_almost_eq((h[i] as Vector3).distance_to(joints[i]), 0.0, 0.0015, "%s bone %d" % [look, i])


func test_people_are_dyed_per_person_and_not_rebuilt():
	var a := Humanoid.create(0)
	var b := Humanoid.create(0, Humanoid.recoloured(0, RandomNumberGenerator.new()))
	add_child_autofree(a)
	add_child_autofree(b)
	var ma: MeshInstance3D = a.skeleton.get_node("Body")
	var mb: MeshInstance3D = b.skeleton.get_node("Body")
	assert_same(ma.mesh, mb.mesh, "same look, same mesh")
	assert_eq(ma.material_override.resource_name, "people")
	assert_eq(mb.get_instance_shader_parameter("dye_top"), b.outfit_worn.cols[1])


func test_story_people_wear_their_own_look():
	for who: String in PeopleLooks.STORY:
		var o := Humanoid.adi_outfit() if who == "Adi" else SceneCast.outfit(who)
		assert_eq(PeopleLooks.look_of(o), PeopleLooks.STORY[who], who)


func test_vehicle_shaders_expose_wear_per_instance():
	var mesh := VehicleMeshes.get_mesh("taxi_body")
	var mat: ShaderMaterial = mesh.surface_get_material(0)
	# instance uniforms are not in get_shader_uniform_list: check the source
	assert_true(mat.shader.code.contains("instance uniform float wear"), "instance uniform wear on the paint")
	var glass: ShaderMaterial = mesh.surface_get_material(1)
	assert_true(glass.shader.code.contains("env_sample"), "glass reflects the environment")


func test_street_kits_are_deterministic_and_use_real_tiles():
	var map := MapData.get_map()
	StreetKit.clear_cache()
	for e in range(0, map.edge_count(), 37):
		var k := StreetKit.for_edge(map, e)
		StreetKit.clear_cache()
		assert_eq(StreetKit.signature(StreetKit.for_edge(map, e)), StreetKit.signature(k), "same street, same kit")
		for t in [k.road_tile, k.foot_tile, k.kerb_tile]:
			assert_true(AtlasTiles.TILES.has(t), "tile %s in the atlas" % t)
		assert_true(StreetKit.LAMPS.has(k.lamp))


func test_every_district_gets_its_own_look_and_neighbours_differ():
	var map := MapData.get_map()
	var seen := {}
	var same := 0
	var pairs := 0
	for nd in map.node_edges.size():
		var es: Array = map.node_edges[nd]
		for i in es.size():
			var ki := StreetKit.for_edge(map, es[i])
			seen[ki.district] = true
			for j in range(i + 1, es.size()):
				if map.e_street[es[i]] >= 0 and map.e_street[es[i]] == map.e_street[es[j]]:
					assert_true(StreetKit.signature(ki) == StreetKit.signature(StreetKit.for_edge(map, es[j])) or ki.district != StreetKit.for_edge(map, es[j]).district
						or (map.e_rank[es[i]] >= 3) != (map.e_rank[es[j]] >= 3), "a street keeps its look past a junction")
					continue
				pairs += 1
				if StreetKit.signature(ki) == StreetKit.signature(StreetKit.for_edge(map, es[j])):
					same += 1
	for d in ["mill", "girgaon", "fort", "colaba", "seafront"]:
		assert_true(seen.has(d), "district %s has streets" % d)
	assert_gt(pairs, 1000)
	assert_lt(float(same) / pairs, 0.15, "streets meeting at a junction rarely look the same (%d of %d)" % [same, pairs])


func test_dressed_cell_stays_in_the_phone_draw_budget():
	var map := MapData.get_map()
	var c := Vector2i(int(map.anchor_on_street("girgaon_chawls").x / MapData.CELL), int(map.anchor_on_street("girgaon_chawls").z / MapData.CELL))
	var n := CityCell.generate(c, 71995)
	var meshes := 0
	for ch in n.get_children():
		if ch is MeshInstance3D:
			meshes += (ch as MeshInstance3D).mesh.get_surface_count()
	# street dressing reuses the cell's materials: no new draw calls per cell
	assert_lt(meshes, 40, "draw calls per cell")
	n.free()


## Whoever is a few metres off is drawn from a lighter level of the same mesh:
## it must fill the same outline, or legs and waists thin out as Adi walks away.
func test_lighter_levels_keep_the_outline() -> void:
	for look: String in ["adi", "juhi", "salim", "pinto", "male.kurta_cap", "male.lawyer", "male_thin.schoolboy", "female_heavy.office", "female.saree"]:
		var m: ArrayMesh = load("res://art/people/%s.res" % look)
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var full := _outline(v, a[Mesh.ARRAY_INDEX])
		var lods: Array = RenderingServer.mesh_get_surface(m.get_rid(), 0).lods
		assert_eq(lods.size(), 3, look)
		for l: Dictionary in lods:
			var raw: PackedByteArray = l.index_data
			var idx := PackedInt32Array()
			if v.size() > 65536:
				idx = raw.to_int32_array()
			else:
				idx.resize(raw.size() / 2)
				for i in idx.size():
					idx[i] = raw.decode_u16(i * 2)
			var kept := _outline(v, idx)
			var lost := full.keys().filter(func(c: Vector2i) -> bool: return not kept.has(c)).size()
			assert_lt(float(lost) / full.size(), 0.12, "%s at %.3f loses part of its outline" % [look, l.edge_length])


## The 3 cm squares a body covers, seen from the front.
## Teeth, moustaches and beards hang on the skull, so the skin round them must
## too, or they slide over each other when the head turns.
func test_the_whole_face_moves_as_one() -> void:
	var looks := {}
	for who: String in PeopleLooks.STORY:
		looks[PeopleLooks.STORY[who]] = true
	for body: String in Wardrobe.OUTFITS:
		for o: Dictionary in Wardrobe.of(body):
			looks["%s.%s" % [body, o.id]] = true
	for look: String in looks:
		for level: String in ["", "_mid"]:
			var m: ArrayMesh = load("res://art/people/%s%s.res" % [look, level])
			var head: Vector3 = m.get_meta("heads")[5]
			var a := m.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var loose := 0
			var seen := 0
			for i in v.size():
				var p := v[i] - head
				if absf(p.x) > 0.045 or p.z > -0.06 or p.y < -0.056 or p.y > 0.06:
					continue
				var slot := roundi(a[Mesh.ARRAY_CUSTOM0][i * 4] / 255.0 * 8.0)
				if slot in [2, 3, 6]:           # a scarf under the chin may follow the neck
					continue
				seen += 1
				if _share(a, i, 5) < 0.95:
					loose += 1
			assert_gt(seen, 30, look + level + " has a face")
			assert_eq(loose, 0, look + level + ": face points that follow the neck")


## How much of vertex `i` goes with `bone`; crowd bodies keep theirs in CUSTOM1 and 2.
func _share(a: Array, i: int, bone: int) -> float:
	var near := a[Mesh.ARRAY_BONES] != null
	var b: Variant = a[Mesh.ARRAY_BONES] if near else a[Mesh.ARRAY_CUSTOM1]
	var w: Variant = a[Mesh.ARRAY_WEIGHTS] if near else a[Mesh.ARRAY_CUSTOM2]
	var out := 0.0
	for k in 4:
		if int(b[i * 4 + k]) == bone:
			out += float(w[i * 4 + k]) / (1.0 if near else 255.0)
	return out


func _outline(v: PackedVector3Array, idx: PackedInt32Array) -> Dictionary:
	var on := {}
	for t in range(0, idx.size(), 3):
		var p := Vector2(v[idx[t]].x, v[idx[t]].y)
		var e := Vector2(v[idx[t + 1]].x, v[idx[t + 1]].y) - p
		var f := Vector2(v[idx[t + 2]].x, v[idx[t + 2]].y) - p
		var n := ceili(maxf(maxf(e.length(), f.length()), (e - f).length()) / 0.02)
		for i in n + 1:
			for j in n + 1 - i:
				on[Vector2i(((p + (e * i + f * j) / maxi(n, 1)) / 0.03).floor())] = true
	return on
