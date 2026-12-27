class_name StoryAct4
extends RefCounted
## Act 4, September (the mills) and the finale: Mandal Night, Rider Convoy,
## Balcony, and Visarjan with its three endings. All positions are built
## inside the functions, because Places needs the map loaded.


static func missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = [StoryGuns.mill_compound(), mandal_night(), rider_convoy(), balcony()]
	out.append_array(StoryMatch.missions())
	out.append(visarjan())
	return out


static func mandal_night() -> Dictionary:
	return {
		"id": "a4_dhol", "light": "dusk", "title": "Mandal Night", "strand": "Dhol", "type": "Rhythm",
		"giver": "Bhau", "start": MissionDefs.at("mills"), "reward": 300,
		"month": 9, "requires": ["a3_cost"],
		"steps": [
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Adi. You came. I was about to give your dhol to a boy from Lalbaug who claps on the off-beat."],
				["Adi", "Bhau, I've been busy. Floods, loans, a lawyer who isn't a lawyer..."],
				["Bhau", "Everybody is busy. The mandal doesn't care. Ten days to Visarjan, and tonight we practise in the mill compound."],
				["Juhi", "He's faster now, Bhau. 116. My phone's metronome is already scared."],
				["Bhau", "116 for twelve bars, no stopping. The tasha boys will eat you alive if you drag."],
				["Adi", "No pressure, then."],
				["Bhau", "Pressure is the only thing a dhol understands. Strap in."],
			]},
			{"type": "rhythm", "text": "Hold the mandal beat at 116 for twelve bars", "parade": {"kind": "troupe", "who": ["Adi", "Bhau", "Juhi", "Drummer", "Drummer 2", "Drummer 3", "Drummer 4"]}, "bpm": 116.0, "bars": 12, "pass": 0.6},
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Hm."],
				["Adi", "\"Hm\" good or \"hm\" go home?"],
				["Bhau", "\"Hm\" means the uncle on the third floor stopped complaining and started dancing. That's the only review that matters."],
				["Bhau", "On Visarjan you walk in the front row. Next to me. Don't make me regret it."],
				["Juhi", "Front row. Your Aai is going to film the entire thing vertically."],
			], "choices": [
				{"text": "\"Front row. I won't drop a beat.\"", "flag": "dhol_front_row", "rep": "Dhol"},
				{"text": "\"Second row is also very nice, Bhau...\"", "flag": "dhol_back_row"},
			]},
		],
	}


static func rider_convoy() -> Dictionary:
	return {
		"id": "a4_convoy", "title": "Rider Convoy", "strand": "Rider", "type": "Run",
		"giver": "ZipZap", "start": MissionDefs.at("byculla"), "reward": 260,
		"month": 9, "requires": ["a3_cost"],
		"steps": [
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "FESTIVE SURGE! 40 modak boxes for a mandal near the racecourse. Promise: 10 minutes. Rider rating at risk."],
				["Adi", "Forty boxes. One scooter. The app thinks I'm a goods train."],
				["Rider", "Not alone you won't, bhai. Remember the flood night? You towed my bike out of knee-deep water."],
				["Rider", "Six of us are free. Split the boxes. ZipZap can't see who rides together."],
				["Adi", "A convoy? Bhai, that's the most organised thing I've ever done."],
			]},
			{"type": "run", "need": "vehicle", "text": "Lead the convoy with the modak boxes to the racecourse mandal", "pos": MissionDefs.at("racecourse"), "radius": 10.0, "time": 150.0,
				"load": {"name": "modaks", "meter": "SQUASHED", "fragile": 0.75, "tip": 90, "lost": "That is no longer forty boxes of modak. That is one large modak. Again!"},
				"banter": [
					["Rider", "Behind you, bhai! All six! We look like a wedding!"],
					["Adi", "Nobody brake hard! There are forty boxes of happiness here!"],
					["ZipZap", "Unusual rider activity detected. Are you... helping each other?"],
					["Adi", "Mute. Mute. How do you mute this thing?"],
				]},
			{"type": "talk", "speaker": "Auntie", "lines": [
				["Auntie", "Seven boys, seven boxes, all on time? Arre, who trained you people?"],
				["Adi", "Nobody, Auntie. We just hate the countdown timer."],
				["Auntie", "Take two modaks each. Not three. I am counting."],
			]},
			{"type": "run", "need": "vehicle", "text": "Back-haul the empty crates to the mills before the slot closes", "pos": MissionDefs.at("mills", 10.0, 6.0), "radius": 10.0, "time": 140.0},
			{"type": "talk", "speaker": "Rider", "lines": [
				["Rider", "Listen. Visarjan day, roads shut, app goes mad. But if your mandal needs anything, you message the group."],
				["Rider", "Water bottles, a tow, a shortcut, a guy to hold the banner. Riders' word."],
				["Adi", "Riders' word? Since when do we have a motto?"],
				["Rider", "Since five minutes. Don't spoil it."],
			], "choices": [
				{"text": "\"Riders' word. Visarjan, all of us.\"", "flag": "convoy_promise", "rep": "Rider"},
				{"text": "\"Just bring water, bhai. And the shortcut.\"", "flag": "convoy_water"},
			]},
		],
	}


