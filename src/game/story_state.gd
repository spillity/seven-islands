class_name StoryState
extends RefCounted
## Everything a save file holds: money, calendar, finished missions, story
## flags, where Adi was and which vehicle he left where. JSON in user://.

const SAVE_PATH := "user://save.json"
const VERSION := 1
const DAYS_PER_MONTH := 30

## Which map the saved positions belong to.
const MAP_ID := "south_bombay_2"

var money := 150
var day := 1                       ## 1 = 1 June; Visarjan is about day 100
var completed: Array[String] = []
var flags := {}                    ## string -> variant, set by dialogue choices
var reputation := {}               ## strand -> int
var player_pos := Vector3.ZERO
var vehicle_kind := "scooter"
var vehicle_pos := Vector3.ZERO
var vehicle_yaw := 0.0
var deliveries := 0
var for_keeps := true              ## false: Online, which never touches the story's save
var records := {}                  ## mission or street job -> {stars, time, points} (MissionScore.keep)
var small_jobs := {}               ## the three small tasks going on (SmallTasks.to_dict())
var guns := {}                     ## Arsenal.to_dict(): guns owned, rounds (src/combat/)


func month() -> int:
	return MapLayout.START_MONTH + int((day - 1) / DAYS_PER_MONTH)


func is_done(id: String) -> bool:
	return completed.has(id)


func complete(id: String, reward: int, days := 1) -> void:
	if not completed.has(id):
		completed.append(id)
	money += reward
	day += days


func add_rep(strand: String, amount: int) -> void:
	reputation[strand] = int(reputation.get(strand, 0)) + amount


func to_dict() -> Dictionary:
	return {
		"version": VERSION, "map": MAP_ID, "money": money, "day": day, "completed": completed.duplicate(),
		"flags": flags.duplicate(), "reputation": reputation.duplicate(), "deliveries": deliveries, "guns": guns.duplicate(true),
		"records": records.duplicate(true), "small_jobs": small_jobs.duplicate(true),
		"player_pos": [player_pos.x, player_pos.y, player_pos.z],
		"vehicle": {"kind": vehicle_kind, "pos": [vehicle_pos.x, vehicle_pos.y, vehicle_pos.z], "yaw": vehicle_yaw},
	}


static func from_dict(d: Dictionary) -> StoryState:
	var s := StoryState.new()
	s.money = int(d.get("money", s.money))
	s.day = int(d.get("day", s.day))
	for id in d.get("completed", []):
		s.completed.append(str(id))
	s.flags = d.get("flags", {})
	s.reputation = d.get("reputation", {})
	s.deliveries = int(d.get("deliveries", 0))
	s.guns = d.get("guns", {})
	s.records = d.get("records", {})
	s.small_jobs = d.get("small_jobs", {})
	var v: Dictionary = d.get("vehicle", {})
	s.vehicle_kind = str(v.get("kind", "scooter"))
	# positions from another map (the old grid) mean nothing here: keep the
	# story progress, start at home
	if str(d.get("map", "")) != MAP_ID:
		return s
	var p: Array = d.get("player_pos", [0, 0, 0])
	s.player_pos = Vector3(p[0], p[1], p[2])
	var vp: Array = v.get("pos", [0, 0, 0])
	s.vehicle_pos = Vector3(vp[0], vp[1], vp[2])
	s.vehicle_yaw = float(v.get("yaw", 0.0))
	return s


func save(path := SAVE_PATH) -> bool:
	if not for_keeps:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "  "))
	return true


static func load_from(path := SAVE_PATH) -> StoryState:
	if not FileAccess.file_exists(path):
		return null
	var txt := FileAccess.get_file_as_string(path)
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return null
	return from_dict(d)
