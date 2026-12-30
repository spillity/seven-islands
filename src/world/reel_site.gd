class_name ReelSite
extends Node3D
## Stands the painted reel lane (ReelLane) in the real map, a block east of the
## Girgaon maidan. The "clear" rectangle in data/map/areas.json keeps generated
## buildings off it. The lane loads when the player comes near, and the sun
## turns to the reel's side on the way in.

## Lane origin (the reel camera's foot) in the world, and the lane's yaw. The
## yaw keeps LaneLight's sun within 20 degrees of the city's.
const ORIGIN := Vector3(1620.78, MapData.KERB_H + 0.02, 4307.61)
const YAW := deg_to_rad(274.0)
## Lane-space ground of the site: x, z, width, depth (as SITE in build_lane.py).
const RECT := Rect2(-14, -50, 36, 54)
const LOAD_R := 150.0
const WARM_R := 260.0              ## its files start loading in the background
const MUST_R := 60.0               ## nearer than this, finish loading at once
const FREE_R := 190.0
const FADE_M := 22.0

## Solid parts, lane space: [centre, size, yaw in degrees].
const SOLIDS := [
	[Vector3(-0.95, 0.55, -5.25), Vector3(3.2, 1.1, 1.1), 11.0],
	[Vector3(-8.3, 8.0, -33.2), Vector3(17.6, 16.0, 9.0), -45.4],
	[Vector3(1.25, 0.8, -3.55), Vector3(1.0, 1.6, 0.6), -30.0],
	[Vector3(3.7, 2.0, -7.3), Vector3(0.5, 4.0, 0.5), 0.0],
	[Vector3(-4.45, 2.0, -13.15), Vector3(0.4, 4.0, 0.4), 0.0],
	[Vector3(4.05, 2.2, -31.4), Vector3(2.7, 4.4, 9.6), 43.0],
	[Vector3(6.0, 0.8, -17.6), Vector3(1.7, 1.6, 4.2), -122.0],
	[Vector3(-6.18, 0.075, -4.52), Vector3(13.4, 0.15, 4.6), 16.3],
	# the piers of the viaduct under the train
	[Vector3(4.47, 2.52, -66.13), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(6.94, 2.52, -62.57), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(9.42, 2.52, -59.01), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(11.89, 2.52, -55.45), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(14.36, 2.52, -51.90), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(16.84, 2.52, -48.34), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(19.31, 2.52, -44.78), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(21.79, 2.52, -41.22), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(24.26, 2.52, -37.66), Vector3(1.0, 5.03, 1.5), -55.2],
	[Vector3(26.74, 2.52, -34.11), Vector3(1.0, 5.03, 1.5), -55.2],
]

var lane: ReelLane
var light: LaneLight
var _warming: Array[String] = []   ## files still loading in the background
var _held: Array[Resource] = []    ## loaded files, kept until the lane has them


func _ready() -> void:
	name = "ReelSite"
	transform = site_transform()


static func site_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, YAW), ORIGIN)


## Give the site the city's sun so it can turn it.
func use_light(sun: DirectionalLight3D) -> void:
	light = LaneLight.new(sun, Basis(Vector3.UP, YAW))


## Metres from a world point to the site's ground, 0 inside.
static func distance_to(p: Vector3) -> float:
	var q := site_transform().affine_inverse() * p
	var c := RECT.get_center()
	return Vector2(maxf(absf(q.x - c.x) - RECT.size.x * 0.5, 0.0), maxf(absf(q.z - c.y) - RECT.size.y * 0.5, 0.0)).length()


func update_focus(p: Vector3) -> void:
	var d := distance_to(p)
	if lane == null and d < WARM_R and d >= LOAD_R and _warming.is_empty() and _held.is_empty():
		_warm()
	_take_warm()
	if lane == null and d < LOAD_R and (_warming.is_empty() or d < MUST_R):
		_load_lane()
		_warming.clear()
		_held.clear()
	elif lane != null and d > FREE_R:
		lane.queue_free()
		lane = null
	if light != null:
		light.blend(1.0 - smoothstep(0.0, FADE_M, d) if lane != null else 0.0)


## Reading the lane's files takes about a quarter of a second, so it is done on
## a thread while the player is still a street away.
func _warm() -> void:
	for dir: String in [PaintedMesh.DIR, PaintedMesh.DIR + "cast/"]:
		for f in ResourceLoader.list_directory(dir):
			if (f.ends_with(".res") or f.ends_with(".png")) and not f.begins_with("beyond"):
				if ResourceLoader.load_threaded_request(dir + f) == OK:
					_warming.append(dir + f)


func _take_warm() -> void:
	for f: String in _warming.duplicate():
		if ResourceLoader.load_threaded_get_status(f) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var r := ResourceLoader.load_threaded_get(f)
			if r:
				_held.append(r)
			_warming.erase(f)
			return                           # one a frame


func _load_lane() -> void:
	lane = ReelLane.new()
	lane.in_map = true
	add_child(lane)
	var body := StaticBody3D.new()
	body.name = "Solids"
	for s: Array in SOLIDS:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s[1]
		cs.shape = box
		cs.position = s[0]
		cs.rotation.y = deg_to_rad(s[2])
		body.add_child(cs)
	lane.add_child(body)
