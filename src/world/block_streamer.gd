extends Node
## Streams 200m city blocks around a focus point (autoload "BlockStreamer").
##
## Near ring: the 3x3 blocks around the focus, full detail, loaded with
## ResourceLoader.load_threaded_request and added to the tree a few child
## nodes per frame. Far ring: the next 16 blocks as one merged mesh each.
## Everything past that is fog.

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
const SLICE_USEC := 8000
var _job: CityCell.Job             ## the one cell being built
var _job_cell := Vector2i.ZERO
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


func _cell_loadable(b: Vector2i) -> bool:
	if not _land_cache.has(b):
		_land_cache[b] = MapData.get_map().cell_land(b) > 0.0
	if not _land_cache[b]:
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
	_far_wait.clear()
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
	var cell := cell_for(pos)
	if cell != current_cell:
		current_cell = cell
		_retarget()
	_poll()


func _near(cell: Vector2i) -> Array[Vector2i]:
	return _loadable(BlockCoords.near_set(cell, blocks))


func _far(cell: Vector2i) -> Array[Vector2i]:
	return _loadable(BlockCoords.far_set(cell, blocks))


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
	for b in loaded.keys():
		if not want.has(b):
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


## Moves the one cell under construction on by one slice.
func _build_step() -> void:
	if _job == null:
		for b in pending:
			if pending[b].has("build"):
				_job_cell = b
				_job = CityCell.start(b, world_seed, SLICE_USEC)
				break
	elif _job.result == null:
		_job.step()
	if _job != null and _job.result != null:
		_take_job()


func _take_job() -> void:
	var node := _job.result
	_job = null
	if pending.has(_job_cell) and pending[_job_cell].has("build"):
		var t0: int = pending[_job_cell].t0
		pending.erase(_job_cell)
		_begin_fill(_job_cell, node, t0)
	else:
		node.free()          # driven away from before it was done


## A paused build must be run to its end, or its pieces are never freed.
func _drop_job() -> void:
	if _job:
		_job.finish().free()
		_job = null


func _poll() -> void:
	_build_step()
	if not _far_wait.is_empty():
		var w: Vector2i = _far_wait.pop_front()
		if not far_nodes.has(w) and _far(current_cell).has(w):
			_place_far(w, CityCell.generate_far_mesh(w, world_seed))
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
	if far_nodes.has(b):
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
				if _job == null or _job_cell != b:
					_drop_job()
					_job_cell = b
					_job = CityCell.start(b, world_seed, SLICE_USEC)
				_job.finish()
				_take_job()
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

func _retarget_far() -> void:
	var want := _far(current_cell)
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
				if sliced and real_map and loaded.size() > 0:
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
	mi.visible = not loaded.has(b)
	far_nodes[b] = mi
	if root:
		root.add_child(mi)
