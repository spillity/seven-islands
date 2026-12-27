class_name MissionDefs
extends RefCounted
## The June missions in Girgaon and Marine Drive, as data. Each mission is a
## list of steps the MissionRunner plays in order. Step types:
##   talk     {speaker, lines: [[who, text]...], choices: [{text, flag, rep}]}
##   goto     {pos, radius, text, need: "foot"|"vehicle"|"any", vehicle: kind}
##   run      goto with a time limit in seconds (fail when it runs out)
##   chase    {path: [Vector3...], speed, catch, lose, text}; with car: true
##            and hold, the player stays within catch metres for hold seconds
##   reel     {id, name, pos, seconds, pass, text}
##   snap     {targets: [{id, name, pos, range}], text}
##   rhythm   {bpm, bars, pass, text}; labels, title and fail rename it, and
##            parade: {kind, from, to, who, banner} plays it over a procession,
##            or kind "troupe" / "wash" {who} over people playing on the spot
##   tail     {who, path, text, near, far, spotted}: follow without being seen
##   stall    {minutes, spots: [{name, pos, minutes, lines}], text, spotted}
##   sneak    {who, item, text}, serve {orders, seconds, who, text} and
##   haul     {what, seconds, text}: the hands-on games in src/ui/games/
## goto and run also take banter: [[who, text]...] (said on the way),
## meet: who (somebody waits at pos), load: {name, meter, fragile, tip, lost}
## (it spills) and pursuit: n (cars that ram). A mission or any step may set weather: {rain, flood, dark}
## (0..1, metres, 0..1), which holds until a later step sets another; a
## mission with dressing: "film_set" has a shoot standing at its start.
## A talk with timer: seconds is a bluff: choices carry sus (0..1) and then: lines said back.
## Positions are story places on the real-street map (Places), moved onto
## footpaths. Names are placeholders from story v2.

const Y := MapData.KERB_H


static func at(id: String, east := 0.0, south := 0.0) -> Vector3:
	var map := MapData.get_map()
	var p := Places.pos(id)
	# never inside a building or a walled yard: step back towards the footpath
	for k: float in [1.0, 0.75, 0.5, 0.25]:
		var q := p + Vector3(east, 0, south) * k
		if not map.in_building(q, 0.5):
			return map.out_of_yard(q)
	return map.out_of_yard(p)


## A cutscene camera point: metres east/south of a place, `height` up.
static func cam(id: String, east := 0.0, south := 0.0, height := 1.7) -> Vector3:
	return Places.pos(id) + Vector3(east, height, south)


## Photo target: a few metres up at a place, so walls and parapets don't hide it.
static func sight(id: String) -> Vector3:
	return Places.pos(id) + Vector3(0, 1.85, 0)


## Every mission giver (also the speaker name on their lines).
const GIVERS := ["Aai", "Tanvi", "Juhi", "ZipZap", "Pandu-kaka", "Bhau", "Pinto", "Havaldar Shinde",
	"Rhea", "Salim-chacha", "Mehta-sir", "Dhobi-mama"]

static var _all: Array[Dictionary] = []


## The June opening missions here, then the story acts in src/game/story/
## (act1.gd .. act4.gd, each with static missions()).
static func all() -> Array[Dictionary]:
	if _all.is_empty():
		_all = [home_1(), rider_1(), tapri_1(), creator_1(), dhol_1()]
		for path in ["act1", "act2", "act3", "act4"]:
			var scr: GDScript = load("res://src/game/story/%s.gd" % path)
			for m in scr.missions():
				_all.append(m)
	return _all


static func by_id(id: String) -> Dictionary:
	for m in all():
		if m.id == id:
			return m
	if id == "zipzap":
		return zipzap_delivery(0)
	return {}


