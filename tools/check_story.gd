extends SceneTree
## Validates the story mission data in src/game/story/*.gd (and MissionDefs):
## step types and fields, place ids, giver names, requirements and months.
##   godot --headless --path . -s res://tools/check_story.gd

const STEP_FIELDS := {
	"talk": ["speaker", "lines"],
	"cutscene": ["shots"],
	"goto": ["pos", "radius", "text"],
	"run": ["pos", "radius", "text", "time"],
	"chase": ["path", "speed", "catch", "lose", "text"],
	"reel": ["id", "name", "pos", "seconds", "text"],
	"snap": ["targets", "text"],
	"rhythm": ["bpm", "bars", "pass", "text"],
	"escape": ["level", "text"],
	"pay": ["amount", "text"],
	"give": ["gun", "text"],
	"shoot": ["targets", "text"],
	"fight": ["enemies", "text"],
	"tail": ["path", "who", "text"],
	"stall": ["minutes", "spots", "text"],
	"sneak": ["who", "item", "text"],
	"serve": ["orders", "seconds", "text"],
	"haul": ["what", "seconds", "text"],
}
const ENEMIES := ["goon_melee", "goon_gun", "cop", "encounter"]
const VEHICLES := ["scooter", "motorbike", "taxi", "hatch", "tempo", "auto", "police_jeep", "team_bus"]

var errors := 0


func _err(where: String, msg: String) -> void:
	errors += 1
	printerr("STORY ERROR %s: %s" % [where, msg])


func _initialize() -> void:
	var ms: Array = MissionDefs.all()
	var ids := {}
	for m in ms:
		if ids.has(m.id):
			_err(m.id, "duplicate id")
		ids[m.id] = m
	for m in ms:
		var w: String = m.id
		for k in ["id", "title", "strand", "giver", "start", "steps"]:
			if not m.has(k):
				_err(w, "missing " + k)
		if not MissionDefs.GIVERS.has(m.get("giver", "")):
			_err(w, "unknown giver %s (add to MissionDefs.GIVERS)" % m.get("giver", ""))
		for r in m.get("requires", []):
			if not ids.has(r):
				_err(w, "requires unknown " + r)
			elif int(ids[r].get("month", 6)) > int(m.get("month", 6)):
				_err(w, "requires %s from a later month" % r)
		var mp := MapData.get_map()
		if m.has("start") and not mp.district_open(m.start, int(m.get("month", 6))):
			_err(w, "start is in a district closed in month %d" % int(m.get("month", 6)))
		var i := 0
		for s in m.get("steps", []):
			var sw := "%s step %d" % [w, i]
			i += 1
			var t: String = s.get("type", "")
			if not STEP_FIELDS.has(t):
				_err(sw, "unknown type " + t)
				continue
			for f in STEP_FIELDS[t]:
				if not s.has(f):
					_err(sw, "missing " + f)
			if t == "give" and not WeaponDefs.GUNS.has(str(s.gun)):
				_err(sw, "unknown gun " + str(s.gun))
			if t == "fight":
				for e in s.enemies:
					if not ENEMIES.has(str(e.get("kind", ""))):
						_err(sw, "unknown enemy kind " + str(e.get("kind", "")))
					if str(e.get("gun", "")) != "" and not WeaponDefs.GUNS.has(str(e.gun)):
						_err(sw, "enemy with unknown gun " + str(e.gun))
					if not mp.district_open(e.pos, int(m.get("month", 6))):
						_err(sw, "enemy in a closed district")
			if t == "shoot":
				for tg in s.targets:
					if not mp.district_open(tg.pos, int(m.get("month", 6))):
						_err(sw, "target in a closed district")
			if s.has("vehicle") and not VEHICLES.has(s.vehicle):
				_err(sw, "unknown vehicle " + str(s.vehicle))
			if s.has("pos") and not mp.district_open(s.pos, int(m.get("month", 6))):
				_err(sw, "pos in a closed district for month %d" % int(m.get("month", 6)))
			if t in ["chase", "tail"]:
				var closed := 0
				for cp in s.path:
					if not mp.district_open(cp, int(m.get("month", 6))):
						closed += 1
				if closed > 0:
					_err(sw, "chase path: %d of %d points in closed districts" % [closed, s.path.size()])
				var plen := 0.0
				for pi in range(1, s.path.size()):
					plen += s.path[pi].distance_to(s.path[pi - 1])
				if plen < (110.0 if s.type == "tail" else 150.0):
					_err(sw, "chase path is only %.0f m long" % plen)
			if s.has("bring") and s.bring != s.get("vehicle", ""):
				_err(sw, "brings a vehicle the step does not ask for")
			if t == "talk" and s.has("timer"):
				var ways := 0
				for c in s.get("choices", []):
					if float(c.get("sus", 0.0)) <= 0.1:
						ways += 1
				if ways != 1:
					_err(sw, "a bluff needs exactly one safe answer, has %d" % ways)
			for sp in s.get("spots", []):
				if not mp.district_open(sp.pos, int(m.get("month", 6))):
					_err(sw, "sight in a closed district: " + sp.name)
			if t == "talk" or t == "cutscene" or s.has("banter") or s.has("spots"):
				var lines: Array = s.get("lines", []) + s.get("banter", [])
				for sp in s.get("spots", []):
					lines = lines + sp.lines
				for c in s.get("choices", []):
					lines = lines + c.get("then", [])
				if t == "cutscene":
					for sh in s.shots:
						for k in ["cam", "look"]:
							if not sh.has(k):
								_err(sw, "shot missing " + k)
						lines = lines + sh.get("lines", [])
				for l in lines:
					if not (l is Array and l.size() == 2 and l[0] is String and l[1] is String):
						_err(sw, "line must be [who, text]: " + str(l))
	print("STORY CHECK: %d missions, %d errors" % [ms.size(), errors])
	quit(1 if errors > 0 else 0)
