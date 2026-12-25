class_name TransitNet
extends RefCounted
## The public transport network, built by tools/transit/build_transit.py into
## data/transit/transit.json: three local-train lines on the real rail
## corridors (Sea, Mill and Dock lines), SBT (Saat Bet Transport) bus routes
## on the road graph, and the shared bus stops. One shared instance:
## TransitNet.get_net(). World space as MapData: x east, z south, metres.
##
## Every name here is invented (rename list).

const JSON_PATH := "res://data/transit/transit.json"

## Train line: centre-line polyline, stations by distance along it.
class Line:
	var id := ""
	var name := ""
	var name_hi := ""
	var color := Color.WHITE
	var phase := 0.0                     ## 0..1 of a headway: offsets a line sharing track
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	var stations: Array = []             ## [{id, name, name_hi, s, shared?}] south to north
	var crossings: Array = []            ## [{s, half, w}]
	var shared_until := 0.0              ## the first metres run on another line's track
	var shared_with := ""

	func frame(s: float) -> Array:
		return TransitNet.poly_frame(pts, cum, s)

	func point(s: float) -> Vector3:
		var p: Vector2 = frame(s)[0]
		return Vector3(p.x, 0.0, p.y)

	## Track centre for a train running `dir` (+1 = increasing s, northbound).
	## Trains keep left: the +1 track is left of the +s direction.
	func track_point(s: float, dir: int) -> Vector3:
		var fr := frame(s)
		var p: Vector2 = fr[0]
		var f: Vector2 = fr[1]
		var left := Vector2(f.y, -f.x)
		var q := p + left * TransitNet.TRACK_OFF * float(dir)
		return Vector3(q.x, 0.0, q.y)

	func station(id: String) -> Dictionary:
		for st in stations:
			if st.id == id:
				return st
		return {}

	func station_index(id: String) -> int:
		for i in stations.size():
			if stations[i].id == id:
				return i
		return -1


## Bus route: one closed loop (out to the far terminal and back).
class Route:
	var id := ""
	var number := ""
	var color := Color.WHITE
	var from_name := ""
	var to_name := ""
	var from_hi := ""
	var to_hi := ""
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	var turn_s := 0.0                    ## where the far terminal is
	var stops: Array = []                ## [[stop index, s along the loop]] in loop order

	func frame(s: float) -> Array:
		return TransitNet.poly_frame(pts, cum, fposmod(s, length))

	func point(s: float) -> Vector3:
		var p: Vector2 = frame(s)[0]
		return Vector3(p.x, 0.0, p.y)

	## Board text: "7  Chowpatty" (where the bus is heading at s).
	func heading_to(s: float) -> String:
		var m := fposmod(s, length)
		return to_name if m < turn_s else from_name


const TRACK_OFF := 2.3               ## track centre from the line centre
const TRACK_GAUGE := 1.676           ## broad gauge, real size
const PLATFORM_LEN := 190.0
const PLATFORM_EDGE := 2.3 + 1.95    ## platform edge from the line centre
const PLATFORM_W := 6.0
const PLATFORM_H := 0.85

static var _shared: TransitNet

var lines: Array[Line] = []
var routes: Array[Route] = []
var stops: Array = []                ## [{id, name, name_hi, pos: Vector3, face: Vector3, along: Vector3, routes}]
var operator := "SBT"
var operator_name := "Saat Bet Transport"


static func get_net() -> TransitNet:
	if _shared == null:
		_shared = TransitNet.new()
		_shared._load()
	return _shared


func _load() -> void:
	var txt := FileAccess.get_file_as_string(JSON_PATH)
	var d: Dictionary = JSON.parse_string(txt)
	operator = d.meta.get("operator", "SBT")
	operator_name = d.meta.get("operator_name", operator)
	for l in d.lines:
		var ln := Line.new()
		ln.id = l.id
		ln.name = l.name
		ln.name_hi = l.name_hi
		ln.color = Color(l.color[0], l.color[1], l.color[2])
		ln.phase = float(l.get("phase", 0.0))
		ln.pts = _pts(l.pts)
		ln.cum = _cum(ln.pts)
		ln.length = ln.cum[ln.cum.size() - 1]
		ln.stations = l.stations
		ln.crossings = l.crossings
		ln.shared_until = float(l.get("shared_until", 0.0))
		ln.shared_with = l.get("shared_with", "")
		lines.append(ln)
	for r in d.routes:
		var rt := Route.new()
		rt.id = r.id
		rt.number = r.number
		rt.color = Color(r.color[0], r.color[1], r.color[2])
		rt.from_name = r.from
		rt.to_name = r.to
		rt.from_hi = r.get("from_hi", "")
		rt.to_hi = r.get("to_hi", "")
		rt.pts = _pts(r.pts)
		rt.cum = _cum(rt.pts)
		rt.length = rt.cum[rt.cum.size() - 1]
		rt.turn_s = float(r.turn_s)
		rt.stops = r.stops
		routes.append(rt)
	for s in d.stops:
		stops.append({"id": s.id, "name": s.name, "name_hi": s.name_hi,
			"pos": Vector3(s.pos[0], MapData.KERB_H, s.pos[1]),
			"face": Vector3(s.face[0], 0, s.face[1]), "along": Vector3(s.along[0], 0, s.along[1]),
			"routes": s.routes})


