extends GutTest
## People stand on what is really under them.

func _slab(top: float, x: float) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 1, 4)
	cs.shape = box
	b.add_child(cs)
	add_child_autofree(b)
	b.global_position = Vector3(x, top - 0.5, 0)


func test_height_follows_road_and_kerb():
	_slab(0.0, 0.0)
	_slab(0.15, 10.0)
	_slab(3.0, 20.0)
	await wait_physics_frames(3)
	var space := (get_tree().root as Window).world_3d.direct_space_state
	assert_almost_eq(Footing.height(space, Vector3(0, 0.15, 0)), 0.0, 0.01, "not hovering at kerb height over the road")
	assert_almost_eq(Footing.height(space, Vector3(10, 0.03, 0)), 0.15, 0.01, "not ankle deep in the footpath")
	assert_almost_eq(Footing.height(space, Vector3(20, 0.15, 0)), 0.15, 0.01, "never climbs a wall")
	assert_almost_eq(Footing.height(space, Vector3(40, 0.15, 0)), 0.15, 0.01, "no ground loaded: stays put")
