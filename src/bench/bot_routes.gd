class_name BotRoutes
extends RefCounted
## Fixed routes for the bench bot. Pure data, unit tested.

## On foot, 180s at sprint pace on footpaths, crossing 6 block edges in a
## staircase (x=400, z=400, x=600, z=600, x=800, z=800).
static func walk_route() -> PackedVector3Array:
	var y := CityLayout.KERB_H
	var pts := [
		Vector2(330, 391), Vector2(409, 391), Vector2(409, 409), Vector2(591, 409),
		Vector2(609, 409), Vector2(609, 591), Vector2(609, 609), Vector2(791, 609),
		Vector2(809, 609), Vector2(809, 791), Vector2(809, 809), Vector2(991, 809),
	]
	var out := PackedVector3Array()
	for p in pts:
		out.append(Vector3(p.x, y, p.y))
	return out


## Taxi loop on the inner lane of the roads x=300, z=700, x=700, z=300,
## keeping left and taking left turns. 8 block edges per ~1.6km lap.
static func drive_loop() -> PackedVector3Array:
	var o: float = CityLayout.LANE_OFFSETS[0]
	return PackedVector3Array([
		Vector3(300 + o, 0, 300 + o),
		Vector3(300 + o, 0, 700 - o),
		Vector3(700 - o, 0, 700 - o),
		Vector3(700 - o, 0, 300 + o),
	])


static func drive_start() -> Transform3D:
	var o: float = CityLayout.LANE_OFFSETS[0]
	return Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), Vector3(300 + o, 0.3, 340))


static func walk_start() -> Vector3:
	return walk_route()[0]


## Where the taxi waits for the walk scenario and free play: kerb lane, facing +x.
static func parked_taxi() -> Transform3D:
	var p := CityLayout.lane_point(0, 400.0, 1, 1, 345.0)
	return Transform3D(Basis.looking_at(Vector3(1, 0, 0), Vector3.UP), p + Vector3(0, 0.3, 0))


## Block edges a polyline crosses (each 200m line crossed counts once).
static func edges_crossed(pts: PackedVector3Array, closed := false) -> int:
	var n := 0
	var count := pts.size() if closed else pts.size() - 1
	for i in count:
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		n += absi(floori(b.x / CityLayout.BLOCK) - floori(a.x / CityLayout.BLOCK))
		n += absi(floori(b.z / CityLayout.BLOCK) - floori(a.z / CityLayout.BLOCK))
	return n


static func length(pts: PackedVector3Array, closed := false) -> float:
	var t := 0.0
	var count := pts.size() if closed else pts.size() - 1
	for i in count:
		t += pts[i].distance_to(pts[(i + 1) % pts.size()])
	return t
