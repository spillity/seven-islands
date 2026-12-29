class_name PauseMenu
extends Control
## Esc on a computer: pauses the game, frees the mouse and shows the
## controls, picture quality, full screen and quit. Drawn in GameHud's style.
## Arrow keys and Enter, number keys or the mouse.

const CREAM := GameHud.CREAM
const TEAL := GameHud.TEAL
const KEYS := [
	["W A S D", "Walk, drive"], ["Shift", "Run"], ["Mouse", "Look around"],
	["E, T", "Get in or take it, talk to a driver"], ["Space", "Jump. Driving: turn and hold to drift"], ["H", "Horn"],
	["M", "Map"], ["C", "Take a photo"], ["R", "Radio (driving), reload (on foot)"],
	["1 to 6, wheel", "Pick a gun"], ["Q", "Gun away or out. Hold: all guns"], ["Mouse buttons", "Left fires or punches, right zooms"],
	["J K, arrows", "Drum beats"], ["J", "Online: join a friend's game"], ["G", "Online: chalo, drive to a game together"], ["T, Shift", "Online, driving: back on the road, chai"], ["F7", "Street language"], ["F8", "Blood on or off"],
]
## The real recordings (art/audio/real/CREDITS.md has titles and links).
const CREDITS := [
	["Mumbai recorded by", ""], ["Jean-Francois Cavro", "market, public domain"],
	["Francois-Emmanuel Fodere", "Dadar station, CC BY-SA 3.0"], ["pminuss", "horns, CC BY-SA 3.0"],
	["The_Sound_Side", "rooftops and crows, CC BY 4.0"], ["dropctuned", "Marine Drive, CC0"],
	["chhavi", "local train, CC BY 4.0"], ["loganbking", "Ganpati drums, CC BY 3.0"],
	["kalhan", "auto rickshaw, CC BY 4.0"], ["sankalp", "Kurla and Kharghar, CC BY 4.0"],
	["mad_ad13", "waves, CC BY 4.0"], ["Nicolas Durand", "Malabar Hill, CC BY-SA 3.0"],
	["kyles, TRP, SoundEnsemble", "street voices, CC0"], ["Lenguaverde", "market, CC0"],
	["", "Links: art/audio/real/CREDITS.md"],
	["Map", "OpenStreetMap contributors, ODbL"],
]

signal quit_chosen
signal restart_chosen       ## the running mission, from its start
signal leave_chosen         ## give it up
signal replay_chosen(id: String)   ## a finished mission again
signal quality_changed
signal room_left            ## Online: back to the title

var cfg: Node
var mission := ""            ## title of the running mission, "" for none
var can_restart := true
var online: Online           ## the game goes on behind the menu: friends are in it
var _friend := 0             ## the one "Go to" names
var _sel := 0
var _credits := false
var missions: Array = []     ## [{id, title, stars, best, job?}] finished ones and the street jobs
var tasks: Array = []        ## the three small tasks (SmallTasks.slots)
var _log := false            ## the list of missions is open
var _games := false          ## Online: the list of games is open
var _pick := 0
var _font: Font


func _ready() -> void:
	name = "PauseMenu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_font = UiFonts.main()
	get_viewport().size_changed.connect(queue_redraw)


func open() -> void:
	_sel = 0
	_credits = false
	_log = false
	_games = false
	visible = true
	get_tree().paused = online == null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	queue_redraw()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The rows of the menu, as ids: the mission ones only during a mission.
func ids() -> Array[String]:
	var out: Array[String] = ["resume"]
	if online and _games:
		out = ["back"]
		for kind: int in online.games.matches:
			out.append("game:%d" % kind)
		return out
	if online:
		if not online.friends.is_empty():
			out.append("friend")
		if online.games.mine() != null:
			out.append("stop_match")
		else:
			out.append_array(["chalo", "games"])
		out.append_array(["graphics", "steering", "screen", "room", "credits"])
		return out
	if mission != "":
		if can_restart:
			out.append("restart")
		out.append("leave")
	elif not missions.is_empty():
		out.append("missions")
	out.append_array(["graphics", "steering", "screen", "quit", "credits"])
	return out


