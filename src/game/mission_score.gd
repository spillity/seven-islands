class_name MissionScore
extends RefCounted
## How well a mission went. One star for finishing it, one for not failing a
## step, one for getting about quickly. Only the riding, driving and running
## is timed: talking, drumming and serving chai never cost a star.

const WHEELS := 8.0                ## m/s a relaxed driver averages in town
const FEET := 3.6
const WINDING := 1.4               ## streets over the straight line
const SPARE := 8.0                 ## seconds to get going, per ride
const RUN_SHARE := 0.8             ## of a step's own clock

var clock := 0.0                   ## seconds spent getting about
var par := 0.0
var fails := 0
var fixed := 0                     ## stars given by the step itself (races, drifts)


## A step that is timed has begun with Adi at `from`.
func leg(s: Dictionary, from: Vector3) -> void:
	if s.type == "run":
		par += float(s.time) * RUN_SHARE
	elif s.type == "goto":
		var d := Vector2(from.x - s.pos.x, from.z - s.pos.z).length() - float(s.radius)
		par += maxf(d, 0.0) * WINDING / (FEET if s.get("need", "any") == "foot" else WHEELS) + SPARE


static func timed(type: String) -> bool:
	return type in ["goto", "run", "race"]


func quick() -> bool:
	return clock <= par or par == 0.0


func stars() -> int:
	return fixed if fixed > 0 else 1 + int(fails == 0) + int(quick())


## Seconds as 1:05.
static func clock_text(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]


## What the card says under the stars: how to do better next time.
func notes() -> Array[String]:
	var out: Array[String] = []
	if fixed > 0:
		return out
	out.append("No slip-ups" if fails == 0 else ("One slip-up" if fails == 1 else "%d slip-ups" % fails))
	if par > 0.0:
		out.append("On the road %s%s" % [clock_text(clock), "" if quick() else ", quick is %s" % clock_text(par)])
	return out


## Keeps the better of the two results. True when this one is a new best.
static func keep(records: Dictionary, id: String, stars_now: int, time := 0.0, points := 0) -> bool:
	var old: Dictionary = records.get(id, {})
	var new := old.duplicate()
	new["stars"] = maxi(int(old.get("stars", 0)), stars_now)
	if time > 0.0 and time < float(old.get("time", INF)):
		new["time"] = snappedf(time, 0.1)
	if points > int(old.get("points", 0)):
		new["points"] = points
	records[id] = new
	return not old.is_empty() and new != old
