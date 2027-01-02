extends Node
## Streams 200m city blocks around a focus point (autoload "BlockStreamer").
##
## Near ring: the 3x3 blocks around the focus, full detail, loaded with
## ResourceLoader.load_threaded_request and added to the tree a few child
## nodes per frame. Far ring: the next 16 blocks as one merged mesh each.
## Everything past that is fog. A browser builds only the four or so nearest
## (REACH_M) and shows the rest of the 3x3 as plain shapes.

signal block_load_started(b: Vector2i)
signal block_loaded(b: Vector2i, ms: float)
signal block_freed(b: Vector2i)

const BLOCK_DIR := "res://world/blocks"
const MAX_IN_MEMORY := 12          ## near blocks loaded + loading
const PIECES_PER_FRAME := 3        ## child nodes attached per frame while a block comes in

## "baked": threaded load of baked .scn files. "generate": build on the main
## thread from the seed (slow; editor and fallback). "stub": empty nodes, for tests.
var source := "baked"
var blocks := Vector2i(CityLayout.BLOCKS_X, CityLayout.BLOCKS_Z)
## Story month: only blocks of districts open by this month stream in.
## 12 = everything (bench and tests).
var month := 12
var world_seed := 71995
var far_enabled := true
## true: stream the real-street map (MapData + CityCell) from CELL_DIR instead
## of the grid city. The game turns it on; the bench keeps the grid.
var real_map := false
const CELL_DIR := "res://world/cells"
var _land_cache := {}

var root: Node3D                   ## parent for block nodes; set by attach()
var current_cell := Vector2i(-99, -99)

var loaded := {}                   ## Vector2i -> Node3D (in the tree, possibly still filling)
var pending := {}                  ## Vector2i -> {path, t0}
var queued: Array[Vector2i] = []   ## wanted but over the memory cap
var far_nodes := {}                ## Vector2i -> MeshInstance3D
var far_pending := {}              ## Vector2i -> path
var _filling: Array = []           ## [{b, node, parts: Array[Node], t0}]

## With no baked cells a browser builds them a few milliseconds per frame.
var sliced := OS.has_feature("web")
const SLICE_USEC := 5000           ## a frame also has the game to run
const SLICE_URGENT_USEC := 14000   ## while a street this close is still missing
const SLICE_FAST_USEC := 9000     ## while driving fast and a street ahead is missing
const FAST_LEAD_M := 60.0
const URGENT_M := 50.0             ## less than REACH_M, or every build is urgent
const SOLID_M := 45.0              ## settle() waits for the ground this far round
## A browser builds only the streets whose square comes this close (four blocks,
## not nine) and keeps them to KEEP_M; past that the plain shapes stand in.
## Street detail is not drawn much past 110 m anyway.
const REACH_M := 100.0
const KEEP_M := 140.0
const FAR_M := 260.0               ## plain shapes past this are behind the fog
## A street takes a few seconds to build, so the ones ahead are asked for as
## if Adi were already this much farther on.
const LEAD_FRAMES := 360.0         ## about 6 s of travel
const LEAD_M := 150.0
const JUMP_M := 20.0               ## a move this long in one frame is a teleport
var _lead := Vector3.ZERO
var _wanted: Array[Vector2i] = []  ## _near() as last asked for
var _far_job: CityCell.Job         ## the one plain shape being made
var _far_job_cell := Vector2i.ZERO
var _focus := Vector3.ZERO
var _job: CityCell.Job             ## the one cell being built
var _job_cell := Vector2i.ZERO
var _parked := {}                  ## Vector2i -> Job put by for a street in the way
var _far_wait: Array[Vector2i] = []  ## far meshes to make, one per frame

## Counters for tests and the bench summary.
var load_count := {}               ## Vector2i -> times loaded
var double_loads := 0
var max_resident := 0
var slowest_load_ms := 0.0
var loads_done := 0


