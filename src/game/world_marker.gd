class_name WorldMarker
extends Node3D
## A mission marker: a glowing ring on the ground, a spinning diamond and,
## for the active objective, a tall beam you can see over the rooftops.
## Unshaded so it reads in every light.

var color := GameHud.TEAL
var beam := false
var _diamond: MeshInstance3D
var _t := 0.0

static var _mats := {}


static func make(col: Color, with_beam: bool, radius := 1.6) -> WorldMarker:
	var m := WorldMarker.new()
	m.color = col
	m.beam = with_beam
	m.set_meta("radius", radius)
	return m


static func _mat(col: Color, alpha: float) -> StandardMaterial3D:
	var key := "%s_%.2f" % [col.to_html(), alpha]
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(col, alpha)
		if alpha < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		_mats[key] = mat
	return _mats[key]


func _ready() -> void:
	var r: float = get_meta("radius", 1.6)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.12
	tm.outer_radius = r
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.material_override = _mat(color, 0.85)
	ring.position.y = 0.06
	ring.scale = Vector3(1, 0.3, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_diamond = MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.5, 0.45, 0.5)
	_diamond.mesh = pm
	_diamond.material_override = _mat(color, 1.0)
	_diamond.position.y = 2.4
	_diamond.rotation.z = PI
	_diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_diamond)
	if beam:
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 60.0
		cm.radial_segments = 8
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		b.mesh = cm
		b.material_override = _mat(color, 0.22)
		b.position.y = 30.0
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)


func _process(delta: float) -> void:
	_t += delta
	_diamond.rotation.y = _t * 2.0
	_diamond.position.y = 2.4 + sin(_t * 2.5) * 0.15
	var view := get_viewport().get_camera_3d()
	if view != null:
		var size := diamond_size(view.global_position.distance_to(_diamond.global_position))
		_diamond.visible = size > 0.0
		_diamond.scale = Vector3.ONE * maxf(size, 0.001)


## The diamond shrinks away as the camera closes on it. Standing in a marker
## puts it right in front of the lens, where it filled the top of the screen.
static func diamond_size(camera_m: float) -> float:
	return smoothstep(3.5, 9.0, camera_m)
