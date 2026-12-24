class_name LooseCart
extends RigidBody3D
## A handcart or stall cart that something ran into. On its rails a cart is a
## solid block; this is what it turns into: light, tumbling, left where it
## lands. Crashes owns it and clears it away.

const KG := 110.0

var age := 0.0


## Takes over the traffic body's looks and place.
static func from(car: RoadTraffic.Car) -> LooseCart:
	var b := LooseCart.new()
	b.name = "LooseCart"
	b.mass = KG
	b.collision_layer = 8
	b.collision_mask = 1 | 2 | 8
	b.angular_damp = 0.6
	b.linear_damp = 0.3
	var size: Vector3 = car.shape.size
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# a little small, so it does not start wedged into what hit it
	box.size = size * Vector3(0.9, 0.9, 0.9)
	cs.shape = box
	cs.position.y = size.y * 0.5
	b.add_child(cs)
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, size.y * 0.4, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = car.mesh.mesh
	mi.position = car.mesh.position
	b.add_child(mi)
	return b
