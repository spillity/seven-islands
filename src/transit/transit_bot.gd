class_name TransitBot
extends Node
## Ride test (`--transit-bot --new-game --shots-out=DIR`): Adi walks up to an
## SBT stop in an open district, waits for a bus, buys a ticket, rides one
## stop for real, gets off; then goes to a station platform, waits for a
## local, boards, rides, dozes to his stop, and gets off. Screenshots at each
## step; exits 0 when both rides finished, 1 on a timeout.

var game: Node
var out_dir := ""
var transit: Transit
var _step := "start"
var _t := 0.0
var _total := 0.0
var _shots := 0
var _stop := -1
var _plat := {}
var _shot_later := 0
var _looked := false
var _stop_yaw := 0.0
var log_lines: Array[String] = []


func _init(game_node: Node, shots_dir: String) -> void:
	game = game_node
	out_dir = shots_dir
	name = "TransitBot"


func _log(t: String) -> void:
	var line := "[%6.1f] %s" % [_total, t]
	print("TransitBot ", line)
	log_lines.append(line)


func _shot(label: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var img := game.get_viewport().get_texture().get_image()
	_shots += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, _shots, label])


func _finish(code: int) -> void:
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
		var f := FileAccess.open(out_dir + "/transit_log.txt", FileAccess.WRITE)
		if f:
			f.store_string("\n".join(log_lines))
	_log("done, code %d" % code)
	game.quit_game(code)


func _go(step: String) -> void:
	_step = step
	_t = 0.0


func _process(delta: float) -> void:
	_t += delta
	_total += delta
	if transit == null:
		transit = game.transit
		return
	if _total > 900.0:
		_log("timeout in step " + _step)
		_finish(1)
		return
	if game.dialogue.is_open():
		if game.dialogue.showing_choices:
			game.dialogue.advance(0)
		else:
			game.dialogue.advance()
		return
	match _step:
		"start":
			if _t > 2.0:
				_stop = _pick_stop()
				if _stop < 0:
					_log("no open stop (month %d, %d stops, %d buses)" % [transit.month, transit.net.stops.size(), transit.buses.buses.size()])
					_finish(1)
					return
				var st: Dictionary = transit.net.stops[_stop]
				_log("going to stop %s (%s), routes %s" % [st.name, st.id, st.routes])
				game._teleport(st.pos + (st.face as Vector3) * -0.2 + Vector3(0, 0.3, 0))
				_face(st.pos + (st.along as Vector3) * -20.0)
				_go("at_stop")
		"at_stop":
			if _t > 1.0 and _shots == 0 and _shot_later == 0 and not _looked:
				_looked = true
				# look at the shelter from across the footpath first
				var st: Dictionary = transit.net.stops[_stop]
				var keep_yaw: float = game.cam.yaw
				game._teleport(st.pos + (st.face as Vector3) * 2.0 + (st.along as Vector3) * 5.0 + Vector3(0, 0.3, 0))
				_face(st.pos)
				_shot_later = 2
				_stop_yaw = keep_yaw
			if _shot_later > 0:
				_shot_later -= 1
				if _shot_later == 0:
					_shot("bus_stop")
					var st: Dictionary = transit.net.stops[_stop]
					game._teleport(st.pos + (st.face as Vector3) * -0.2 + Vector3(0, 0.3, 0))
					_face(st.pos + (st.along as Vector3) * -20.0)
			var b := transit.buses.bus_at(_stop)
			if b and _t > 3.0:
				_shot("bus_arrives")
				_log("bus %s arrived after %.0f s" % [b.route.number, _t])
				transit.try_interact()
				_go("boarding_bus")
		"boarding_bus":
			if transit.riding():
				_log("on the bus to " + transit.net.stops[transit.ride.dest].name)
				_go("on_bus")
			elif _t > 20.0:
				_log("could not board")
				_finish(1)
		"on_bus":
			if _t > 6.0 and _t - delta <= 6.0:
				_shot("riding_bus")
			if not transit.riding():
				_log("off the bus at %s" % game.player.global_position)
				_shot("off_bus")
				_go("to_station")
			elif _t > 240.0:
				_log("bus ride too long, dozing")
				game.input.interact = true
		"to_station":
			if _t > 1.5:
				_plat = _pick_platform()
				var l: TransitNet.Line = _plat.line
				var st: Dictionary = _plat.station
				var fr := TransitWorld.line_frame(l, float(st.s) + 30.0)
				var side := float(_plat.side)
				var p: Vector3 = fr[0] + fr[2] * side * (TransitNet.PLATFORM_EDGE + 2.0) + Vector3(0, TransitWorld.PLAT_Y + 0.3, 0)
				_log("going to %s platform %s on the %s" % [st.name, "1" if side < 0 else "2", l.name])
				game._teleport(p)
				_face(fr[0] + fr[1] * 40.0 + fr[2] * side * 3.0)
				_go("on_platform")
		"on_platform":
			if _t > 3.0 and _t - delta <= 3.0:
				_shot("platform")
				_log("prompt: " + transit.prompt)
			if _t > 3.0 and transit.prompt.begins_with("E  ·  Board"):
				_shot("train_in")
				_log("train in after %.0f s" % _t)
				transit.try_interact()
				_go("boarding_train")
			elif _t > 600.0:
				_log("no train")
				_finish(1)
		"boarding_train":
			if transit.riding():
				_log("on the train to " + str(transit.ride.dest))
				_go("on_train")
			elif _t > 20.0:
				_log("could not board the train")
				_finish(1)
		"on_train":
			if _t > 30.0 and _t - delta <= 30.0:
				_shot("doorway_ride")
			if _t > 42.0 and _t - delta <= 42.0:
				_shot("doorway_ride_2")
				_log("dozing off")
				game.input.interact = true
			if not transit.riding():
				_log("off the train at %s" % game.player.global_position)
				_go("after")
		"after":
			if _t > 2.0:
				_shot("off_train")
				_log("rides taken: %d" % transit.rides_taken)
				var ms: Control = game.map_screen
				ms.player_pos = game.player.global_position
				ms.month = transit.month
				ms.open()
				_go("map")
		"map":
			if _t > 1.0:
				_shot("map")
				game.map_screen.close()
				_finish(0 if transit.rides_taken >= 2 else 1)


