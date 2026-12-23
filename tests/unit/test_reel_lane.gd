extends GutTest
## The painted stall lane: its meshes load with materials and textures, the
## cast is skinned to the 20-bone skeleton, hands reach their targets and
## reel pixels map to lane space and back.

const MAX_BYTES := 3000000
const FRAME := Vector2i(1180, 2300)


func _cast_files() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(PaintedPerson.CAST):
		if f.ends_with(".pmesh.gz"):
			out.append(PaintedPerson.CAST + f)
	return out


func _all_files() -> PackedStringArray:
	var out := _cast_files()
	for f in DirAccess.get_files_at(PaintedMesh.DIR):
		if f.ends_with(".pmesh.gz"):
			out.append(PaintedMesh.DIR + f)
	return out


func test_every_lane_piece_builds_with_materials():
	for p: String in ReelLane.PIECES:
		var path: String = PaintedMesh.DIR + p + ".pmesh.gz"
		assert_true(FileAccess.file_exists(path), "file for " + p)
		var m := PaintedMesh.build(path)
		assert_not_null(m, p)
		assert_gt(m.get_surface_count(), 0, p + " has surfaces")
		var box := m.get_aabb()
		assert_true(box.position.is_finite() and box.size.is_finite(), p + " finite AABB")
		assert_gt(box.size.length(), 0.0, p + " non-empty AABB")
		for i in m.get_surface_count():
			assert_not_null(m.surface_get_material(i), "%s surface %d material" % [p, i])


func test_every_material_texture_exists():
	for n: String in PaintedMesh.MATS:
		var tex: String = PaintedMesh.MATS[n][0]
		if tex == "":
			continue
		var path: String = PaintedMesh.DIR + tex + ".png"
		assert_true(FileAccess.file_exists(path), "%s texture %s" % [n, path])
		assert_true(ResourceLoader.exists(path), "%s texture imported %s" % [n, path])


func test_every_surface_name_is_a_known_material():
	var files := _all_files()
	assert_gt(files.size(), ReelLane.PIECES.size(), "lane and cast files found")
	for path in files:
		for s: Dictionary in PaintedMesh.read(path).surfaces:
			assert_true(PaintedMesh.MATS.has(s.mat), "%s uses unknown material '%s'" % [path.get_file(), s.mat])


func test_every_placed_person_has_a_pose_file_and_skeleton():
	var cast := LaneCast.new()
	for who: String in LaneCast.PLACES:
		assert_true(cast.has_method("_" + who), "pose method for " + who)
		var path: String = PaintedPerson.CAST + who + ".pmesh.gz"
		assert_true(FileAccess.file_exists(path), "cast file for " + who)
		assert_eq(PaintedPerson.heads_of(who).size(), 20, who + " heads")
		var p := PaintedPerson.create(who)
		assert_true(p.skeleton is Skeleton3D, who + " skeleton")
		assert_eq(p.skeleton.get_bone_count(), 20, who + " bones")
		p.free()
	cast.free()


func test_every_cast_file_is_skinned_within_20_bones():
	for path in _cast_files():
		var data := PaintedMesh.read(path)
		assert_eq(data.meta.heads.size(), 20, path.get_file() + " heads")
		for s: Dictionary in data.surfaces:
			var label := "%s %s" % [path.get_file(), s.mat]
			if not (s.has("b") and s.has("w")):
				fail_test(label + " has no bones/weights")
				continue
			var verts := Marshalls.base64_to_raw(s.v).size() / 12
			var bones := Marshalls.base64_to_raw(s.b).to_int32_array()
			var weights := Marshalls.base64_to_raw(s.w).to_float32_array()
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
	assert_almost_eq(cam.fov, 59.8, 0.001, "vertical fov")
	assert_eq(cam.keep_aspect, Camera3D.KEEP_HEIGHT)
	assert_almost_eq(FRAME.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5), 2000.0, 1.0, "focal length in px")
	# near the horizon the pitched camera and the level pixel plane agree
	for px: Vector2 in [Vector2(590, 1032), Vector2(280, 1130), Vector2(835, 1032), Vector2(200, 1140)]:
		for d: float in [4.0, 11.5]:
			var back := cam.unproject_position(ReelLane.at(px.x, px.y, d))
			assert_lt(back.distance_to(px), 3.0, "pixel %s at %s m came back as %s" % [px, d, back])


func test_no_lane_or_cast_file_is_above_3_mb():
	for path in _all_files():
		var size := FileAccess.get_file_as_bytes(path).size()
		assert_between(size, 1, MAX_BYTES, "%s is %d bytes" % [path.get_file(), size])
