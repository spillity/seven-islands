class_name StoryMoments
extends RefCounted
## Mumbai Moments: one-minute surprises between missions. Somebody on the
## street waves Adi over, he helps (or doesn't), and it is never the same
## kind of thing twice in a row. Moments (src/game/moment_director.gd) picks
## and places them. Also the lines the city says back to him as he gets known.

const KINDS := ["ball", "wallet", "auto", "dabbas", "tourist", "baraat", "eggs", "stall", "thief", "race", "selfie"]

## Said by people he passes, once each: [mission that must be done, who, line].
const ECHOES := [
	["rider_1", "Uncle", "Arre, five-star boy! My chai was hot!"],
	["tapri_1", "Rider", "Bhai, you chased a sports car on a bike? For CHAI?"],
	["dhol_1", "Auntie", "Was that you on the dhol on Thursday? My windows are still shaking."],
	["a1_seacurve", "Fruitwala", "I saw your video from Marine Drive! You look taller in it."],
	["a2_extra", "Peon", "Sir! Sir! Say it! Say 'Hmm'!"],
	["a2_tarp", "Uncle", "Best chai of my life, in that rain. Best tarp also."],
	["a3_pankhudi", "Old Lady", "Honest meter, loud horn! That's the boy!"],
	["a3_rhea", "Spot boy", "Raw local king! One photo, king!"],
	["a3_paniraat", "Fruitwala", "On the house, bhai. Any fruit. After that night, any fruit."],
	["a4_convoy", "Rider", "Riders' word, bhai! Riders' word!"],
	["a4_bus", "Constable", "Drive slowly, hero. No, okay, drive how you want."],
	["a4_parade", "Crowd", "Dus minute! Dus minute!"],
	["a4_parade", "Auntie", "Adi beta! Have you eaten? The whole city is asking!"],
	["a4_parade", "Uncle", "I told everybody. I gave him five stars FIRST."],
	["a4_parade", "Banker", "My office wants to name a lift after you!"],
]


const COURSE_TRIES := 16
const CROSSING_REACH := 4.0          ## metres off a crossing that still counts as using it


## Where a race from `at` ends: somewhere whose road there crosses no railway,
## so a train cannot decide it. {to, metres by road, clear}. If nowhere is
## clear, the first place tried: the clock then waits at a shut gate.
static func race_course(at: Vector3, month: int, seed_value: int) -> Dictionary:
	var first := {}
	for i in COURSE_TRIES:
		var to := Places.random_drop(at, 300.0, 520.0, month, seed_value + 1 + i * 7)
		var path := Navigator.find(MapData.get_map(), at, to, month, true)
		var c := {"to": to, "metres": Navigator.length(path), "clear": not uses_crossing(path)}
		if c.clear and c.metres <= 900.0:
			return c
		if first.is_empty():
			first = c
	return first


## True when a route (world x, z) goes over a level crossing.
static func uses_crossing(path: PackedVector2Array) -> bool:
	for l in TransitNet.get_net().lines:
		for c in l.crossings:
			var p: Vector3 = l.point(float(c.s))
			var q := Vector2(p.x, p.z)
			for i in range(1, path.size()):
				if Geometry2D.get_closest_point_to_segment(q, path[i - 1], path[i]).distance_to(q) < float(c.w) * 0.5 + CROSSING_REACH:
					return true
	return false