func _ready() -> void:
	if Engine.has_singleton("Config") or has_node("/root/Config"):
		var cfg := get_node_or_null("/root/Config")
		if cfg:
			source = cfg.block_source
	if source == "baked" and not DirAccess.dir_exists_absolute(BLOCK_DIR):
		push_warning("BlockStreamer: %s missing, generating blocks on the main thread. Run tools/bake_blocks.gd." % BLOCK_DIR)
		source = "generate"


func attach(parent: Node3D) -> void:
	root = parent


## Switches to the real-street map. Bakes live in CELL_DIR; without them
## cells are generated on the main thread.
func use_real_map() -> void:
	reset()
	real_map = true
	blocks = MapData.get_map().cells()
	var cfg := get_node_or_null("/root/Config")
	source = cfg.block_source if cfg else "baked"
	if source == "baked" and not DirAccess.dir_exists_absolute(CELL_DIR):
		push_warning("BlockStreamer: %s missing, generating cells on the main thread. Run tools/bake_blocks.gd -- --cells." % CELL_DIR)
		source = "generate"
	elif source == "baked" and baked_map() != FileAccess.get_md5(MapData.MAP_JSON):
		# old cells would show last month's roads under today's traffic
		push_warning("BlockStreamer: %s was baked from another map, generating cells live. Run tools/bake_blocks.gd -- --cells." % CELL_DIR)
		source = "generate"


## Fingerprint of the map the cells in CELL_DIR were baked from ("" unknown).
static func baked_map() -> String:
	var path := CELL_DIR + "/stamp.res"
	return str(load(path).get_meta("map", "")) if ResourceLoader.exists(path) else ""


func _has_land(b: Vector2i) -> bool:
	if not _land_cache.has(b):
		_land_cache[b] = MapData.get_map().cell_land(b) > 0.0
	return _land_cache[b]


func _cell_loadable(b: Vector2i) -> bool:
	if not _has_land(b):
		return false
	var map := MapData.get_map()
	for z: float in [b.y * MapData.CELL + 1.0, (b.y + 0.5) * MapData.CELL, (b.y + 1) * MapData.CELL - 1.0]:
		if map.district_open(Vector3(0, 0, z), month):
			return true
	return false


func reset() -> void:
	_land_cache.clear()
	current_cell = Vector2i(-99, -99)
	if root == null or not is_instance_valid(root):
		# the scene that held the blocks is gone (a reload): they went with it
		root = null
		loaded.clear()
		far_nodes.clear()
	for b in loaded.keys():
		if is_instance_valid(loaded[b]):
			_free_block(b)
		else:
			loaded.erase(b)
	for b in far_nodes.keys():
		if is_instance_valid(far_nodes[b]):
			far_nodes[b].queue_free()
	far_nodes.clear()
	far_pending.clear()
	_drop_job()
	_drop_far_job()
	_far_wait.clear()
	_wanted.clear()
	_lead = Vector3.ZERO
	pending.clear()
	queued.clear()
	_filling.clear()
	load_count.clear()
	double_loads = 0
	max_resident = 0
	slowest_load_ms = 0.0
	loads_done = 0
	current_cell = Vector2i(-99, -99)


func block_path(b: Vector2i) -> String:
	return "%s/block_%s.scn" % [CELL_DIR if real_map else BLOCK_DIR, BlockCoords.block_id(b)]


func far_path(b: Vector2i) -> String:
	return "%s/far_%s.res" % [CELL_DIR if real_map else BLOCK_DIR, BlockCoords.block_id(b)]


func cell_for(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(pos.x / CityLayout.BLOCK), 0, blocks.x - 1), clampi(floori(pos.z / CityLayout.BLOCK), 0, blocks.y - 1))


## Call every frame with the player (or camera) position.
func update_focus(pos: Vector3) -> void:
	var step := pos - _focus
	step.y = 0.0
	if not step.is_finite() or step.length() > JUMP_M:
		_lead = Vector3.ZERO
	else:
		_lead = _lead.lerp((step * LEAD_FRAMES).limit_length(LEAD_M), 0.05)
	_focus = pos
	var cell := cell_for(pos)
	if cell != current_cell:
		current_cell = cell
		_retarget()
	elif _by_distance() and _set_changed():
		_retarget()
	_poll()


