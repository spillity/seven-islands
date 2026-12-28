extends DriveBot
## DriveBot that sets off from any place, for promo films.
var place := "tapri"


func _start(kind: String) -> void:
	for v: Vehicle in game.vehicles.duplicate():
		game._drop_vehicle(v)
	var map := MapData.get_map()
	_path = _wander(map, map.nearest_road(Places.pos(place), 80.0).e)
	_k = 0
	var st := _path[0]
	var L := map.edge_length(st.x)
	var a := map.lane_point(st.x, st.y, 0, 4.0 if st.y > 0 else L - 4.0)
	var b := map.lane_point(st.x, st.y, 0, minf(8.0, L) if st.y > 0 else maxf(L - 8.0, 0.0))
	game._teleport(a + Vector3(0, 0.3, 0))
	_v = game._add_borrowed(kind, 1, Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), a + Vector3(0, 0.3, 0)))
	game.player.enter(_v)
	game.cam.yaw = atan2(-(b - a).x, -(b - a).z)
	_t = 0.0
	_last = _v.global_position
