extends GutTest
## Realism pass: people detail per tier, skin masks, vehicle look, street kits.

const BODIES := ["male", "male_thin", "male_heavy", "male_strong", "male_old", "female", "female_heavy", "female_old"]


func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n


func test_every_body_has_all_four_detail_levels_with_skin_uvs():
	for b in BODIES:
		for lvl in ["_hd", "", "_lite", "_crowd"]:
			var path := "res://art/people/%s%s.json" % [b, lvl]
			assert_true(FileAccess.file_exists(path), path)
		var hd := PeopleMesh.data(b, "_hd")
		assert_true(hd.parts.body.has("uvs"), "%s hd body carries MakeHuman UVs" % b)
		assert_true(hd.parts.body.has("smooth"), "%s hd body carries the cloth drape copy" % b)
		assert_eq(hd.parts.body.uvs.size(), hd.parts.body.verts.size())
	assert_true(FileAccess.file_exists("res://art/people/skin_masks.png"))


func test_detail_level_follows_the_tier():
	assert_eq(PeopleMesh.level_for("full"), "_hd" if PeopleMesh.tier() == "pc" else "")
	assert_eq(PeopleMesh.level_for("crowd"), "_crowd", "baked city people stay light")
	assert_eq(PeopleMesh.level_for("crowd", {"crowd_masks": true}), "" if PeopleMesh.tier() == "pc" else "_crowd")


func test_pc_hero_is_much_denser_than_the_phone_hero_but_in_budget():
	var o := Humanoid.adi_outfit()
	var hd := PeopleMesh.data("male", "_hd")
	var phone := PeopleMesh.data("male", "")
	assert_gt(hd.parts.body.tris.size(), phone.parts.body.tris.size() * 4)
	# plan budgets: hero 60k triangles on PC, 20k on phones
	if PeopleMesh.tier() == "pc":
		var m := PeopleMesh.build("male", o)
		assert_lt(_tris(m), 60000, "PC hero under 60k triangles")
	assert_lt(phone.parts.body.tris.size() + phone.parts.hair.tris.size() * 2 + 1000, 20000, "phone hero under 20k")


func test_people_mesh_carries_skin_channels_and_the_people_material():
	var m := PeopleMesh.build("female", Humanoid.friend_outfit())
	var a := m.surface_get_arrays(0)
	assert_not_null(a[Mesh.ARRAY_CUSTOM0], "MakeHuman UV + kind")
	assert_not_null(a[Mesh.ARRAY_CUSTOM1], "hair colour + beard")
	assert_eq(m.surface_get_material(0).resource_name, "people")
	# some vertices are skin (kind 1), some hair (3), some eye (2)
	var c0: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var kinds := {}
	for i in range(2, c0.size(), 4):
		kinds[int(round(c0[i]))] = true
	for k in [0, 1, 2, 3]:
		assert_true(kinds.has(k), "kind %d present" % k)


func test_crowd_mesh_still_builds_with_tints():
	var m := Crowd.build_mesh("male")
	assert_gt(_tris(m), 100)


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
