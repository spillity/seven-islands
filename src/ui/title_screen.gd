class_name TitleScreen
extends Control
## The first screen: Story or Online. Online asks for a name, who to look like
## and which room, gets into the room, and only then loads the city.
##
## Command line: `--online-host[=port]` opens a room here and goes in,
## `--online-join=ADDRESS-OR-CODE` goes into one, with `--name=` and `--look=`.
## Any other option that the game itself understands (bots, --new-game...) skips
## this screen, so scripts that start the game keep working.

const GAME := "res://scenes/game.tscn"
const PICTURE := "res://art/ui/title.jpg"
const CREAM := GameHud.CREAM
const TEAL := GameHud.TEAL
const GOLD := Color(0.98, 0.85, 0.45)
const LEFT := 90.0                 ## design units, 1280 x 720
## Options that say how to show the game, not what to run.
const STAY := ["--fps-log", "--quality", "--tier", "--render-scale", "--touch", "--net-lag", "--name", "--look", "--shadow-distance"]

static var news := ""              ## why the last room ended, shown once

var cfg: Node
var _page := "main"                ## "main", "online" or "wait"
var _sel := 0
var _said := ""                    ## a line at the bottom: what went wrong
var _link: NetLink
var _name: LineEdit
var _room: LineEdit
var _font: Font
var _picture: Texture2D
var _view: SubViewport             ## whoever is chosen, for a look
var _doll: Humanoid
var _turn := 0.0
var _from_script := false          ## started with --online-...: nobody is there to read an error