func items() -> Array[String]:
	var labels := {"friend": "Go to " + _friend_name(), "room": "Leave the room", "games": "Play a game now", "chalo": "Chalo: drive to a game together", "back": "Back", "stop_match": "Leave the game", "resume": "Resume", "restart": "Restart mission", "missions": "Missions  ·  %d of %d stars" % [stars(), missions.size() * 3], "leave": "Quit mission",
		"graphics": "Graphics: " + cfg.graphics_label(), "steering": "Steering: " + str(cfg.steering).capitalize(),
		"screen": "Full screen: " + ("On" if cfg.fullscreen else "Off"),
		"quit": "Save" if OS.has_feature("web") else "Save and quit", "credits": "Controls" if _credits else "Credits"}
	var out: Array[String] = []
	for id in ids():
		out.append(_game_name(int(id.substr(5))) if id.begins_with("game:") else labels[id])
	return out


func choose(i: int) -> void:
	var id := ids()[i]
	if id.begins_with("game:"):
		close()
		online.games.join(int(id.substr(5)))
		return
	match id:
		"resume":
			close()
		"friend":
			var ids_now := online.friends.keys()
			close()
			online.go_to(ids_now[_friend % ids_now.size()])
			_friend += 1
		"chalo":
			close()
			online.chalo.press()
		"games", "back":
			_games = id == "games"
			_sel = 0
		"stop_match":
			close()
			online.games.leave()
		"room":
			close()
			room_left.emit()
		"restart":
			close()
			restart_chosen.emit()
		"leave":
			close()
			leave_chosen.emit()
		"missions":
			_log = true
			_pick = 0
		"graphics":
			cfg.next_graphics()
			cfg.save_settings()
			quality_changed.emit()
		"steering":
			cfg.next_steering()
			cfg.save_settings()
		"screen":
			cfg.fullscreen = not cfg.fullscreen
			cfg.save_settings()
			apply_window(cfg)
		"quit":
			get_tree().paused = false
			quit_chosen.emit()
		"credits":
			_credits = not _credits
	queue_redraw()


func stars() -> int:
	return missions.reduce(func(n: int, m: Dictionary) -> int: return n + int(m.stars), 0)


## Enter on a mission in the list. The street jobs are played by going there.
func replay(i: int) -> void:
	if missions[i].has("job"):
		return
	close()
	replay_chosen.emit(missions[i].id)


func _log_input(event: InputEvent) -> void:
	var n := missions.size()
	if event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_ESCAPE, KEY_BACKSPACE: _log = false
			KEY_UP, KEY_W: _pick = posmod(_pick - 1, n)
			KEY_DOWN, KEY_S: _pick = posmod(_pick + 1, n)
			KEY_ENTER, KEY_SPACE, KEY_E:
				if not event.echo:
					replay(_pick)
	elif event is InputEventMouse:
		var first := _first()
		for row in mini(LOG_ROWS, n):
			if _log_rect(row).has_point(event.position):
				if event is InputEventMouseMotion:
					_pick = first + row
				elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					replay(first + row)
					break
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_pick = maxi(_pick - 1, 0)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_pick = mini(_pick + 1, n - 1)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_log = false
	queue_redraw()
	get_viewport().set_input_as_handled()


const LOG_ROWS := 12


func _first() -> int:
	return clampi(_pick - LOG_ROWS / 2, 0, maxi(missions.size() - LOG_ROWS, 0))


func _log_rect(row: int) -> Rect2:
	var u := _u()
	var s := get_viewport_rect().size
	return Rect2(Vector2(s.x * 0.5 - 420 * u, s.y * 0.5 + (-215 + row * 38) * u), Vector2(840, 34) * u)


func _draw_log(u: float) -> void:
	var s := get_viewport_rect().size
	var left := s.x * 0.5 - 420 * u
	_text(Vector2(left, s.y * 0.5 - 250 * u), "Missions", int(40 * u), Color(0.98, 0.85, 0.45))
	_text(Vector2(left + 250 * u, s.y * 0.5 - 250 * u), "Finish  ·  no slip-ups  ·  quick on the road: a star each", int(18 * u), CREAM)
	var first := _first()
	for row in mini(LOG_ROWS, missions.size()):
		var m: Dictionary = missions[first + row]
		var r := _log_rect(row)
		var on := first + row == _pick
		draw_rect(r, Color(0.07, 0.05, 0.04, 0.9 if on else 0.7))
		draw_rect(Rect2(r.position, Vector2((8 if on else 4) * u, r.size.y)), StreetJobs.COLOR if m.has("job") else TEAL)
		_text(r.position + Vector2(20, 24) * u, m.title, int(20 * u), CREAM if on else Color(CREAM, 0.75))
		_text(r.position + Vector2(560, 24) * u, m.best, int(18 * u), Color(CREAM, 0.75))
		for i in 3:
			draw_colored_polygon(GameHud.star(r.position + Vector2(720 + i * 36, 17) * u, 13 * u), Color(0.99, 0.78, 0.25) if i < int(m.stars) else Color(0.3, 0.26, 0.22))
	var picked: Dictionary = missions[_pick]
	_text(Vector2(left, s.y * 0.5 + 275 * u), "On the street: look for the red marker on the map" if picked.has("job") else "Enter  ·  play it again (stars only, no pay)", int(18 * u), Color(0.55, 0.85, 0.8))
	_text(Vector2(left + 640 * u, s.y * 0.5 + 275 * u), "Esc  ·  back", int(18 * u), CREAM)


