class_name NpcManager
extends Node3D
## Keeps `count` smart NPCs within RADIUS of the player. NPCs that fall too
## far behind are moved to a free footpath spot ahead, never freed, so the
## benchmark has no allocation churn.

const RADIUS := 60.0
const RESPAWN_MIN := 25.0

var count := 20
var npcs: Array[Npc] = []
var _rng := RandomNumberGenerator.new()
var use_map := false
var month := 12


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
		_respawn(npc, focus, 4.0)


func _respawn(npc: Npc, focus: Vector3, min_r: float) -> void:
	if use_map:
		var map := MapData.get_map()
		for attempt in 12:
			var pick := map.random_walk_edge(focus, RADIUS - 5.0, _rng, month)
			if pick.is_empty():
				continue
			var s := _rng.randf() * map.edge_length(pick[0])
			if map.walk_pos(pick[0], pick[1], s, 0.0).distance_to(focus) >= min_r or attempt == 11:
				npc.place_on_edge(pick[0], pick[1], s)
				return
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


## Combat promoted this NPC to a Victim in its place: move it out of sight.
func retire_npc(npc: Npc) -> void:
	_respawn(npc, npc.global_position, RESPAWN_MIN + 15.0)


func update_npcs(delta: float, focus: Vector3, threats: Array) -> void:
	for npc in npcs:
		var d := npc.global_position.distance_to(focus)
		if d > RADIUS + 10.0:
			_respawn(npc, focus, RESPAWN_MIN)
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
		if npc.get_index() % 2 == 0:      # half the street is curious
			npc.notice(focus)