func _ready() -> void:
	name = "Title"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	cfg = get_node("/root/Config")
	var args := OS.get_cmdline_user_args()
	var host := option(args, "--online-host")
	var join := option(args, "--online-join")
	if host == "-" and join == "-" and straight_in(args, cfg.scenario):
		_go()
		return
	_font = UiFonts.main()
	_said = news
	news = ""
	if ResourceLoader.exists(PICTURE):
		_picture = load(PICTURE)
	get_viewport().size_changed.connect(_lay_out)
	cfg.player_name = NetPack.clean_name(option(args, "--name")) if option(args, "--name") != "-" else cfg.player_name
	cfg.player_look = int(option(args, "--look")) if option(args, "--look") != "-" else cfg.player_look
	_make_fields()
	if DisplayServer.get_name() != "headless":
		if cfg.quality != "" and not PauseMenu.window_set and not OS.has_feature("web") and host == "-" and join == "-":
			PauseMenu.window_set = true
			PauseMenu.apply_window(cfg)
		_make_doll()
		get_node("/root/Audio").music("title_theme", 0.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_turn_to("main")
	var sent := code_in(str(JavaScriptBridge.eval("window.location.search"))) if OS.has_feature("web") else ""
	if sent != "" and not get_tree().has_meta("sent_to_room"):
		get_tree().set_meta("sent_to_room", true)
		_turn_to("online")
		_room.text = sent
	# only once: coming back from a room must not go straight in again
	if (host != "-" or join != "-") and not get_tree().has_meta("scripted"):
		get_tree().set_meta("scripted", true)
		_from_script = true
		await get_tree().process_frame     # the root is still taking this screen in
		if host != "-":
			host_here(int(host) if host != "" else RoomServer.PORT)
		else:
			go_in(join)


## The value of `--key=value`, "" for a bare `--key`, "-" when it isn't there.
static func option(args: PackedStringArray, key: String) -> String:
	for a in args:
		if a == key:
			return ""
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return "-"


## The room in a link a friend sent, https://...?room=QWERT, or "".
static func code_in(query: String) -> String:
	for part in query.trim_prefix("?").split("&"):
		if part.begins_with("room=") and NetLink.is_code(part.substr(5)):
			return part.substr(5).to_upper()
	return ""


static func straight_in(args: PackedStringArray, scenario := 0) -> bool:
	return scenario > 0 or Array(args).any(func(a: String) -> bool: return not STAY.has(a.get_slice("=", 0)))


# ------------------------------------------------------------------ going in

func _go() -> void:
	get_tree().change_scene_to_file.call_deferred(GAME)


## Shows "Loading" before the long wait, not after it.
func _load_city() -> void:
	_turn_to("wait")
	_said = "Loading the city..."
	queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	_go()


func _new_link() -> NetLink:
	_drop_link()
	_link = NetLink.new()
	get_tree().root.add_child(_link)
	_link.joined.connect(_on_in)
	_link.refused.connect(_on_refused)
	return _link


func _drop_link() -> void:
	if _link != null and is_instance_valid(_link):
		_link.joined.disconnect(_on_in)
		_link.refused.disconnect(_on_refused)
		_link.leave()
	_link = null


## A room on this computer, for friends on the same network.
func host_here(port := RoomServer.PORT) -> void:
	var s := RoomServer.new()
	get_tree().root.add_child(s)
	if not s.open(port):
		s.queue_free()
		_on_refused("Could not open a room here. Is one open already?")
		return
	_new_link()
	_link.server = s
	_link.code = RoomServer.address() if port == RoomServer.PORT else "%s:%d" % [RoomServer.address(), port]
	_knock("ws://127.0.0.1:%d" % port, "Opening the room...")


## A new room on the internet.
func open_room() -> void:
	go_in(NetLink.new_code())


func go_in(typed: String) -> void:
	var to := NetLink.url_for(typed)
	if to == "":
		_on_refused("Type the room code or address your friend gave you." if NetServer.ROOMS != "" \
				else "Type the address your friend's screen shows, like 192.168.1.20.")
		return
	_new_link()
	_link.code = typed.strip_edges().to_upper()
	_knock(to, "Knocking...")


func _knock(url: String, say: String) -> void:
	cfg.player_name = NetPack.clean_name(_name.text)
	cfg.save_settings()
	_turn_to("wait")
	_said = say
	_link.join(url, cfg.player_name, cfg.player_look)


func _on_in() -> void:
	_link.joined.disconnect(_on_in)
	_link.refused.disconnect(_on_refused)
	NetLink.current = _link
	_load_city()


func _on_refused(why: String) -> void:
	_drop_link()
	if _from_script and DisplayServer.get_name() == "headless":
		print("[online] refused: ", why)
		get_tree().quit(3)
	_turn_to("online")
	_said = why


# ------------------------------------------------------------------ the page

func ids() -> Array[String]:
	var web := OS.has_feature("web")
	var out: Array[String] = []
	match _page:
		"main":
			out.append_array(["story", "online"] if web else ["story", "online", "quit"])
		"online":
			out.append_array(["name", "look"])
			if NetServer.ROOMS != "":
				out.append("open")
			if not web:              # a browser cannot take calls
				out.append("host")
			out.append_array(["room", "join", "back"])
		"wait":
			if _link != null and NetLink.current == null:
				out.append("back")
	return out


func label(id: String) -> String:
	return {"story": "Story", "online": "Online with friends", "quit": "Quit", "open": "Open a new room",
		"host": "Open a room on this Wi-Fi", "join": "Join that room", "back": "Back",
		"look": "<   %s   >" % Online.LOOKS[posmod(cfg.player_look, Online.LOOKS.size())]}.get(id, "")


func choose(id: String, back := false) -> void:
	_said = ""
	match id:
		"story":
			_load_city()
		"online": _turn_to("online")
		"quit": get_tree().quit()
		"look":
			cfg.player_look = posmod(cfg.player_look + (-1 if back else 1), Online.LOOKS.size())
			_dress()
		"open": open_room()
		"host": host_here()
		"join": go_in(_room.text)
		"back":
			_drop_link()
			_turn_to("online" if _page == "wait" else "main")
	queue_redraw()


func _turn_to(page: String) -> void:
	_page = page
	_sel = 0
	for e: LineEdit in [_name, _room]:
		e.visible = page == "online"
		e.release_focus()
	_lay_out()


func _make_fields() -> void:
	_name = _field("Your name", 16)
	_name.text = cfg.player_name
	_room = _field("Room code" if OS.has_feature("web") else "Room code or address" if NetServer.ROOMS != "" else "Friend's address", 60)
	_room.text_submitted.connect(func(t: String) -> void: go_in(t))
	_name.text_submitted.connect(func(_t: String) -> void: _name.release_focus())


func _field(hint: String, most: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.max_length = most
	e.add_theme_font_override("font", _font)
	e.add_theme_color_override("font_color", CREAM)
	e.add_theme_color_override("font_placeholder_color", Color(CREAM, 0.45))
	for st: String in ["normal", "focus"]:
		var b := StyleBoxFlat.new()
		b.bg_color = Color(0.07, 0.05, 0.04, 0.85)
		b.border_color = TEAL if st == "focus" else Color(CREAM, 0.35)
		b.set_border_width_all(2)
		b.content_margin_left = 16
		e.add_theme_stylebox_override(st, b)
	add_child(e)
	return e


func _u() -> float:
	var s := get_viewport_rect().size
	return minf(s.x / 1280.0, s.y / 720.0)


func _rect(i: int) -> Rect2:
	var u := _u()
	var top := get_viewport_rect().size.y * 0.5 + (-40.0 if _page != "online" else -150.0) * u
	return Rect2(Vector2(LEFT * u, top + i * 62 * u), Vector2(400, 50) * u)


func _lay_out() -> void:
	var list := ids()
	for i in list.size():
		var e: LineEdit = {"name": _name, "room": _room}.get(list[i])
		if e != null:
			e.position = _rect(i).position
			e.size = _rect(i).size
			e.add_theme_font_size_override("font_size", int(22 * _u()))
	queue_redraw()


# ------------------------------------------------------------------ the figure

func _make_doll() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(560, 900)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.68, 0.72)
	env.environment.ambient_light_energy = 1.3
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 40, 0)
	sun.light_color = Color(1.0, 0.86, 0.66)
	sun.light_energy = 1.9
	_view.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.position = Vector3(0, 1.0, 4.5)
	_view.add_child(cam)
	_dress()