func _by_distance() -> bool:
	return sliced and real_map and source == "generate"


func _set_changed() -> bool:
	var now := _near(current_cell)
	return now.size() != _wanted.size() or now.any(func(b: Vector2i) -> bool: return not _wanted.has(b))


## Is block b's square within r metres of the focus, along both axes?
func _within(b: Vector2i, r: float) -> bool:
	var lo := Vector2(b) * CityLayout.BLOCK - Vector2.ONE * r
	var hi := Vector2(b + Vector2i.ONE) * CityLayout.BLOCK + Vector2.ONE * r
	for p: Vector3 in [_focus, _focus + _lead]:
		if p.x >= lo.x and p.x <= hi.x and p.z >= lo.y and p.z <= hi.y:
			return true
	return false


## Nearest first, so the street Adi stands in comes before the one behind it.
func _near(cell: Vector2i) -> Array[Vector2i]:
	var set := _loadable(BlockCoords.near_set(cell, blocks))
	if _by_distance():
		set = set.filter(func(b: Vector2i) -> bool: return _within(b, REACH_M))
	return _nearest_first(set)


## Cells drawn as plain shapes. A district the story has not opened yet is
## one of them too, near or far: left out, its land showed as open sea.
func _far(cell: Vector2i) -> Array[Vector2i]:
	if not real_map:
		return _nearest_first(_loadable(BlockCoords.far_set(cell, blocks)))
	var out: Array[Vector2i] = []
	for b in BlockCoords.far_set(cell, blocks):
		if _has_land(b):
			out.append(b)
	for b in BlockCoords.near_set(cell, blocks):
		if _has_land(b) and not _cell_loadable(b):
			out.append(b)
	return _nearest_first(out)


func _nearest_first(set: Array[Vector2i]) -> Array[Vector2i]:
	set.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _away(a) < _away(b))
	return set


## Metres from the focus to the nearest edge of a cell, 0 inside it.
func _away(b: Vector2i) -> float:
	var lo := Vector2(b) * CityLayout.BLOCK
	var p := Vector2(_focus.x, _focus.z)
	return p.distance_to(p.clamp(lo, lo + Vector2.ONE * CityLayout.BLOCK))


## Is there a street to stand on here (or nothing that will ever be built)?
func has_ground(pos: Vector3) -> bool:
	var b := cell_for(pos)
	if real_map and not _cell_loadable(b):
		return true
	return loaded.has(b) and not _is_filling(b)


## What has to be there before play goes on: everything, or in a browser only
## the ground close by, with plain shapes standing in for the rest until built.
func settle() -> void:
	if not (sliced and real_map and source == "generate"):
		flush()
		return
	for b in _near(current_cell):
		if pending.has(b) and pending[b].has("build") and _away(b) <= SOLID_M:
			_finish_build(b)
	_fill_step(1000)
	if _far_job:
		_far_job.finish()
		_far_step()
	while not _far_wait.is_empty():
		var w: Vector2i = _far_wait.pop_front()
		if _away(w) < CityLayout.BLOCK * 1.5:
			_place_far(w, CityCell.generate_far_mesh(w, world_seed))
		else:
			_far_wait.push_front(w)
			break


func _finish_build(b: Vector2i) -> void:
	if _job == null or _job_cell != b:
		if _job:
			_parked[_job_cell] = _job
		_job_cell = b
		_job = _parked[b] if _parked.has(b) else CityCell.start(b, world_seed, SLICE_USEC)
		_parked.erase(b)
	_job.finish()
	_take_job()


