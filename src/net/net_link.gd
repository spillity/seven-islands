class_name NetLink
extends Node
## This computer's line to an Online room. Lives under the root, so it lasts
## from the title screen into the game. `NetLink.current` is null in the story,
## and everything Online hangs off that.

signal joined                      ## in the room (again, after a break)
signal refused(why: String)        ## could not get in, or lost the room for good
signal peer_joined(id: int)
signal peer_left(id: int)
signal broken                      ## the line dropped: trying again
signal packet(from: int, data: PackedByteArray)

const TRIES := 6
const WAIT := 2.0                  ## seconds between them
const PATIENCE := 8.0              ## to get an answer
const SILENCE := 50.0              ## seconds without a word from a room with others in it

const NO := 4000                   ## a room that shuts with this gives the reason

static var current: NetLink

var url := ""
var my_name := ""
var look := 0
var id := 0                        ## my number in the room, 0 while not in it
var peers := {}                    ## id -> {name, look}
## Seconds since the room opened, the same for everybody. Read off the clock on
## the wall: a computer that froze for a while is not behind afterwards.
var room_age: float:
	get: return (Time.get_ticks_usec() - _opened) / 1e6
	set(v): _opened = Time.get_ticks_usec() - int(v * 1e6)
var _opened := Time.get_ticks_usec()
var server: RoomServer             ## when the room is on this computer
var code := ""                     ## what friends type to get in
var sent_bytes := 0
var got_bytes := 0
var lag := 0.0                     ## testing (--net-lag=ms,jitter): seconds added each way
var jitter := 0.0
var _ws: WebSocketPeer
var _tries := 0
var _t := 0.0
var _was_in := false
var _said_hello := false
var _heard := 0.0
var _out: Array = []               ## [when, data] held back by the pretend lag
var _in: Array = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "NetLink"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100          # news before anybody uses it
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-lag="):
			var v := a.substr(10).split(",")
			lag = float(v[0]) / 1000.0
			jitter = float(v[1]) / 1000.0 if v.size() > 1 else 0.0


func in_room() -> bool:
	return id > 0


## ws://host:port for whatever a friend typed: an address, or a room code when
## this copy of the game knows an internet room server.
static func url_for(typed: String) -> String:
	var s := typed.strip_edges()
	if s.begins_with("ws://") or s.begins_with("wss://"):
		return s
	if s == "":
		return ""
	if is_code(s):
		return NetServer.ROOMS + "/" + s.to_upper() if NetServer.ROOMS != "" else ""
	for ch in s:
		if not (ch.is_valid_int() or ch in ".:-" or (ch.to_lower() >= "a" and ch.to_lower() <= "z")):
			return ""
	return "ws://" + (s if ":" in s else "%s:%d" % [s, RoomServer.PORT])


## Five letters without the ones that look alike.
static func is_code(s: String) -> bool:
	if s.length() != 5:
		return false
	for ch in s.to_upper():
		if not ch in NetServer.LETTERS:
			return false
	return true


static func new_code() -> String:
	var out := ""
	var bytes := Crypto.new().generate_random_bytes(5)
	for b in bytes:
		out += NetServer.LETTERS[b % NetServer.LETTERS.length()]
	return out


func join(to: String, who: String, my_look: int) -> void:
	url = to
	my_name = NetPack.clean_name(who)
	look = my_look
	_tries = 0
	_was_in = false
	_dial()


func leave() -> void:
	if current == self:
		current = null
	_forget_all()
	if _ws != null:
		_ws.close(1000, "bye")
		for i in 3:
			_ws.poll()
	_ws = null
	if server != null:
		server.queue_free()
		server = null
	queue_free()


## A binary packet to everybody else in the room.
func send(data: PackedByteArray) -> void:
	if id == 0 or _ws == null:
		return
	sent_bytes += data.size()
	if lag > 0.0 or jitter > 0.0:
		_out.append([_due(_out), data])
	else:
		_ws.send(data)


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20      # a browser tab in the background reads nothing for a while
	_ws.outbound_buffer_size = 1 << 18
	_ws.max_queued_packets = 8192
	_said_hello = false
	_t = 0.0
	_out.clear()
	_in.clear()
	if _ws.connect_to_url(url) != OK:
		_ws = null