func _dress() -> void:
	if _view == null:
		return
	if _doll:
		_doll.queue_free()
	_doll = Humanoid.create(0, Online.outfit(cfg.player_look))
	_doll.rotation.y = PI - 0.35
	_view.add_child(_doll)


func _process(delta: float) -> void:
	if _doll != null:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _page == "online" else SubViewport.UPDATE_DISABLED
		_turn += delta
		_doll.rotation.y = PI - 0.35 + sin(_turn * 0.6) * 0.5
	if _page == "online":
		queue_redraw()


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if _name == null:
		return
	var list := ids()
	if event is InputEventKey and event.pressed and not event.echo:
		var typing := _name.has_focus() or _room.has_focus()
		if event.physical_keycode == KEY_ESCAPE and list.has("back"):
			choose("back")
		elif typing or list.is_empty():
			return
		else:
			match event.physical_keycode:
				KEY_UP, KEY_W: _sel = posmod(_sel - 1, list.size())
				KEY_DOWN, KEY_S: _sel = posmod(_sel + 1, list.size())
				KEY_LEFT, KEY_RIGHT:
					if list[_sel] == "look":
						choose("look", event.physical_keycode == KEY_LEFT)
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					match list[_sel]:
						"name": _name.grab_focus()
						"room": _room.grab_focus()
						_: choose(list[_sel])
				_: return
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	var at := Vector2.INF
	var pressed := false
	if event is InputEventMouse:
		at = event.position
		pressed = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch and event.pressed:
		at = event.position
		pressed = true
	for i in list.size():
		if not _rect(i).has_point(at):
			continue
		_sel = i
		if list[i] in ["name", "room"]:
			if pressed and event is InputEventScreenTouch:
				(_name if list[i] == "name" else _room).grab_focus()
		elif pressed:
			_name.release_focus()
			_room.release_focus()
			choose(list[i], at.x < _rect(i).get_center().x)
			get_viewport().set_input_as_handled()
		queue_redraw()
		return


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if _font == null:
		return
	var s := get_viewport_rect().size
	var u := _u()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.13, 0.07, 0.06))
	if _picture != null:
		var ps := _picture.get_size()
		var k := maxf(s.x / ps.x, s.y / ps.y)
		draw_texture_rect(_picture, Rect2((s - ps * k) * 0.5, ps * k), false)
	# dark under the words, clear on the right
	var shade := Color(0.06, 0.03, 0.03, 0.86)
	var w := s.x * 0.62
	draw_polygon([Vector2.ZERO, Vector2(w, 0), Vector2(w, s.y), Vector2(0, s.y)], [shade, Color(shade, 0), Color(shade, 0), shade])
	var top := s.y * 0.5 - (150 if _page != "online" else 235) * u
	_text(Vector2(LEFT * u, top), "Bombay Tera Adda", int((64 if _page != "online" else 48) * u), GOLD)
	if _page == "online":
		_text(Vector2(LEFT * u, top + 40 * u), "Up to %d of you, the whole city, no police." % RoomServer.MOST, int(20 * u), CREAM)
		if _view != null:
			var h := s.y * 0.86
			draw_texture_rect(_view.get_texture(), Rect2(Vector2(s.x * 0.70 - h * 0.31, s.y * 0.1), Vector2(h * 560.0 / 900.0, h)), false)
	var list := ids()
	for i in list.size():
		if list[i] in ["name", "room"]:
			continue
		var r := _rect(i)
		draw_rect(r, Color(0.07, 0.05, 0.04, 0.85))
		draw_rect(Rect2(r.position, Vector2((8 if i == _sel else 4) * u, r.size.y)), TEAL)
		_text(r.position + Vector2(22, 34) * u, label(list[i]), int(24 * u), CREAM if i == _sel else Color(CREAM, 0.75))
	if _said != "":
		var y := _rect(list.size()).position.y + 34 * u if _page != "wait" else s.y * 0.5 + 60 * u
		_text(Vector2(LEFT * u, y), _said, int(22 * u), Color(1.0, 0.72, 0.4) if _page != "wait" else CREAM)


func _text(p: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
