class_name PoliceLights
extends Node3D
## A red-blue light bar that flashes while `on`. Sits on police jeeps.

var on := true
var _red: MeshInstance3D
var _blue: MeshInstance3D
var _t := 0.0


static func make(height: float, z := 0.0) -> PoliceLights:
	var l := PoliceLights.new()
	l.name = "Lights"
	l.position = Vector3(0, height, z)
	return l


func _ready() -> void:
	_red = _lamp(Color(1.0, 0.12, 0.08), -0.28)
	_blue = _lamp(Color(0.15, 0.35, 1.0), 0.28)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.06, 0.24)
	base.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.1, 0.1)
	bm.material = mat
	base.position.y = -0.06
	add_child(base)


func _lamp(col: Color, x: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.12, 0.22)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bm.material = mat
	mi.mesh = bm
	mi.position.x = x
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	var phase := int(_t * 4.0) % 2 == 0
	_red.visible = not on or phase
	_blue.visible = not on or not phase
	if not on:
		_red.transparency = 0.6
		_blue.transparency = 0.6
	else:
		_red.transparency = 0.0
		_blue.transparency = 0.0
