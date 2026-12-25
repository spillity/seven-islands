class_name NpcManager
extends Node3D
## Keeps `count` smart NPCs within RADIUS of the player. NPCs that fall too
## far behind are moved to a free footpath spot ahead, never freed, so the
## benchmark has no allocation churn.

const RADIUS := 60.0
const RESPAWN_MIN := 25.0
const WALKING := 5               ## one in this many is on their way somewhere, the rest stand about

var count := 20
var npcs: Array[Npc] = []
var _rng := RandomNumberGenerator.new()
var use_map := false
var month := 12
var hour := 18.5
var view := Vector3.ZERO         ## where the camera looks, flat
var _arriving := 10.0            ## seconds left to fill a street Adi has just been put in
var _was := Vector3.ZERO         ## focus last tick
var limit := 9999                ## Online shares the street between friends: only this many are mine
signal jostled(pos: Vector3)
signal fell(npc: Npc)            ## about to be replaced by a body that can be hurt


func setup(n: int, seed_value: int, focus: Vector3, on_map := false, open_month := 12) -> void:
	use_map = on_map
	month = open_month
	name = "Npcs"
	count = n
	_rng.seed = seed_value
	for i in n:
		var npc := Npc.new()
		npc.setup(i, seed_value + i * 31)
		add_child(npc)
		npcs.append(npc)
		npc.month = open_month
		npc.settled = on_map and i % WALKING != 0
		npc.jostled.connect(jostled.emit)
		_respawn(npc, focus, 4.0, true)


## Move someone to a new place: when `anywhere` (nobody is watching yet) any
## footpath will do, else out of Adi's sight or indoors, to walk out of a shop.
func _respawn(npc: Npc, focus: Vector3, min_r: float, anywhere := false) -> void:
	if use_map:
		var map := MapData.get_map()
		if npc.settled:
			var fits := func(p: Vector3) -> bool:
				var d := p - focus
				d.y = 0.0
				return d.length() >= min_r and (anywhere or (view != Vector3.ZERO and d.dot(view) < 0.3 * d.length()))
			var got := Footways.stand_near(focus, RADIUS - 5.0, _rng, month, fits)
			if not got.is_empty():
				npc.place_standing(got[0], got[1], got[2])
				_suit(npc, map)
			else:
				npc.wait()
			return
		var last := []
		for attempt in 8:
			var pick := Footways.pick_near(focus, RADIUS - 5.0, _rng, month)
			if pick.is_empty():
				continue
			var s: float = pick[2]
			var d := map.walk_pos(pick[0], pick[1], s, 0.0) - focus
			d.y = 0.0
			if d.length() >= min_r and (anywhere or (view != Vector3.ZERO and d.dot(view) < 0.3 * d.length())):
				npc.place_on_edge(pick[0], pick[1], s)
				_suit(npc, map)
				return
			var doors := Footways.spots(pick[0], pick[1]).filter(func(x: Footways.Spot) -> bool:
				return x.kind == "door" and x.users < 2 and x.pos.distance_squared_to(focus) > 100.0)
			if not doors.is_empty():
				npc.place_in_shop(pick[0], pick[1], doors[_rng.randi() % doors.size()])
				_suit(npc, map)
				return
			last = [pick[0], pick[1], s, d.length()]
		if not last.is_empty() and (anywhere or last[3] > 45.0):
			npc.place_on_edge(last[0], last[1], last[2])
			_suit(npc, map)
		return
	for attempt in 12:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(min_r, RADIUS - 5.0)
		var p := focus + Vector3(cos(ang), 0, sin(ang)) * r
		if not CityLayout.in_world(p, -12.0) or not MapLayout.is_land(MapLayout.lot_kind_at(p)):
			continue
		var lot := CityLayout.lot_min_of(p)
		var u := CityLayout.lot_loop_u(lot, p)
		if CityLayout.lot_loop_point(lot, u).distance_to(focus) >= min_r or attempt == 11:
			npc.place_on_lot(lot, u)
			return


func _suit(npc: Npc, map: MapData) -> void:
	var p := map.walk_pos(npc.edge, npc.wside, npc.ws, 0.0)
	npc.suit(map.area_id(p.x, p.z), hour)


## Combat promoted this NPC to a Victim in its place: move it out of sight.
func retire_npc(npc: Npc) -> void:
	fell.emit(npc)
	var was := npc.global_position
	_respawn(npc, was, RESPAWN_MIN + 15.0)
	if npc.global_position.distance_squared_to(was) < 1.0:
		_respawn(npc, was, RESPAWN_MIN, true)       # nowhere hidden: anywhere but here


var solids: Array = []               ## vehicles nobody may stand in, see Crowd.solids


func update_npcs(delta: float, focus: Vector3, threats: Array) -> void:
	var moved := focus - _was
	_was = focus
	var jumped := moved.length_squared() > 1600.0
	var adi_v := moved / maxf(delta, 0.001) if not jumped else Vector3.ZERO
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		view = -cam.global_transform.basis.z
		view.y = 0.0
		view = view.normalized()
	_arriving = 10.0 if jumped else _arriving - delta
	for npc in npcs:
		if npc.get_index() >= limit:
			if not npc.waiting:
				npc.wait()
			continue
		if npc.waiting:
			if (Engine.get_physics_frames() + npc.get_index()) % 12 == 0:
				var fill := _arriving > 0.0 and not Footways.reading(focus)
				_respawn(npc, focus, 4.0 if fill else RESPAWN_MIN, fill)
			continue
		var d := npc.global_position.distance_to(focus)
		if d > RADIUS + 10.0:
			_respawn(npc, focus, 6.0 if jumped else RESPAWN_MIN, jumped)
			continue
		for t in threats:
			var tp: Vector3 = t.pos
			var tv: Vector3 = t.vel
			var rel := npc.global_position - tp
			var r: float = t.radius
			if rel.length() < r:
				var ahead := tv.length() < 0.5 or rel.dot(tv) > 0.0
				if ahead:
					npc.threaten(tp, tv)
		npc.tick(delta)
		if not solids.is_empty():
			npc.global_position = Crowd.out_of(npc.global_position, solids)
		if npc.get_index() % 2 == 0 or npc.global_position.distance_squared_to(focus) < 1.0:   # half the street is curious
			npc.notice(focus, adi_v)
