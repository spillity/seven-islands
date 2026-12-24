class_name SkidMarks
extends MultiMeshInstance3D
## Dark rubber left on the road by one vehicle's sliding wheels: a ring of
## short flat strips, oldest reused first, one draw call.

const STRIPS := 160
const STEP := 0.4               ## metres of road per strip
const LIFT := 0.07             ## the painted road and its patches are drawn this far over the solid one
const LOUD := 0.35              ## how hard the tyres must be skidding to leave a mark

static var _mesh: Mesh

var _next := 0
var _last: Array = []           ## per wheel: where its last strip ended, or null


func _init() -> void:
	name = "SkidMarks"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _mesh == null:
		var q := PlaneMesh.new()
		q.size = Vector2.ONE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.05, 0.035, 0.035, 0.5)
		q.material = m
		_mesh = q
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _mesh
	multimesh.instance_count = STRIPS
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-9999, -99, -9999), Vector3(19998, 999, 19998))    # laid anywhere in town


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


## One wheel, touching the road at `at` (`up` out of the road), skidding `loud` 0..1.
func lay(wheel: int, at: Vector3, up: Vector3, width: float, loud: float) -> void:
	while _last.size() <= wheel:
		_last.append(null)
	if loud < LOUD:
		_last[wheel] = null
		return
	var from = _last[wheel]
	if from == null or at.distance_to(from) > 3.0:
		_last[wheel] = at
		return
	var run: Vector3 = at - from
	if run.length() < STEP:
		return
	var z := run.normalized()
	var x := up.cross(z).normalized()
	multimesh.set_instance_transform(_next, Transform3D(Basis(x * width, up, z * (run.length() + 0.05)), (at + from) * 0.5 + up * LIFT))
	_next = (_next + 1) % STRIPS
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, _next)
	if _next == 0:
		multimesh.visible_instance_count = STRIPS
	_last[wheel] = at