static func _modaks() -> Dictionary:
	return {"name": "plate of modaks", "meter": "DROPPED", "fragile": 0.7, "tip": 40, "lost": "Forty modaks, one gutter. Aai heard it from the third floor. She is making more. Again!"}


static func balcony() -> Dictionary:
	var street := MissionDefs.sight("adi_chawl")
	return {
		"id": "a4_aai", "title": "Balcony", "strand": "Home", "type": "Run",
		"giver": "Aai", "start": MissionDefs.at("adi_chawl"), "reward": 0,
		"month": 9, "requires": ["a3_cost"],
		"steps": [
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("adi_chawl", -18.0, 12.0, 6.0), "look": street + Vector3(0, 3.5, 0), "time": 3.5},
				{"cam": MissionDefs.cam("adi_chawl", 4.0, 3.0, 6.0), "look": street + Vector3(-10, 4.0, -4), "lines": [
					["Aai", "Pressure cooker is off. The building is quiet for once. Sit, both of you. Balcony."],
					["Adi", "The balcony is one metre wide, Aai."],
					["Aai", "Then sit sideways. Like the clothes on the line."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -6.0, -2.0, 6.5), "look": street + Vector3(4, 4.0, 2), "lines": [
					["Tanvi", "Aai... I'm sorry. I took the loan because I didn't want to be one more bill on this table."],
					["Tanvi", "And then the app called you. And Dada fought a man on Marine Drive. For my phone."],
					["Adi", "Technically I fell on him. Strategically."],
				]},
			]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "You think I was angry? Arre, पगली. I was scared."],
				["Aai", "A stranger at my door, saying my daughter's name like it's a number on his list. That night I didn't sleep."],
				["Aai", "Angry is easy. Angry I can do while making chapatis. Scared sits in the stomach."],
				["Tanvi", "I'll pay it back. Reels, tuition, whatever."],
				["Aai", "We will pay it back. This house doesn't do anything alone. Not even fights."],
				["Aai", "And you, Mister Yes-To-Everything. Visarjan is next week. I'm still waiting for your answer."],
				["Adi", "I know, Aai. This time I'm actually thinking about it."],
				["Aai", "Wonderful. Think fast."],
			], "choices": [
				{"text": "Hug Tanvi: \"Bas. It's done. We're together.\"", "flag": "forgave_tanvi", "rep": "Home"},
				{"text": "\"No more secrets. From anyone. Including me.\"", "flag": "no_more_secrets", "rep": "Home"},
				{"text": "Make a terrible joke so nobody cries.", "flag": "balcony_joke"},
			]},
			{"type": "talk", "speaker": "Tanvi", "if_flag": "balcony_joke", "lines": [
				["Adi", "On the bright side, our family is now famous with a loan app. That's basically a celebrity."],
				["Tanvi", "You're so stupid. ...Thank you."],
			]},
			{"type": "talk", "speaker": "Tanvi", "if_flag": "forgave_tanvi", "lines": [
				["Tanvi", "Dada, if you squeeze any harder my phone will need a loan too."],
				["Aai", "Let him. He only hugs once a year. On my birthday. Under protest."],
			]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Enough crying. Forty modaks, nineteen doors. Everyone who signed that paper thinks they are alone. Go and tell them they are not."],
				["Adi", "Aai, that's a resistance movement. With snacks."],
				["Aai", "It is dinner. If one modak falls, you are the resistance movement."],
			]},
			{"type": "run", "need": "foot", "meet": "Uncle", "text": "Take the modaks round to Joshi-kaka. Smooth hands, no sudden stops", "pos": MissionDefs.at("adi_chawl", 13.0, -36.0), "radius": 4.0, "time": 70.0, "late": "The modaks went cold and three doors went to sleep. Aai is warming them up.", "load": _modaks(),
				"banter": [
					["Tanvi", "(call) Dada, I made a group. 'Nineteen Doors'. Forty-one people and one uncle sending good morning flowers."],
				]},
			{"type": "run", "need": "foot", "meet": "Fruitwala", "text": "Next plate: the shops down the lane, before the lights come on", "pos": MissionDefs.at("adi_chawl", 12.0, 34.0), "radius": 4.0, "time": 70.0, "late": "The modaks went cold and three doors went to sleep. Aai is warming them up.", "load": _modaks(),
				"banter": [
					["Uncle", "Adi! I also signed. I thought it was only me. I told my wife it was a gas form."],
					["Adi", "It's nineteen of us, kaka. Don't sign anything else. Have a modak."],
				]},
			{"type": "run", "need": "foot", "meet": "Old Lady", "text": "Last plate: everyone is waiting at the chawl gate", "pos": MissionDefs.at("adi_chawl", 6.0, 4.0), "radius": 4.0, "time": 70.0, "late": "The modaks went cold and three doors went to sleep. Aai is warming them up.", "load": _modaks(),
				"banter": [
					["Fruitwala", "Nobody signs? NOBODY signs? Then I also don't sign! Give me two modaks!"],
					["Old Lady", "Beta, I signed three times. He had such nice shoes."],
				]},
			{"type": "talk", "speaker": "Uncle", "lines": [
				["Uncle", "So it is decided. Nobody opens for the red file. Nobody signs. And nobody tells my wife about the gas form."],
				["Adi", "Nineteen doors, kaka. One building."],
				["Uncle", "Very nice line. Now where is the last modak? I counted forty. There were thirty-nine."],
			]},
		],
	}