## Missions the player can start now: requirements met and not yet done.
static func available(state: StoryState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in all():
		if m.has("until") and state.is_done(m.until):
			continue            # its moment has passed
		# a reworked mission ("redo") is offered once more to saves that
		# finished the old version
		if state.is_done(m.id) and (not m.has("redo") or state.flags.has(m.redo)):
			continue
		if int(m.get("month", 6)) > state.month():
			continue
		var ok := true
		for r in m.get("requires", []):
			if not state.is_done(r):
				ok = false
		if ok:
			out.append(m)
	return out


static func home_1() -> Dictionary:
	return {
		"id": "home_1", "title": "Mum's Deadline", "strand": "Home", "type": "Talk",
		"giver": "Aai", "start": at("adi_chawl"), "reward": 0,
		"steps": [
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Adi. Sit. No phone. Sit."],
				["Adi", "I'm sitting, Aai. I'm literally sitting."],
				["Aai", "Two years you watched college on that cracked screen. One year you deliver biryani to strangers."],
				["Aai", "Tanvi's fees are due the week of Visarjan. By Visarjan you tell this family what you are going to DO."],
				["Adi", "By Visarjan. Done. Easy."],
				["Aai", "You say yes to everything. That's the problem."],
			], "choices": [
				{"text": "\"I'll figure it out, promise.\"", "flag": "promise_aai", "rep": "Home"},
				{"text": "\"Can we talk after my shift?\"", "flag": "dodged_aai"},
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "scooter", "text": "Get on your scooter", "pos": Places.lane_near(at("adi_chawl"))[0] + Vector3(0, Y, 0), "radius": 5.0},
			{"type": "goto", "need": "vehicle", "text": "Ride to the ZipZap dark store", "pos": at("zipzap_hub"), "radius": 8.0},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Late again, delivery boy. The app gave your slot to a guy with a helmet camera."],
				["Adi", "I have a helmet."],
				["Juhi", "You have a helmet-shaped bucket. Go. They'll ping you."],
			]},
		],
	}


static func rider_1() -> Dictionary:
	return {
		"id": "rider_1", "title": "The Ten-Minute Promise", "strand": "Rider", "type": "Run",
		"giver": "ZipZap", "start": at("zipzap_hub"), "reward": 120, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "NEW ORDER: 2 masala chai + 1 bun maska. Sea-facing flat, Marine Drive. Promise: 10 minutes."],
				["Adi", "Ten minutes in app time is about three in real life. Fine."],
			]},
			{"type": "run", "late": "Too late. The customer cancelled.", "need": "vehicle", "text": "Deliver to the sea-facing flat on Marine Drive", "pos": at("sea_flat"), "radius": 8.0, "time": 120.0,
				"load": {"name": "chai", "meter": "SPILLED", "fragile": 0.8, "tip": 40, "lost": "Both chais are now part of Marine Drive. Start again."}},
			{"type": "talk", "speaker": "Uncle", "lines": [
				["Uncle", "Chai is hot. Good boy. No tip, but I'll give you five stars."],
				["Adi", "Five stars. My mother will be thrilled."],
			]},
			{"type": "run", "late": "Too late. The customer cancelled.", "need": "vehicle", "text": "Second drop: bhel for a family at Chowpatty", "pos": at("chowpatty"), "radius": 9.0, "time": 130.0,
				"banter": [
					["ZipZap", "You are 40 seconds behind the average rider."],
					["Adi", "The average rider doesn't stop for cows."],
					["ZipZap", "Cows are not a valid delay reason."],
				]},
		],
	}


static func tapri_1() -> Dictionary:
	return {
		"id": "tapri_1", "title": "Cutting Chai", "strand": "Tapri", "type": "Chase",
		"giver": "Pandu-kaka", "start": at("tapri"), "reward": 80, "requires": ["home_1"],
		"redo": "tapri_car",
		"steps": [
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "Adi! One cutting? On the house, because your face looks like a Monday."],
				["Adi", "Kaka, who's the guy in the shiny shirt photographing your stall?"],
				["Pandu-kaka", "Builder's son. He wants my licence. Forty years this tapri... ARRE! He took it! The licence!"],
				["Adi", "And he's getting into a very expensive car."],
				["Pandu-kaka", "My nephew's bike is right there. Go! Sit on his tail till he loses his nerve!"],
			]},
			{"type": "chase", "text": "Stay on the builder's son's tail", "car": true, "speed": CarChase.CRUISE, "catch": 14.0, "hold": 5.0, "lose": 220.0,
				"path": Places.street_route(at("tapri"), 1400.0, 11, 6)},
			{"type": "talk", "speaker": "Builder's son", "lines": [
				["Builder's son", "OK OK! Take it! Just don't scratch the car, it's my dad's."],
				["Adi", "Tell your dad the tapri isn't moving."],
			]},
			{"type": "goto", "need": "any", "text": "Return the licence to Pandu-kaka", "pos": at("tapri"), "radius": 4.0},
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "You rode faster than my chai boils. Come every morning. I'll teach you the real recipe."],
			], "choices": [
				{"text": "\"Teach me, kaka.\"", "flag": "tapri_apprentice", "rep": "Tapri"},
				{"text": "\"Just keep the chai coming.\"", "flag": "tapri_regular"},
			]},
		],
	}


