class_name VehicleRoster
extends RefCounted
## The 50 vehicle archetypes on the city's roads (data/vehicles/roster.json,
## from research/vehicles/top50.md): invented names, sizes, paint palettes,
## plate colour and how often each turns up by district and hour.
##
## A roster id is also the vehicle's profile kind (data/vehicles/<id>.tres)
## for the drivable ones, and its traffic model name (art/vehicles/<id>.json.gz).
## The seven vehicles that existed before the roster keep their old ids
## (scooter, motorbike, taxi, hatch, tempo, auto, police_jeep) and the
## double-decker stays "bus".

const PATH := "res://data/vehicles/roster.json"

## Traffic kinds from before the roster -> roster id.
const LEGACY := {"car": "hatch", "bike": "motorbike"}

## Model names that are not "<id>" or "<id>_body".
const MODEL_OWNER := {"taxi_body": "taxi", "hatch_body": "hatch", "scooter_body": "scooter",
	"motorbike_body": "motorbike", "tempo_body": "tempo", "auto_body": "auto", "police_jeep_body": "police_jeep",
	"car": "hatch", "bike": "motorbike"}

static var _data := {}
static var _by_id := {}
static var _ids := PackedStringArray()


static func _ensure() -> void:
	if not _by_id.is_empty():
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if d == null:
		push_error("VehicleRoster: cannot read %s" % PATH)
		return
	_data = d
	for e in d.vehicles:
		_by_id[e.id] = e
		_ids.append(e.id)


static func ids() -> PackedStringArray:
	_ensure()
	return _ids


static func has(id: String) -> bool:
	_ensure()
	return _by_id.has(LEGACY.get(id, id))


static func entry(id: String) -> Dictionary:
	_ensure()
	return _by_id.get(LEGACY.get(id, id), {})


static func name_of(id: String) -> String:
	return str(entry(id).get("name", id.capitalize()))


## car, taxi, cab, luxury, scooter, bike, cycle, cart, auto, goods, truck,
## bus or police: what the rest of the game cares about (fares, hailing,
## borrow fees, driver lines, the radio).
static func role(id: String) -> String:
	return str(entry(id).get("role", "car"))


## The drivable profile that stands in for a traffic kind: roster ids drive
## as themselves, the old "car" and "bike" as the Gilli GX and Daudh 100.
static func drive_kind(traffic_kind: String) -> String:
	var id: String = LEGACY.get(traffic_kind, traffic_kind)
	return id if drivable(id) else "hatch"


static func drivable(id: String) -> bool:
	var e := entry(id)
	return not e.is_empty() and bool(e.get("drivable", true))


## Roster id that owns a model name ("shaan_body" -> "shaan").
static func owner_of(model: String) -> String:
	if MODEL_OWNER.has(model):
		return MODEL_OWNER[model]
	var id := model.trim_suffix("_body")
	return id if has(id) else ""


static func palette(id: String) -> Array:
	_ensure()
	var p = entry(id).get("paint", "")
	return _data.palettes.get(p, []) if _data.has("palettes") else []


static func paint(id: String, variant: int) -> Color:
	var pal := palette(id)
	if pal.is_empty():
		return Color(0.6, 0.6, 0.62)
	var c: Array = pal[posmod(variant, pal.size())]
	return Color(c[0], c[1], c[2])


## Plate board colour: white private, yellow commercial, green electric.
static func plate_colour(id: String) -> Color:
	match str(entry(id).get("plate", "white")):
		"yellow": return Color(0.98, 0.82, 0.2)
		"green": return Color(0.12, 0.5, 0.26)
	return Color(0.93, 0.92, 0.88)


## Story district id -> the roster's district column. The current map has
## no suburbs yet, so autos never qualify.
static func district_key(district: String) -> String:
	return district if district in ["colaba", "fort", "girgaon", "mill", "docks", "suburbs"] else "fort"


static func _in_range(range_s: String, hour: float) -> bool:
	var ab := range_s.split("-")
	if ab.size() != 2:
		return false
	return hour >= float(ab[0]) and hour < float(ab[1])


static func _time_mult(table: Dictionary, hour: float) -> float:
	var m := 1.0
	for k in table:
		if _in_range(k, hour):
			m *= float(table[k])
	return m


## Spawn weight of one archetype in a district at an hour (0..24).
static func weight(id: String, district: String, hour: float) -> float:
	var e := entry(id)
	if e.is_empty():
		return 0.0
	var dk := district_key(district)
	var group := str(e.group)
	var w := float(e.share)
	if e.has("only"):
		w *= float(e.only.get(dk, 0.0))
	else:
		w *= float(_data.districts.get(dk, {}).get(group, 1.0))
	w *= _time_mult(_data.group_time.get(group, {}), hour)
	for tag in e.get("tags", []):
		w *= _time_mult(_data.tag_time.get(tag, {}), hour)
	if e.has("time"):
		w *= _time_mult(e.time, hour)
	return w


## A weighted random archetype for a traffic slot. `skip_groups` leaves
## groups out (buses come from the transit timetable, not random traffic).
static func pick(district: String, hour: float, rng: RandomNumberGenerator,
		skip_groups: Array = ["bus", "police"]) -> String:
	_ensure()
	var total := 0.0
	var ws := PackedFloat32Array()
	for id in _ids:
		var w := 0.0 if skip_groups.has(str(_by_id[id].group)) else weight(id, district, hour)
		ws.append(w)
		total += w
	if total <= 0.0:
		return "hatch"
	var t := rng.randf() * total
	for i in _ids.size():
		t -= ws[i]
		if t <= 0.0:
			return _ids[i]
	return _ids[_ids.size() - 1]


## Share of the moving traffic each archetype has here and now, 0..1,
## for tests and the debug overlay.
static func mix(district: String, hour: float, skip_groups: Array = ["bus", "police"]) -> Dictionary:
	_ensure()
	var out := {}
	var total := 0.0
	for id in _ids:
		var w := 0.0 if skip_groups.has(str(_by_id[id].group)) else weight(id, district, hour)
		out[id] = w
		total += w
	for id in out:
		out[id] = out[id] / total if total > 0.0 else 0.0
	return out


## Size (x width, y height, z length) of an archetype, for collision boxes.
static func size_of(id: String) -> Vector3:
	var d: Dictionary = entry(id).get("dims", {})
	if d.is_empty():
		return Vector3.ZERO
	return Vector3(float(d.W), float(d.H), float(d.L))
