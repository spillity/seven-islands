class_name StoryAct1
extends RefCounted
## Act 1, June (Girgaon + Marine Drive): Juhi's audition, the KhataKhat debt
## lands at the chawl door, and the Sea Curve night chase. See STORY.md.


static func missions() -> Array[Dictionary]:
	return [pillion_promise(), khatakhat(), sea_curve_night()]


## Juhi rides pillion to her first audition at Chowpatty. She bombs it.
static func pillion_promise() -> Dictionary:
	var scooter_spot: Vector3 = Places.lane_near(MissionDefs.at("adi_chawl"))[0] + Vector3(0, MissionDefs.Y, 0)
	return {
		"id": "a1_juhi", "light": "dusk", "title": "Pillion Promise", "strand": "Extra", "type": "Ride",
		"giver": "Juhi", "start": MissionDefs.at("adi_chawl", 10.0, 6.0), "reward": 150, "companion": "Juhi",
		"month": 6, "requires": ["home_1"],
		"steps": [
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Adi. Emergency. Not a real emergency. A film emergency."],
				["Adi", "Is it the kind where I get fed?"],
				["Juhi", "Open audition at Chowpatty. Assistant director trainee. Mehta-sir's casting guy is taking pitches till sunset."],
				["Juhi", "My local train is cancelled, my auto guy laughed at me, and you have a scooter and no shame."],
				["Adi", "That scooter has a personality, Juhi. It doesn't like weight."],
				["Juhi", "Say one more word about weight and I'll direct your funeral. Chal."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "scooter", "text": "Get on your scooter (Juhi hops on the back)",
				"pos": scooter_spot, "radius": 5.0},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Okay, run my pitch with me. 'A boy delivers chai to every house on one street, and the street falls in love.'"],
				["Adi", "Does he get tips?"],
				["Juhi", "That's the SECOND act, Adi."],
				["Adi", "Pakad ke baith. Hold on. Pothole season."],
			]},
			{"type": "run", "need": "vehicle", "text": "Get Juhi to Chowpatty before the casting tent closes",
				"pos": MissionDefs.at("chowpatty"), "radius": 10.0, "time": 150.0,
				"banter": [
					["Juhi", "Faster! No, slower! My hair is part of the pitch!"],
					["Adi", "Your hair is in my mouth, Juhi."],
					["Juhi", "Then stop talking and lean!"],
				]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("chowpatty", -14.0, 10.0, 3.0), "look": MissionDefs.sight("chowpatty"), "lines": [
					["Casting guy", "Next! Name, experience, one line. Fast, my phone is at four percent."],
					["Juhi", "Juhi. Twenty. Experience: I have watched every film ever made. Twice. My pitch is..."],
				]},
				{"cam": MissionDefs.cam("chowpatty", 5.0, -4.0, 1.6), "look": MissionDefs.sight("chowpatty"), "lines": [
					["Juhi", "A boy delivers chai to... to every... the street. The street loves the... chai?"],
					["Casting guy", "So it's an ad. For chai."],
					["Juhi", "No! It's about longing. And also chai."],
					["Casting guy", "Thank you, beta. We'll call you. We won't, but we'll think about calling you."],
				]},
				{"cam": MissionDefs.cam("chowpatty", 20.0, 18.0, 6.0), "look": MissionDefs.at("chowpatty"), "time": 3.5},
			]},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Well. That was a disaster with a sea view."],
				["Adi", "He was at four percent. Nobody makes good decisions at four percent."],
				["Juhi", "I forgot my own pitch, Adi. My OWN pitch. I've been saying it in the shower for a month."],
				["Juhi", "(laughing) 'It's about longing. And also chai.' Oh god. Put that on my tombstone."],
				["Adi", "Honestly? I'd watch the chai movie."],
				["Juhi", "You'd watch anything with free food in it."],
			], "choices": [
				{"text": "\"You'll be the one shouting 'cut' one day. Watch.\"", "flag": "juhi_cheered", "rep": "Extra"},
				{"text": "\"Longing. And also chai.\" (tease her)", "flag": "juhi_teased"},
			]},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "...Okay. Next audition, you're coming with me. As my driver. And my audience."],
				["Adi", "Unpaid?"],
				["Juhi", "Paid in vada pav. Industry standard. Now drop me home before Aai calls you a vagabond again."],
			]},
			{"type": "goto", "need": "vehicle", "text": "Ride Juhi back to Girgaon",
				"pos": MissionDefs.at("adi_chawl", 10.0, 6.0), "radius": 9.0},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Thanks, Adi. Seriously. Most people would've said 'films are not a real job'."],
				["Adi", "Aai says delivery isn't a real job either. We're both fake employed."],
				["Juhi", "Fake employed. That's my next film's title. Bye, hero."],
			]},
		],
	}