static func creator_1() -> Dictionary:
	var steps: Array = [
		{"type": "talk", "speaker": "Tanvi", "lines": [
			["Tanvi", "Dada. Dada. Dada. I have to make reels before the sun goes, and you're my cameraman."],
			["Adi", "I'm working."],
			["Tanvi", "You're sitting on a scooter eating my vada pav. Sea curve, Chowpatty, Pandu-kaka's tapri. You record, I dance. Go!"],
		]},
	]
	for spot in [
		["sea_curve", "the sea curve", "Here! Sea behind me. Hold the phone steady and keep me in the frame."],
		["chowpatty", "Chowpatty", "Chowpatty! Sand, sunset and me. Don't you dare cut my head off."],
		["tapri", "Pandu-kaka's tapri", "Last one. Kaka, watch this!"],
	]:
		steps.append({"type": "goto", "need": "vehicle", "text": "Take Tanvi to %s" % spot[1], "pos": at(spot[0]), "radius": 10.0})
		steps.append({"type": "talk", "speaker": "Tanvi", "lines": [["Tanvi", spot[2]]]})
		steps.append({"type": "reel", "id": spot[0], "name": str(spot[1]).capitalize() if spot[0] != "tapri" else "The tapri",
			"text": "Record Tanvi's dance", "pos": at(spot[0]), "seconds": 10.0, "pass": 0.68})
	steps.append({"type": "goto", "need": "vehicle", "text": "Take Tanvi home", "pos": at("tanvi"), "radius": 9.0})
	steps.append({"type": "talk", "speaker": "Tanvi", "lines": [
		["Tanvi", "Okay these are actually good?? You're hired, cameraman."],
		["Adi", "Do I get paid?"],
		["Tanvi", "You get to keep the vada pav you stole."],
	]})
	return {
		"id": "creator_1", "light": "dusk", "title": "Golden Hour Reels", "strand": "Creator", "type": "Reel",
		"giver": "Tanvi", "start": at("tanvi"), "reward": 90, "requires": ["home_1"],
		"companion": "Tanvi", "redo": "reels_ride", "steps": steps,
	}


static func dhol_1() -> Dictionary:
	return {
		"id": "dhol_1", "light": "dusk", "title": "Practice Night", "strand": "Dhol", "type": "Rhythm",
		"giver": "Bhau", "start": at("dhol_maidan"), "reward": 50, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Our second dhol fainted. Heat. You have arms? Good. Strap this on."],
				["Adi", "I've never played a dhol."],
				["Bhau", "Nobody has, the first time. Left hand dha, right hand tin. Follow me."],
			]},
			{"type": "rhythm", "text": "Keep the beat with the troupe", "parade": {"kind": "troupe", "who": ["Adi", "Bhau", "Drummer", "Drummer 2", "Drummer 3", "Drummer 4"]}, "bpm": 100.0, "bars": 8, "pass": 0.6},
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Not bad. Not good either. Come every Thursday until Ganpati."],
			], "choices": [
				{"text": "\"Every Thursday. I'm in.\"", "flag": "dhol_member", "rep": "Dhol"},
				{"text": "\"I'll try...\"", "flag": "dhol_maybe"},
			]},
		],
	}


## Endless side job: pick up at the dark store, drop at a random footpath
## point in the open district, against the clock. Seeded, so repeatable.
static func zipzap_delivery(seed_value: int, month := 6) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var hub := at("zipzap_hub")
	var drop := Places.random_drop(hub, 250.0, 750.0, month, seed_value)
	var dist := drop.distance_to(hub)
	var t := ceilf((dist * 1.6 / 11.0 + 25.0) / 5.0) * 5.0
	var dishes := ["pav bhaji", "a cold coffee", "two dosas", "misal pav", "a birthday cake", "a phone charger", "falooda"]
	return {
		"id": "zipzap", "title": "ZipZap delivery", "strand": "Rider", "type": "Run", "side": true,
		"giver": "ZipZap", "start": hub, "reward": 40 + int(dist / 20.0),
		"steps": [
			{"type": "run", "late": "Too late. The customer cancelled.", "need": "vehicle", "text": "Deliver %s" % dishes[rng.randi() % dishes.size()], "pos": drop, "radius": 7.0, "time": t},
		],
	}
