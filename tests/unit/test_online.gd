extends GutTest
## Online: packets, smoothing, the room server and the promise that it never
## touches the story's save. tools/net/try_online.py plays whole games.


func test_packet_round_trip() -> void:
	var w := NetPack.Writer.new()
	w.u8(7)
	w.pos(Vector3(1234.5, -2.25, -4000.125))
	w.vec(Vector3(1.5, -20, 0.01))
	var q := Quaternion(Vector3(1, 2, 3).normalized(), 1.1)
	w.quat(q)
	w.angle(-1.0)
	w.unit(-0.5)
	w.u8(NetPack.kind_no("taxi"))
	var r := NetPack.Reader.new(w.bytes())
	assert_eq(r.u8(), 7)
	assert_almost_eq(r.pos(), Vector3(1234.5, -2.25, -4000.125), Vector3.ONE * 0.01)
	assert_almost_eq(r.vec(), Vector3(1.5, -20, 0.01), Vector3.ONE * 0.011)
	assert_lt(r.quat().angle_to(q), 0.001)
	assert_almost_eq(r.angle(), TAU - 1.0, 0.001)
	assert_almost_eq(r.unit(), -0.5, 0.01)
	assert_eq(r.kind(), "taxi")
	assert_eq(r.left(), 0)
	assert_false(r.bad)


func test_nonsense_reads_as_bad_not_as_a_crash() -> void:
	var r := NetPack.Reader.new(PackedByteArray([1, 2]))
	r.pos()
	assert_true(r.bad)
	var w := NetPack.Writer.new()
	w.f32(NAN)
	assert_eq(NetPack.Reader.new(w.bytes()).f32(), 0.0)
	var k := NetPack.Reader.new(PackedByteArray([255]))
	k.kind()
	assert_true(k.bad)


func test_names_are_tidied() -> void:
	assert_eq(NetPack.clean_name("  Juhi\n\t "), "Juhi")
	assert_eq(NetPack.clean_name("x".repeat(99)).length(), 16)


