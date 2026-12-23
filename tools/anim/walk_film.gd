extends SceneTree
## Movement review film: people walk past a camera in the game's own light, on
## a plain pavement. Writes numbered JPEGs (join them with ffmpeg).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##     -s res://tools/anim/walk_film.gd -- --out=/tmp/film --shot=lineup [--secs=6]
## Shots: lineup (named styles side by side), crowd (the real Crowd walking a
## block), street (Adi walking down a real street among the crowd and the smart
## NPCs), corner (a fixed camera on a street corner),
## shops, shops2 (a fixed camera across from, and beside, the busiest shop fronts nearby), adi (Adi standing, walking, running, turning and stopping).

const FPS := 30
var _out := "/tmp/film"
var _shot := "lineup"
var _secs := 6.0
var _n := -8
var _root: Node3D
var _cam: Camera3D
var _walkers: Array = []
var _crowd: Crowd
var _player: Player
var _npcs: NpcManager
var _path := Vector3.ZERO       ## unit direction Adi walks in "street"
var _edge := -1
var _s := 0.0


class Cfg:
	extends Node
	var shadow_distance := 40.0
	var shadow_splits := 2
	var fog_begin := 120.0
	var far_plane := 250.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): _out = a.substr(6)
		if a.begins_with("--shot="): _shot = a.substr(7)
		if a.begins_with("--secs="): _secs = float(a.substr(7))
	DirAccess.make_dir_recursive_absolute(_out)
	_build.call_deferred()


func _build() -> void:
	_root = Node3D.new()
	get_root().add_child(_root)
	var cfg := Cfg.new()
	_root.add_child(cfg)
	Lighting.golden_hour(_root, cfg)
	if _shot in ["street", "corner", "shops", "shops2"]:
		_street()
		return
	var o := Vector3(500, 0, 500) if _shot == "crowd" else Vector3.ZERO
	var g := MeshBuilder.new()
	g.tile("paving", Vector2(2, 2))
	g.quad(o.x - 120, o.z - 120, o.x + 120, o.z + 120, 0.0, Palette.FOOTPATH)
	var gm := MeshInstance3D.new()
	gm.mesh = g.build(WorldMaterials.world())
	_root.add_child(gm)
	_cam = Camera3D.new()
	_cam.fov = 36
	_root.add_child(_cam)
	_cam.current = true
	match _shot:
		"lineup":
			var rows := [["male", "office"], ["male_heavy", "heavy"], ["female", "w_easy"], ["male_old", "old_stick"], ["male_thin", "slouch"],
				["male_strong", "headload"], ["female", "w_phone"], ["male", "swagger"], ["female_old", "old_w_waddle"], ["male_thin", "bouncy"]]
			for i in rows.size():
				var rng := RandomNumberGenerator.new()
				rng.seed = 40 + i
				var spec := Humanoid.street_outfit(i, rng)
				var fem: bool = str(rows[i][0]).begins_with("female")
				spec.merge({"body": rows[i][0], "walk": rows[i][1], "prop": Gait.style(rows[i][1]).prop, "backpack": false, "tote": false,
					"kurta": fem, "hem": 0.5, "face": "face_f" if fem else "face_m", "cap": false, "bun": fem, "braid": false}, true)
				var h := Humanoid.create(0, spec)
				h.set_shadows(true)
				_root.add_child(h)
				h.position = Vector3(-4.6 + i * 1.02, 0, -4.0 - 0.5 * (i % 2))
				h.rotation.y = PI
				_walkers.append(h)
			_cam.position = Vector3(2.4, 1.6, 6.4)
			_cam.look_at(Vector3(0, 0.8, -1.5))
		"crowd":
			_crowd = Crowd.new()
			_root.add_child(_crowd)
			_crowd.setup(150, 5, o)
			for i in 150:
				_crowd._lot[i] = CityLayout.lot_min_of(o)
				_crowd._u[i] = fposmod(0.02 + i * 0.0011, 1.0)
				_crowd._fresh[i] = 1
			var p := CityLayout.lot_loop_point(CityLayout.lot_min_of(o), 0.09)
			var q := CityLayout.lot_loop_point(CityLayout.lot_min_of(o), 0.12)
			_cam.position = p + Vector3(0, 1.75, 0)
			_cam.look_at(q + Vector3(0, 0.4, 0))
			_crowd.set_meta("focus", p)
		"adi":
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = WorldBoundaryShape3D.new()
			body.add_child(cs)
			_root.add_child(body)
			_player = Player.new()
			_root.add_child(_player)
			_cam.fov = 42