## Packets stay in order, as they do on a real line.
func _due(q: Array) -> float:
	var t := Time.get_ticks_msec() / 1000.0 + lag + _rng.randf() * jitter
	return maxf(t, q[-1][0]) if not q.is_empty() else t


func _process(delta: float) -> void:
	_t += delta
	if _ws == null:
		if url != "" and _t > WAIT:
			_again()
		return
	_ws.poll()
	var now := Time.get_ticks_msec() / 1000.0
	while not _out.is_empty() and _out[0][0] <= now:
		_ws.send(_out.pop_front()[1])
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _said_hello:
				_said_hello = true
				_ws.send_text(JSON.stringify({"t": "hello", "v": NetPack.PROTO, "name": my_name, "look": look}))
			while _ws != null and _ws.get_available_packet_count() > 0:
				var data := _ws.get_packet()
				_heard = 0.0
				if _ws.was_string_packet():
					_room_news(data.get_string_from_utf8())
				elif id > 0 and data.size() > 1:
					got_bytes += data.size()
					if lag > 0.0 or jitter > 0.0:
						_in.append([_due(_in), data])
					else:
						packet.emit(data[0], data.slice(1))
			while not _in.is_empty() and _in[0][0] <= now:
				var data: PackedByteArray = _in.pop_front()[1]
				if peers.has(int(data[0])):
					packet.emit(data[0], data.slice(1))
			_heard += minf(delta, 0.5)
			if id > 0 and not peers.is_empty() and _heard > SILENCE:
				_lost()             # others are in there and none of them says a word: the line is dead
			elif id == 0 and _t > PATIENCE:
				_lost()
		WebSocketPeer.STATE_CLOSED:
			# the word "no" can be lost when the door shuts right behind it, so it is on the door too
			var why := _ws.get_close_reason()
			if id == 0 and why != "" and _ws.get_close_code() == NO:
				_room_news(JSON.stringify({"t": "no", "why": why}))
			else:
				_lost()
		_:
			if _t > PATIENCE:
				_lost()


func _room_news(txt: String) -> void:
	var d: Variant = JSON.parse_string(txt)
	if not d is Dictionary:
		return
	match d.get("t"):
		"welcome":
			_forget_all()
			id = int(d.get("id", 0))
			my_name = NetPack.clean_name(str(d.get("name", my_name)))
			room_age = float(d.get("age", 0.0))
			_tries = 0
			_was_in = true
			for p: Variant in d.get("peers", []):
				if p is Dictionary:
					_add(p)
			joined.emit()
		"join":
			_add(d)
		"leave":
			_forget(int(d.get("id", 0)))
		"no":
			var why := str(d.get("why", "The room said no.")).left(120)
			url = ""
			_ws = null
			id = 0
			refused.emit(why)


func _add(p: Dictionary) -> void:
	var pid := int(p.get("id", 0))
	if pid < 1 or pid > 255 or pid == id:
		return
	_forget(pid)
	var n := NetPack.clean_name(str(p.get("name", "")))
	peers[pid] = {"name": n if n != "" else "Player %d" % pid, "look": int(p.get("look", 0))}
	peer_joined.emit(pid)


func _forget(pid: int) -> void:
	if peers.has(pid):
		peers.erase(pid)
		peer_left.emit(pid)


func _forget_all() -> void:
	for pid: int in peers.keys():
		_forget(pid)


func _lost() -> void:
	_ws = null
	id = 0
	_t = 0.0
	_heard = 0.0
	_forget_all()
	if _was_in:
		if _tries == 0:
			broken.emit()
	else:
		url = ""
		refused.emit("Nobody answered there. Check the code, and that the room is open.")


func _again() -> void:
	_tries += 1
	if _tries > TRIES:
		url = ""
		refused.emit("Lost the room.")
		return
	_dial()


func name_of(pid: int) -> String:
	if pid == id:
		return my_name
	return str(peers.get(pid, {}).get("name", "Somebody"))
