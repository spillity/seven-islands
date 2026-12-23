class_name ChaseRunner
extends Node3D
## Someone to chase: a Humanoid running a fixed footpath route. Rubber-bands
## a little so the chase stays close: slows when the player falls behind,
## speeds up when they are right on him.

signal reached_end

var path: Array = []
var speed := 5.0
var target: Node3D                 ## the player, for rubber-banding
var body: Humanoid
var _seg := 0
var _done := false


func setup(points: Array, base_speed: float, chaser: Node3D, who := "") -> void:
	path = points
	speed = base_speed
	target = chaser
	if who != "":
		_dress(who)
	_seg = 0
	_done = false
	global_position = path[0]


func _ready() -> void:
	name = "ChaseRunner"
	# shiny-shirt builder's boy
	body = Humanoid.create(3, [Color(0.5, 0.35, 0.25), Color(0.75, 0.7, 0.9), Color(0.1, 0.1, 0.12), Color(0.05, 0.05, 0.05), Color(0.15, 0.1, 0.08)])
	body.set_shadows(true)
	add_child(body)


## Somebody the story knows, instead of the lad in the shiny shirt.
func _dress(who: String) -> void:
	body.queue_free()
	body = SceneCast.create(who)
	body.set_shadows(true)
	add_child(body)


func _physics_process(delta: float) -> void:
	if _done or path.is_empty():
		body.set_speed(0.0)
		return
	var d := 20.0
	if target:
		d = global_position.distance_to(target.global_position)
	var v := speed * (0.7 if d > 35.0 else (1.12 if d < 6.0 else 1.0))
	var step := v * delta
	while step > 0.0 and _seg < path.size() - 1:
		var to: Vector3 = path[_seg + 1] - global_position
		var l := to.length()
		if l <= step:
			global_position = path[_seg + 1]
			_seg += 1
			step -= l
		else:
			global_position += to / l * step
			var flat := Vector3(to.x, 0, to.z)
			if flat.length() > 0.01:
				body.basis = body.basis.slerp(Basis.looking_at(flat.normalized(), Vector3.UP), 0.3).orthonormalized()
			step = 0.0
	body.set_speed(v)
	if _seg >= path.size() - 1:
		_done = true
		reached_end.emit()
