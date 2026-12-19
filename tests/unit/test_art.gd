extends GutTest
## Art pass: atlas tiles, atlas UVs in the mesh builder, materials, people and vehicles.

const NEEDED := ["white", "black", "wall_0", "side_0", "plaster", "win_0", "shutter", "shop_0", "sign_0",
	"asphalt", "paving", "dust", "tarp", "plaid", "denim", "railing", "leaves_0", "face_m", "face_f",
	"skin", "hair", "wheel", "glass", "car_front", "car_rear", "panel", "bus_side"]


func test_atlas_has_every_tile_the_generators_use():
	for n in NEEDED:
		assert_true(AtlasTiles.TILES.has(n), "missing tile %s" % n)
	for r: Vector4i in AtlasTiles.TILES.values():
		assert_true(r.x + r.z <= AtlasTiles.GRID and r.y + r.w <= AtlasTiles.GRID, "tile inside the atlas")


func test_atlas_texture_loads_at_the_expected_size():
	var t := WorldMaterials.atlas()
	assert_not_null(t)
	assert_eq(t.get_width(), AtlasTiles.GRID * 32)


func test_mesh_builder_keeps_uvs_in_step_and_defaults_to_white():
	var m := MeshBuilder.new()
	m.box(Vector3.ZERO, Vector3.ONE, Color.RED)
	assert_eq(m.uvs.size(), m.verts.size())
	assert_eq(m.uv2s[0], MeshBuilder.encode_tile("white"))
	m.tile("wall_2", Vector2(3.6, 3.2), Vector2.ZERO, false, true, "side_1")
	m.box(Vector3.ZERO, Vector3(7.2, 6.4, 4), Color.WHITE)
	m.quad(0, 0, 4, 4, 0, Color.WHITE)
	assert_eq(m.uvs.size(), m.verts.size())
	assert_eq(m.uv2s.size(), m.verts.size())
	var enc := MeshBuilder.encode_tile("wall_2")
	assert_true(m.uv2s.has(enc), "front face painted with the wall tile")
	assert_true(m.uv2s.has(MeshBuilder.encode_tile("side_1")), "other faces get the side tile")


func test_city_materials_are_atlas_shaders():
	assert_true(WorldMaterials.world() is ShaderMaterial)
	assert_not_null(WorldMaterials.world().get_shader_parameter("atlas"))
	assert_not_null(WorldMaterials.cutout().get_shader_parameter("atlas"))


func test_every_vehicle_kind_builds():
	# drivable kinds get the PC detail budget, traffic-only kinds and the bus less
	var budget := {"taxi": 8000, "taxi_body": 13000, "car": 8000, "hatch_body": 13000, "bus": 8500,
		"bike": 8000, "auto": 13000, "scooter_body": 13000, "motorbike_body": 13000, "tempo_body": 13000,
		"police_jeep": 13500, "wheel": 1600, "wheel_steel": 1600, "wheel_spoke": 1600}
	for k: String in budget:
		var mesh := VehicleMeshes.get_mesh(k, 1)
		assert_gt(mesh.get_surface_count(), 0, k)
		var tris := 0
		for s in mesh.get_surface_count():
			tris += mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
		assert_lt(tris, budget[k], "%s under its triangle budget" % k)


func test_modelled_vehicles_have_see_through_glass():
	var mesh := VehicleMeshes.get_mesh("taxi_body", 0)
	assert_eq(mesh.get_surface_count(), 2, "opaque body and a glass surface")
	assert_eq(mesh.surface_get_material(1).resource_name, "vehicle_glass")
	assert_eq(VehicleMeshes.wheel_kind("motorbike"), "wheel_spoke")
	assert_eq(VehicleMeshes.wheel_kind("hatch"), "wheel")


func test_adi_and_friend_build_with_the_rig():
	var adi := Humanoid.create_adi()
	add_child_autofree(adi)
	assert_eq(adi.skeleton.get_bone_count(), 20)
	var friend := Humanoid.create(0, Humanoid.friend_outfit())
	add_child_autofree(friend)
	var body: MeshInstance3D = friend.skeleton.get_node("Body")
	assert_gt(body.mesh.get_surface_count(), 0)


func test_block_has_a_cutout_layer_for_railings_and_leaves():
	var b := BlockGenerator.generate(Vector2i(1, 1), 7)
	assert_not_null(b.get_node_or_null("Cutout0"))
	b.free()
