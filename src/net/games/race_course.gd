class_name RaceCourse
extends RefCounted
## A way through the city to race along: the streets between a few places, as
## one smooth line with its gates, crates and corners. Worked out from the map
## the same way on every computer, so only a course's number goes on the line.

## via: MapData anchors, or [x, z]. A loop ends where it began.
const ALL := [
	{"title": "Sea Curve Sprint", "ride": "hatch", "what": "Small cars, flat out along the sea",
		"via": [[1266, 5576], [830, 4100], [430, 4256]]},
	{"title": "Auto Derby", "ride": "auto", "what": "Three wheels round the lanes of Girgaon",
		"via": [[1240, 4196], [1500, 4130], [1670, 4340], [1664, 4530], [1560, 4554], [1240, 4196]], "posts": [[1504.8, 4131.6]]},
	{"title": "Colaba Scooter Dash", "ride": "scooter", "what": "Scooters, from the fountain down the causeway",
		"via": [[1796, 5370], [1740, 6000], [1030, 6780]]},
	{"title": "Kaali-Peeli Cup", "ride": "taxi", "what": "Taxis, from Grant Road to the great station",
		"via": [[1193, 3754], [1500, 4130], [1670, 4530], "the_terminus"], "posts": [[1504.8, 4131.6]]},
	{"title": "Worli Bike Run", "ride": "motorbike", "what": "Motorbikes, up the sea face to the village",
		"via": [[745, 2840], "worli_seaface", "worli_village"], "cut": 2372.0},
]
## For the baraat (baraat.gd): no gates and no dabbas on these.
const BARAAT := [
	{"title": "Girgaon to Fort", "ride": "bail_pickup", "what": "Out of the lanes and past the great station", "plain": true,
		"via": [[1240, 4196], "the_terminus", "fort_fountain"]},
	{"title": "Grant Road to the Sea", "ride": "bail_pickup", "what": "Along the tracks and down to Marine Drive", "plain": true,
		"via": ["grant_road", "marine_drive_mid"]},
	{"title": "Fort to Colaba", "ride": "bail_pickup", "what": "From the fountain down the causeway", "plain": true,
		"via": [[1796, 5370], [1740, 6000], [1030, 6780]]},
]
const STEP := 3.0                  ## m between the points of the line
const GATE_EVERY := 150.0
const START := 24.0                ## m along the line: room behind it for the grid
const SPILL := 30.0                ## m of road left after the finish

var title := ""
var ride := "hatch"
var what := ""
var pts := PackedVector2Array()
var cum := PackedFloat32Array()
var wide := PackedFloat32Array()   ## half the road, for every point
var bend := PackedFloat32Array()   ## 1 / radius there, + turning left
var length := 0.0
var finish := 0.0                  ## s of the line that ends it
var gates: Array[float] = []       ## s of each gate, the finish last
var crates: Array[float] = []      ## s of each row of dabbas

static var _made := {}


static func get_course(i: int, list: Array = ALL) -> RaceCourse:
	var d: Dictionary = list[posmod(i, list.size())]
	if not _made.has(d.title):
		var c := RaceCourse.new()
		c._make(d)
		_made[d.title] = c
	return _made[d.title]


