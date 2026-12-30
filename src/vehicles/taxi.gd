class_name Taxi
extends Vehicle
## The black-and-yellow taxi: the shared Vehicle controller with the taxi
## tuning. Kept as its own class for the bench and its tests.

const TOP_SPEED := 20.0          ## 72 km/h, the Pankhudi Deluxe profile
const REVERSE_SPEED := 5.0


func _init() -> void:
	kind = "taxi"
	name = "Taxi"
