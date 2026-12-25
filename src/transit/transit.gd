class_name Transit
extends Node3D
## The public transport network in the game: the fixed world (tracks,
## stations, stops), the timetabled local trains, the SBT buses, the people
## using them, and Adi's rides. The game world owns one of these and calls
## a handful of hooks (see game_world.gd, "transit" blocks):
##
##   setup(game, month)           once, after traffic exists
##   update(delta, focus)         every frame while Adi is not riding
##   prompt                       "E · ..." text when Adi stands at a stop or platform
##   try_interact() -> bool       E pressed: board, or hear when the next one comes
##   riding() / ride_tick(delta)  while Adi is on a bus or train (E dozes to his stop)
##   add_obstacles(array)         road traffic waits behind buses and at crossings
##
## Fares (2025 SBT and suburban second-class tables, half-scale map counted
## as real kilometres): bus ₹10 to 5 km, ₹15 to 10 km, ₹20 to 15 km, then ₹25;
## train ₹5 to 10 km, ₹10 beyond. A ticketless rider meets the TC now and
## then: ₹250 fine.

signal ride_started(kind: String)
signal ride_ended(kind: String, where: Vector3)

const STOP_RANGE := 7.0
const BUS_FARES := [[5.0, 10], [10.0, 15], [15.0, 20]]
const BUS_FARE_MAX := 25
const TRAIN_FARES := [[10.0, 5]]
const TRAIN_FARE_MAX := 10
const TC_FINE := 250
const TC_CHANCE := 0.3

var game: Node                    ## game_world.gd (dialogue, hud, player, cam, state, ...)
var net: TransitNet
var world: TransitWorld
var trains: TrainService
var buses: BusService
var people: TransitPeople
var month := 12
var with_buses := true
var prompt := ""
var prompt_label := "BOARD"
var ride := {}                    ## empty when Adi is not riding
var rides_taken := 0              ## for tests and the bot
var _dwell_seen := {}
var _fade: ColorRect
var _fade_t := 0.0
var _fade_cb := Callable()
var _rng := RandomNumberGenerator.new()


func setup(game_node: Node, open_month: int, start_clock := 0.0) -> void:
	name = "Transit"
	game = game_node
	month = open_month
	net = TransitNet.get_net()
	_rng.seed = 77
	world = TransitWorld.new()
	add_child(world)
	world.setup(month)
	trains = TrainService.new()
	add_child(trains)
	trains.month = month
	trains.setup(world, start_clock)
	buses = BusService.new()
	add_child(buses)
	buses.month = month
	buses.setup(game.traffic if game else null, 31, with_buses)
	people = TransitPeople.new()
	add_child(people)
	people.setup(buses, trains)
	var ui := CanvasLayer.new()
	ui.name = "TransitUI"
	ui.layer = 20
	add_child(ui)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_fade)


func set_month(m: int) -> void:
	month = m
	world.set_month(m)
	trains.month = m
	buses.month = m


func update(delta: float, focus: Vector3) -> void:
	trains.update(delta, focus)
	buses.update(delta, focus)
	people.update(delta, focus)
	_watch_dwells()
	_tick_fade(delta)
	if game and not riding():
		if game.player.in_vehicle or game.cutscene.active:
			prompt = ""
		else:
			_update_prompt(game.player.global_position)


func add_obstacles(out: Array) -> void:
	buses.add_obstacles(out)
	trains.add_obstacles(out)


## Train dwells near the player start the boarding crowd once each.
func _watch_dwells() -> void:
	for tr in trains.trains:
		if not tr.used:
			continue
		var st := trains.state(tr.line_i, tr.k)
		if not st.active or st.station == "":
			continue
		var key := "%d:%d:%s:%d" % [tr.line_i, tr.k, st.station, st.dir]
		if _dwell_seen.has(key):
			continue
		_dwell_seen[key] = trains.clock
		var l := trains.profiles[tr.line_i].line
		var s := float(l.station(st.station).s)
		var side := int(signf(trains.track_side(tr.line_i, s, int(st.dir))))
		people.train_dwell(tr.line_i, tr.k, st.station, side)
	if _dwell_seen.size() > 200:
		_dwell_seen.clear()


# ------------------------------------------------------------------ fares

static func bus_fare(game_m: float) -> int:
	var km := Fares.real_km(game_m)
	for row in BUS_FARES:
		if km <= float(row[0]):
			return int(row[1])
	return BUS_FARE_MAX


