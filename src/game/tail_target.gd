class_name TailTarget
extends Node3D
## Someone to follow without being noticed: walks a footpath route, and every
## so often slows, then turns round for a good look. A mark over his head
## says so just before ("tail" step).

signal reached_end

const WALK := 1.75
const WARN := 0.75               ## he slows down for this long before he turns
const LOOK := 2.1

var path: Array = []
var target: Node3D
var body: Humanoid
var watching := false            ## he is looking back right now
var _seg := 0
var _next := 7.0
var _state_t := 0.0
var _state := 0                  ## 0 walking, 1 about to turn, 2 looking
var _mark: Label3D
var _done := false
var _rng := RandomNumberGenerator.new()


func setup(points: Array, who: String, follower: Node3D) -> void:
	name = "TailTarget"
	path = points
	target = follower
	_rng.seed = who.hash()
	body = SceneCast.create(who)
	body.set_shadows(true)
	add_child(body)
	if who == "Red File Man":
		var f := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.32, 0.25)
		f.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.06, 0.05)
		f.material_override = m
		f.position = Vector3(-0.27, 1.05, -0.05)
		body.add_child(f)
	_mark = Label3D.new()
	_mark.font = UiFonts.main()
	_mark.font_size = 96
	_mark.outline_size = 24
	_mark.pixel_size = 0.010
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.position.y = 2.4
	add_child(_mark)
	position = path[0]


func _physics_process(delta: float) -> void:
	if _done or path.size() < 2:
		body.set_speed(0.0)
		return
	_state_t += delta
	match _state:
		0:
			if _state_t > _next:
				_go(1)
		1:
			if _state_t > WARN:
				_go(2)
		2:
			if _state_t > LOOK:
				_go(0)
				_next = _rng.randf_range(5.0, 10.0)
	watching = _state == 2
	_mark.text = ["", "?", "!"][_state]
	_mark.modulate = Color(1.0, 0.78, 0.3) if _state == 1 else Color(0.95, 0.3, 0.2)
	var flat := heading()
	if _state == 2:
		body.set_speed(0.0)
		_face(-flat, 0.25)
		return
	var v := WALK * (0.35 if _state == 1 else 1.0)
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
			step = 0.0
	_face(flat, 0.16)
	body.set_speed(v)
	if _seg >= path.size() - 1:
		_done = true
		_mark.text = ""
		watching = false
		reached_end.emit()


func heading() -> Vector3:
	var to: Vector3 = path[mini(_seg + 1, path.size() - 1)] - global_position
	to.y = 0.0
	return to.normalized() if to.length() > 0.05 else body.basis.z * -1.0


func _go(s: int) -> void:
	_state = s
	_state_t = 0.0


func _face(dir: Vector3, k: float) -> void:
	if dir.length() > 0.1:
		body.basis = body.basis.slerp(Basis.looking_at(dir, Vector3.UP), k).orthonormalized()
