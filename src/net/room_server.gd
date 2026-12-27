class_name RoomServer
extends Node
## The meeting place for a game on one network: friends' computers connect
## here and it passes each packet on to the others. It knows nothing about the
## game. tools/net/worker/ is the same thing for the internet; keep both alike.
##
## Text messages run the room (JSON): in "hello" {v, name, look}; out
## "welcome" {id, age, peers}, "join" {id, name, look}, "leave" {id}, "no"
## {why}. Binary ones are the game's: they go to everybody else with the
## sender's number put in front.

const PORT := 8077
const LOADING := 180.0             ## the same for somebody whose game is still loading the city
const MOST := 8                    ## players
const QUIET := 45.0                ## seconds of silence before someone counts as gone
const BIGGEST := 8192              ## bytes in one packet
const BUSIEST := 40                ## packets a second from one player
const BEHIND := 1 << 20            ## bytes waiting for someone who doesn't read

class Peer:
	var ws := WebSocketPeer.new()
	var id := 0                     ## 0 until they said hello
	var who := ""
	var look := 0
	var quiet := 0.0
	var playing := false            ## has sent something of the game's
	var allowance := float(BUSIEST)


var _tcp := TCPServer.new()
var _peers: Array[Peer] = []
var _opened := Time.get_ticks_usec()
var port := 0


func _init() -> void:
	name = "RoomServer"
	process_mode = Node.PROCESS_MODE_ALWAYS


func open(on_port := PORT) -> bool:
	port = on_port
	return _tcp.listen(on_port) == OK


func close() -> void:
	for p in _peers:
		p.ws.close(1001, "closed")
	_peers.clear()
	_tcp.stop()


func _exit_tree() -> void:
	close()


func count() -> int:
	return _peers.filter(func(p: Peer) -> bool: return p.id > 0).size()


func _process(delta: float) -> void:
	while _tcp.is_connection_available():
		var s := _tcp.take_connection()
		if _peers.size() >= MOST * 2:
			s.disconnect_from_host()
			continue
		s.set_no_delay(true)
		var p := Peer.new()
		p.ws.inbound_buffer_size = 1 << 18
		p.ws.outbound_buffer_size = 1 << 21
		p.ws.max_queued_packets = 4096
		if p.ws.accept_stream(s) == OK:
			_peers.append(p)
	for p: Peer in _peers.duplicate():
		p.ws.poll()
		p.quiet += delta
		p.allowance = minf(p.allowance + BUSIEST * delta, BUSIEST * 2.0)
		var st := p.ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while p.ws.get_available_packet_count() > 0:
				var data := p.ws.get_packet()
				_got(p, data, p.ws.was_string_packet())
		if st == WebSocketPeer.STATE_CLOSED or p.quiet > (QUIET if p.playing or p.id == 0 else LOADING) or p.ws.get_current_outbound_buffered_amount() > BEHIND:
			_drop(p)


func _got(p: Peer, data: PackedByteArray, text: bool) -> void:
	p.quiet = 0.0
	if data.size() > BIGGEST:
		return
	if text:
		if p.id == 0:
			_hello(p, data.get_string_from_utf8())
		return
	if p.id == 0 or p.allowance < 1.0:
		return
	p.playing = true
	p.allowance -= 1.0
	var out := PackedByteArray([p.id])
	out.append_array(data)
	for o in _peers:
		if o != p and o.playing:         # no use to somebody still loading
			o.ws.send(out)


func _hello(p: Peer, txt: String) -> void:
	var d: Variant = JSON.parse_string(txt)
	if not d is Dictionary or d.get("t") != "hello":
		return _refuse(p, "That is not a game.")
	if int(d.get("v", 0)) != NetPack.PROTO:
		return _refuse(p, "You and the room have different versions of the game.")
	var free := 0
	var taken := _peers.map(func(o: Peer) -> int: return o.id)
	for i in range(1, MOST + 1):
		if not taken.has(i):
			free = i
			break
	if free == 0:
		return _refuse(p, "The room is full.")
	p.who = NetPack.clean_name(str(d.get("name", "")))
	if p.who == "":
		p.who = "Player %d" % free
	p.look = clampi(int(d.get("look", 0)), 0, 255)
	var others := []
	for o in _peers:
		if o.id > 0:
			others.append({"id": o.id, "name": o.who, "look": o.look})
	p.id = free
	_say(p, {"t": "welcome", "id": p.id, "name": p.who, "age": (Time.get_ticks_usec() - _opened) / 1e6, "peers": others})
	_tell(p, {"t": "join", "id": p.id, "name": p.who, "look": p.look})


func _refuse(p: Peer, why: String) -> void:
	_say(p, {"t": "no", "why": why})
	p.ws.close(NetLink.NO, why)


func _drop(p: Peer) -> void:
	_peers.erase(p)
	p.ws.close()
	if p.id > 0:
		_tell(p, {"t": "leave", "id": p.id})


func _say(p: Peer, d: Dictionary) -> void:
	p.ws.send_text(JSON.stringify(d))


func _tell(but: Peer, d: Dictionary) -> void:
	for o in _peers:
		if o != but and o.id > 0:
			_say(o, d)


## This computer's address on the home network, to tell friends.
static func address() -> String:
	var best := ""
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			if best == "" or a.begins_with("192.168."):
				best = a
	return best