## The moment `kind` starting at `at` (a footpath point), or {}.
static func make(kind: String, at: Vector3, month: int, seed_value: int) -> Dictionary:
	var near := Places.random_drop(at, 130.0, 260.0, month, seed_value)
	var far := Places.random_drop(at, 300.0, 520.0, month, seed_value + 1)
	var walk := Places.street_route(at, 260.0, seed_value, month)
	var run_m := 0.0                   # race: metres by road
	if kind == "race":
		var course := race_course(at, month, seed_value)
		far = course.to
		run_m = course.metres
	var m := {"id": "moment", "moment": kind, "side": true, "strand": "Street", "type": "Moment", "giver": "", "start": at, "month": month}
	match kind:
		"ball":
			m.merge({"title": "One Ball Left", "who": "Spot boy", "reward": 60, "steps": [
				{"type": "talk", "speaker": "Spot boy", "lines": [
					["Spot boy", "Bhaiya! Our ball went in Mehra-aunty's window. She's sleeping next to it. She has eleven balls already."],
					["Adi", "Why don't you ask her?"],
					["Spot boy", "Sunny asked in 2019. We don't talk about Sunny."]]},
				{"type": "sneak", "who": "Old Lady", "item": "ball", "asleep": true, "pos": at, "seconds": 5.0, "nerve": 0.45, "text": "Get the ball back without waking Mehra-aunty", "fail": "\"WHO IS THERE?\" Everybody is gone in two seconds. That makes twelve balls."},
				{"type": "talk", "speaker": "Spot boy", "lines": [
					["Spot boy", "He did it! LEGEND! You can bat first, bhaiya. No, second. No, you can field."]]}]})
		"wallet":
			m.merge({"title": "Dropped Something", "who": "Auntie", "reward": 40, "steps": [
				{"type": "talk", "speaker": "Auntie", "lines": [
					["Auntie", "Beta! That man dropped his wallet and he's running for a train! I would run, but look at me and look at these sandals."]]},
				{"type": "chase", "text": "Catch the man who dropped his wallet", "speed": 4.6, "catch": 2.4, "lose": 70.0, "path": walk},
				{"type": "talk", "speaker": "Banker", "lines": [
					["Banker", "Why are you CHASING me? I have nothing! ...Oh. I really do have nothing. That's my wallet."],
					["Adi", "There's forty rupees in it, madam. I ran for forty rupees."],
					["Banker", "It has my daughter's drawing in it. Take the forty. Thank you."]]}]})
		"auto":
			m.merge({"title": "Push Start", "who": "Rider", "reward": 120, "steps": [
				{"type": "talk", "speaker": "Rider", "lines": [
					["Rider", "Bhai, one hand! The auto went into the pothole. The pothole has been here longer than the auto."]]},
				{"type": "haul", "what": "auto", "who": "Rider", "pos": at, "seconds": 34.0, "flood": false, "text": "Pull the auto out: A and D in turn. Hold SPACE when it rolls back", "fail": "It rolled back in. The pothole wins today."},
				{"type": "talk", "speaker": "Rider", "lines": [
					["Rider", "It's out! Three governments couldn't do that. Here, take, take."]]}]})
		"dabbas":
			m.merge({"title": "Somebody's Lunch", "who": "Peon", "reward": 160, "steps": [
				{"type": "talk", "speaker": "Peon", "lines": [
					["Peon", "Brother, my cycle chain is finished and forty people's lunch is on it. In my whole life one dabba was late. ONE. I still think about it."],
					["Adi", "Give. Where?"]]},
				{"type": "run", "need": "any", "text": "Get the dabbas to the office. Keep them level", "pos": near, "radius": 7.0, "time": ceilf(at.distance_to(near) * 1.5 / 5.0 + 35.0),
					"load": {"name": "lunch", "meter": "SPILLED", "fragile": 0.9, "tip": 60, "lost": "Forty lunches, one road. The dogs send their thanks."}, "late": "Lunch time is over. Forty people ate biscuits."}]})
		"tourist":
			m.merge({"title": "Local Guide", "who": "Foreigner Aunty", "reward": 200, "steps": [
				{"type": "talk", "speaker": "Foreigner Aunty", "timer": 9.0, "spotted": "She has opened the map on her phone. The tour is over.", "lines": [
					["Foreigner Aunty", "Excuse me! Are you a guide? This building, how old is it?"]], "choices": [
					{"text": "\"Older than my grandmother, madam, and in better shape.\"", "sus": 0.0, "then": [["Foreigner Aunty", "Oh, wonderful! Harold, write that down!"]]},
					{"text": "\"It's a bank.\"", "sus": 0.5, "then": [["Foreigner Aunty", "Oh. It looked so historical."]]},
					{"text": "\"Four thousand years.\"", "sus": 0.6, "then": [["Foreigner Aunty", "With an air conditioner?"]]}]},
				{"type": "talk", "speaker": "Foreigner Aunty", "timer": 8.0, "spotted": "She has opened the map on her phone. The tour is over.", "lines": [
					["Foreigner Aunty", "And why is everybody honking?"]], "choices": [
					{"text": "\"They're angry.\"", "sus": 0.4, "then": [["Foreigner Aunty", "All of them? All day?"]]},
					{"text": "\"It's how we say 'I am here'. One honk hello, two honks move, three honks family.\"", "sus": 0.0, "then": [["Foreigner Aunty", "That's the loveliest thing I've ever heard. Honk honk honk, dear!"]]},
					{"text": "\"What honking?\"", "sus": 0.3, "then": [["Foreigner Aunty", "Pardon? I can't hear you!"]]}]},
				{"type": "talk", "speaker": "Foreigner Aunty", "lines": [
					["Foreigner Aunty", "Best guide of the entire trip. Here, for you. Do you do weddings?"]]}]})
		"baraat":
			m.merge({"title": "Uninvited Guest", "who": "Uncle", "reward": 150, "steps": [
				{"type": "talk", "speaker": "Uncle", "lines": [
					["Uncle", "You! You have a dhol face! Our drummer is stuck in traffic and the groom has been on the horse for forty minutes. Both of them are unhappy."]]},
				{"type": "rhythm", "text": "Play the groom in", "title": "Somebody's wedding", "parade": {"kind": "troupe", "who": ["Adi", "Drummer", "Drummer 2", "Drummer 3"]}, "bpm": 118.0, "bars": 7, "pass": 0.55, "fail": "The horse sat down."},
				{"type": "talk", "speaker": "Uncle", "lines": [
					["Uncle", "The HORSE danced! Did you see? Eat, eat. Tell anyone who asks that you're from the bride's side."]]}]})
		"eggs":
			m.merge({"title": "Three Hundred Eggs", "who": "Fruitwala", "reward": 180, "steps": [
				{"type": "talk", "speaker": "Fruitwala", "lines": [
					["Fruitwala", "Bhai, you have a vehicle? Three hundred eggs for the bakery, and my tempo man has discovered love. Slowly, haan? They're EGGS."]]},
				{"type": "goto", "need": "vehicle", "bring": "scooter", "vehicle": "scooter", "text": "Get on a scooter", "pos": at, "radius": 22.0},
				{"type": "run", "need": "vehicle", "text": "Take the eggs to the bakery. Gently", "pos": far, "radius": 8.0, "time": ceilf(at.distance_to(far) * 1.5 / 8.0 + 45.0),
					"load": {"name": "eggs", "meter": "CRACKED", "fragile": 1.35, "tip": 120, "lost": "Omelette. Three hundred of them."}, "late": "The bakery made eggless cake. They say it's healthier."}]})
		"stall":
			m.merge({"title": "Two Minutes Only", "who": "Dhobi-mama", "reward": 140, "steps": [
				{"type": "talk", "speaker": "Dhobi-mama", "lines": [
					["Dhobi-mama", "Beta, hold my brother's stall. Two minutes. He has gone to the toilet and there is a queue. There, not here."]]},
				{"type": "serve", "orders": 6, "seconds": 13.0, "pos": at, "pass": 0.5, "text": "Hold the stall for two minutes", "who": ["Rider", "Auntie", "Peon", "Uncle", "Constable"], "fail": "The queue has moved to the next stall. So has the brother."}]})
		"thief":
			m.merge({"title": "Stop That Boy", "who": "Old Lady", "reward": 130, "steps": [
				{"type": "talk", "speaker": "Old Lady", "lines": [
					["Old Lady", "MY BAG! That one, that one! He took my bag! My teeth are in it!"]]},
				{"type": "chase", "text": "Catch the bag thief", "speed": 5.2, "catch": 2.2, "lose": 65.0, "path": walk},
				{"type": "talk", "speaker": "Old Lady", "lines": [
					["Old Lady", "Teeth, glasses, one toffee. All here. The toffee is for you. No, no arguments. Eat it in front of me."]]}]})
		"race":
			m.merge({"title": "First One to the Signal", "who": "Green Rider", "reward": 220, "lost_title": "RACE LOST", "steps": [
				{"type": "talk", "speaker": "Green Rider", "lines": [
					["Green Rider", "ZipZap, ha? I'm with the green app. We say you people are slow. My bike's there. Beat my time and I'll delete my own app."]]},
				{"type": "goto", "need": "vehicle", "vehicle": "motorbike", "bring": "motorbike", "text": "Take the green-app rider's motorbike", "pos": at, "radius": 22.0},
				{"type": "run", "need": "vehicle", "text": "Beat the green app's time", "pos": far, "radius": 9.0, "time": ceilf(maxf(at.distance_to(far) * 1.45, run_m) / 10.5 + 14.0), "gate_holds_clock": true, "late": "\"Slow, slow, slow.\" He has taken a screenshot."}]})
		"selfie":
			m.merge({"title": "One Photo, King", "who": "Tourist girl", "reward": 0, "steps": [
				{"type": "talk", "speaker": "Tourist girl", "lines": [
					["Tourist girl", "Oh my god. It's you. It's HIM. Say the filter line!"],
					["Adi", "\"This is my Bombay, and it doesn't care about your...\""],
					["Tourist girl", "AAAH! My mother doesn't believe me. Talk to my mother."]], "choices": [
					{"text": "\"Aunty, your daughter is very brave. She stopped me in the middle of the road.\"", "then": [["Tourist girl", "She says you're too thin and she's sending food. It's done. You're family."]]},
					{"text": "\"Aunty, please tell her to study.\"", "then": [["Tourist girl", "TRAITOR! ...She says she loves you."]]}]}]})
		_:
			return {}
	return m