## Raju from KhataKhat comes to the door. Tanvi's secret loan comes out.
static func khatakhat() -> Dictionary:
	var door := MissionDefs.at("adi_chawl")
	return {
		"id": "a1_debt", "title": "KhataKhat", "strand": "Home", "type": "Story",
		"giver": "Aai", "start": MissionDefs.at("adi_chawl", -4.0, 3.0), "reward": 100,
		"month": 6, "requires": ["a1_juhi", "rider_1"],
		"steps": [
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Adi, there is a man outside asking for Tanvi. He has a helmet with a sticker that says 'KhataKhat'."],
				["Adi", "Probably a delivery. Tanvi orders lip gloss every other day."],
				["Aai", "Delivery boys don't stand like that. He's standing like a landlord. Go see."],
			]},
			{"type": "goto", "need": "foot", "text": "Go to the chawl door", "pos": door, "radius": 4.0},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("adi_chawl", 4.0, 5.0, 1.7), "look": MissionDefs.sight("adi_chawl"), "lines": [
					["Raju", "Namaste, namaste! Raju. KhataKhat Instant Loans. 'Money in minutes, tension for life.' That's not the official slogan."],
					["Adi", "Okay... who are you looking for?"],
					["Raju", "Miss Tanvi More. Loan amount ₹18,000. Processing fee, late fee, convenience fee, inconvenience fee... total today: ₹40,000."],
					["Adi", "चालीस हज़ार?! For eighteen?!"],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -3.0, 2.0, 1.5), "look": MissionDefs.sight("adi_chawl"), "lines": [
					["Tanvi", "Dada... don't shout. Please. Not in front of the whole building."],
					["Aai", "Tanvi. What is he saying?"],
					["Tanvi", "The fees, Aai. The coaching fees were due and you were doing double shifts and I didn't want... it was one tap. The app said 'zero tension'."],
					["Raju", "Zero tension for the first week, madam. After that, full tension. It's in the terms. Page forty."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", 12.0, -8.0, 7.0), "look": MissionDefs.at("adi_chawl"), "lines": [
					["Uncle", "(from the balcony) Everything okay, More-vahini?"],
					["Aai", "Everything is wonderful, Joshi-kaka! Go back to your news!"],
				]},
			]},
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "I was going to pay it back from my reels. I have eleven thousand followers, dada. Eleven."],
				["Adi", "Eleven thousand followers and not one of them is paying your fees?"],
				["Tanvi", "They called me. Every day. They messaged my friends. They messaged my TEACHER, dada."],
				["Aai", "And you said nothing. To me. Your mother. Who knows when you've eaten one extra biscuit."],
				["Tanvi", "I'm sorry, Aai. I'm so sorry."],
			], "choices": [
				{"text": "Hug her. \"We'll sort it. Together.\"", "flag": "tanvi_forgiven", "rep": "Home"},
				{"text": "\"Do you know how many deliveries ₹40,000 is?!\"", "flag": "tanvi_scolded"},
			]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("adi_chawl", 3.0, 4.0, 1.6), "look": MissionDefs.sight("adi_chawl"), "lines": [
					["Raju", "Very emotional. Beautiful. Ten out of ten. Now, as security, I'll take the phone."],
					["Tanvi", "My phone?! My whole life is on that!"],
					["Raju", "Exactly, madam. That's why it's good security. Ta-ta, family!"],
				]},
				{"cam": MissionDefs.cam("adi_chawl", -10.0, 14.0, 2.5), "look": MissionDefs.at("adi_chawl", 0.0, 12.0), "lines": [
					["Adi", "अबे! Oye! Give that back!"],
					["Raju", "(revving away) Forty thousand, hero! Or the phone goes to my cousin's shop in Lamington Road!"],
				]},
			]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Forty thousand. And Visarjan in three months. Ganpati Bappa has a sense of humour this year."],
				["Adi", "Aai, I'll handle it."],
				["Aai", "You'll handle it. You say that the way other people say 'bless you'."],
				["Aai", "Go find your sister. She ran down the stairs crying. And Adi... be soft. She's seventeen."],
			]},
			{"type": "goto", "need": "foot", "text": "Find Tanvi in the lane", "pos": MissionDefs.at("tanvi"), "radius": 5.0},
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "Don't. I know. I'm an idiot."],
				["Adi", "You're not an idiot. You're an idiot with eleven thousand followers. That's called an influencer."],
				["Tanvi", "(half laughing) Shut up."],
				["Tanvi", "Listen. My phone has location sharing on. My old laptop can see it. He's not at any shop, dada."],
				["Tanvi", "He's parked on Marine Drive. Eating corn. Like a villain on holiday."],
			]},
		],
	}