static func train_fare(game_m: float) -> int:
	var km := Fares.real_km(game_m)
	for row in TRAIN_FARES:
		if km <= float(row[0]):
			return int(row[1])
	return TRAIN_FARE_MAX


# ------------------------------------------------------------------ where Adi stands

## Bus stop index Adi is at, or -1.
func stop_at(p: Vector3) -> int:
	return net.nearest_stop(p, STOP_RANGE)


func _update_prompt(p: Vector3) -> void:
	prompt = ""
	var si := stop_at(p)
	if si >= 0:
		var st: Dictionary = net.stops[si]
		var b := buses.bus_at(si)
		if b:
			prompt = "E  ·  Get on the %s to %s" % [b.route.number, b.route.heading_to(b.s)]
			prompt_label = "BUS"
		else:
			prompt = "E  ·  %s: when's the next bus?" % st.name
			prompt_label = "ASK"
		return
	var pl := platform_at(p)
	if not pl.is_empty():
		var hit := _train_here(pl)
		if not hit.is_empty():
			prompt = "E  ·  Board the %s" % (hit.line as TransitNet.Line).name
			prompt_label = "BOARD"
		else:
			prompt = "E  ·  %s: next train?" % pl.station.name
			prompt_label = "ASK"


## The platform under Adi's feet, or {} from the street below it.
func platform_at(p: Vector3) -> Dictionary:
	if p.y < TransitWorld.PLAT_Y - 0.4:
		return {}
	return net.nearest_platform(p)


## A train standing at this platform side, ready to board:
## {li, k, line, dir (travel direction once aboard)} or {}.
func _train_here(pl: Dictionary) -> Dictionary:
	var st: Dictionary = pl.station
	for li in trains.profiles.size():
		var l := trains.profiles[li].line
		if l.station_index(st.id) < 0:
			continue
		var s := float(l.station(st.id).s)
		for k in trains.active_k(li):
			var ts := trains.state(li, k)
			if not ts.active or ts.station != st.id or float(ts.remain) < 3.0:
				continue
			var side := int(signf(trains.track_side(li, s, int(ts.dir))))
			if side != int(pl.side) and l == pl.line:
				continue
			if l != pl.line:
				# shared platform: compare by position
				var lp := l.point(s)
				var fr := TransitWorld.line_frame(pl.line, float(pl.s))
				var lat := (Vector3(lp.x, 0, lp.z) - (fr[0] as Vector3)).dot(fr[2] as Vector3)
				if signf(lat + float(side) * TransitNet.TRACK_OFF) != float(pl.side):
					continue
			var dir := int(ts.dir)
			if l.station_index(st.id) == 0:
				dir = 1            # the layover train leaves north
			return {"li": li, "k": k, "line": l, "dir": dir}
	return {}


# ------------------------------------------------------------------ boarding

func try_interact() -> bool:
	if game == null or riding():
		return false
	var p: Vector3 = game.player.global_position
	var si := stop_at(p)
	if si >= 0:
		_at_stop(si)
		return true
	var pl := platform_at(p)
	if not pl.is_empty():
		_at_platform(pl)
		return true
	return false


func _toast(t: String, sec := 3.0) -> void:
	if game:
		game.hud.toast(t, sec)


func _at_stop(si: int) -> void:
	var st: Dictionary = net.stops[si]
	var b := buses.bus_at(si)
	if b == null:
		var lines: Array[String] = []
		for num in st.routes:
			var rt := net.route(num)
			var k := net.route_stop_index(rt, si)
			if k < 0:
				continue
			var eta := buses.eta(rt, k)
			lines.append("%s in %s" % [num, "a minute" if eta < 70.0 else "%d min" % ceili(eta / 60.0)])
		_toast("%s  ·  SBT %s" % [st.name, ",  ".join(lines)], 4.0)
		return
	b.hold = 12.0
	var rt := b.route
	var k := net.route_stop_index(rt, si)
	var ahead := net.stops_after(rt, k)
	var picks: Array = []
	var open_ahead := ahead.filter(func(a): return MapData.get_map().district_open(net.stops[a[0]].pos, month))
	if open_ahead.is_empty():
		_toast("This bus goes where you can't yet.", 2.5)
		return
	picks.append(open_ahead[0])
	if open_ahead.size() > 4:
		picks.append(open_ahead[mini(3, open_ahead.size() - 1)])
	if open_ahead.size() > 9:
		picks.append(open_ahead[open_ahead.size() / 2])
	var choices: Array = []
	for a in picks:
		choices.append({"text": "%s  (₹%d)" % [net.stops[a[0]].name, bus_fare(a[2])]})
	choices.append({"text": "Never mind"})
	game.dialogue.open({"lines": [["Conductor", "%s, %s! चलो, जल्दी बैठो। कहाँ का टिकट?" % [rt.number, rt.heading_to(b.s)]]], "choices": choices})
	game._dialog_cb = func(choice: int) -> void:
		if choice < 0 or choice >= picks.size():
			b.hold = 0.0
			return
		var pick: Array = picks[choice]
		var fare := bus_fare(pick[2])
		if game.state.money < fare:
			_toast("कंडक्टर: पैसे नहीं? उतरो, भाई!  (you need ₹%d)" % fare, 3.0)
			b.hold = 0.0
			return
		game.state.money -= fare
		_start_bus(b, int(pick[0]), fare)