func _make(d: Dictionary) -> void:
	title = d.title
	ride = d.ride
	what = d.what
	var map := MapData.get_map()
	var raw := PackedVector2Array()
	var half := PackedFloat32Array()
	var stops: Array[int] = []
	for v: Variant in d.via:
		var at: Vector3 = map.anchor(v) if v is String else Vector3(v[0], 0, v[1])
		stops.append(map.node_near(at, 400.0))
	for k in stops.size() - 1:
		for st: Vector2i in map.route(stops[k], stops[k + 1], 12, 20000):
			var n := maxi(1, ceili(map.e_len[st.x] / STEP))
			for j in n:
				var s := map.e_len[st.x] * j / n
				var fr := map.edge_frame(st.x, s if st.y > 0 else map.e_len[st.x] - s)
				var f: Vector2 = fr[1] * float(st.y)
				# keep left on a road with traffic both ways
				var off := 0.0 if map.e_oneway[st.x] else map.e_w[st.x] * 0.18
				raw.append(fr[0] + Vector2(f.y, -f.x) * off)
				half.append(map.e_w[st.x] * 0.5)
	_smooth(raw, half)
	for q: Array in d.get("posts", []):     # signal posts on a corner: well round them
		for i in pts.size():
			var off := pts[i] - Vector2(q[0], q[1])
			if off.length() < 3.6:
				pts[i] += off.normalized() * (3.6 - off.length())
	if d.has("cut"):                   # the road goes on over the water there
		var keep := floori(float(d.cut) / STEP)
		pts = pts.slice(0, keep)
		wide = wide.slice(0, keep)
	cum = TransitNet._cum(pts)
	length = cum[-1]
	finish = length - SPILL
	_measure()
	if d.get("plain", false):
		gates.append(finish)
		return
	var n := maxi(3, roundi((finish - START) / GATE_EVERY))
	for k in n:
		gates.append(START + (finish - START) * (k + 1) / n)
	for k in n:                        # half way between two gates, on a straight bit if there is one
		var mid := gates[k] - (finish - START) / n * 0.5
		var best := mid
		for o: float in [0.0, -15.0, 15.0, -30.0, 30.0]:
			if absf(bend_at(mid + o)) < absf(bend_at(best)) - 0.004:
				best = mid + o
		if k > 0:
			crates.append(best)


## Corners of the map are sharp: pull them round, then space the points evenly.
func _smooth(raw: PackedVector2Array, half: PackedFloat32Array) -> void:
	for pass_i in 5:
		var was := raw.duplicate()
		for i in range(1, raw.size() - 1):
			raw[i] = was[i] * 0.5 + (was[i - 1] + was[i + 1]) * 0.25
	var c := TransitNet._cum(raw)
	var n := maxi(2, floori(c[-1] / STEP))
	for i in n + 1:
		var s := c[-1] * i / n
		pts.append(TransitNet.poly_frame(raw, c, s)[0])
		wide.append(half[clampi(c.bsearch(s), 0, half.size() - 1)])


func _measure() -> void:
	bend.resize(pts.size())
	for i in range(2, pts.size() - 2):
		var a := pts[i] - pts[i - 2]
		var b := pts[i + 2] - pts[i]
		bend[i] = -a.angle_to(b) / maxf((a.length() + b.length()) * 0.5, 0.1)


func _i(s: float) -> int:
	return clampi(roundi(s / length * (pts.size() - 1)), 0, pts.size() - 1)


func bend_at(s: float) -> float:
	return bend[_i(s)]


func half_at(s: float) -> float:
	return wide[_i(s)]


## [point, way it goes] at s, `lat` metres to the left of the line.
func at(s: float, lat := 0.0) -> Array:
	var fr := TransitNet.poly_frame(pts, cum, s)
	var f: Vector2 = fr[1]
	var p: Vector2 = fr[0] + Vector2(f.y, -f.x) * lat
	return [Vector3(p.x, 0, p.y), Vector3(f.x, 0, f.y)]


## How far along somebody at `p` is, looking only near where they were, and
## how far they are off the line: Vector2(s, distance).
func along(p: Vector3, was: float) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := Vector2(was, INF)
	for i in range(maxi(_i(was) - 12, 0), mini(_i(was) + 30, pts.size() - 1)):
		var a := pts[i]
		var ab := pts[i + 1] - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		if d < best.y:
			best = Vector2(cum[i] + ab.length() * t, d)
	return best


## Place `k` on the grid: two by two behind the line.
func grid(k: int) -> Array:
	return at(START - 5.0 - 5.0 * (k / 2), 1.5 if k % 2 == 0 else -1.5)


## As fast as the corners from s on let somebody with `grip` m/s2 go.
func pace(s: float, grip: float, brakes: float) -> float:
	var most := 60.0
	for k in 14:
		var d := k * 4.0
		var b := absf(bend_at(s + d))
		if b > 0.003:
			most = minf(most, sqrt(grip / b + 2.0 * brakes * d))
	return most


## The next `m` metres, for the mini map. Nothing past the finish.
func ahead(s: float, m: float) -> PackedVector2Array:
	if s >= finish:
		return PackedVector2Array()
	return pts.slice(_i(s), _i(minf(s + m, finish)) + 1)