static func visarjan() -> Dictionary:
	var mills := MissionDefs.sight("mills")
	var sea := MissionDefs.sight("chowpatty") + Vector3(-30, 0, 220)
	var beach := MissionDefs.sight("chowpatty") + Vector3(0, 0, 45)
	return {
		"id": "a4_visarjan", "light": "dusk", "title": "Visarjan", "strand": "Home", "type": "Finale",
		"giver": "Bhau", "start": MissionDefs.at("mills"), "reward": 15000,
		"month": 9, "requires": ["a4_aai", "a4_dhol", "a4_parade"], "final": true, "sets": ["hero"],
		"steps": [
			# --- The procession leaves the mills ---
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("mills", -40.0, 30.0, 14.0), "look": mills + Vector3(0, 6, 0), "time": 4.0},
				{"cam": MissionDefs.cam("mills", -12.0, 8.0, 3.0), "look": mills, "lines": [
					["Bhau", "Old mill gate. My father played here when the sirens still meant shift change."],
					["Bhau", "Today the chimney doesn't smoke. Today the street does the work."],
					["Bhau", "And look at the banner, front-row boy. The mandal voted. It says 'Led by Adi of Shanti Niwas'. Don't cry on my dhol."],
				]},
				{"cam": MissionDefs.cam("mills", 15.0, -10.0, 2.2), "look": mills + Vector3(-6, 0, 4), "lines": [
					["Juhi", "Gulal, flowers, a thousand people and one very nervous delivery boy. I should be filming this."],
					["Aai", "I AM filming this. Adi, smile. Not like that. Like a human."],
					["Tanvi", "Aai, you're on the front camera. We can only see your ear."],
				]},
				{"cam": MissionDefs.cam("mills", 0.0, 22.0, 6.0), "look": mills + Vector3(0, 1, -10), "lines": [
					["Bhau", "Dhols up. Tashas ready. We walk all the way to the sea, and nobody drops the beat."],
				]},
			]},
			{"type": "rhythm", "text": "Lead the procession: keep the dhol-tasha together", "title": "Front row", "bpm": 120.0, "bars": 14, "pass": 0.55,
				"parade": {"kind": "truck", "from": MissionDefs.at("mills"), "to": MissionDefs.at("byculla"), "who": ["Bhau", "Adi", "Rider", "Spot boy", "Fruitwala", "Peon", "Dhobi-mama", "Ramesh", "Raju"]},
				"banter": [
					["Crowd", "Ganpati Bappa... MORYA!"],
					["Auntie", "That's him! The boy with the bus! Adi! ADI! Look here!"],
					["Crowd", "Dus minute! Dus minute! Dus minute!"],
					["Bhau", "Don't look at them! Look at the beat! ...Okay. Look at them once."],
				]},
			# --- Raju and the collection box ---
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Adi. ADI. The collection box. The man in the KhataKhat jacket just walked off with it."],
				["Adi", "Raju? On Visarjan? From a mandal? Bhai has no shame, only a jacket."],
				["Bhau", "Go. I'll cover your side. And Adi, bring it back before my blood pressure finishes the procession."],
			]},
			{"type": "chase", "text": "Catch Raju before he loses you in the crowd", "speed": 5.2, "catch": 2.2, "lose": 60.0,
				"path": Places.street_route(MissionDefs.at("mills"), 450.0, 917)},
			{"type": "talk", "speaker": "Raju", "lines": [
				["Raju", "Ok ok ok! Stop! I have asthma. Emotional asthma."],
				["Adi", "You stole a mandal's box, Raju. Today."],
				["Raju", "KhataKhat is finished, thanks to you! And the app STILL fired me. By itself! Push notification! \"Your services are no longer required 🙏\". With the folded-hands emoji, bro!"],
				["Raju", "No salary, no incentive, and my bike EMI is with... another loan app. I am a recovery agent who needs recovering."],
				["Adi", "So you thought, let me rob the one thing everyone in the street is watching."],
				["Raju", "In hindsight, the planning was weak."],
			], "choices": [
				{"text": "Take the box. \"Go home, Raju. Delete those apps.\"", "flag": "let_raju_go", "rep": "Home"},
				{"text": "Walk him to Havaldar Shinde at the barricade.", "flag": "raju_to_shinde"},
			]},
			{"type": "talk", "speaker": "Raju", "if_flag": "let_raju_go", "lines": [
				["Raju", "You're... letting me go? After I took your sister's phone?"],
				["Adi", "I grabbed it back on Marine Drive. You cried more than she did."],
				["Raju", "Hero. Honestly. If you ever need a recovery agent, don't. Bad profession."],
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "raju_to_shinde", "lines": [
				["Havaldar Shinde", "Collection box thief, on Visarjan. Raju, even my lathi is embarrassed for you."],
				["Raju", "Saheb, can I at least walk with the procession? I'll carry water."],
				["Havaldar Shinde", "You'll carry water for the constables till midnight. Adi, go. Your Bhau is waving like a windmill."],
			]},
			{"type": "goto", "need": "foot", "text": "Return the collection box to the mandal", "pos": MissionDefs.at("mills", 6.0, 10.0), "radius": 5.0},
			{"type": "talk", "speaker": "Bhau", "lines": [
				["Bhau", "Box is back. Good. Your dhol is on that handcart. You lead from here; I'm keeping the beat with the boys."],
				["Juhi", "It's a long walk to Chowpatty. Walk it, ride beside it, just don't lose it."],
			]},
			{"type": "talk", "speaker": "Rider", "if_flag": "convoy_promise", "lines": [
				["Rider", "Riders' word, bhai. Six bikes clearing the side lanes. Water, shortcuts, banner, everything. Go."],
			]},
			# --- To the sea ---
			{"type": "goto", "need": "any", "text": "Lead the procession west through Tardeo", "pos": MissionDefs.at("tardeo"), "radius": 14.0},
			{"type": "goto", "need": "any", "text": "Lead the procession to Girgaon Chowpatty", "pos": MissionDefs.at("chowpatty"), "radius": 12.0},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("chowpatty", 30.0, 25.0, 9.0), "look": sea + Vector3(0, 8, 0), "time": 4.0},
				{"cam": MissionDefs.cam("chowpatty", -8.0, 30.0, 2.0), "look": beach, "lines": [
					["Bhau", "Slowly now. Nobody pushes. Let her go with the same love we brought her with."],
					["Aai", "Every year I cry here. Every year I say I won't."],
				]},
				{"cam": MissionDefs.cam("chowpatty", 6.0, 50.0, 2.5), "look": sea + Vector3(0, 10, 0), "lines": [
					["Juhi", "Look at that sun. If I shot this in a film they'd say it's too much."],
					["Adi", "Everything here is too much. That's the whole city."],
				]},
				{"cam": MissionDefs.cam("chowpatty", -15.0, 40.0, 4.0), "look": beach + Vector3(0, 1, 0), "time": 3.0},
			]},
			# --- The answer ---
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "So. Visarjan. Sea, sunset, your mother, your sister, your best friend, one sweaty dhol man."],
				["Bhau", "Present."],
				["Aai", "You promised an answer by today. What are you going to DO, Adi?"],
				["Adi", "ZipZap offered me hub supervisor. Fixed salary. PF. A chair. An actual chair, Aai. And from a chair I can kill the ten-minute timer."],
				["Adi", "Pinto is out on bail. He sent a cake. He wants to sell ME now. Adi biscuits, Adi loans, my face on every bus. Big money. He says it's legal. Mostly. Spiritually."],
				["Juhi", "And there's the film school form I filled for you and you pretended not to see. Mehta-sir needs an AD trainee. With me."],
				["Tanvi", "Dada, whatever it is, don't say \"yes\" to all three. I'm begging."],
			], "choices": [
				{"text": "\"I'll take the hub job. Fix it from the inside. Stay with you all.\"", "flag": "ending_family", "rep": "Home"},
				{"text": "\"Pinto's cake. Sell the face while it's famous. I'll fix the rest later.\"", "flag": "ending_pinto", "rep": "Fixer"},
				{"text": "\"Film school. AD work with Juhi. My own thing.\"", "flag": "ending_own", "rep": "Extra"},
			]},
			# --- Ending: family ---
			{"type": "cutscene", "if_flag": "ending_family", "shots": [
				{"cam": MissionDefs.cam("zipzap_hub", -10.0, 8.0, 3.0), "look": MissionDefs.sight("zipzap_hub"), "lines": [
					["ZipZap", "CONGRATULATIONS, HUB SUPERVISOR ADITYA! Your new KPI: other people's ten minutes."],
					["Adi", "I have a lanyard. I have a chair. The chair has wheels. I am a king."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -16.0, 10.0, 6.0), "look": MissionDefs.sight("adi_chawl") + Vector3(0, 4, 0), "lines": [
					["Tanvi", "It's official. The court cancelled every KhataKhat loan. All nineteen doors. Mine says \"Balance: zero.\" I took a screenshot."],
					["Aai", "Frame that screenshot. Next to your college photo. Above the TV."],
				]},
				{"cam": MissionDefs.cam("sea_curve", 10.0, -6.0, 2.0), "look": MissionDefs.sight("sea_curve") + Vector3(-40, 0, 60), "lines": [
					["Juhi", "You're good at it, you know. Keeping everyone together."],
					["Adi", "Some nights I still look at the film sets when I ride past. Then I go home and the dal is hot."],
				]},
			]},
			{"type": "talk", "speaker": "Aai", "if_flag": "ending_family", "lines": [
				["Aai", "You chose us. I won't pretend that's small. But don't let the chair eat your whole life, haan?"],
				["Adi", "Sundays are for the dhol and Pandu-kaka. The chair can wait."],
			]},
			# --- Ending: Pinto ---
			{"type": "cutscene", "if_flag": "ending_pinto", "shots": [
				{"cam": MissionDefs.cam("fort_fountain", -8.0, 6.0, 2.5), "look": MissionDefs.sight("fort_fountain"), "lines": [
					["Pinto", "Partner! Welcome back to the setting of settings. Adi Biscuits. Adi Helmets. And this one, my favourite: Adi Instant Loans."],
					["Adi", "Loans, Pinto?"],
					["Pinto", "Your face, my small letters. People trust that face. That's the whole beauty of it."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -14.0, 8.0, 6.0), "look": MissionDefs.sight("adi_chawl") + Vector3(0, 4, 0), "lines": [
					["Tanvi", "There's a new app going round my college. It has your photo on it, dada. Two of my friends have already taken a loan."],
					["Aai", "New fridge, new phone, new shoes. And a son who comes home at two in the night and doesn't say where from."],
				]},
				{"cam": MissionDefs.cam("sea_flat", 0.0, -12.0, 3.0), "look": MissionDefs.sight("sea_flat") + Vector3(-30, 0, 40), "lines": [
					["Juhi", "You look rich, Adi. You also look tired. Those used to be different looks."],
					["Adi", "One more year. Then I'm out. Pinto says everyone gets out."],
					["Juhi", "Pinto says a lot of things."],
				]},
			]},
			{"type": "talk", "speaker": "Aai", "if_flag": "ending_pinto", "lines": [
				["Aai", "I'm not going to shout. I'm only going to keep the light on until you come home."],
				["Adi", "Aai, it's fine. It's all \"settings\"."],
				["Aai", "Settings change, beta. Your face also changes. Keep an eye on both."],
			]},
			# --- Ending: own path ---
			{"type": "cutscene", "if_flag": "ending_own", "shots": [
				{"cam": MissionDefs.cam("the_terminus", -10.0, 10.0, 2.5), "look": MissionDefs.sight("the_terminus"), "lines": [
					["Mehta-sir", "New AD trainee! Can you hold a walkie, manage 200 extras and get me chai in under four minutes?"],
					["Adi", "Sir, I did ten-minute deliveries for a year. Four minutes is a holiday."],
				]},
				{"cam": MissionDefs.cam("azad_maidan", 6.0, -8.0, 4.0), "look": MissionDefs.sight("azad_maidan"), "lines": [
					["Juhi", "Rolling! ...Adi, you just yelled \"order picked up\" instead of \"action\"."],
					["Adi", "Muscle memory. It'll pass. Mostly."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -16.0, 10.0, 6.0), "look": MissionDefs.sight("adi_chawl") + Vector3(0, 4, 0), "lines": [
					["Tanvi", "Loans cancelled, nineteen doors safe, fees paid from Dada's stipend and my reels. Slow, but it's ours."],
					["Aai", "Night shoots, day classes, no money. You've chosen the hardest one, you idiot. I'm so proud I could slap you."],
				]},
			]},
			{"type": "talk", "speaker": "Juhi", "if_flag": "ending_own", "lines": [
				["Juhi", "First film, I'll direct, you'll AD. Second film, you direct, I'll complain."],
				["Adi", "Deal. Call sheet says chai at six, dreams at seven."],
			]},
			# --- Callbacks to earlier choices ---
			{"type": "talk", "speaker": "Aai", "if_flag": "promise_aai", "lines": [
				["Aai", "In June you said \"I'll figure it out, promise.\" I didn't believe you. I'm saying it now so it's on record: you did."],
			]},
			{"type": "talk", "speaker": "Pandu-kaka", "if_flag": "tapri_apprentice", "lines": [
				["Pandu-kaka", "Sunday morning, my apprentice. Ginger first, then the leaves, then patience. You still boil it too fast."],
				["Adi", "Forty years and you're still correcting me, kaka."],
			]},
			{"type": "talk", "speaker": "Bhau", "if_flag": "dhol_member", "lines": [
				["Bhau", "Every Thursday, like you promised. Next year you teach the new boys. God help them."],
			]},
			{"type": "talk", "speaker": "Tanvi", "if_flag": "paid_debt_part", "lines": [
				["Tanvi", "That first money you gave Aai in July? She never spent it on the debt. She bought my exam books. Don't tell her I told you."],
			]},
			{"type": "talk", "speaker": "Juhi", "if_flag": "kept_cut", "lines": [
				["Juhi", "You know that cut you kept from Pinto in July? You still check over your shoulder at Kalbadevi. Just saying."],
				["Adi", "Habit."],
				["Juhi", "Guilt is also a habit."],
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "told_shinde", "lines": [
				["Havaldar Shinde", "You told me the truth at the dock when lying was easier. I remember that, Adi. In this job, I remember very few things."],
			]},
			{"type": "talk", "speaker": "Juhi", "if_flag": "blood_on_hands", "lines": [
				["Juhi", "You don't talk about August. Or the mill. That's fine. I won't ask."],
				["Juhi", "Just... don't carry it into the water with the idol, okay? Let something go today."],
				["Adi", "(Some things don't float, Juhi.)"],
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "lied_shinde", "lines": [
				["Havaldar Shinde", "That night at the dock you lied to my face and ran. I knew your father. I let it go once. Only once."],
				["Adi", "I know, saheb. I'm sorry."],
			]},
			{"type": "cutscene", "if_flag": "flood_rescue", "shots": [
				{"cam": MissionDefs.cam("market_hall", -10.0, 8.0, 3.0), "look": MissionDefs.sight("market_hall"), "lines": [
					["Auntie", "That's the boy! Flood night, he pulled my sack of onions AND my husband out of the water. In that order, but still."],
					["Adi", "Your husband said onions first, Auntie."],
				]},
			]},
			{"type": "cutscene", "if_flag": "flood_ledger", "shots": [
				{"cam": MissionDefs.cam("tapri", -8.0, 6.0, 2.5), "look": MissionDefs.sight("tapri"), "lines": [
					["Pandu-kaka", "This morning the ward officer came himself and cut the red tape. With my own bun knife. He asked for a selfie and a cutting."],
					["Adi", "Kaka... the ledger. That was me."],
					["Pandu-kaka", "I know, beta. I always knew. You broke it, and then you fixed it for the whole city. Drink. Being sorry also goes better with chai."],
				]},
			]},
			{"type": "talk", "speaker": "Tanvi", "if_flag": "forgave_tanvi", "lines": [
				["Tanvi", "Since the balcony, no secrets. Okay, small secrets. Reels-level secrets."],
			]},
			{"type": "talk", "speaker": "Raju", "if_flag": "let_raju_go", "lines": [
				["Raju", "Bhai! New job! I deliver for ZipZap now. Ten-minute promise. I'm always late. Customers are very rude."],
				["Adi", "Welcome to the other side, Raju."],
			]},
			{"type": "talk", "speaker": "Rider", "if_flag": "convoy_promise", "lines": [
				["Rider", "Group is called \"Riders' Word\" now. 340 members. We fixed a pothole last week. Illegally. With love."],
			]},
			# --- The city stays open ---
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("sea_curve", 0.0, -20.0, 30.0), "look": MissionDefs.sight("sea_curve") + Vector3(-80, 0, 120), "lines": [
					["Adi", "Seven islands, stitched into one loud, impossible city. And I still haven't seen half of it."],
				]},
				{"cam": MissionDefs.cam("chowpatty", 0.0, 30.0, 6.0), "look": sea + Vector3(0, 4, 0), "lines": [
					["Juhi", "So? What now, hero?"],
					["Adi", "Now? Now I ride."],
				]},
			]},
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "THE END... of this chapter. Bombay is still open: deliveries, fares, chai and side jobs are waiting all over the city."],
			]},
		],
	}