func _loadable(set: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for b in set:
		if (_cell_loadable(b) if real_map else MapLayout.block_loadable(b, month)):
			out.append(b)
	return out


func wanted_near() -> Array[Vector2i]:
	return _near(current_cell)


func is_ready_at(cell: Vector2i) -> bool:
	for b in _near(cell):
		if not loaded.has(b) or _is_filling(b):
			return false
	return true


func _retarget() -> void:
	var want := _near(current_cell)
	_wanted = want
	var ring := BlockCoords.near_set(current_cell, blocks)
	for b in loaded.keys():
		if not want.has(b) and not (_by_distance() and ring.has(b) and _within(b, KEEP_M)):
			_free_block(b)
	for b in pending.keys():
		if not want.has(b):
			pending.erase(b)   # result is dropped when the thread finishes
	queued = queued.filter(func(q): return want.has(q))
	for b in want:
		if not loaded.has(b) and not pending.has(b) and not queued.has(b):
			queued.append(b)
	_start_queued()
	if far_enabled:
		_retarget_far()


func _start_queued() -> void:
	while not queued.is_empty() and loaded.size() + pending.size() < MAX_IN_MEMORY:
		var b: Vector2i = queued.pop_front()
		_request(b)


func _request(b: Vector2i) -> void:
	block_load_started.emit(b)
	var t0 := Time.get_ticks_usec()
	var src := source
	if src == "baked" and not ResourceLoader.exists(block_path(b)):
		src = "generate"  # district not baked yet: build it live
	match src:
		"baked":
			var path := block_path(b)
			var err := ResourceLoader.load_threaded_request(path, "PackedScene", false, ResourceLoader.CACHE_MODE_REUSE)
			if err != OK:
				push_error("BlockStreamer: cannot request %s (%d)" % [path, err])
				return
			pending[b] = {"path": path, "t0": t0}
		"generate":
			if sliced and real_map:
				pending[b] = {"build": true, "t0": t0}
				return
			var node := CityCell.generate(b, world_seed) if real_map else BlockGenerator.generate(b, world_seed)
			_begin_fill(b, node, t0)
		_:
			var stub := Node3D.new()
			stub.name = "Block_%s" % BlockCoords.block_id(b)
			_begin_fill(b, stub, t0)


## Moves the plain shape in the making on by one slice. False: nothing to do.
func _far_step() -> bool:
	if _far_job == null:
		while not _far_wait.is_empty():
			var w: Vector2i = _far_wait.pop_front()
			if not far_nodes.has(w) and _wants_far(w):
				_far_job_cell = w
				_far_job = CityCell.start_far(w, world_seed, SLICE_USEC)
				break
		if _far_job == null:
			return false
	elif _far_job.result == null:
		_far_job.budget_usec = SLICE_USEC
		_far_job.step()
	if _far_job.result != null:
		if _wants_far(_far_job_cell):
			_place_far(_far_job_cell, _far_job.result as ArrayMesh)
		_far_job = null
	return true


func _drop_far_job() -> void:
	if _far_job:
		_far_job.finish()
		_far_job = null


## Moves the one cell under construction on by one slice.
func _build_step() -> void:
	# a half-built street off to the side waits while one in the way is built
	if _job != null and _job.result == null and _street_due() and _urgency(_job_cell) >= 10.0:
		_parked[_job_cell] = _job      # finishing it now would freeze the game
		_job = null
	if _job == null:
		var best := Vector2i(-1, -1)
		for b: Vector2i in pending:
			if pending[b].has("build") and (best.x < 0 or _urgency(b) < _urgency(best)):
				best = b
		if best.x < 0:
			if _parked.is_empty():
				return
			best = _parked.keys()[0]   # nothing wanted: run a put-by one to its end
		_job_cell = best
		if _parked.has(best):
			_job = _parked[best]
			_parked.erase(best)
		else:
			_job = CityCell.start(best, world_seed, _slice_for(best))
	elif _job.result == null:
		_job.budget_usec = _slice_for(_job_cell)
		_job.step()
	if _job != null and _job.result != null:
		_take_job()


func _slice_for(b: Vector2i) -> int:
	if _away(b) < URGENT_M:
		return SLICE_URGENT_USEC
	return SLICE_FAST_USEC if _lead.length() > FAST_LEAD_M else SLICE_USEC


## Lower is built sooner: streets in the way by how soon they are reached,
## then the rest by distance.
func _urgency(b: Vector2i) -> float:
	for k in 9:
		if cell_for(_focus + _lead * (k / 8.0)) == b:
			return float(k)
	return 10.0 + _away(b)


## Is a street in the way, and close, still not built?
func _street_due() -> bool:
	for b: Vector2i in pending:
		if pending[b].has("build") and _urgency(b) < 10.0 and _away(b) < URGENT_M:
			return true
	return false


## Metres along dir to the first place with no street to drive on, INF if none
## within reach.
func clear_ahead(pos: Vector3, dir: Vector3, reach: float) -> float:
	if not (sliced and real_map and source == "generate"):
		return INF
	var d := 0.0
	while d <= reach:
		if not has_ground(pos + dir * d):
			return d
		d += 3.0
	return INF


func _take_job() -> void:
	var node := _job.result as Node3D
	_job = null
	if pending.has(_job_cell) and pending[_job_cell].has("build"):
		var t0: int = pending[_job_cell].t0
		pending.erase(_job_cell)
		_begin_fill(_job_cell, node, t0)
	else:
		node.free()          # driven away from before it was done


## A paused build must be run to its end, or its pieces are never freed.
func _drop_job() -> void:
	for job: CityCell.Job in _parked.values():
		job.finish().free()
	_parked.clear()
	if _job:
		_job.finish().free()
		_job = null


func _poll() -> void:
	# one slice of one thing a frame: plain shapes come first, so something
	# shows at once
	# but not before the street about to be driven on
	if _street_due():
		_build_step()
	elif not _far_step():
		_build_step()
	for b in pending.keys():
		var info: Dictionary = pending[b]
		if info.has("build"):
			continue
		var st := ResourceLoader.load_threaded_get_status(info.path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var ps: PackedScene = ResourceLoader.load_threaded_get(info.path)
			pending.erase(b)
			_begin_fill(b, ps.instantiate(), info.t0)
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("BlockStreamer: load failed %s" % info.path)
			pending.erase(b)
	_fill_step(PIECES_PER_FRAME)
	_poll_far()
	_start_queued()


func _begin_fill(b: Vector2i, node: Node3D, t0: int) -> void:
	if loaded.has(b):
		double_loads += 1
		node.free()
		return
	load_count[b] = load_count.get(b, 0) + 1
	var parts: Array[Node] = []
	for c in node.get_children():
		parts.append(c)
	for c in parts:
		_clear_owner(c, node)
		node.remove_child(c)
	node.position = CityLayout.block_origin(b)
	loaded[b] = node
	if root:
		root.add_child(node)
	_filling.append({"b": b, "node": node, "parts": parts, "t0": t0})
	max_resident = maxi(max_resident, loaded.size() + pending.size())
	if far_nodes.has(b) and not sliced:
		far_nodes[b].visible = false


## Detached pieces must not keep the block as owner (Godot warns otherwise).
static func _clear_owner(n: Node, block: Node) -> void:
	if n.owner == block:
		n.owner = null
	for c in n.get_children():
		_clear_owner(c, block)


func _fill_step(budget: int) -> void:
	while budget > 0 and not _filling.is_empty():
		var f: Dictionary = _filling[0]
		var node = f.node   # untyped: may already be freed when the focus jumped
		if not is_instance_valid(node) or not loaded.has(f.b) or loaded[f.b] != node:
			for p in f.parts:
				if is_instance_valid(p):
					p.free()
			_filling.pop_front()
			continue
		if f.parts.is_empty():
			_filling.pop_front()
			if far_nodes.has(f.b):
				far_nodes[f.b].visible = false
			var ms: float = (Time.get_ticks_usec() - f.t0) / 1000.0
			slowest_load_ms = maxf(slowest_load_ms, ms)
			loads_done += 1
			block_loaded.emit(f.b, ms)
			continue
		var part: Node = f.parts.pop_front()
		node.add_child(part)
		budget -= 1


func _is_filling(b: Vector2i) -> bool:
	for f in _filling:
		if f.b == b:
			return true
	return false


## Finish every pending load now (tests, teleports, first frame).
func flush() -> void:
	var guard := 0
	while (not pending.is_empty() or not _filling.is_empty() or not queued.is_empty()) and guard < 100000:
		for b in pending.keys():
			if not pending.has(b):
				continue             # waiting for another one let this one in
			var info: Dictionary = pending[b]
			if info.has("build"):
				_finish_build(b)
				continue
			var ps: PackedScene = ResourceLoader.load_threaded_get(info.path)
			pending.erase(b)
			if ps:
				_begin_fill(b, ps.instantiate(), info.t0)
		_fill_step(1000)
		_start_queued()
		guard += 1
	for b in far_pending.keys():
		var m: Mesh = ResourceLoader.load_threaded_get(far_pending[b])
		far_pending.erase(b)
		_place_far(b, m)


func _free_block(b: Vector2i) -> void:
	var node: Node3D = loaded[b]
	loaded.erase(b)
	for f in _filling:
		if f.node == node:
			for p in f.parts:
				if is_instance_valid(p):
					p.free()
			f.parts.clear()
	if is_instance_valid(node):
		if node.is_inside_tree():
			node.queue_free()
		else:
			node.free()
	block_freed.emit(b)
	if far_nodes.has(b) and _far(current_cell).has(b):
		far_nodes[b].visible = true


# ---------------------------------------------------------------- far ring

## The far ring, and in a browser the near cells still waiting to be built.
func _wants_far(b: Vector2i) -> bool:
	if _far(current_cell).has(b):
		return true
	return _by_distance() and _loadable(BlockCoords.near_set(current_cell, blocks)).has(b) and (not loaded.has(b) or _is_filling(b))


func _retarget_far() -> void:
	var want := _far(current_cell)
	if _by_distance():
		want = want.filter(func(b: Vector2i) -> bool: return _within(b, FAR_M))
		for b in _loadable(BlockCoords.near_set(current_cell, blocks)):
			if not loaded.has(b) or _is_filling(b):
				want.append(b)
		want = _nearest_first(want)
	_far_wait = _far_wait.filter(func(q): return want.has(q))
	for b in far_nodes.keys():
		if not want.has(b):
			far_nodes[b].queue_free()
			far_nodes.erase(b)
	for b in want:
		if far_nodes.has(b) or far_pending.has(b):
			if far_nodes.has(b):
				far_nodes[b].visible = not loaded.has(b)
			continue
		var fsrc := source
		if fsrc == "baked" and not ResourceLoader.exists(far_path(b)):
			fsrc = "generate"
		match fsrc:
			"baked":
				var path := far_path(b)
				if ResourceLoader.load_threaded_request(path, "Mesh") == OK:
					far_pending[b] = path
			"generate":
				if sliced and real_map:
					if not _far_wait.has(b):
						_far_wait.append(b)
					continue
				_place_far(b, CityCell.generate_far_mesh(b, world_seed) if real_map else BlockGenerator.generate_far_mesh(b, world_seed))
			_:
				_place_far(b, null)


func _poll_far() -> void:
	for b in far_pending.keys():
		var st := ResourceLoader.load_threaded_get_status(far_pending[b])
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var m: Mesh = ResourceLoader.load_threaded_get(far_pending[b])
			far_pending.erase(b)
			if _far(current_cell).has(b):
				_place_far(b, m)
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			far_pending.erase(b)


func _place_far(b: Vector2i, m: Mesh) -> void:
	if far_nodes.has(b):
		return
	var mi := MeshInstance3D.new()
	mi.name = "Far_%s" % BlockCoords.block_id(b)
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = CityLayout.block_origin(b)
	mi.visible = not loaded.has(b) or (sliced and _is_filling(b))
	far_nodes[b] = mi
	if root:
		root.add_child(mi)