## Tentpole: chase Raju along Marine Drive, grab the phone, shake the cop.
static func sea_curve_night() -> Dictionary:
	var curve := MissionDefs.at("sea_curve")
	return {
		"id": "a1_seacurve", "light": "dusk", "title": "Sea Curve Night", "strand": "Home", "type": "Chase",
		"giver": "Tanvi", "start": MissionDefs.at("tanvi", 3.0, 0.0), "reward": 1500,
		"month": 6, "requires": ["a1_debt"], "advance_month": 7,
		"steps": [
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "He's still there. The sea curve, right by the parapet. The dot hasn't moved in ten minutes."],
				["Adi", "The scooter won't catch a bike. Whose motorbike is that?"],
				["Tanvi", "Building's. Sort of. Ganesh-dada leaves the key on the tyre. Everyone knows. Nobody says."],
				["Adi", "Okay. I'm borrowing it. Not stealing. Borrowing with intent to return."],
				["Tanvi", "Dada, be careful. And if you get the phone, DON'T read my chats."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "motorbike", "text": "Take the motorbike parked near Tanvi",
				"pos": MissionDefs.at("tanvi", 6.0, 4.0), "radius": 7.0},
			{"type": "run", "need": "vehicle", "text": "Get to Marine Drive before Raju moves",
				"pos": curve, "radius": 25.0, "time": 140.0,
				"banter": [
					["Tanvi", "(on the laptop) He's still there. He has bought a second corn."],
					["Adi", "Who eats two corns with a stolen phone in his pocket?"],
					["Tanvi", "(on the laptop) Somebody who has done this many times, dada."],
				]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("sea_curve", -18.0, 6.0, 2.2), "look": MissionDefs.sight("sea_curve"), "lines": [
					["Raju", "(on the phone) Haan, boss. Phone collected. Girl's crying, brother's useless, mother is scary. Standard family."],
					["Raju", "This bhutta is incredible, by the way. Lemon, chilli, salt. Art."],
				]},
				{"cam": MissionDefs.cam("sea_flat", 0.0, 0.0, 24.0), "look": MissionDefs.sight("sea_curve"), "time": 3.0},
				{"cam": MissionDefs.cam("sea_curve", 6.0, -3.0, 1.5), "look": MissionDefs.sight("sea_curve"), "lines": [
					["Adi", "Raju-bhai! Nice night, no? Good corn?"],
					["Raju", "The useless brother! साला, how did you... (throws the corn) Bye!"],
				]},
			]},
			{"type": "chase", "text": "Chase Raju's bike off the sea curve towards Chowpatty", "speed": 10.0, "catch": 4.5, "lose": 90.0,
				"path": Places.street_route(curve, 800.0, 2)},
			{"type": "talk", "speaker": "Raju", "lines": [
				["Raju", "Arre, arre! Okay! Stop! You'll scratch the bike, it's on EMI!"],
				["Adi", "The phone. Now."],
				["Raju", "Take it, take it! Phone is just security, hero. The loan is still the loan."],
				["Adi", "(grabbing it) Then send me the bill. Without the inconvenience fee."],
				["Constable", "OYE! You two! What is this tamasha on my Marine Drive? Stop right there!"],
				["Raju", "(grinning) Ooh. Your problem now. Bye-bye!"],
			]},
			{"type": "escape", "level": 1, "text": "A constable saw the scuffle. Lose the police"},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("chowpatty", -12.0, 8.0, 2.0), "look": MissionDefs.sight("chowpatty"), "lines": [
					["Adi", "(panting) Got it. Got it. Tanvi's whole life. Eleven thousand followers."],
				]},
				{"cam": MissionDefs.cam("chowpatty", 10.0, 4.0, 1.6), "look": MissionDefs.sight("chowpatty"), "lines": [
					["Raju", "(rolling up slowly, helmet off) Nice riding, hero. Really. I'm impressed."],
					["Raju", "But listen. Phones I don't need. KhataKhat has your address, your building, your mother's number."],
					["Raju", "₹40,000 by Visarjan, hero. Not one day late. Ganpati Bappa Morya!"],
				]},
				{"cam": MissionDefs.cam("chowpatty", 60.0, 40.0, 30.0), "look": MissionDefs.at("sea_curve"), "time": 4.0, "lines": [
					["Raju", "(on the phone, riding off) Boss? Girgaon, Shanti Niwas. Yes. That makes nineteen doors."],
				]},
			]},
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "(on a borrowed phone) Dada?! The dot moved! Did you... is that you?"],
				["Adi", "It's me. I have your phone. And a slight criminal record. Not officially."],
				["Tanvi", "You're actually insane. Thank you. Did you read my chats?"],
				["Adi", "No. I read one. You call me 'the scooter guy' to your friends?"],
				["Tanvi", "...Come home. What do we do about the forty thousand?"],
			], "choices": [
				{"text": "\"We pay it. Every rupee. I'll ride double shifts.\"", "flag": "debt_vow", "rep": "Home"},
				{"text": "\"Leave it to me. I'll find a faster way.\"", "flag": "debt_shortcut"},
			]},
			{"type": "goto", "need": "any", "text": "Bring Tanvi's phone home", "pos": MissionDefs.at("tanvi"), "radius": 6.0},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "You chased a loan agent. On a stolen bike. Along Marine Drive. At night."],
				["Adi", "Borrowed bike, Aai."],
				["Aai", "(hugging them both) Idiots. Both of you. My idiots. Now eat, the dal is cold."],
			]},
		],
	}
