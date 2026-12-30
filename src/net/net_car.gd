class_name NetCar
extends AnimatableBody3D
## A car in the traffic that a friend's computer is driving.

var owner_id := 0
var slot := 0
var gen := 0
var car := RoadTraffic.Car.new()   ## dressed like one of our own, so a crash can treat it as one
var track := NetTrack.new()
var quiet := 0.0
var speed := 0.0


func setup(traffic: RoadTraffic, from: int, number: int, generation: int, kind: String, variant: int) -> void:
	owner_id = from
	slot = number
	gen = generation
	sync_to_physics = false
	collision_layer = 0                # until it has been put in its place
	collision_mask = 0
	var size := VehicleMeshes.size_of(kind)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	add_child(cs)
	car.kind = kind
	car.variant = variant
	car.body = self
	car.mesh = MeshInstance3D.new()
	car.mesh.mesh = VehicleMeshes.get_mesh(kind, variant)
	car.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if size.z > 6.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(car.mesh)
	RoadTraffic.join_rail(self, size)
	traffic._seat_driver(car)


func follow(t: float, delta: float) -> void:
	quiet += delta
	var a := track.at(t)
	if a.is_empty():
		return
	speed = (a.vel as Vector3).length()
	car.speed = speed
	global_transform = Transform3D(Basis(a.rot), a.pos)
	if collision_layer == 0 and quiet > 0.1:
		collision_layer = 2
	if car.walker and car.driver:
		car.driver.set_speed(speed)
