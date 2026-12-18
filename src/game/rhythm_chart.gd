class_name RhythmChart
extends RefCounted
## Dhol practice: a chart of notes in two lanes (0 = left hand "dha",
## 1 = right hand "tin") and the hit judging. Pure logic, unit tested; the
## overlay only draws it and forwards taps.

const WINDOW := 0.14               ## seconds either side of a note that count as a hit
const LEAD_IN := 2.0

var notes: Array[Dictionary] = []  ## {t, lane, hit, judged}
var t := 0.0
var hits := 0
var misses := 0
var length := 0.0


## A dhol-tasha style pattern: dha on the beat, tin on the offbeats, with a
## fill every fourth bar. Deterministic for a given bpm and bar count.
static func make(bpm: float, bars: int) -> RhythmChart:
	var c := RhythmChart.new()
	var beat := 60.0 / bpm
	var patterns := [
		[[0.0, 0], [1.0, 1], [2.0, 0], [3.0, 1]],
		[[0.0, 0], [1.0, 1], [1.5, 1], [2.0, 0], [3.0, 1]],
		[[0.0, 0], [0.5, 0], [1.0, 1], [2.0, 0], [3.0, 1], [3.5, 1]],
		[[0.0, 0], [0.5, 1], [1.0, 0], [1.5, 1], [2.0, 0], [2.5, 1], [3.0, 0], [3.5, 0]],
	]
	for bar in bars:
		var pat: Array = patterns[3] if bar % 4 == 3 else patterns[mini(bar / 2, 2)]
		for n in pat:
			c.notes.append({"t": LEAD_IN + (bar * 4 + n[0]) * beat, "lane": n[1], "hit": false, "judged": false})
	c.length = LEAD_IN + bars * 4 * beat + 1.0
	return c


func advance(delta: float) -> void:
	t += delta
	for n in notes:
		if not n.judged and t > n.t + WINDOW:
			n.judged = true
			misses += 1


## Player hit a lane at the current time. Returns true on a hit.
func tap(lane: int) -> bool:
	var best := -1
	var best_d := WINDOW
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n.judged or n.lane != lane:
			continue
		var d: float = absf(n.t - t)
		if d <= best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	notes[best].judged = true
	notes[best].hit = true
	hits += 1
	return true


func finished() -> bool:
	return t >= length


func score() -> float:
	return float(hits) / maxf(1.0, float(notes.size()))


## Notes due right now (for the autoplay bot).
func due(lane: int) -> bool:
	for n in notes:
		if not n.judged and n.lane == lane and absf(n.t - t) < 0.05:
			return true
	return false
