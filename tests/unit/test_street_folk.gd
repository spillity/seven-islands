extends GutTest
## Everyone in the street can be hit (src/combat/street_folk.gd).

class StubNpcs:
	extends Node
	var npcs: Array[Npc] = []


class StubWorld:
	extends Node3D
	var crowd = null
	var npcs := StubNpcs.new()
	var cutscene = null

	func _init() -> void:
		add_child(npcs)


var world: StubWorld
var folk: StreetFolk


func before_each() -> void:
	world = StubWorld.new()
	add_child_autofree(world)
	folk = StreetFolk.new()
	folk.setup(world)
	world.add_child(folk)


func _stall() -> MeshInstance3D:
	var mb := MeshBuilder.new()
	StreetPeople.add(mb, "chai_heavy", Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), Color.RED, Color.BLUE)
	StreetPeople.add(mb, "talk_f", Transform3D(Basis.IDENTITY, Vector3(-2, 0, 0)), Color.GREEN, Color.BLACK)
	StreetPeople.add(mb, "kid_wave", Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), Color.WHITE, Color.BLACK)
	var node := StreetPeople.make_node(mb, "Life0", 90.0)
	node.position = Vector3(100, 0, 0)
	world.add_child(node)
	return node


func test_people_baked_into_the_street_can_be_hit_one_at_a_time():
	var node := _stall()
	folk._scan()
	var near := folk.near(Vector3(100, 0, 0), 5.0)
	assert_eq(near.size(), 2, "the two grown-ups, not the child")
	var hit := folk.along(Vector3(102, 1.2, 5), Vector3(0, 0, -1), 20.0)
	assert_false(hit.is_empty(), "a bullet meets the chai drinker")
	assert_eq(hit.one.xf.origin, Vector3(102, 0, 0))
	assert_eq(folk.outfit(hit.one)["cols"][1], Color.RED, "whoever falls wears the same shirt")
	var before: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	folk.take(hit.one, null)
	assert_eq(folk.near(Vector3(100, 0, 0), 5.0).size(), 1, "gone from the stall")
	var f: Array = node.get_meta("folk")[1]
	assert_eq(int(f[5]) > 0, true, "the other one still stands")
	assert_eq(before.size(), node.mesh.surface_get_array_len(0))


func test_baked_people_leave_the_list_with_their_street():
	var node := _stall()
	folk._scan()
	node.free()
	folk._scan()
	assert_eq(folk.near(Vector3(100, 0, 0), 5.0).size(), 0)
	assert_eq(folk._grid.size(), 0)


func test_someone_of_the_story_falls_gets_up_and_carries_on():
	var giver := Humanoid.create(3)
	world.add_child(giver)
	var found := folk.near(Vector3.ZERO, 2.0)
	assert_eq(found.size(), 1)
	var v := Victim.new()
	v.setup(3)
	world.add_child(v)
	v.spawn(found[0].xf)
	folk.take(found[0], v)
	assert_false(giver.skeleton.visible, "one of him at a time")
	assert_eq(folk.near(Vector3.ZERO, 2.0).size(), 0)
	assert_eq(v.knock_down(500.0, Vector3(0, 50, -200), Vector3(0, 0, 3)), "downed", "never killed")
	assert_eq(v.hit(500.0, Vector3.ZERO), "downed")
	assert_gt(v.hp, 0.0)
	assert_false(v.is_home())
	v.retire()
	assert_true(giver.skeleton.visible, "back where he was")
	assert_false(v.is_stand_in())


func test_somebody_in_a_vehicle_is_not_on_the_street():
	var car := AnimatableBody3D.new()
	world.add_child(car)
	car.add_child(Humanoid.create(1))
	assert_eq(folk.near(Vector3.ZERO, 3.0).size(), 0)


func test_a_cart_becomes_loose_with_its_own_looks():
	var c := RoadTraffic.Car.new()
	c.shape = BoxShape3D.new()
	c.shape.size = Vector3(1.2, 0.9, 2.8)
	c.mesh = MeshInstance3D.new()
	c.mesh.mesh = VehicleMeshes.get_mesh("handcart", 0)
	var cart := LooseCart.from(c)
	world.add_child(cart)
	assert_eq(cart.mass, LooseCart.KG)
	assert_eq((cart.get_child(1) as MeshInstance3D).mesh, c.mesh.mesh)
	c.mesh.free()
