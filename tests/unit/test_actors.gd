extends GutTest
## Humanoid rig, NPC states and the crowd.

func test_humanoid_has_20_bone_skeleton_and_blends():
	var h := Humanoid.create(3)
	add_child_autofree(h)
	assert_eq(h.skeleton.get_bone_count(), 20)
	h.set_speed(4.5)
	await wait_frames(3)
	var bp: float = h.anim_tree.get("parameters/gait/blend_position")
	assert_gt(bp, 0.5)
	h.set_state("ride")
	assert_eq(h.get_state(), "ride")


func test_npc_flees_from_a_fast_car():
	var n := Npc.new()
	n.setup(1, 9)
	add_child_autofree(n)
	n.place_on_lot(Vector2(300, 300), 0.1)
	n.threaten(n.global_position + Vector3(0, 0, -6), Vector3(0, 0, 12))
	assert_eq(n.state, Npc.State.FLEE)


func test_npc_manager_keeps_npcs_near_player():
	var m := NpcManager.new()
	add_child_autofree(m)
	m.setup(8, 4, Vector3(500, 0, 500))
	for i in 10:
		m.update_npcs(1.0 / 30.0, Vector3(500 + i * 20, 0, 500), [])
	for n in m.npcs:
		assert_lt(n.global_position.distance_to(Vector3(680, 0, 500)), NpcManager.RADIUS + 15.0)


func test_the_whole_crowd_is_drawn_once():
	var c := Crowd.new()
	add_child_autofree(c)
	c.setup(150, 1, Vector3(500, 0, 500))
	c.update_crowd(0.1, Vector3(500, 0, 500))
	assert_eq(c.instance_total(), 150)
	assert_eq(c.multimesh.mesh.get_surface_count(), 1)
	# only walkers near the player get the fuller body, and nobody is lost
	var near := 0
	var tris := 0
	for set_i in [c._mms, c._far]:
		for mm: MultiMesh in set_i:
			near += mm.visible_instance_count if set_i == c._mms else 0
			tris += mm.visible_instance_count * mm.mesh.surface_get_array_index_len(0) / 3
	var shown := near
	for mm: MultiMesh in c._far:
		shown += mm.visible_instance_count
	assert_eq(shown, 150)
	assert_lt(tris, 300000, "crowd triangle budget")


func test_people_seen_from_afar_wear_the_light_body():
	var h := Humanoid.create(3)
	h.lighten_far()
	var near: MeshInstance3D = h.skeleton.get_node("Body")
	var far: MeshInstance3D = h.skeleton.get_node("BodyFar")
	assert_eq(near.visibility_range_end, far.visibility_range_begin, "one takes over from the other")
	assert_eq(far.skin, near.skin)
	assert_lt(far.mesh.surface_get_array_index_len(0), near.mesh.surface_get_array_index_len(0) / 10)
	var w: PackedFloat32Array = far.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	assert_almost_eq(w[0] + w[1] + w[2] + w[3], 1.0, 0.01, "weights add up")
	h.free()