static func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]))
	return out


static func _cum(pts: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + pts[k - 1].distance_to(pts[k]))
	return cum


## [point, unit direction] at distance s along a polyline.
static func poly_frame(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Array:
	var L := cum[cum.size() - 1]
	s = clampf(s, 0.0, L)
	var k := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
	var seg := pts[k + 1] - pts[k]
	var sl := maxf(seg.length(), 0.0001)
	var t := clampf((s - cum[k]) / sl, 0.0, 1.0)
	return [pts[k].lerp(pts[k + 1], t), seg / sl]


## Distance along a polyline of the point nearest p, and how far p is from it.
static func poly_project(pts: PackedVector2Array, cum: PackedFloat32Array, p: Vector2) -> Vector2:
	var best_d := INF
	var best_s := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var ab := pts[k + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_s = cum[k] + ab.length() * t
	return Vector2(best_s, best_d)


func line(id: String) -> Line:
	for l in lines:
		if l.id == id:
			return l
	return null


func route(id: String) -> Route:
	for r in routes:
		if r.id == id or r.number == id:
			return r
	return null


## Station centre (on the line) and the line's direction there.
func station_pos(l: Line, st: Dictionary) -> Vector3:
	return l.point(float(st.s))


## Every station once (a station shared by two lines is listed once):
## [{id, name, name_hi, pos, lines: [line ids]}].
func all_stations() -> Array:
	var seen := {}
	var out: Array = []
	for l in lines:
		for st in l.stations:
			if seen.has(st.id):
				out[seen[st.id]].lines.append(l.id)
				continue
			seen[st.id] = out.size()
			out.append({"id": st.id, "name": st.name, "name_hi": st.name_hi, "pos": station_pos(l, st), "lines": [l.id]})
	return out


## Nearest bus stop to p within r: index, or -1.
func nearest_stop(p: Vector3, r: float) -> int:
	var best := -1
	var bd := r
	for i in stops.size():
		var q: Vector3 = stops[i].pos
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < bd:
			bd = d
			best = i
	return best


## Nearest platform to p within r: {line, station, side (+1/-1), s} or {}.
## A platform spans PLATFORM_LEN along the line, beside the tracks.
func nearest_platform(p: Vector3, r := 4.0) -> Dictionary:
	var q := Vector2(p.x, p.z)
	for l in lines:
		for st in l.stations:
			var c := l.point(float(st.s))
			if Vector2(c.x, c.z).distance_to(q) > PLATFORM_LEN * 0.5 + 20.0:
				continue
			var pr := poly_project(l.pts, l.cum, q)
			if absf(pr.x - float(st.s)) > PLATFORM_LEN * 0.5:
				continue
			var fr := l.frame(pr.x)
			var f: Vector2 = fr[1]
			var left := Vector2(f.y, -f.x)
			var lat := (q - (fr[0] as Vector2)).dot(left)
			if absf(lat) >= PLATFORM_EDGE - 0.3 and absf(lat) <= PLATFORM_EDGE + PLATFORM_W + r:
				return {"line": l, "station": st, "side": 1 if lat > 0 else -1, "s": pr.x}
	return {}


## Stops a route calls at, in loop order from the stop at index `from_i` of
## route.stops, for one lap: [[stop index, s, metres from here]].
func stops_after(rt: Route, from_i: int) -> Array:
	var out: Array = []
	var n := rt.stops.size()
	var s0: float = rt.stops[from_i][1]
	for k in range(1, n):
		var st: Array = rt.stops[(from_i + k) % n]
		var ds := fposmod(float(st[1]) - s0, rt.length)
		out.append([int(st[0]), float(st[1]), ds])
	return out


## Index within rt.stops of a stop index, or -1.
func route_stop_index(rt: Route, stop_i: int) -> int:
	for k in rt.stops.size():
		if int(rt.stops[k][0]) == stop_i:
			return k
	return -1