func _street() -> void:
	var map := MapData.get_map()
	for e in map.edge_count():
		if map.edge_length(e) > 110.0 and map.e_rank[e] in [2, 3] and map.walk_side_ok(e, 1.0) and map.walk_side_ok(e, -1.0) \
				and StreetKit.for_edge(map, e).district == "girgaon":
			_edge = e
			break
	_s = 25.0
	var at := map.walk_pos(_edge, 1.0, _s, 0.5)
	var c := Vector2i(int(at.x / MapData.CELL), int(at.z / MapData.CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := c + Vector2i(dx, dz)
			if b.x < 0 or b.y < 0 or b.x >= map.cells().x or b.y >= map.cells().y:
				continue
			var n := CityCell.generate(b, 71995)
			n.position = CityCell.origin(b)
			_root.add_child(n)
			Footways._cells[b] = true
			Footways._queue.append_array(n.get_meta("errands"))
	_crowd = Crowd.new()
	_root.add_child(_crowd)
	_crowd.setup(150, 777, at, true, 6)
	for n in 60:
		Footways.prepare(at, 40)
	# a busy evening: bring half the crowd onto this street
	for i in range(0, 150, 3 if _shot == "corner" else 5):
		_crowd._e[i] = _edge
		_crowd._ws[i] = 1.0 if i % 6 < 4 else -1.0
		_crowd._s[i] = 5.0 + fposmod(i * 13.7, 62.0)
		_crowd._keep_left(i)
	for n in 900:                      # half a minute for them to get busy
		_crowd.update_crowd(1.0 / FPS, at)
	_crowd.set_meta("focus", at)
	_npcs = NpcManager.new()
	_root.add_child(_npcs)
	_npcs.setup(20, 1234, at, true, 6)
	_cam = Camera3D.new()
	_cam.fov = 50
	_root.add_child(_cam)
	_cam.current = true
	if _shot == "corner":
		var from := map.walk_pos(_edge, 1.0, 30.0, 1.1)
		_cam.position = from + Vector3(0, 1.8, 0)
		_cam.look_at(map.walk_pos(_edge, 1.0, 48.0, -0.7) + Vector3(0, 0.6, 0))
		return
	if _shot.begins_with("shops"):
		var best := 0
		var mid := 20.0
		var sd := 1.0
		for side: float in [-1.0, 1.0]:
			for s in range(20, int(map.edge_length(_edge)) - 20, 4):
				var busy := 0
				for i in 150:
					if _crowd._e[i] == _edge and _crowd._ws[i] == side and absf(_crowd._s[i] - s) < 9.0:
						busy += 3 if _crowd._job[i] == Crowd.Job.DO else 1
				if busy > best:
					best = busy
					mid = s
					sd = side
		var eye := map.walk_pos(_edge, -sd, mid - 3.0, -0.9) if _shot == "shops" else map.walk_pos(_edge, sd, mid - 9.0, -3.4)
		_cam.position = eye + Vector3(0, 1.9, 0)
		_cam.look_at(map.walk_pos(_edge, sd, mid + (1.0 if _shot == "shops" else 2.0), 0.4) + Vector3(0, 0.9, 0))
		_cam.fov = 34 if _shot == "shops" else 40
		return
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	body.position.y = at.y
	_root.add_child(body)
	_player = Player.new()
	_root.add_child(_player)
	_player.global_position = at + Vector3(0, 0.05, 0)


## Adi's script: [until second, move, sprint].
const ACT := [[1.0, Vector2.ZERO, false], [3.0, Vector2(1, 0), false], [4.0, Vector2.ZERO, false], [5.6, Vector2(-0.6, 0.25), false],
	[7.6, Vector2(-1, 0), true], [9.4, Vector2(1, 0), true], [10.4, Vector2.ZERO, false], [12.0, Vector2(0.2, -0.8), false], [13.5, Vector2.ZERO, false]]


func _process(_d: float) -> bool:
	if _cam == null:
		return false
	_n += 1
	var dt := 1.0 / FPS
	var t := maxf(_n, 0) * dt
	for h: Humanoid in _walkers:
		h.set_speed(h.walk_pace())
		h.position.z += h.walk_pace() * dt
	if _npcs:
		_npcs.update_npcs(dt, _crowd.get_meta("focus"), [])
	if _player and _edge >= 0:
		_film_adi_street(t)
	elif _player:
		_film_adi(t)
	if _crowd:
		_crowd.update_crowd(dt, _crowd.get_meta("focus"))
	if _n >= 1:
		get_root().get_texture().get_image().save_jpg("%s/%04d.jpg" % [_out, _n - 1], 0.92)
	return _n >= int(_secs * FPS)


func _film_adi(t: float) -> void:
	for a in ACT:
		if t <= a[0]:
			_player.input.move = a[1]
			_player.input.sprint = a[2]
			break
	var at := _player.global_position
	_cam.position = _cam.position.lerp(at + Vector3(0.6, 1.4, 3.6), 1.0 if _n < 2 else 0.12)
	_cam.look_at(at.lerp(_cam.position - Vector3(0.6, 1.4, 3.6), 0.5) + Vector3(0, 0.85, 0))


## Down the footpath: stand, walk, run a little, walk, stop.
func _film_adi_street(t: float) -> void:
	var map := MapData.get_map()
	var at := _player.global_position
	var fr := map.edge_frame(_edge, _s)
	var along := Vector3(fr[1].x, 0, fr[1].y)
	_s = 25.0 + (at - map.walk_pos(_edge, 1.0, 25.0, 0.5)).dot(along)
	var to := map.walk_pos(_edge, 1.0, _s + 3.0, 0.5) - at
	_player.camera_yaw = atan2(-to.x, -to.z)
	var amount := 0.0 if t < 0.8 or t > _secs - 1.6 else 0.62
	_player.input.sprint = t > _secs * 0.5 and t < _secs * 0.5 + 2.0
	_player.input.move = Vector2(0, 1.0 if _player.input.sprint else amount)
	_crowd.set_meta("focus", at)
	var right := along.cross(Vector3.UP)
	var want := at - along * 2.9 + right * 0.55 + Vector3(0, 1.7, 0)
	_cam.position = want if _n < 2 else _cam.position.lerp(want, 0.2)
	_cam.look_at(at + along * 3.0 + Vector3(0, 1.1, 0))
