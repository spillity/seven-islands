class_name StreetFolk
extends Node
## Everyone in the street who can be hit, however they are drawn: crowd
## walkers, smart NPCs, commuters at stops and stations, the havaldar at his
## booth, the people baked into the city's cells (stall keepers and their
## customers), the painted lane's cast, and the people of the story. Fists,
## bullets and bumpers all ask here, so nobody is left out: a new kind of
## person needs a line in near(), or to be a Humanoid, which is found anyway.
##
## Combat puts a Victim in the place of whoever is hit. Story people come to
## no harm: they fall, get up and go back to what they were doing. Children
## are never hit.

enum { WALKER, NPC, COMMUTER, BAKED, PAINTED, STORY }

const GRID := 16.0
const SCAN_EVERY := 0.5
const TALL := 1.72
const WIDE := 0.36
const PAINTED_LOOKS := {"friend": "male_thin.lad", "auntie": "female_heavy.saree", "yellow": "female.salwar"}

class One:
	var kind := WALKER
	var xf := Transform3D.IDENTITY  ## feet on the ground, model -Z forward
	var i := -1                     ## crowd walker, or number in the baked batch
	var node: Node3D                ## the Npc, Humanoid, batch or painted person
	var cop := false


var world: Node
var _rng := RandomNumberGenerator.new()
var _grid := {}                     ## Vector2i -> Array of [batch node, number, place]
var _indexed := {}                  ## batch instance id -> the grid keys it is in
var _scan_t := 0.0


func setup(w: Node) -> void:
	world = w
	name = "StreetFolk"
	_rng.seed = 311


func _physics_process(delta: float) -> void:
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_EVERY
		_scan()


# ------------------------------------------------------------------ who is there

## Everyone standing within `r` metres of `p`.
func near(p: Vector3, r: float) -> Array[One]:
	var out: Array[One] = []
	var r2 := r * r
	if world.crowd:
		for i: int in world.crowd.near(p, r):
			if not is_kid(Wardrobe.of(world.crowd.body_of(i))[world.crowd._outfit[i]].id):
				out.append(_one(WALKER, world.crowd.walker_xf(i), null, i))
	for npc: Npc in world.npcs.npcs:
		if npc.visible and npc.global_position.distance_squared_to(p) < r2 and not is_kid(npc.body.outfit_worn.get("job", "")):
			out.append(_one(NPC, npc.global_transform, npc))
	out.append_array(others(p, r))
	return out


## The same without crowd walkers and smart NPCs, who have ways of their own
## to be shot at and to step aside.
func others(p: Vector3, r: float) -> Array[One]:
	var out: Array[One] = []
	var r2 := r * r
	for x in range(floori((p.x - r) / GRID), floori((p.x + r) / GRID) + 1):
		for z in range(floori((p.z - r) / GRID), floori((p.z + r) / GRID) + 1):
			for f: Array in _grid.get(Vector2i(x, z), []):
				if (f[2] as Vector3).distance_squared_to(p) < r2 and is_instance_valid(f[0]):
					var batch: MeshInstance3D = f[0]
					if batch.is_visible_in_tree():
						out.append(_one(BAKED, _baked_xf(batch, f[1]), batch, f[1]))
	if world.cutscene and world.cutscene.active:
		return out                  # nobody hits the actors
	for n: Node in get_tree().get_nodes_in_group("painted_people"):
		var who := n as Node3D
		if who.global_position.distance_squared_to(p) < r2 and who.is_visible_in_tree():
			out.append(_one(PAINTED, who.global_transform, who))
	for n: Node in get_tree().get_nodes_in_group("humanoids"):
		var h := n as Humanoid
		if h.global_position.distance_squared_to(p) > r2 or not _loose(h):
			continue
		var one := _one(STORY, h.global_transform, h)
		if h.get_parent() is TransitPeople:
			one.kind = COMMUTER
		elif h.get_parent() is PoliceBooths:
			one.cop = true
		out.append(one)
	return out


## A Humanoid on his own two feet: not Adi, not somebody with a body of his
## own (a Victim, an Npc) and not somebody sitting in or on a vehicle.
func _loose(h: Humanoid) -> bool:
	if not h.is_visible_in_tree() or not h.skeleton.visible or h.get_viewport() != get_viewport():
		return false
	if h.get_state() in ["ride", "drive"] or is_kid(h.outfit_worn.get("job", "")):
		return false
	var n := h.get_parent()
	while n != null and n != world:
		if n is PhysicsBody3D:
			return false
		n = n.get_parent()
	return true