func test_track_goes_between_and_coasts() -> void:
	var tr := NetTrack.new()
	for i in 4:
		tr.add({"t": i * 0.1, "pos": Vector3(i, 0, 0), "rot": Quaternion.IDENTITY, "vel": Vector3(10, 0, 0)})
	assert_almost_eq(tr.at(0.15).pos, Vector3(1.5, 0, 0), Vector3.ONE * 0.01)
	var on: Vector3 = tr.at(0.4).pos
	assert_between(on.x, 3.5, 4.0, "goes on a little when the next is late")
	assert_eq(tr.at(5.0).pos, tr.at(9.0).pos, "then waits")
	tr.add({"t": 0.4, "pos": Vector3(500, 0, 0), "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO})
	assert_lt(tr.at(0.39).pos.x, 4.0, "somebody who was moved is not dragged across the map")


func test_room_codes_and_addresses() -> void:
	assert_true(NetLink.is_code(NetLink.new_code()))
	assert_false(NetLink.is_code("HELLO"), "O and L look like other things")
	assert_eq(NetLink.url_for(" qwert "), NetServer.ROOMS + "/QWERT")
	assert_eq(NetLink.url_for("192.168.1.20"), "ws://192.168.1.20:%d" % RoomServer.PORT)
	assert_eq(NetLink.url_for("192.168.1.20:9000"), "ws://192.168.1.20:9000")
	assert_eq(NetLink.url_for("a b/c"), "")


func test_a_link_can_name_the_room() -> void:
	assert_eq(TitleScreen.code_in("?room=qwert"), "QWERT")
	assert_eq(TitleScreen.code_in("?a=1&room=QWERT"), "QWERT")
	assert_eq(TitleScreen.code_in("?room=<b>"), "")
	assert_eq(TitleScreen.code_in(""), "")


func _link(port: int, who: String) -> NetLink:
	var l := NetLink.new()
	add_child(l)
	l.join("ws://127.0.0.1:%d" % port, who, 2)
	return l


func test_room_passes_packets_on_and_says_who_leaves() -> void:
	var room := RoomServer.new()
	add_child_autofree(room)
	assert_true(room.open(8391))
	var a := _link(8391, "A")
	assert_true(await wait_for_signal(a.joined, 3.0))
	var b := _link(8391, "B")
	assert_true(await wait_for_signal(b.joined, 3.0))
	await wait_seconds(0.2)
	assert_eq(a.peers.size(), 1)
	assert_eq(a.name_of(b.id), "B")
	assert_almost_eq(a.room_age, b.room_age, 0.3)
	watch_signals(b)
	watch_signals(a)
	a.send(PackedByteArray([1, 1]))       # B is still loading: not for them
	await wait_seconds(0.2)
	assert_signal_not_emitted(b, "packet")
	b.send(PackedByteArray([1, 1]))
	await wait_seconds(0.2)
	a.send(PackedByteArray([9, 8, 7]))
	await wait_seconds(0.3)
	assert_signal_emitted_with_parameters(b, "packet", [a.id, PackedByteArray([9, 8, 7])])
	assert_signal_emit_count(a, "packet", 1)
	b.leave()
	await wait_seconds(0.3)
	assert_signal_emitted(a, "peer_left")
	assert_eq(room.count(), 1)
	a.leave()


func test_a_full_room_says_so() -> void:
	var room := RoomServer.new()
	add_child_autofree(room)
	room.open(8392)
	var all: Array[NetLink] = []
	for i in RoomServer.MOST:
		all.append(_link(8392, "P%d" % i))
	await wait_seconds(0.6)
	assert_eq(room.count(), RoomServer.MOST)
	var late := _link(8392, "late")
	watch_signals(late)
	await wait_seconds(0.5)
	assert_signal_emitted_with_parameters(late, "refused", ["The room is full."])
	all.append(late)
	for l in all:
		l.leave()


func test_online_state_is_never_saved() -> void:
	var s := StoryState.new()
	s.for_keeps = false
	var path := "user://online_must_not_save.json"
	assert_false(s.save(path))
	assert_false(FileAccess.file_exists(path))


func test_options_that_skip_the_title() -> void:
	assert_false(TitleScreen.straight_in([]))
	assert_false(TitleScreen.straight_in(["--fps-log", "--quality=low"]))
	assert_true(TitleScreen.straight_in(["--new-game", "--crash-bot"]))
	assert_true(TitleScreen.straight_in([], 2))
	assert_eq(TitleScreen.option(["--online-host"], "--online-host"), "")
	assert_eq(TitleScreen.option(["--online-host=81"], "--online-host"), "81")
	assert_eq(TitleScreen.option([], "--online-host"), "-")


func test_everybody_can_be_dressed() -> void:
	for i in Online.LOOKS.size():
		assert_true(Online.outfit(i).has("cols"), Online.LOOKS[i])


func _online_with_friend() -> Online:
	var o := Online.new()
	var w := Node3D.new()
	add_child_autofree(w)
	o.world = w
	o.link = autofree(NetLink.new())
	o.link.id = 1
	autofree(o)
	var f := NetPlayer.new()
	f.setup(o, 2, "Juhi", Online.outfit(1))
	w.add_child(f)
	f.set_physics_process(false)
	f.visible = true
	o.friends[2] = f
	return o


func test_a_shot_finds_the_friend_it_is_aimed_at() -> void:
	var o := _online_with_friend()
	var f: NetPlayer = o.friends[2]
	f.global_position = Vector3(0, 0, -10)
	f.reset_physics_interpolation()
	var eye := Vector3(0, 1.4, 0)
	assert_eq(o.along(eye, Vector3.FORWARD, 50.0, null).get("friend"), f)
	assert_true(o.along(eye + Vector3(1, 0, 0), Vector3.FORWARD, 50.0, null).is_empty(), "a metre beside")
	assert_true(o.along(eye, Vector3.FORWARD, 6.0, null).is_empty(), "behind a wall")


func test_a_friend_whose_game_freezes_keeps_the_vehicle() -> void:
	var o := _online_with_friend()
	var f: NetPlayer = o.friends[2]
	var s := {"t": 1.0, "flags": Online.R_USED, "pos": Vector3(0, 0.5, -10), "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "steer": 0.0, "lean": 0.0}
	var r := o._new_ride(Vector2i(2, 7), "taxi", "", 0, s)
	r.track.add(s)
	f.quiet = 5.0
	for i in 300:
		o._follow(1.0 / 30.0)
	assert_eq(o.vehicle_of(2, 7), r.v, "ten seconds without a word")
	# and a shot at the door reaches whoever sits behind it
	f.ride = r.v
	f.global_position = Vector3(0, 0, -10)
	f.reset_physics_interpolation()
	assert_true(o.along(Vector3(0, 1.0, 0), Vector3.FORWARD, 8.5, null).is_empty())
	assert_eq(o.along(Vector3(0, 1.0, 0), Vector3.FORWARD, 8.5, r.v).get("friend"), f)
