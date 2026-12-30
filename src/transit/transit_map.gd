class_name TransitMap
extends RefCounted
## Draws the public transport network on the full-screen map: train lines in
## their colours with station names, SBT routes as thin lines, and bus stops
## once zoomed in. One call from MapScreen._draw (marked "transit").

const STATION_ZOOM := 0.18      ## station names from this zoom (px per metre)
const STOP_ZOOM := 0.7          ## bus stops from this zoom


static func draw(c: CanvasItem, to_screen: Callable, u: float, zoom: float, font: Font) -> void:
	var net := TransitNet.get_net()
	# bus routes under the trains, faint so roads still read
	for r in net.routes:
		var pts := PackedVector2Array()
		for i in range(0, r.pts.size(), 2):
			pts.append(to_screen.call(r.pts[i]))
		pts.append(to_screen.call(r.pts[r.pts.size() - 1]))
		c.draw_polyline(pts, Color(r.color, 0.55), 2.0 * u)
	if zoom >= STOP_ZOOM:
		for st in net.stops:
			var p: Vector2 = to_screen.call(Vector2(st.pos.x, st.pos.z))
			c.draw_circle(p, 3.5 * u, Color(0.95, 0.92, 0.85))
			c.draw_arc(p, 3.5 * u, 0, TAU, 10, Color(0.72, 0.14, 0.11), 1.5 * u)
	for l in net.lines:
		var pts := PackedVector2Array()
		for p in l.pts:
			pts.append(to_screen.call(p))
		c.draw_polyline(pts, Color(0.05, 0.04, 0.03, 0.8), 7.0 * u)
		c.draw_polyline(pts, l.color, 4.5 * u)
	for st in net.all_stations():
		var p: Vector2 = to_screen.call(Vector2(st.pos.x, st.pos.z))
		c.draw_circle(p, 7.0 * u, Color(0.98, 0.96, 0.9))
		c.draw_arc(p, 7.0 * u, 0, TAU, 16, Color(0.05, 0.04, 0.03), 2.5 * u)
		if zoom >= STATION_ZOOM:
			var size := int(15 * u)
			var t: String = st.name
			var at := p + Vector2(11 * u, 5 * u)
			c.draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(size * 0.2), Color(0.05, 0.04, 0.03, 0.9))
			c.draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.98, 0.95, 0.85))
