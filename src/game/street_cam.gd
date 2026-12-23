class_name StreetCam
extends Node
## Films the people of the running game at eye level (`--street-film=DIR`,
## best with `--new-game --story-from=a4_visarjan --fixed-fps 60`): stands Adi
## at a few places, lets the street settle, then follows one passer-by after
## another and writes every second frame as a numbered JPEG.
## `--film-places=tapri,fort_fountain`, `--film-secs=N` per place; the name of
## an area films its longest street. `--film-wide` takes two pictures down the
## footpath at each place instead, to see who is about.

const SETTLE := 3.0
const SHOT := 2.0

var game: Node
var out := ""
var places: Array = ["tapri", "fort_fountain", "colaba_causeway"]
var secs := 6.0
var wide := false
var _i := -1
var _t := 0.0
var _n := 0
var _odd := false
var _cam := Camera3D.new()
var _left := 0.0
var _kind := 1
var _who := Vector2i.ZERO
var _done := {}
var _look := Vector3.ZERO
var _off := Vector3.ZERO


func _init(g: Node) -> void:
	game = g
	name = "StreetCam"
	process_priority = 500
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--street-film="): out = a.substr(14)
		if a.begins_with("--film-places="): places = Array(a.substr(14).split(","))
		if a.begins_with("--film-secs="): secs = float(a.substr(12))
		if a == "--film-wide": wide = true
	if wide:
		secs = 3.0
	DirAccess.make_dir_recursive_absolute(out)
	_cam.fov = 45
	add_child(_cam)


func _process(delta: float) -> void:
	if game.dialogue.is_open():
		game.dialogue.advance()
	game.hud.visible = false
	_t -= delta
	if _t <= 0.0:
		_i += 1
		if _i >= places.size():
			game.quit_game(0)
			return
		_t = SETTLE + secs
		var map := MapData.get_map()
		var road := map.nearest_road(_where(places[_i]), 90.0)
		var side := 1.0 if map.walk_side_ok(road.e, 1.0) else -1.0
		road.s = clampf(road.s, 16.0, maxf(16.0, map.edge_length(road.e) - 16.0))
		game._teleport(map.walk_pos(road.e, side, road.s - 7.0, 0.9) + Vector3(0, 0.2, 0))
		return
	_cam.current = true
	if _t >= secs:
		_left = 0.0
		RenderingServer.render_loop_enabled = false
		return
	if wide:
		_stand(delta)
		return
	_follow(delta)
	_odd = not _odd
	RenderingServer.render_loop_enabled = _t < secs and _odd    # software rendering is slow
	if _t < secs and _odd:
		RenderingServer.frame_post_draw.connect(_save, CONNECT_ONE_SHOT)


static func _where(id: String) -> Vector3:
	var map := MapData.get_map()
	var best := 0.0
	var at := Vector3.ZERO
	if id in Areas.ids():
		for e in map.edge_count():
			var mid := map.edge_point(e, map.edge_length(e) * 0.5)
			if map.edge_length(e) > best and map.e_rank[e] <= 3 and map.area_id(mid.x, mid.z) == id and (Footways.ok(e, 1.0) or Footways.ok(e, -1.0)):
				best = map.edge_length(e)
				at = mid
	return at if best > 0.0 else Places.pos(id)


## Eye level at the kerb behind Adi, looking down the footpath.
func _stand(delta: float) -> void:
	var at: Vector3 = game.player.global_position
	var road := MapData.get_map().nearest_road(at, 30.0)
	var ahead: Vector3 = road.dir
	_cam.fov = 55
	_cam.global_position = Vector3(at.x, 1.9, at.z) + (road.pos - at).normalized() * 1.6 - ahead * 5.0
	_cam.look_at(_cam.global_position + ahead * 10.0 - (road.pos - at).normalized() * 1.2 + Vector3(0, -0.9, 0))
	game.player.visible = false
	var snap := int(_t / 1.5) != int((_t - delta) / 1.5)
	RenderingServer.render_loop_enabled = snap
	if snap:
		var n := [0, 0, 0]
		for i: int in game.crowd.instance_total():
			var p: Vector3 = game.crowd.walker_xf(i).origin
			if p.y > -10.0:
				var d := p.distance_to(at)
				n[0] += 1 if d < 25.0 else 0
				n[1] += 1 if d < 60.0 else 0
				n[2] += 1
		print("STREETCAM %s walkers within 25 m %d, 60 m %d, all %d" % [places[_i], n[0], n[1], n[2]])
		RenderingServer.frame_post_draw.connect(_save, CONNECT_ONE_SHOT)


## Where person `k` is: even ones from the crowd, odd ones smart NPCs.
func _person(who: Vector2i) -> Vector3:
	return game.crowd.walker_xf(who.y).origin if who.x == 0 else game.npcs.npcs[who.y].global_position


## Keep one person in shot from the road side for SHOT seconds, then the next.
func _follow(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_kind = 1 - _kind
		var at: Vector3 = game.player.global_position
		var best := 1e9
		var n: int = game.crowd.instance_total() if _kind == 0 else game.npcs.npcs.size()
		for i in n:
			var p := _person(Vector2i(_kind, i))
			var moving: bool = game.crowd._vel[i].length() > 0.5 if _kind == 0 else game.npcs.npcs[i].velocity.length() > 0.5
			var d := p.distance_to(at)
			if moving and d < best and d > 1.5 and p.y > -10.0 and not _done.has(Vector2i(_kind, i)):
				best = d
				_who = Vector2i(_kind, i)
		if best > 1e8:
			return                       # nobody of this kind is walking; try the other next time
		_done[_who] = true
		_left = SHOT
		_look = _person(_who)
		var r := MapData.get_map().nearest_road(_look, 30.0)
		var out: Vector3 = (r.pos - _look) if not r.is_empty() else Vector3.RIGHT
		out.y = 0.0
		var ahead: Vector3 = game.crowd._vel[_who.y] if _kind == 0 else game.npcs.npcs[_who.y].velocity
		_off = (out.normalized() + ahead.normalized() * (0.6 if _done.size() % 4 < 2 else 0.0)).normalized() * 4.2 + Vector3(0, 1.3, 0)
		print("STREETCAM frame %d %s %s" % [_n, "walker" if _kind == 0 else "npc", _what()])
	_look = _look.lerp(_person(_who), 1.0 - exp(-6.0 * delta))
	_cam.global_position = _look + _off
	_cam.look_at(_look + Vector3(0, 0.85, 0))


func _what() -> String:
	if _kind == 1:
		return game.npcs.npcs[_who.y].body.walk_style
	var c: Crowd = game.crowd
	return "%d %s" % [_who.y, c._styles[_who.y % c._styles.size()][0][c._walk[_who.y]]]


func _save() -> void:
	get_viewport().get_texture().get_image().save_jpg("%s/%04d.jpg" % [out, _n], 0.9)
	_n += 1