## The first person but a crowd walker (Crowd.hit_test) that a straight line
## meets, as {one, t, pos}, or {}.
func along(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var best := {}
	var best_t := reach
	var flat := Vector2(dir.x, dir.z)
	var fl := flat.length()
	if fl < 1e-4:
		return best
	var them := others(from + dir * reach * 0.5, reach * 0.5 + 2.0)
	for npc: Npc in world.npcs.npcs:       # one just put down here has no body in the physics yet
		if npc.visible and not is_kid(npc.body.outfit_worn.get("job", "")):
			them.append(_one(NPC, npc.global_transform, npc))
	for one in them:
		var rel := Vector2(one.xf.origin.x - from.x, one.xf.origin.z - from.z)
		var by := rel.dot(flat / fl)
		var off := (rel - flat / fl * by).length()
		if by < 0.0 or off > WIDE:
			continue
		var t := (by - sqrt(WIDE * WIDE - off * off)) / fl
		var y := from.y + dir.y * t - one.xf.origin.y
		if t < best_t and y > 0.0 and y < TALL:
			best_t = t
			best = {"one": one, "t": t, "pos": from + dir * t}
	return best


static func is_kid(job: String) -> bool:
	return job.begins_with("school") or job.begins_with("kid")


func _one(kind: int, xf: Transform3D, node: Node3D, i := -1) -> One:
	var o := One.new()
	o.kind = kind
	o.xf = xf
	o.node = node
	o.i = i
	return o


# ------------------------------------------------------------------ hit

## What they have on, for the body that takes their place.
func outfit(o: One) -> Dictionary:
	match o.kind:
		WALKER:
			return world.crowd.outfit_of(o.i)
		NPC:
			return (o.node as Npc).body.outfit_worn
		BAKED:
			var f: Array = o.node.get_meta("folk")[o.i]
			var look: String = StreetPeople.KINDS[f[0]][0]
			var d := _dress(look if "." in look else "male.local")
			d["cols"][1] = f[2]
			d["cols"][2] = f[3]
			return d
		PAINTED:
			return _dress(PAINTED_LOOKS.get(o.node.get_meta("who", ""), "male.local"))
	return (o.node as Humanoid).outfit_worn


func _dress(look: String) -> Dictionary:
	return Wardrobe.dressed(look.get_slice(".", 0), look.get_slice(".", 1), _rng)


## Takes them out of the street, now that `v` stands in their place.
func take(o: One, v: Victim) -> void:
	match o.kind:
		WALKER:
			world.crowd.remove_walker(o.i)
		NPC:
			world.npcs.retire_npc(o.node)
		COMMUTER:
			(o.node.get_parent() as TransitPeople).leave_for_good(o.node as Humanoid)
		BAKED:
			_rub_out(o.node as MeshInstance3D, o.i)
		PAINTED:
			o.node.visible = false
		STORY:
			v.stand_in_for(o.node as Humanoid)


# ------------------------------------------------------------------ baked people

func _scan() -> void:
	var live := {}
	for n: Node in get_tree().get_nodes_in_group("street_batches"):
		var id := n.get_instance_id()
		live[id] = true
		if _indexed.has(id):
			continue
		var keys := {}
		var folk: Array = n.get_meta("folk", [])
		for i in folk.size():
			if folk[i][5] < 0:
				continue            # already gone
			var at := _baked_xf(n as Node3D, i).origin
			var k := Vector2i(floori(at.x / GRID), floori(at.z / GRID))
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append([n, i, at])
			keys[k] = true
		_indexed[id] = keys
	for id: int in _indexed.keys():
		if live.has(id):
			continue
		for k: Vector2i in _indexed[id]:
			var left: Array = _grid.get(k, []).filter(func(f: Array) -> bool: return is_instance_valid(f[0]) and live.has(f[0].get_instance_id()))
			if left.is_empty():
				_grid.erase(k)
			else:
				_grid[k] = left
		_indexed.erase(id)


func _baked_xf(batch: Node3D, i: int) -> Transform3D:
	return batch.global_transform * (batch.get_meta("folk")[i][1] as Transform3D)


## One person out of a merged mesh: all their corners go to one point. The
## street has them back when the cell is next loaded.
func _rub_out(batch: MeshInstance3D, i: int) -> void:
	var f: Array = batch.get_meta("folk")[i]
	var gone := PackedVector3Array()
	gone.resize(f[5])
	gone.fill((f[1] as Transform3D).origin)
	(batch.mesh as ArrayMesh).surface_update_vertex_region(0, f[4] * 12, gone.to_byte_array())
	f[5] = -1
	var at := _baked_xf(batch, i).origin
	var k := Vector2i(floori(at.x / GRID), floori(at.z / GRID))
	_grid[k] = _grid.get(k, []).filter(func(g: Array) -> bool: return g[0] != batch or g[1] != i)
