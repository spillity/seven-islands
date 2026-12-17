extends Node
## Logs every frame of a bench run and writes the summary (autoload "BenchRecorder").
##
## Per frame: wall frame time, process and physics CPU time, viewport CPU/GPU
## render time, draw calls, triangles, objects. Per second: memory.
## Output folder: frames.csv, memory.csv, events.csv, summary.json, shot_*.png.

var active := false
var route := ""
var out_dir := ""

var _frame_ms := PackedFloat32Array()
var _rows := PackedStringArray()
var _mem_rows := PackedStringArray()
var _events := PackedStringArray()
var _last_us := 0
var _t := 0.0
var _mem_t := 0.0
var _max_draw := 0
var _max_tris := 0
var _max_objects := 0
var _peak_static := 0.0
var _peak_video := 0.0
var _min_free := INF
var _block_ms := PackedFloat32Array()
var _edges := 0
var _last_cell := Vector2i(-1, -1)
var _extra := {}
var _vp_rid: RID
var _late_fps := PackedFloat32Array()   ## frame ms, last 5 minutes (soak heat check)
var _late_from := -1.0
var _skip := 0            ## frames to leave out of the stats (screenshot capture)


func _ready() -> void:
	process_priority = 1000
	var bs := get_node_or_null("/root/BlockStreamer")
	if bs:
		bs.block_load_started.connect(func(b): _event("load_start", b))
		bs.block_loaded.connect(_on_block_loaded)
		bs.block_freed.connect(func(b): _event("freed", b))


func start(route_name: String, dir: String, late_from_s := -1.0) -> void:
	route = route_name
	out_dir = dir
	DirAccess.make_dir_recursive_absolute(out_dir)
	_frame_ms.clear()
	_rows = PackedStringArray(["t,frame_ms,process_ms,physics_ms,render_cpu_ms,render_gpu_ms,draw_calls,triangles,objects,block"])
	_mem_rows = PackedStringArray(["t,static_mb,video_mb,free_mb,thermal_headroom"])
	_events = PackedStringArray(["t,event,block,ms"])
	_t = 0.0
	_mem_t = 0.0
	_max_draw = 0
	_max_tris = 0
	_max_objects = 0
	_peak_static = 0.0
	_peak_video = 0.0
	_min_free = INF
	_block_ms.clear()
	_edges = 0
	_last_cell = Vector2i(-1, -1)
	_late_fps.clear()
	_late_from = late_from_s
	_extra = {}
	_vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	_last_us = Time.get_ticks_usec()
	active = true


func set_extra(key: String, value: Variant) -> void:
	_extra[key] = value


func _process(delta: float) -> void:
	if not active:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	_t += delta
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var cell := Vector2i(-1, -1)
	var bs := get_node_or_null("/root/BlockStreamer")
	if bs:
		cell = bs.current_cell
		if _last_cell.x >= 0 and cell != _last_cell:
			_edges += absi(cell.x - _last_cell.x) + absi(cell.y - _last_cell.y)
		_last_cell = cell
	# skip the very first frames: they include scene setup, not gameplay
	if _skip > 0:
		_skip -= 1
	elif _t > 0.5:
		_frame_ms.append(ms)
		_max_draw = maxi(_max_draw, dc)
		_max_tris = maxi(_max_tris, tris)
		_max_objects = maxi(_max_objects, objs)
		if _late_from >= 0.0 and _t >= _late_from:
			_late_fps.append(ms)
	_rows.append("%.3f,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d_%d" % [
		_t, ms,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid),
		RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid),
		dc, tris, objs, cell.x, cell.y])
	_mem_t += delta
	if _mem_t >= 1.0:
		_mem_t = 0.0
		_sample_memory()


func _sample_memory() -> void:
	var st := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vid := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var info := OS.get_memory_info()
	var free_mb := float(info.get("available", info.get("free", -1))) / 1048576.0
	_peak_static = maxf(_peak_static, st)
	_peak_video = maxf(_peak_video, vid)
	if free_mb >= 0.0:
		_min_free = minf(_min_free, free_mb)
	_mem_rows.append("%.1f,%.1f,%.1f,%.1f,%.2f" % [_t, st, vid, free_mb, DeviceInfo.thermal_headroom()])


func _on_block_loaded(b: Vector2i, ms: float) -> void:
	_block_ms.append(ms)
	_event("loaded", b, ms)


func _event(kind: String, b: Vector2i, ms := 0.0) -> void:
	if active:
		_events.append("%.3f,%s,%d_%d,%.1f" % [_t, kind, b.x, b.y, ms])


func screenshot(label: String) -> String:
	if out_dir == "":
		return ""
	_skip = 2
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join("shot_%s.png" % label)
	img.save_png(path)
	_event("shot_" + label, Vector2i(-1, -1))
	return path


## Ends the run and writes the files. Returns the summary.
func stop() -> Dictionary:
	if not active:
		return {}
	active = false
	_sample_memory()
	var s := BenchStats.summarize(_frame_ms)
	s["route"] = route
	s["renderer"] = RenderingServer.get_current_rendering_method()
	s["gpu"] = RenderingServer.get_video_adapter_name()
	s["device"] = OS.get_model_name()
	s["os"] = OS.get_name()
	s["engine"] = Engine.get_version_info().string
	s["duration_s"] = _t
	s["max_draw_calls"] = _max_draw
	s["max_triangles"] = _max_tris
	s["max_objects"] = _max_objects
	s["peak_static_mb"] = _peak_static
	s["peak_video_mb"] = _peak_video
	s["min_free_system_mb"] = _min_free if _min_free != INF else -1.0
	s["block_loads"] = _block_ms.size()
	s["slowest_block_load_ms"] = 0.0 if _block_ms.is_empty() else BenchStats.percentile(_block_ms, 100.0)
	s["block_edges_crossed"] = _edges
	s["max_fps_cap"] = Engine.max_fps
	if _late_fps.size() > 0:
		s["late_median_fps"] = 1000.0 / maxf(0.001, BenchStats.median(_late_fps))
	for k in _extra:
		s[k] = _extra[k]
	var bs := get_node_or_null("/root/BlockStreamer")
	if bs:
		s["double_loads"] = bs.double_loads
		s["max_resident_blocks"] = bs.max_resident
	_write(out_dir.path_join("frames.csv"), "\n".join(_rows))
	_write(out_dir.path_join("memory.csv"), "\n".join(_mem_rows))
	_write(out_dir.path_join("events.csv"), "\n".join(_events))
	_write(out_dir.path_join("summary.json"), JSON.stringify(s, "  "))
	return s


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text + "\n")
		f.close()
	else:
		push_error("BenchRecorder: cannot write %s" % path)
