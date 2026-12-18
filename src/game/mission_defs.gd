class_name MissionDefs
extends RefCounted
## The June missions in Girgaon and Marine Drive, as data. Each mission is a
## list of steps the MissionRunner plays in order. Step types:
##   talk     {speaker, lines: [[who, text]...], choices: [{text, flag, rep}]}
##   goto     {pos, radius, text, need: "foot"|"vehicle"|"any", vehicle: kind}
##   run      goto with a time limit in seconds (fail when it runs out)
##   chase    {path: [Vector3...], speed, catch, lose, text}
##   snap     {targets: [{id, name, pos, range}], text}
##   rhythm   {bpm, bars, pass, text}
## Positions are on footpaths (road line +- 9 m) so the greybox and the
## art blocks agree. Names are placeholders from story v2.

const Y := CityLayout.KERB_H


static func p(x: float, z: float) -> Vector3:
	return Vector3(x, Y, z)


static func all() -> Array[Dictionary]:
	return [home_1(), rider_1(), tapri_1(), creator_1(), dhol_1()]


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
		if state.is_done(m.id):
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
		"giver": "Aai", "start": p(509, 1340), "reward": 0,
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
			{"type": "goto", "need": "vehicle", "vehicle": "scooter", "text": "Get on your scooter", "pos": p(505, 1330), "radius": 4.0},
			{"type": "goto", "need": "vehicle", "text": "Ride to the ZipZap dark store", "pos": p(891, 1250), "radius": 8.0},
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
		"giver": "ZipZap", "start": p(891, 1250), "reward": 120, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "NEW ORDER: 2 masala chai + 1 bun maska. Sea-facing flat, Marine Drive. Promise: 10 minutes."],
				["Adi", "Ten minutes in app time is about three in real life. Fine."],
			]},
			{"type": "run", "need": "vehicle", "text": "Deliver to the sea-facing flat on Marine Drive", "pos": p(309, 1460), "radius": 8.0, "time": 120.0},
			{"type": "talk", "speaker": "Uncle", "lines": [
				["Uncle", "Chai is hot. Good boy. No tip, but I'll give you five stars."],
				["Adi", "Five stars. My mother will be thrilled."],
			]},
			{"type": "run", "need": "vehicle", "text": "Second drop: bhel for a family at Chowpatty", "pos": p(309, 1060), "radius": 9.0, "time": 90.0},
		],
	}


static func tapri_1() -> Dictionary:
	return {
		"id": "tapri_1", "title": "Cutting Chai", "strand": "Tapri", "type": "Chase",
		"giver": "Pandu-kaka", "start": p(650, 1409), "reward": 80, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "Adi! One cutting? On the house, because your face looks like a Monday."],
				["Adi", "Kaka, who's the guy in the shiny shirt photographing your stall?"],
				["Pandu-kaka", "Builder's boy. He wants my licence. Forty years this tapri... ARRE! He took it! The licence!"],
			]},
			{"type": "chase", "text": "Catch the builder's boy", "speed": 5.0, "catch": 2.2, "lose": 60.0,
				"path": [p(660, 1409), p(791, 1409), p(809, 1409), p(809, 1591), p(791, 1609), p(609, 1609), p(591, 1591), p(591, 1409), p(509, 1409)]},
			{"type": "talk", "speaker": "Builder's boy", "lines": [
				["Builder's boy", "OK OK! Take it. I'm just an intern, bro. Unpaid."],
				["Adi", "Then you're doing a really good job for nobody."],
			]},
			{"type": "goto", "need": "any", "text": "Return the licence to Pandu-kaka", "pos": p(650, 1409), "radius": 4.0},
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "You ran faster than my chai boils. Come every morning. I'll teach you the real recipe."],
			], "choices": [
				{"text": "\"Teach me, kaka.\"", "flag": "tapri_apprentice", "rep": "Tapri"},
				{"text": "\"Just keep the chai coming.\"", "flag": "tapri_regular"},
			]},
		],
	}


static func creator_1() -> Dictionary:
	return {
		"id": "creator_1", "title": "Golden Hour Reel", "strand": "Creator", "type": "Snap",
		"giver": "Tanvi", "start": p(509, 1360), "reward": 60, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "Dada. Dada. Dada. I need three shots for my reel before the sun goes."],
				["Adi", "I'm working."],
				["Tanvi", "You're sitting on a scooter eating my vada pav. Sea curve, Chowpatty, and Pandu-kaka's tapri. Go!"],
			]},
			{"type": "snap", "text": "Take the three shots for Tanvi's reel", "targets": [
				{"id": "sea_curve", "name": "The sea curve", "pos": Vector3(240, 2.0, 1700), "range": 140.0},
				{"id": "chowpatty", "name": "Chowpatty beach", "pos": Vector3(250, 2.0, 1050), "range": 90.0},
				{"id": "tapri", "name": "Pandu-kaka's tapri", "pos": Vector3(650, 1.2, 1404), "range": 40.0},
			]},
			{"type": "goto", "need": "any", "text": "Bring the shots back to Tanvi", "pos": p(509, 1360), "radius": 5.0},
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "Okay these are actually good?? Who taught you framing?"],
				["Adi", "Three years of delivering to film sets. You pick things up."],
			]},
		],
	}


static func dhol_1() -> Dictionary:
	return {
		"id": "dhol_1", "title": "Practice Night", "strand": "Dhol", "type": "Rhythm",
		"giver": "Bhau", "start": p(650, 1609), "reward": 50, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Our second dhol fainted. Heat. You have arms? Good. Strap this on."],
				["Adi", "I've never played a dhol."],
				["Bhau", "Nobody has, the first time. Left hand dha, right hand tin. Follow me."],
			]},
			{"type": "rhythm", "text": "Keep the beat with the troupe", "bpm": 100.0, "bars": 8, "pass": 0.6},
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
static func zipzap_delivery(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var hub := p(891, 1250)
	var drop := hub
	for i in 40:
		var vertical := rng.randf() < 0.5
		var line := rng.randi_range(4, 15) * 100.0 if vertical else rng.randi_range(11, 19) * 100.0
		var side := 9.0 if rng.randf() < 0.5 else -9.0
		var along := rng.randf_range(20.0, 80.0) + 100.0 * (rng.randi_range(11, 19) if vertical else rng.randi_range(3, 13))
		drop = p(line + side, along) if vertical else p(along, line + side)
		if drop.distance_to(hub) > 250.0 and MapLayout.is_land(MapLayout.lot_kind_at(drop)) and drop.x > 300 and drop.x < 1390:
			break
	var dist := drop.distance_to(hub)
	var t := ceilf((dist * 1.6 / 11.0 + 25.0) / 5.0) * 5.0
	var dishes := ["pav bhaji", "a cold coffee", "two dosas", "misal pav", "a birthday cake", "a phone charger", "falooda"]
	return {
		"id": "zipzap", "title": "ZipZap delivery", "strand": "Rider", "type": "Run", "side": true,
		"giver": "ZipZap", "start": hub, "reward": 40 + int(dist / 20.0),
		"steps": [
			{"type": "run", "need": "vehicle", "text": "Deliver %s" % dishes[rng.randi() % dishes.size()], "pos": drop, "radius": 7.0, "time": t},
		],
	}