func _at_platform(pl: Dictionary) -> void:
	var hit := _train_here(pl)
	var st: Dictionary = pl.station
	if hit.is_empty():
		var msg: Array[String] = []
		for li in trains.profiles.size():
			var l := trains.profiles[li].line
			if l.station_index(st.id) < 0:
				continue
			var s := float(l.station(st.id).s)
			for dir: int in [1, -1]:
				var ts_side := int(signf(trains.track_side(li, s, dir)))
				if l == pl.line and ts_side != int(pl.side):
					continue
				var nc := trains.next_call(li, st.id, dir)
				if nc[0] == INF:
					continue
				var to: String = l.stations[l.stations.size() - 1].name if dir > 0 else l.stations[0].name
				if to == st.name:
					continue          # it ends here: nothing to catch
				msg.append("%s to %s in %s" % [l.name, to, "a minute" if nc[0] < 70.0 else "%d min" % ceili(nc[0] / 60.0)])
		_toast("%s  ·  %s" % [st.name, ";  ".join(msg) if not msg.is_empty() else "trains leave from the other platform"], 4.5)
		return
	var l: TransitNet.Line = hit.line
	var dir: int = hit.dir
	var i0 := l.station_index(st.id)
	var ahead: Array = []
	var j := i0 + dir
	while j >= 0 and j < l.stations.size():
		var cand: Dictionary = l.stations[j]
		if MapData.get_map().district_open(l.point(float(cand.s)), month):
			ahead.append(cand)
		j += dir
	if ahead.is_empty():
		_toast("This train runs where you can't go yet.", 2.5)
		return
	var picks: Array = [ahead[0]]
	if ahead.size() > 2:
		picks.append(ahead[ahead.size() / 2])
	if ahead.size() > 1:
		picks.append(ahead[ahead.size() - 1])
	var choices: Array = []
	for c in picks:
		var d := absf(float(c.s) - float(st.s))
		choices.append({"text": "%s  (₹%d)" % [c.name, train_fare(d)]})
	choices.append({"text": "Never mind"})
	var who := ["Uncle at the door", "आगे चलो, आगे चलो! अंदर आओ!"] if _rng.randf() < 0.5 else ["Auntie", "धक्का मत दो! जगह है, आ जाओ।"]
	game.dialogue.open({"lines": [[who[0], who[1]]], "choices": choices})
	game._dialog_cb = func(choice: int) -> void:
		if choice < 0 or choice >= picks.size():
			return
		var dest: Dictionary = picks[choice]
		# still there?
		var ts := trains.state(hit.li, hit.k)
		if not ts.active or ts.station != st.id:
			_toast("Missed it! Next one is a few minutes.", 2.5)
			return
		var fare := train_fare(absf(float(dest.s) - float(st.s)))
		var ticket: bool = game.state.money >= fare
		if ticket:
			game.state.money -= fare
		_start_train(hit.li, hit.k, dir, dest.id, int(pl.side), fare, ticket)


# ------------------------------------------------------------------ riding

## A level crossing is down within reach of p.
func gate_shut_near(p: Vector3, reach := 30.0) -> bool:
	return world.gates.any(func(g: Dictionary) -> bool:
		return g.get("closed", false) and Vector2(g.pos.x - p.x, g.pos.z - p.z).length() < reach)


func riding() -> bool:
	return not ride.is_empty()


func _hide_player() -> void:
	var pl: Node3D = game.player
	pl.visible = false
	pl.collision_layer = 0
	pl.collision_mask = 0
	pl.set_physics_process(false)
	pl.velocity = Vector3.ZERO


