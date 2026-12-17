class_name BenchStats
extends RefCounted
## Summary maths for frame-time logs. Pure functions, unit tested.

static func percentile(values: PackedFloat32Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var s := values.duplicate()
	s.sort()
	var idx := clampi(int(ceil(p / 100.0 * s.size())) - 1, 0, s.size() - 1)
	return s[idx]


static func median(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var s := values.duplicate()
	s.sort()
	var n := s.size()
	if n % 2 == 1:
		return s[n / 2]
	return (s[n / 2 - 1] + s[n / 2]) * 0.5


static func share_over(values: PackedFloat32Array, limit: float) -> float:
	if values.is_empty():
		return 0.0
	var c := 0
	for v in values:
		if v > limit:
			c += 1
	return float(c) / values.size()


static func count_over(values: PackedFloat32Array, limit: float) -> int:
	var c := 0
	for v in values:
		if v > limit:
			c += 1
	return c


static func mean(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var t := 0.0
	for v in values:
		t += v
	return t / values.size()


## Frame times in ms -> summary dictionary with fps figures.
static func summarize(frame_ms: PackedFloat32Array) -> Dictionary:
	var med := median(frame_ms)
	var p99 := percentile(frame_ms, 99.0)
	return {
		"frames": frame_ms.size(),
		"median_fps": 1000.0 / med if med > 0.0 else 0.0,
		"one_percent_low_fps": 1000.0 / p99 if p99 > 0.0 else 0.0,
		"mean_frame_ms": mean(frame_ms),
		"share_over_33ms": share_over(frame_ms, 33.4),
		"share_over_50ms": share_over(frame_ms, 50.0),
		"hitches_over_100ms": count_over(frame_ms, 100.0),
	}
