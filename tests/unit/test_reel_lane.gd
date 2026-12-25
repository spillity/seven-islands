extends GutTest
## The painted stall lane: its baked meshes load with materials, textures and
## shadow meshes, the cast is skinned to the 20-bone skeleton, hands reach
## their targets and reel pixels map to lane space and back.

const MAX_BYTES := 3000000
const MAX_TRIANGLES := 1000000
const FRAME := Vector2i(1180, 2300)


## Names PaintedMesh.build() takes: "stall", "cast/adi".
func _mesh_names(sub := "") -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(PaintedMesh.DIR + sub):
		if f.ends_with(".res") and not f.ends_with("_shadow.res"):
			out.append(sub + f.get_basename())
	return out


func _all_names() -> PackedStringArray:
	return _mesh_names() + _mesh_names(PaintedPerson.CAST)


func _triangles(m: Mesh) -> int:
	var n := 0
	for i in m.get_surface_count():
		n += (m.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func test_every_lane_piece_builds_with_materials():
	for p: String in ReelLane.PIECES:
		assert_true(ResourceLoader.exists(PaintedMesh.DIR + p + ".res"), "file for " + p)
	var names := _all_names()
	assert_gt(names.size(), ReelLane.PIECES.size(), "lane and cast files found")
	for n in names:
		var m := PaintedMesh.build(n)
		assert_not_null(m, n)
		assert_gt(m.get_surface_count(), 0, n + " has surfaces")
		var box := m.get_aabb()
		assert_true(box.position.is_finite() and box.size.is_finite(), n + " finite AABB")
		assert_gt(box.size.length(), 0.0, n + " non-empty AABB")
		for i in m.get_surface_count():
			var mat := m.surface_get_name(i)
			assert_true(PaintedMesh.MATS.has(mat), "%s uses unknown material '%s'" % [n, mat])
			assert_eq(m.surface_get_material(i), PaintedMesh.material(mat), "%s surface %d material" % [n, i])


func test_crowd_people_are_one_paint_surface():
	for k in 6:
		var m := PaintedPerson.mesh_of("crowd%d" % k)
		assert_eq(m.get_surface_count(), 1, "crowd%d surfaces" % k)
		assert_eq(m.surface_get_name(0), "paint", "crowd%d surface name" % k)


func test_every_material_texture_exists():
	assert_true(ResourceLoader.exists(PaintedMesh.DIR + "strokes.png"), "strokes texture")
	for n: String in PaintedMesh.MATS:
		var tex: String = PaintedMesh.MATS[n][0]
		if tex == "":
			continue
		var path: String = PaintedMesh.DIR + tex + ".png"
		assert_true(FileAccess.file_exists(path), "%s texture %s" % [n, path])
		assert_true(ResourceLoader.exists(path), "%s texture imported %s" % [n, path])


func test_every_mesh_has_a_one_surface_shadow_no_heavier():
	# the surfaces bake_lane.gd leaves out of shadows
	var no_shadow: Array = load("res://tools/art/reel/bake_lane.gd").NO_SHADOW
	for n in _all_names():
		if "/crowd" in n or n.ends_with("_far"):      # far bodies stand on a contact patch
			continue
		var m := PaintedMesh.build(n)
		var casts := false
		for i in m.get_surface_count():
			casts = casts or m.surface_get_name(i) not in no_shadow
		if not casts:
			continue
		var path: String = PaintedMesh.DIR + n + "_shadow.res"
		assert_true(ResourceLoader.exists(path), "shadow file for " + n)
		if not ResourceLoader.exists(path):
			continue
		var sh: ArrayMesh = load(path)
		assert_eq(sh.get_surface_count(), 1, n + " shadow surfaces")
		assert_eq(sh.surface_get_name(0), "shadow", n + " shadow surface name")
		assert_between(_triangles(sh), 1, _triangles(m), n + " shadow triangles")


func test_every_placed_person_has_a_pose_file_and_skeleton():
	var cast := LaneCast.new()
	for who: String in LaneCast.PLACES:
		assert_true(cast.has_method("_" + who), "pose method for " + who)
		var path: String = PaintedMesh.DIR + PaintedPerson.CAST + who + ".res"
		assert_true(ResourceLoader.exists(path), "cast file for " + who)
		assert_eq(PaintedPerson.heads_of(who).size(), 20, who + " heads")
		var p := PaintedPerson.create(who)
		assert_true(p.skeleton is Skeleton3D, who + " skeleton")
		assert_eq(p.skeleton.get_bone_count(), 20, who + " bones")
		var body := p.skeleton.get_node_or_null("Body") as MeshInstance3D
		var shadow := p.skeleton.get_node_or_null("BodyShadow") as MeshInstance3D
		assert_not_null(body, who + " Body")
		assert_not_null(shadow, who + " BodyShadow")
		if body and shadow:
			assert_eq(body.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, who + " Body casts none")
			assert_eq(shadow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, who + " shadows only")
			assert_eq(body.mesh, PaintedPerson.mesh_of(who), who + " Body mesh")
			assert_eq(shadow.mesh.resource_path, PaintedMesh.DIR + PaintedPerson.CAST + who + "_shadow.res")
			for mi: MeshInstance3D in [body, shadow]:
				assert_not_null(mi.skin, "%s %s skin" % [who, mi.name])
				assert_eq(mi.skeleton, NodePath(".."), "%s %s skeleton path" % [who, mi.name])
		p.free()
	cast.free()


func test_every_cast_file_is_skinned_within_20_bones():
	for n in _mesh_names(PaintedPerson.CAST):
		var m := PaintedMesh.build(n)
		if n.contains("/crowd") and not n.ends_with("_far") and not n.ends_with("_mid"):
			assert_true(ResourceLoader.exists(PaintedMesh.DIR + n + "_mid.res"), n + " middle body")
		if not n.ends_with("_far") and not n.ends_with("_mid"):      # lighter copies of a body
			assert_true(m.has_meta("heads"), n + " has heads")
			assert_eq(m.get_meta("heads", []).size(), 20, n + " heads")
			assert_true(ResourceLoader.exists(PaintedMesh.DIR + n + "_far.res"), n + " far body")
		var meshes: Array[ArrayMesh] = [m]
		if ResourceLoader.exists(PaintedMesh.DIR + n + "_shadow.res"):
			meshes.append(load(PaintedMesh.DIR + n + "_shadow.res"))
		for mesh in meshes:
			for s in mesh.get_surface_count():
				var label := "%s %s" % [n, mesh.surface_get_name(s)]
				var a := mesh.surface_get_arrays(s)
				if a[Mesh.ARRAY_BONES] == null or a[Mesh.ARRAY_WEIGHTS] == null:
					fail_test(label + " has no bones/weights")
					continue
				var verts: int = a[Mesh.ARRAY_VERTEX].size()
				var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				assert_eq(bones.size(), verts * 4, label + " 4 bones a vertex")
				assert_eq(weights.size(), verts * 4, label + " 4 weights a vertex")
				var bad_bones := 0
				for b in bones:
					if b < 0 or b >= 20:
						bad_bones += 1
				assert_eq(bad_bones, 0, label + " bone indices below 20")
				var bad_sums := 0
				for i in weights.size() / 4:
					var sum := weights[i * 4] + weights[i * 4 + 1] + weights[i * 4 + 2] + weights[i * 4 + 3]
					if not absf(sum - 1.0) < 0.01:
						bad_sums += 1
				assert_eq(bad_sums, 0, "%s weights sum to 1 (%d of %d off)" % [label, bad_sums, verts])


func test_reach_puts_the_hand_on_the_target():
	for who: String in LaneCast.PLACES:
		var p := PaintedPerson.create(who)
		add_child_autofree(p)
		p.pose({"Spine": Vector3(-5, 4, 1), "Chest": Vector3(-4, -6, 0)})
		var sk := p.skeleton
		for side: String in ["L", "R"]:
			var iu := sk.find_bone(side + "_UpperArm")
			var il := sk.find_bone(side + "_LowerArm")
			var ih := sk.find_bone(side + "_Hand")
			var length := p.heads[il].distance_to(p.heads[iu]) + p.heads[ih].distance_to(p.heads[il])
			var shoulder := sk.get_bone_global_pose(iu).origin
			var out := 1.0 if side == "L" else -1.0
			for t: Vector3 in [Vector3(0.2 * out, -0.4, -1.0), Vector3(1.0 * out, -0.2, -0.3), Vector3(-0.3 * out, 0.3, -1.0)]:
				var to := shoulder + t.normalized() * length * 0.75
				var pole := shoulder + Vector3(0.5 * out, -0.3, 0.5)
				p.reach(side, to, pole, Vector3(0, 0, -1), Vector3(0, -1, 0))
				var miss := sk.get_bone_global_pose(ih).origin.distance_to(to)
				assert_lt(miss, 0.02, "%s %s hand misses %s by %.3f m" % [who, side, t, miss])


func test_reel_pixels_map_to_lane_space():
	for d: float in [1.0, 4.22, 30.0]:
		var p := ReelLane.at(590.0, 1032.0, d)
		assert_almost_eq(p, Vector3(0, 2.22, -d), Vector3.ONE * 0.0001, "horizon centre at %s m" % d)


func test_reel_camera_projects_lane_points_back_to_their_pixels():
	var vp := SubViewport.new()
	vp.size = FRAME
	add_child_autofree(vp)
	var cam := ReelLane.reel_camera()
	vp.add_child(cam)
	assert_eq(cam.projection, Camera3D.PROJECTION_FRUSTUM)
	assert_eq(cam.keep_aspect, Camera3D.KEEP_HEIGHT)
	assert_almost_eq(cam.rotation, Vector3.ZERO, Vector3.ONE * 0.0001, "level")
	for x: float in [0.0, 280.0, 590.0, 835.0, 1180.0]:
		for y: float in [0.0, 500.0, 1032.0, 1150.0, 1700.0, 2300.0]:
			for d: float in [1.0, 4.0, 11.5, 30.0]:
				var px := Vector2(x, y)
				var back := cam.unproject_position(ReelLane.at(x, y, d))
				assert_lt(back.distance_to(px), 1.0, "pixel %s at %s m came back as %s" % [px, d, back])


func test_no_lane_or_cast_file_is_above_3_mb():
	for sub: String in ["", PaintedPerson.CAST]:
		for f in DirAccess.get_files_at(PaintedMesh.DIR + sub):
			if f.ends_with(".res"):
				var size := FileAccess.get_file_as_bytes(PaintedMesh.DIR + sub + f).size()
				assert_between(size, 1, MAX_BYTES, "%s is %d bytes" % [sub + f, size])


## Counts every placed copy, including the multimesh crowd; shadow-only
## instances and the game's vehicle meshes are not painted main meshes.
func test_whole_lane_stays_under_a_million_triangles():
	var lane := ReelLane.new()
	add_child_autofree(lane)
	var total := 0
	for n: Node in lane.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var copies := 1
		if n is MeshInstance3D:
			mesh = n.mesh
		elif n is MultiMeshInstance3D:
			mesh = n.multimesh.mesh
			copies = n.multimesh.instance_count
		if mesh and mesh.resource_path.begins_with(PaintedMesh.DIR) and not mesh.resource_path.ends_with("_shadow.res") and n.name != "Far":
			total += _triangles(mesh) * copies
	gut.p("painted lane triangles: %d" % total)
	assert_between(total, 1, MAX_TRIANGLES - 1, "lane triangles")