func _show_player(at: Vector3) -> void:
	var pl: Node3D = game.player
	pl.set_physics_process(true)
	pl.visible = true
	pl.collision_layer = 16
	pl.collision_mask = 1 | 2 | 8 | 32
	game._teleport(at)


func _start_bus(b: BusService.Bus, dest_stop: int, fare: int) -> void:
	b.hold = 2.0
	ride = {"kind": "bus", "bus": b, "dest": dest_stop, "dest_k": net.route_stop_index(b.route, dest_stop), "fare": fare}
	_hide_player()
	rides_taken += 1
	_toast("Ticket ₹%d to %s. Hold on to something." % [fare, net.stops[dest_stop].name], 3.0)
	ride_started.emit("bus")


func _start_train(li: int, k: int, dir: int, dest: String, side: int, fare: int, ticket: bool) -> void:
	var tr := trains.train_body(li, k)
	if tr == null:
		return
	# Adi stands in the doorway of the car nearest him, on the platform side
	var me: Vector3 = game.player.global_position
	var best := 0
	for c in tr.cars.size():
		if tr.cars[c].global_position.distance_to(me) < tr.cars[best].global_position.distance_to(me):
			best = c
	var car: AnimatableBody3D = tr.cars[best]
	var local := car.global_transform.affine_inverse() * me
	var door_z: float = TransitMeshes.DOORS[0]
	for dz: float in TransitMeshes.DOORS:
		if absf(dz - local.z) < absf(door_z - local.z):
			door_z = dz
	var xside := signf(local.x) if absf(local.x) > 0.1 else float(side)
	var adi := Humanoid.create_adi()
	adi.name = "AdiOnTrain"
	car.add_child(adi)
	# in the open doorway, one hand on the pole, facing the way the train goes
	adi.position = Vector3(xside * (TransitMeshes.CAR_W * 0.5 + 0.02), TransitMeshes.FLOOR, door_z)
	adi.rotation = Vector3(0, (0.0 if dir > 0 else PI) - xside * 0.35 * (1.0 if dir > 0 else -1.0), 0)
	var eye := Node3D.new()
	eye.name = "RideCam"
	car.add_child(eye)
	eye.position = Vector3(xside * 2.3, TransitMeshes.FLOOR - 0.3, door_z + (-1.2 if dir > 0 else 1.2))
	eye.rotation = Vector3(0, 0.0 if dir > 0 else PI, 0)
	ride = {"kind": "train", "li": li, "k": k, "dir": dir, "dest": dest, "fare": fare, "ticket": ticket,
		"adi": adi, "eye": eye, "car": best, "xside": xside, "tc_done": false}
	_hide_player()
	rides_taken += 1
	if ticket:
		_toast("Phone ticket ₹%d to %s. Stand clear of the edge." % [fare, trains.profiles[li].line.station(dest).name], 3.0)
	else:
		_toast("No money for a ticket... pray the TC doesn't come.", 3.0)
	ride_started.emit("train")


## Where the ride is now (for streaming, crowds, traffic, police).
func ride_pos() -> Vector3:
	if ride.kind == "bus":
		return (ride.bus as BusService.Bus).xf.origin
	var eye: Node3D = ride.eye
	var ts := trains.state(ride.li, ride.k)
	if ts.active and is_instance_valid(eye):
		return trains.car_xform(ride.li, ts, ride.car) * eye.position
	return game.player.global_position