func _face(p: Vector3) -> void:
	var to: Vector3 = p - game.player.global_position
	game.cam.yaw = atan2(-to.x, -to.z)
	game.cam.snap()


## An open stop on a route whose next stops are open too, with a bus coming soon.
func _pick_stop() -> int:
	var best := -1
	var best_eta := INF
	var map := MapData.get_map()
	for i in transit.net.stops.size():
		var st: Dictionary = transit.net.stops[i]
		if not map.district_open(st.pos, transit.month):
			continue
		for num in st.routes:
			var rt := transit.net.route(num)
			var k := transit.net.route_stop_index(rt, i)
			var nxt: Array = transit.net.stops_after(rt, k)
			if nxt.is_empty() or not map.district_open(transit.net.stops[nxt[0][0]].pos, transit.month):
				continue
			var eta := transit.buses.eta(rt, k)
			if eta < 12.0:
				eta += 400.0      # one about to leave: only if nothing else
			if eta < best_eta:
				best_eta = eta
				best = i
	return best


## Girgaon Halt (or any open station) on the up side.
func _pick_platform() -> Dictionary:
	var map := MapData.get_map()
	for l in transit.net.lines:
		for st in l.stations:
			var i := l.station_index(st.id)
			if i <= 0 or i >= l.stations.size() - 1:
				continue
			var nxt: Dictionary = l.stations[i + 1]
			if map.district_open(l.point(float(st.s)), transit.month) and map.district_open(l.point(float(nxt.s)), transit.month):
				return {"line": l, "station": st, "side": 1}
	var l0: TransitNet.Line = transit.net.lines[0]
	return {"line": l0, "station": l0.stations[1], "side": 1}