func _friend_name() -> String:
	if online == null or online.friends.is_empty():
		return ""
	var all := online.friends.values()
	return (all[_friend % all.size()] as NetPlayer).who


func _game_name(kind: int) -> String:
	var m: GroundMatch = online.games.matches[kind]
	return m.title + ("  ·  on now, join" if m.on() else "")


static var window_set := false     ## done once, when the program starts


static func apply_window(c: Node) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if c.fullscreen else DisplayServer.WINDOW_MODE_MAXIMIZED)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _log:
		_log_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var n := items().size()
		match event.physical_keycode:
			KEY_ESCAPE when _games:
				_games = false
				_sel = 0
			KEY_ESCAPE: close()
			KEY_UP, KEY_W: _sel = posmod(_sel - 1, n)
			KEY_DOWN, KEY_S: _sel = posmod(_sel + 1, n)
			KEY_ENTER, KEY_SPACE, KEY_E: choose(_sel)
			_:
				var k: int = event.physical_keycode - KEY_1
				if k >= 0 and k < n:
					_sel = k
					choose(k)
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouse:
		for i in items().size():
			if _rect(i).has_point(event.position):
				_sel = i
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					choose(i)
		queue_redraw()
		get_viewport().set_input_as_handled()


func _u() -> float:
	var s := get_viewport_rect().size
	return minf(s.x / 1280.0, s.y / 720.0)


func _rect(i: int) -> Rect2:
	var u := _u()
	var s := get_viewport_rect().size
	var step := clampf(440.0 / ids().size(), 36.0, 56.0)      # Online has the most rows
	return Rect2(Vector2(s.x * 0.5 - 520 * u, s.y * 0.5 + (-110 + i * step) * u), Vector2(380, step - 6.0) * u)


func _draw() -> void:
	var u := _u()
	var s := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.03, 0.03, 0.72))
	if _log:
		_draw_log(u)
		return
	var left := s.x * 0.5 - 520 * u
	var mid := s.y * 0.5
	_text(Vector2(left, mid - 190 * u), "Bombay Tera Adda", int(48 * u), Color(0.98, 0.85, 0.45))
	_text(Vector2(left, mid - 145 * u), "Paused" if online == null else "Room %s  ·  the game goes on" % online.link.code, int(24 * u), CREAM)
	var list := items()
	for i in list.size():
		var r := _rect(i)
		draw_rect(r, Color(0.07, 0.05, 0.04, 0.85))
		draw_rect(Rect2(r.position, Vector2((8 if i == _sel else 4) * u, r.size.y)), TEAL)
		_text(r.position + Vector2(22 * u, r.size.y * 0.5 + 8 * u), list[i], int(24 * u), CREAM if i == _sel else Color(CREAM, 0.75))
	if not tasks.is_empty():
		_text(Vector2(s.x * 0.5 - 60 * u, mid + 255 * u), "Small jobs", int(18 * u), Color(0.98, 0.85, 0.45))
		for i in tasks.size():
			_text(Vector2(s.x * 0.5 + 100 * u, mid + (255 + i * 26) * u), "%s   (%d%%, ₹%d)" % [SmallTasks.text(tasks[i]), int(SmallTasks.share(tasks[i]) * 100.0), SmallTasks.PAY[int(tasks[i].level)]], int(18 * u), CREAM)
	var x := s.x * 0.5 - 60 * u
	var rows: Array = CREDITS if _credits else KEYS
	for i in rows.size():
		var y := mid + (-190 + i * 32) * u
		_text(Vector2(x, y), rows[i][0], int(18 * u), Color(0.55, 0.85, 0.8))
		_text(Vector2(x + (250 if _credits else 160) * u, y), rows[i][1], int(18 * u), CREAM)


func _text(p: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