## Called by the game every frame while riding (instead of the foot/drive tick).
func ride_tick(delta: float, interact: bool) -> void:
	var rp := ride_pos()
	update(delta, rp)
	var cam: ShoulderCamera = game.cam
	cam.in_car = true
	cam.on_bike = false
	if interact and _fade_t <= 0.0 and not game.dialogue.is_open():
		_doze()
	if ride.is_empty():
		return
	if ride.kind == "bus":
		var b: BusService.Bus = ride.bus
		b.near = true
		cam.vehicle_cam = "tall"
		cam.target = b.body.get_node("RideCam")
		game.hud.meter_text = "SBT %s  ·  to %s" % [b.route.number, net.stops[ride.dest].name]
		if b.at_stop == ride.dest and b.dwell > 0.0:
			_end_bus(b)
			return
	else:
		var ts := trains.state(ride.li, ride.k)
		cam.vehicle_cam = "auto"
		cam.target = ride.eye
		var l := trains.profiles[ride.li].line
		game.hud.meter_text = "%s  ·  to %s" % [l.name, l.station(ride.dest).name]
		if not ride.ticket and not ride.tc_done and ts.active and ts.station != "" and ts.station != ride.dest:
			ride.tc_done = true
			if _rng.randf() < TC_CHANCE:
				var fine := mini(TC_FINE, int(game.state.money))
				game.state.money -= fine
				_toast("TC: टिकट? नहीं है? ₹250 दंड।  (paid ₹%d)" % fine, 3.5)
		if not ts.active or (ts.station == ride.dest and int(ts.dir) == int(ride.dir)) or trains.train_body(ride.li, ride.k) == null:
			_end_train()
			return
	cam.update_camera(delta, game.input.look)
	BlockStreamer.update_focus(rp)
	game.crowd.update_crowd(delta, rp)
	game.traffic.focus = rp
	game.tick_wanted(delta, rp, true)
	if game.runner.is_running():
		game.runner.tick(delta, rp, "")
	game.hud.player_pos = rp
	if game.touch.enter_label != "SKIP" or not game.touch.can_enter:
		game.touch.can_enter = true
		game.touch.enter_label = "SKIP"
		game.touch.queue_redraw()
	game.hud.prompt = "E  ·  Doze off till your stop" if not game.cfg.is_touch() else ""


## E while riding: fade out, jump to the stop, fade in.
func _doze() -> void:
	_fade_to(1.0, func() -> void:
		if ride.is_empty():
			return
		if ride.kind == "bus":
			buses.jump_to(ride.bus, ride.dest_k)
		else:
			var dt := trains.time_to_station(ride.li, ride.k, ride.dest, ride.dir) + 1.5
			if dt > 0.0:
				trains.clock += dt
				trains.update(0.0, ride_pos())
		game.cam.snap()
		_fade_to(0.0, Callable()))


func _end_bus(b: BusService.Bus) -> void:
	var st: Dictionary = net.stops[ride.dest]
	var at: Vector3 = st.pos + (st.along as Vector3) * -2.0
	ride = {}
	_show_player(at)
	game.hud.meter_text = ""
	game.cam.target = game.player
	game.cam.in_car = false
	_toast("%s. Mind the step." % st.name, 2.5)
	ride_ended.emit("bus", at)
	b.hold = 0.0


func _end_train() -> void:
	var adi: Node3D = ride.adi
	# from the timetable, not the body: a kinematic body moved this frame
	# reports its new place only after the next physics step
	var ts := trains.state(ride.li, ride.k)
	var at: Vector3 = game.player.global_position
	if ts.active and is_instance_valid(adi):
		at = trains.car_xform(ride.li, ts, ride.car) * adi.position
	# step out onto the platform
	var l := trains.profiles[ride.li].line
	var pr := TransitNet.poly_project(l.pts, l.cum, Vector2(at.x, at.z))
	var fr := TransitWorld.line_frame(l, pr.x)
	var lat := (at - (fr[0] as Vector3)).dot(fr[2] as Vector3)
	var out := fr[0] as Vector3 + (fr[2] as Vector3) * signf(lat) * (TransitNet.PLATFORM_EDGE + 1.2)
	out.y = TransitWorld.PLAT_Y + 0.1
	var dest: Dictionary = l.station(ride.dest)
	if is_instance_valid(adi):
		adi.queue_free()
	if is_instance_valid(ride.eye):
		ride.eye.queue_free()
	ride = {}
	_show_player(out)
	game.hud.meter_text = ""
	game.cam.target = game.player
	game.cam.in_car = false
	_toast("%s. %s" % [dest.get("name", "Off"), dest.get("name_hi", "")], 2.5)
	ride_ended.emit("train", out)


# ------------------------------------------------------------------ fade

func _fade_to(a: float, cb: Callable) -> void:
	_fade_t = 0.45
	_fade.set_meta("from", _fade.color.a)
	_fade.set_meta("to", a)
	_fade_cb = cb


func _tick_fade(delta: float) -> void:
	if _fade_t <= 0.0:
		return
	_fade_t -= delta
	var t := 1.0 - clampf(_fade_t / 0.45, 0.0, 1.0)
	_fade.color.a = lerpf(float(_fade.get_meta("from")), float(_fade.get_meta("to")), t)
	if _fade_t <= 0.0:
		var cb := _fade_cb
		_fade_cb = Callable()
		if cb.is_valid():
			cb.call()
