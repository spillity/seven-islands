class_name StoryAct3
extends RefCounted
## Act 3, August: Colaba. Salim-chacha's last kaali-peeli, Rhea's "raw local"
## reel, Pinto's dock job, the flood night and its cost. Ends by opening
## September (the mills).


static func missions() -> Array[Dictionary]:
	return [last_pankhudi(), raw_local(), dock_pass(), StoryGuns.safety_setting(), pani_raat(), someone_pays()]


## Street point beside a place (for steps that need a parked vehicle).
static func _lane(id: String, east := 0.0, south := 0.0) -> Vector3:
	return Places.lane_near(MissionDefs.at(id, east, south))[0] + Vector3(0, MissionDefs.Y, 0)


static func last_pankhudi() -> Dictionary:
	return {
		"id": "a3_pankhudi", "title": "Last Pankhudi", "strand": "Meter", "type": "Fares",
		"giver": "Salim-chacha", "start": MissionDefs.at("colaba_causeway", 6.0, 4.0), "reward": 300,
		"month": 8, "requires": ["a2_sona"],
		"steps": [
			{"type": "talk", "speaker": "Salim-chacha", "lines": [
				["Salim-chacha", "बेटा, इधर आ। You ride the little ZipZap scooter, na? Can you drive a proper gaadi?"],
				["Adi", "Chacha, I can drive anything with wheels. Once I drove a handcart through market-lane traffic."],
				["Salim-chacha", "My knee has gone on strike. Union rules, it says no clutch today."],
				["Salim-chacha", "Thirty-eight years on this stand. Once there were forty of us here. Now? Me and a pigeon."],
				["Salim-chacha", "The pigeon doesn't have a licence. So it is you. Bring a kaali-peeli to the stand, any one. Mine's resting like me."],
				["Adi", "Meter down, chacha. Adi Taxi Service is open."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "taxi", "text": "Bring a black-and-yellow taxi to Salim-chacha's stand on the Causeway",
				"pos": MissionDefs.at("colaba_causeway", 10.0, 0.0), "radius": 22.0},
			{"type": "talk", "speaker": "Foreigner Aunty", "lines": [
				["Foreigner Aunty", "Hello! The big old hotel by the water, please. The one on every postcard."],
				["Adi", "Waterfront. Done. Meter is on, madam, no 'tourist rate'."],
				["Salim-chacha", "(from the pavement) Shabaash! That's how we did it. Honest meter, loud horn."],
				["Foreigner Aunty", "Is it always this... loud?"],
				["Adi", "This is the quiet version, madam. Wait for Ganpati."],
			]},
			{"type": "run", "need": "vehicle", "vehicle": "taxi", "text": "Fare 1: drop the aunty at the waterfront",
				"pos": MissionDefs.at("waterfront_palace", 0.0, 10.0), "radius": 14.0, "time": 95.0},
			{"type": "talk", "speaker": "Runaway Bride", "lines": [
				["Foreigner Aunty", "Lovely! Keep the change. What is 'change' in Hindi?"],
				["Adi", "छुट्टा. And thank you, it's literally the first tip I've had this month."],
				["Runaway Bride", "TAXI! Go. Go go go. Nariman Point, the registrar's office. My wedding is in five minutes."],
				["Adi", "Congratulations, madam! Why are you climbing in through the window?"],
				["Runaway Bride", "Because my uncles are at the door. They have a different groom. I have the correct one. DRIVE!"],
			]},
			{"type": "run", "need": "vehicle", "vehicle": "taxi", "text": "Fare 2: get the bride to her own wedding. Her uncles are behind you",
				"pos": MissionDefs.at("nariman_point", 0.0, 0.0), "radius": 15.0, "time": 125.0, "pursuit": 2, "late": "The registrar went for lunch. In Bombay, that's until Tuesday. Again!",
				"boxed": "The uncles boxed you in and gave you a lecture on family values. Again!",
				"banter": [
					["Runaway Bride", "That's Bunty-uncle! He's bumping us! He gave me a toaster last week!"],
					["Adi", "Madam, hold the toaster memories and hold the seat!"],
					["Runaway Bride", "Left! No, the other left! Oh, I love this taxi!"],
					["Adi", "Sixty years old and she's outrunning an SUV. Did you hear that, Salim-chacha? SIXTY!"],
				]},
			{"type": "talk", "speaker": "Old Lady", "lines": [
				["Runaway Bride", "He's there! With the garlands! Upside down, but he's there! Bhaiya, you are invited to everything I ever do!"],
				["Adi", "Go, go! Sign first, cry later!"],
				["Old Lady", "What a lovely girl. Beta, Causeway. Salim's stand. Is this Salim's taxi? It smells like Salim's taxi."],
				["Adi", "Agarbatti and old leather? Yes, aunty. He's resting his knee."],
				["Old Lady", "Forty years he drove me to the market on Tuesdays. Tell him Kamala sent you."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "taxi", "text": "Fare 3: take Kamala-aunty back to Salim's stand",
				"pos": MissionDefs.at("colaba_causeway", 10.0, 0.0), "radius": 18.0},
			{"type": "talk", "speaker": "Salim-chacha", "lines": [
				["Old Lady", "Salim! Your boy drives like you. Too fast and very polite."],
				["Salim-chacha", "Kamala-ji! Arre, my Tuesday passenger. You came."],
				["Salim-chacha", "Adi, they want to scrap the old Pankhudis. Too old, they say. They make the city look 'untidy'."],
				["Salim-chacha", "Untidy. Sixty years we carried this city in our laps. Now we are untidy."],
				["Adi", "Chacha, untidy is the only honest thing left on this road."],
				["Salim-chacha", "हाहा! Take your money. And come drive her sometimes. A taxi that sits gets sad."],
			], "choices": [
				{"text": "\"Sundays are yours, chacha.\"", "flag": "salim_sundays", "rep": "Meter"},
				{"text": "\"I'll try, chacha... busy month.\"", "flag": "salim_maybe"},
			]},
		],
	}


static func raw_local() -> Dictionary:
	return {
		"id": "a3_rhea", "light": "dusk", "title": "Raw Local", "strand": "Creator", "type": "Dares",
		"giver": "Rhea", "start": MissionDefs.at("waterfront_palace", -8.0, 6.0), "reward": 250,
		"month": 8, "requires": ["a2_sona"],
		"steps": [
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "Oh my god. Stop. Don't move. You are SO raw. Like, so unfiltered."],
				["Adi", "I just came out of a taxi, madam. I'm mostly sweat."],
				["Rhea", "Sweat is content, babe. I'm Rhea. Two point one mil. I'm doing a series: 'South Bombay Through Local Eyes'."],
				["Rhea", "My eyes are, like, from Bandra, so they don't count. I need YOUR eyes. And your face. For the vibe."],
				["Adi", "What does the vibe pay?"],
				["Rhea", "Exposure! And two-fifty. Okay three hundred. Okay two-fifty, my manager's watching."],
			]},
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "So we're live. Like, right now. Nine thousand people. They vote on what you do. Say hi!"],
				["Adi", "Hi. What do you mean, 'on what I do'?"],
				["Rhea", "Dare one! 'Carry twelve cutting chais down the Causeway. Running.' Eighty-eight percent said yes!"],
				["Adi", "Who are the twelve percent? I want to marry them."],
			]},
			{"type": "run", "need": "foot", "text": "DARE 1: run the tray of chai to the Causeway stalls. Smooth, no sudden stops", "pos": MissionDefs.at("colaba_causeway", 4.0, 0.0), "radius": 7.0, "time": 110.0,
				"load": {"name": "chai tray", "meter": "SPILLED", "fragile": 0.7, "tip": 80, "lost": "Twelve glasses. Zero chai. The comments are only crying-laughing faces. Again!"},
				"banter": [
					["Rhea", "(on the live) Guys, he's doing it! He's actually doing it! Forty rupees on the pigeon!"],
					["Adi", "Side! Side please! Hot chai! Side!"],
					["Rhea", "(on the live) Someone in Nagpur says your elbows are wrong!"],
				]},
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "Thirty thousand watching! Dare two: 'Local King versus the Causeway drummers.' These boys drum for tourists all day. Keep up or buy them lunch."],
				["Adi", "Bhau, forgive me. I'm about to use your dhol for the internet."],
			]},
			{"type": "rhythm", "text": "DARE 2: keep up with the Causeway drummers", "title": "Street battle", "parade": {"kind": "troupe", "who": ["Adi", "Drummer", "Drummer 2", "Drummer 3", "Drummer 4", "Drummer 5"]}, "labels": ["DHUM", "TAK"], "bpm": 112.0, "bars": 8, "pass": 0.58, "fail": "The drummers are ordering lunch. On you. Again!"},
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "A HUNDRED thousand! Okay, last one. Top comment. 'Walk into the Raj Mahal Palace like you own it.'"],
				["Adi", "I once delivered a sandwich there. They made me use the lift for vegetables."],
			]},
			{"type": "goto", "need": "any", "text": "DARE 3: walk up to the doorman of the Raj Mahal Palace", "pos": MissionDefs.at("waterfront_palace", -2.0, 4.0), "radius": 6.0},
			{"type": "talk", "speaker": "Doorman", "timer": 8.0, "spotted": "\"The vegetable lift is on the left, sir.\" A hundred thousand people saw that. Again!", "lines": [
				["Doorman", "Good evening, sir. Are you... staying with us?"],
			], "choices": [
				{"text": "\"Staying? I'm deciding whether to buy.\"", "sus": 0.1, "then": [["Doorman", "To buy. Of course, sir. The... whole hotel, sir?"]]},
				{"text": "\"Yes. No. Is there a right answer?\"", "sus": 0.5, "then": [["Doorman", "There is, sir. That was not it."]]},
				{"text": "\"I'm with ZipZap.\"", "sus": 0.7, "then": [["Doorman", "Ah."]]},
			]},
			{"type": "talk", "speaker": "Doorman", "timer": 8.0, "spotted": "\"The vegetable lift is on the left, sir.\" A hundred thousand people saw that. Again!", "lines": [
				["Doorman", "And your car, sir? I did not see it arrive."],
			], "choices": [
				{"text": "\"It's a scooter.\"", "sus": 0.5, "then": [["Doorman", "How... modern, sir."]]},
				{"text": "\"I sent it back. It was the wrong shade of black.\"", "sus": 0.0, "then": [["Doorman", "It happens so often, sir. Please accept my sympathy."]]},
				{"text": "\"Which car? Who said car?\"", "sus": 0.45, "then": [["Doorman", "Nobody, sir. Nobody said car."]]},
			]},
			{"type": "talk", "speaker": "Doorman", "timer": 7.0, "spotted": "\"The vegetable lift is on the left, sir.\" A hundred thousand people saw that. Again!", "lines": [
				["Doorman", "And the name, sir, for the register?"],
			], "choices": [
				{"text": "\"Rider number 4471.\"", "sus": 0.5, "then": [["Doorman", "Four thousand... how many of you ARE there?"]]},
				{"text": "\"If you have to ask, I'm at the wrong hotel.\"", "flag": "hotel_king", "sus": 0.0, "then": [["Doorman", "Forgive me, sir. This way, sir. Mind the step, sir. WELCOME, sir!"]]},
				{"text": "\"Raja. King Raja. The First.\"", "sus": 0.35, "then": [["Doorman", "King King the First. ...Welcome, Your Majesty."]]},
			]},
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "He BOWED. The doorman BOWED! Two hundred thousand people just screamed in, like, eleven languages!"],
				["Adi", "I sat on a sofa that costs more than my building. For nine seconds. Then a man offered me a cold towel and I said thank you too many times."],
				["Rhea", "Now say the closing line. Look into the lens."],
				["Adi", "\"This is my Bombay, and it doesn't care about your filter.\" Who wrote this?"],
				["Rhea", "ChatSomething. Posted. Captioned: 'my raw local king 👑'. Hashtag humble."],
				["Adi", "Please don't call me a king. My mother reads Instagram. She'll want rent."],
			]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("waterfront_palace", -14.0, 12.0, 2.2), "look": MissionDefs.sight("waterfront_palace"), "lines": [
					["Rhea", "Babe. BABE. Forty thousand views. In eleven minutes. Your face is trending in, like, Pune."],
					["Adi", "Pune? What did Pune ever do to me?"],
				]},
				{"cam": MissionDefs.cam("waterfront_palace", 6.0, 18.0, 1.6), "look": MissionDefs.at("waterfront_palace", -8.0, 6.0), "lines": [
					["Tanvi", "(text) DADA WHY ARE YOU ON MY FEED WITH A BANDRA GIRL. 'raw local king' 💀💀💀"],
					["Juhi", "(text) The framing is good. The line is criminal. Call me."],
					["ZipZap", "Congrats Rider #4471! You've been featured. Your daily target is now 25% higher. Keep shining ✨"],
				]},
				{"cam": MissionDefs.cam("waterfront_palace", -3.0, 4.0, 1.5), "look": MissionDefs.at("waterfront_palace", -8.0, 6.0), "lines": [
					["Pinto", "(voice note) Adi-boss! Famous! Very good setting. Also very bad setting. Now everybody knows your face, haan? Come see me."],
					["Adi", "Fame is two minutes old and it's already doing EMIs."],
				]},
			]},
			{"type": "talk", "speaker": "Rhea", "lines": [
				["Rhea", "Part two tomorrow? 'Local King Tries Sushi'. They'll eat it up. Literally."],
				["Adi", "If I do part two, I want the chaiwala in it. Pandu-kaka, Girgaon. Forty years. Tag him."],
				["Rhea", "Is he... raw?"],
				["Adi", "He's been boiling since 1985."],
			], "choices": [
				{"text": "\"Tag Pandu-kaka's tapri or no part two.\"", "flag": "rhea_tapri_tag", "rep": "Tapri"},
				{"text": "\"Double the money and I'll eat anything.\"", "flag": "rhea_paid", "rep": "Creator"},
			]},
		],
	}


static func dock_pass() -> Dictionary:
	return {
		"id": "a3_dock", "light": "dusk", "weather": {"rain": 0.6, "dark": 0.45}, "title": "Dock Pass", "strand": "Fixer", "type": "Drive",
		"giver": "Pinto", "start": MissionDefs.at("colaba_tip", -6.0, -8.0), "reward": 400,
		"month": 8, "requires": ["a2_sona"],
		"steps": [
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Adi-boss! My famous client! Sit, sit. This is a pure, clean, vegetarian setting."],
				["Pinto", "Twelve boxes of printer cartridges. Very innocent. Your ZipZap tempo is at the hub in Girgaon, my cousin loaded it."],
				["Adi", "Why does a printer cartridge need to go to a dock at night?"],
				["Pinto", "Because printers, Adi, are very... international. Don't open the boxes. Ink stains."],
				["Adi", "The last time you said 'innocent' I swapped a necklace in a jewellery shop."],
				["Pinto", "And the debt went down, no? Setting is setting. Tempo, dock, done. Four hundred, cash, no GST."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "text": "Take the ZipZap tempo at the Girgaon hub (Pinto's 'cartridges' are in the back)",
				"pos": _lane("zipzap_hub", 15.0, 0.0), "radius": 9.0},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "text": "Drive the tempo down to Colaba",
				"pos": MissionDefs.at("colaba_causeway", 0.0, 20.0), "radius": 24.0,
				"banter": [
					["Adi", "(Printer cartridges. They're ticking. No, that's the indicator.)"],
					["Pinto", "(call) Adi-boss! Drive normally! What is this 'normally' face I can feel from here?"],
					["Adi", "(Every signal is green tonight. That has never happened to me. Even the city wants me to do something stupid.)"],
				]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("colaba_causeway", 12.0, 30.0, 3.0), "look": MissionDefs.at("colaba_causeway", 0.0, 20.0), "lines": [
					["Havaldar Shinde", "ए, tempo! Side me lo. Side me. Haan, you. Engine off."],
				]},
				{"cam": MissionDefs.cam("colaba_causeway", -4.0, 18.0, 1.6), "look": MissionDefs.sight("colaba_causeway"), "lines": [
					["Havaldar Shinde", "Arre... More-bai's boy? Aditya? The raw local king?"],
					["Adi", "You watched the reel, Shinde-kaka?"],
					["Havaldar Shinde", "My whole chowki watched it. Twelve times. The sub-inspector does your line in the mess."],
				]},
				{"cam": MissionDefs.cam("colaba_causeway", 3.0, 26.0, 1.4), "look": MissionDefs.at("colaba_causeway", 0.0, 20.0), "time": 2.5},
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "lines": [
				["Havaldar Shinde", "ZipZap tempo at eleven at night, going to the dock. What's in the back, beta?"],
				["Adi", "...Printer cartridges."],
				["Havaldar Shinde", "Printer cartridges. In August. In the rain. To a ship."],
				["Havaldar Shinde", "I know your mother. I know her sabudana vada. Don't make me tell her anything bad over it."],
				["Havaldar Shinde", "So. One more time. Whose boxes, going where?"],
			], "choices": [
				{"text": "\"ZipZap order, kaka. Rush delivery.\" (lie)", "flag": "lied_shinde", "rep": "Fixer"},
				{"text": "\"Pinto's boxes. I don't know what's inside.\" (truth)", "flag": "told_shinde", "rep": "Home"},
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "lied_shinde", "lines": [
				["Havaldar Shinde", "Rush delivery. Hm. Then you won't mind if I open one box—"],
				["Adi", "Sorry kaka. Really, really sorry."],
				["Havaldar Shinde", "ADITYA! अबे रुक! Control, tempo heading south, number plate... it's a ZipZap tempo, there are fifty of them!"],
			]},
			{"type": "escape", "if_flag": "lied_shinde", "level": 2, "text": "Shake the police with a tempo full of 'cartridges'"},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "if_flag": "lied_shinde", "text": "Get the boxes to the dock at the tip",
				"pos": MissionDefs.at("colaba_tip", 0.0, 0.0), "radius": 20.0},
			{"type": "talk", "speaker": "Pinto", "if_flag": "lied_shinde", "lines": [
				["Pinto", "Twelve boxes! Twelve! Adi-boss, you are a natural. A natural setting-man."],
				["Adi", "I lied to a man who's eaten my mother's vada, Pinto. With police behind me. In a tempo."],
				["Pinto", "Ha! Shinde is a softie, he'll forget by Diwali. Here, four hundred. And next month: the big one."],
				["Adi", "There's always a big one with you."],
				["Pinto", "Because life, Adi, is big. Go home. Eat something. You look like a printer that's out of ink."],
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "told_shinde", "lines": [
				["Havaldar Shinde", "Pinto. The lawyer with the shiny blazer. Haan, I know him. Everybody knows him, nobody catches him."],
				["Havaldar Shinde", "Listen to me. Take this tempo back to your hub. Leave the boxes. Go home."],
				["Havaldar Shinde", "I didn't see you tonight. But next time I'll have to see you, beta. Samjha?"],
				["Adi", "Samjha, kaka. Thank you. And... please don't tell Aai."],
				["Havaldar Shinde", "Tell her yourself. She's tougher than both of us."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "if_flag": "told_shinde", "text": "Take the tempo back to the ZipZap hub in Girgaon",
				"pos": _lane("zipzap_hub", 15.0, 0.0), "radius": 12.0},
			{"type": "talk", "speaker": "Pinto", "if_flag": "told_shinde", "lines": [
				["Pinto", "(phone) You TOLD him? You told a HAVALDAR? My name? My full name?"],
				["Adi", "He asked nicely, Pinto. He knows my mother."],
				["Pinto", "Everybody knows your mother! That's not a legal defence! Do you know what this does to my settings?"],
				["Pinto", "Okay. Okay. Breathe, Pinto. ...Here is a setting: you owe me one. A big one. Next month."],
				["Adi", "And the four hundred?"],
				["Pinto", "The four hundred went into the sea with my reputation. (click)"],
			]},
		],
	}


static func pani_raat() -> Dictionary:
	return {
		"id": "a3_paniraat", "light": "dusk", "weather": {"rain": 0.45, "dark": 0.3}, "title": "Pani Raat", "strand": "Extra", "type": "Tentpole",
		"giver": "Juhi", "start": MissionDefs.at("the_terminus", 8.0, 10.0), "reward": 3000,
		"month": 8, "requires": ["a3_dock", "a3_rhea"],
		"steps": [
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Adi. Tonight. Mehta-sir's night shoot at the station. He made me second AD. SECOND. AD."],
				["Adi", "Juhi! That's... what does a second AD do?"],
				["Juhi", "Everything nobody else wants to. I need a runner I trust. Ten o'clock. Don't be late. Don't be Adi."],
				["Adi", "I'll be the opposite of Adi. I'll be... Ida."],
				["Juhi", "That's not the opposite, that's backwards. Just come."],
			]},
			{"type": "cutscene", "weather": {"rain": 1.0, "dark": 0.8, "flood": 0.42}, "shots": [
				{"cam": MissionDefs.cam("the_terminus", -20.0, 30.0, 6.0), "look": MissionDefs.sight("the_terminus"), "lines": [
					["Radio", "Red alert for the city. Extremely heavy rain with high tide at 11:40 tonight. Please stay indoors."],
				]},
				{"cam": MissionDefs.cam("adi_chawl", 8.0, 10.0, 2.0), "look": MissionDefs.sight("adi_chawl"), "lines": [
					["Tanvi", "(call) Dada, water is at the second step. Aai is moving the gas cylinder upstairs and shouting at the rain."],
					["Aai", "(in the background) बारिश को भी आज ही आना था!"],
				]},
				{"cam": MissionDefs.cam("tapri", -6.0, 6.0, 1.6), "look": MissionDefs.at("tapri"), "lines": [
					["Pandu-kaka", "(call) Adi... the tapri is floating. My stove, my glasses. I can't lift it alone, beta."],
				]},
				{"cam": MissionDefs.cam("the_terminus", 4.0, 14.0, 1.6), "look": MissionDefs.at("the_terminus", 8.0, 10.0), "lines": [
					["Pinto", "(call) Adi-boss. The builder's office at Grant Road is empty tonight. Everyone ran from the water."],
					["Pinto", "His ledger, the red one. Every bribe, every tapri he wants gone. Bring it to me and your whole debt is settled. Whole."],
					["Juhi", "(text) 9:41. Call time 10. Where are you??"],
				]},
			]},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "Okay. Okay okay okay. The chawl. The tapri. The market's full of people stuck in the hall."],
				["Adi", "Or one red book, and Tanvi's debt is gone. Forty thousand. Gone."],
				["Adi", "And Juhi's shoot. She said don't be Adi."],
				["Adi", "...I'm going to be so Adi tonight."],
			], "choices": [
				{"text": "Go help people. The chawl, the tapri, the market.", "flag": "flood_rescue", "rep": "Home"},
				{"text": "Get the builder's ledger for Pinto.", "flag": "flood_ledger", "rep": "Fixer"},
			]},
			# Rescue branch: three timed runs through the flood.
			{"type": "run", "need": "any", "if_flag": "flood_rescue", "text": "The water is rising: get to the chawl",
				"pos": MissionDefs.at("adi_chawl", 0.0, 0.0), "radius": 8.0, "time": 240.0},
			{"type": "talk", "speaker": "Aai", "if_flag": "flood_rescue", "lines": [
				["Aai", "You came! Good. Carry Joshi-aaji up to the third floor. She weighs less than her opinions."],
				["Adi", "Aaji, hold my neck. Not that hard. Aaji, I need that to breathe."],
				["Tanvi", "Dada, the Shindes' fridge is at the bottom of the stairs, it's blocking everything! I've tied a rope on it!"],
				["Adi", "Okay, on three. One, two... why is a fridge this heavy, what do they keep in it?!"],
			]},
			{"type": "haul", "if_flag": "flood_rescue", "what": "fridge", "who": "Tanvi", "pos": MissionDefs.at("adi_chawl", 0.0, 0.0), "seconds": 45.0, "flood": true, "text": "Pull the fridge off the stairs: A and D in turn. Hold SPACE when the water surges", "fail": "The rope burned through your hands and the fridge slid back. Again, together!"},
			{"type": "talk", "speaker": "Aai", "if_flag": "flood_rescue", "lines": [
				["Tanvi", "It's OUT! Everybody down, everybody up, I don't know, everybody MOVE!"],
				["Aai", "Go to Pandu-kaka. We're fine. GO."],
			]},
			{"type": "run", "need": "any", "if_flag": "flood_rescue", "text": "Get to Pandu-kaka's tapri before the stove goes under",
				"pos": MissionDefs.at("tapri", 0.0, 0.0), "radius": 6.0, "time": 70.0,
				"banter": [["Radio", "Trains have stopped. The Bhuleshwar underpass is closed. If you can hear this, help the person next to you."]]},
			{"type": "talk", "speaker": "Pandu-kaka", "if_flag": "flood_rescue", "lines": [
				["Pandu-kaka", "Adi! The stove! Not me, the stove! I can swim, the stove can't!"],
				["Adi", "Kaka, you're seventy! Stove on my head, you on my arm. Walk."],
				["Pandu-kaka", "Forty years this tapri. The builder wanted it. The rain wants it. Everybody wants my tapri."],
				["Adi", "Nobody gets it tonight. Market next, the hall is full of people."],
			]},
			{"type": "run", "need": "any", "if_flag": "flood_rescue", "text": "People are stuck at the market hall: get there",
				"pos": MissionDefs.at("market_hall", 0.0, 0.0), "radius": 10.0, "time": 160.0,
				"banter": [
					["Rider", "(call) Bhai, the whole riders' group is out. Tell us where!"],
					["Adi", "Market hall! Bring rope! Bring anything that floats!"],
				]},
			{"type": "talk", "speaker": "Fruitwala", "if_flag": "flood_rescue", "lines": [
				["Fruitwala", "Bhai! The back door is jammed, kids are inside, the water's at my knees!"],
				["Adi", "Give me the rope. Kids, stand back from the door! Bhai, on my count!"],
			]},
			{"type": "haul", "if_flag": "flood_rescue", "what": "door", "who": "Fruitwala", "pos": MissionDefs.at("market_hall", 0.0, 0.0), "seconds": 40.0, "flood": true, "text": "Pull the jammed door open: A and D in turn. Hold SPACE when the water surges", "fail": "It slammed shut again. The kids are shouting your name. Again!"},
			{"type": "talk", "speaker": "Fruitwala", "if_flag": "flood_rescue", "lines": [
				["Adi", "It's open! Everybody, rope line! Hold the person in front! Like a Visarjan procession but wetter!"],
				["Fruitwala", "Last one out! That's everybody. You're the reel boy, na? Raw king?"],
				["Adi", "Tonight I'm just wet."],
				["Juhi", "(missed call x 11) (text) They wrapped without a runner. Mehta-sir asked who I trusted. I said you."],
			]},
			# Ledger branch: the builder's office, then the police.
			{"type": "goto", "need": "any", "if_flag": "flood_ledger", "text": "Get to the builder's office at Grant Road",
				"pos": MissionDefs.at("grant_road", 14.0, 8.0), "radius": 12.0},
			{"type": "goto", "need": "foot", "if_flag": "flood_ledger", "text": "Wade into the builder's office on foot",
				"pos": MissionDefs.at("grant_road", 8.0, 4.0), "radius": 4.0},
			{"type": "talk", "speaker": "Watchman", "if_flag": "flood_ledger", "lines": [
				["Watchman", "Kaun hai? Office band hai! The water is in the lift, saab is in Lonavala!"],
				["Adi", "Plumber. Emergency. Saab said to check the... red pipe."],
				["Watchman", "Plumber! Finally! I called three days ago. Check, check. I'm watching the match."],
			]},
			{"type": "sneak", "if_flag": "flood_ledger", "who": "Watchman", "item": "ledger", "pos": MissionDefs.at("grant_road", 8.0, 4.0), "seconds": 6.0, "nerve": 0.5, "text": "Hold SPACE to slide the red ledger out. Let go before he looks up", "fail": "\"That is not a pipe.\" You tap the wall and say 'hmm' until he sits down. Try again."},
			{"type": "talk", "speaker": "Watchman", "if_flag": "flood_ledger", "lines": [
				["Watchman", "Red pipe? ...Bhai, that's a book. You're holding a red book."],
				["Adi", "Very old pipe. Bye!"],
				["Watchman", "CHOR! CHOR! Police! The reel boy is stealing!"],
			]},
			{"type": "escape", "if_flag": "flood_ledger", "level": 3, "text": "Lose the police with the builder's ledger"},
			{"type": "goto", "need": "any", "if_flag": "flood_ledger", "text": "Bring the ledger to Pinto at the fountain",
				"pos": MissionDefs.at("fort_fountain", 6.0, 6.0), "radius": 8.0},
			{"type": "talk", "speaker": "Pinto", "if_flag": "flood_ledger", "lines": [
				["Pinto", "Ohhh, look at her. Red. Fat. Full of sins. Beautiful."],
				["Adi", "Pandu-kaka's tapri is in there, Pinto. Page forty-something. You'll use it against the builder, right?"],
				["Pinto", "Adi-boss. A ledger is like a cartridge. It goes where the ink is needed."],
				["Adi", "That's not an answer."],
				["Pinto", "It is a setting. Debt: settled. Go home, you're dripping on my shoes."],
				["Juhi", "(missed call x 11) (text) They wrapped without a runner. Mehta-sir asked who I trusted. I said you."],
			]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("the_terminus", -10.0, 16.0, 2.0), "look": MissionDefs.at("the_terminus", 8.0, 10.0), "lines": [
					["Juhi", "(voice note, 2:14 a.m.) I'm not angry. I'm just... I'm tired of saying 'he'll come'. Goodnight, Adi."],
				]},
				{"cam": MissionDefs.cam("sea_curve", 0.0, 30.0, 8.0), "look": MissionDefs.sight("sea_curve"), "time": 3.0},
			]},
		],
	}


static func _file_man_banter() -> Array:
	return [
		["Red File Man", "No loans today! Office is closed! Forever!"],
		["Adi", "You walk like an uncle and run like a deer! STOP!"],
	]


static func someone_pays() -> Dictionary:
	return {
		"id": "a3_cost", "title": "Someone Pays", "strand": "Tapri", "type": "Chase",
		"giver": "Pandu-kaka", "start": MissionDefs.at("tapri", 4.0, 3.0), "reward": 150,
		"month": 8, "requires": ["a3_paniraat"], "advance_month": 9,
		"steps": [
			# Ledger: Pinto sold it to the builder, and the builder seals the tapri.
			{"type": "cutscene", "if_flag": "flood_ledger", "shots": [
				{"cam": MissionDefs.cam("tapri", 10.0, 8.0, 2.4), "look": MissionDefs.sight("tapri"), "lines": [
					["Official", "By order of the ward office: unauthorised structure. Sealed. Please don't make this difficult, uncle."],
				]},
				{"cam": MissionDefs.cam("tapri", -3.0, 2.0, 1.5), "look": MissionDefs.at("tapri"), "lines": [
					["Builder's boy", "Saab said thank you for the ledger. Well, Pinto said it. Saab paid him. Very good setting, he said."],
					["Pandu-kaka", "Forty years. Forty years and a piece of red tape."],
				]},
				{"cam": MissionDefs.cam("tapri", 18.0, 14.0, 4.0), "look": MissionDefs.sight("tapri"), "time": 3.0},
			]},
			{"type": "talk", "speaker": "Pandu-kaka", "if_flag": "flood_ledger", "lines": [
				["Pandu-kaka", "Pinto sold the book back to the builder, Adi. Every name in it is safe now. Except mine."],
				["Adi", "Kaka, I didn't know. I swear I didn't—"],
				["Pandu-kaka", "You knew it was a builder's book and you gave it to a dalaal. What did you think it would do? Make chai?"],
				["Pandu-kaka", "...Sit. The stove still works. They sealed the tapri, not my hands."],
				["Adi", "Your debt is gone and his tapri is gone. That's the setting."],
				["Pandu-kaka", "That's what settings are, beta. Someone always pays. Go. See Pinto. Look at him properly this time."],
			]},
			{"type": "goto", "need": "any", "if_flag": "flood_ledger", "text": "Go and look Pinto in the eye at the fountain",
				"pos": MissionDefs.at("fort_fountain", 6.0, 6.0), "radius": 8.0},
			{"type": "talk", "speaker": "Pinto", "if_flag": "flood_ledger", "lines": [
				["Adi", "You sold it back. You sold the kaka."],
				["Pinto", "I sold a book, Adi-boss. Books get sold. That's why they have prices on the back."],
				["Pinto", "And you? Your sister's debt is gone. Smile! September is coming. Ganpati is coming. Big things."],
				["Adi", "Don't call me boss."],
				["Pinto", "Okay, partner."],
				["Adi", "(He forgot one thing. I took a photo of page forty-one. For Kaka. I only looked at Kaka's name.)"],
				["Adi", "(There's a list under it. Shanti Niwas. Nineteen doors. Ours is number nineteen.)"],
			]},
			# Rescue: everyone is alive and dry, but Juhi lost her film job.
			{"type": "cutscene", "if_flag": "flood_rescue", "shots": [
				{"cam": MissionDefs.cam("tapri", 8.0, 6.0, 1.8), "look": MissionDefs.at("tapri"), "lines": [
					["Pandu-kaka", "Hero! Hero of the rain! Cutting on the house. For a month. Okay, a week. Okay, today."],
					["Adi", "Kaka, the stove survived?"],
					["Pandu-kaka", "The stove has seen 1985 and 2005. It laughs at rain."],
				]},
				{"cam": MissionDefs.cam("tapri", -12.0, 10.0, 2.2), "look": MissionDefs.at("tapri", -4.0, 2.0), "lines": [
					["Pandu-kaka", "But beta... Juhi came by this morning. She didn't take chai. Juhi always takes chai."],
					["Pandu-kaka", "Go to the sea. She's sitting where you two sat as kids. Fix it with words, not with jokes."],
				]},
			]},
			{"type": "goto", "need": "any", "if_flag": "flood_rescue", "text": "Find Juhi at Chowpatty",
				"pos": MissionDefs.at("chowpatty", 0.0, 0.0), "radius": 8.0},
			{"type": "talk", "speaker": "Juhi", "if_flag": "flood_rescue", "lines": [
				["Juhi", "Mehta-sir fired me. No runner, no cables, the generator got wet, and the second AD was 'unreliable'."],
				["Adi", "Juhi, the chawl was flooding. Kaka was in the water. There were kids in the market—"],
				["Juhi", "I know. Tanvi sent me videos. You were amazing. I'm proud of you. I'm so proud of you, Adi, and I'm so angry."],
				["Juhi", "Both. At the same time. Because you said yes to me, and then the whole city needed you, and you said yes to it too."],
				["Juhi", "You can't say yes to everything. Then nothing you say means anything."],
				["Adi", "...Then I'll say this one properly. I'm sorry. I'll help you get back on a set. Whatever it takes."],
				["Juhi", "Don't promise. Just show up. Once. Before Visarjan."],
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "if_flag": "flood_rescue", "lines": [
				["Havaldar Shinde", "Aditya. Something came floating down Grant Road that night. A red book. My constable was going to dry his socks on it."],
				["Havaldar Shinde", "The builder's ledger. Look here, page forty-one. A list. Shanti Niwas, nineteen doors. That's your building, no?"],
				["Adi", "That's everybody. Joshi-kaka. The Shindes. Us. Why are we in the builder's book?"],
			]},
			# The man with the red file again, from wherever Adi is standing now.
			{"type": "chase", "who": "Red File Man", "if_flag": "flood_ledger", "text": "That's the man with the red file, selling to another door. Catch him!", "speed": 5.0, "catch": 2.2, "lose": 65.0,
				"path": Places.street_route(MissionDefs.at("fort_fountain", 6.0, 6.0), 420.0, 61), "banter": _file_man_banter()},
			{"type": "chase", "who": "Red File Man", "if_flag": "flood_rescue", "text": "That's the man with the red file, selling to another door. Catch him!", "speed": 5.0, "catch": 2.2, "lose": 65.0,
				"path": Places.street_route(MissionDefs.at("chowpatty"), 420.0, 61), "banter": _file_man_banter()},
			{"type": "talk", "speaker": "Red File Man", "lines": [
				["Red File Man", "Please! I only carry the file! I get two hundred rupees per signature and one samosa!"],
				["Adi", "Nineteen doors in my building. Who sent you?"],
				["Red File Man", "I have never met him! He sends voice notes! He calls everybody boss! Take the file, take it, my knees are finished!"],
				["Adi", "(He calls everybody boss.)"],
			]},
			{"type": "talk", "speaker": "Tanvi", "lines": [
				["Tanvi", "Dada, I asked around the building. Quietly. All nineteen took a loan from KhataKhat. Every single one thought they were the only one."],
				["Adi", "And everyone who can't pay by Visarjan signs over their door. That's what the man with the red file was selling."],
				["Tanvi", "It was never a loan. It's a trap with a nice logo. So I looked up who owns the app. It took me four hours and a lot of biscuits."],
				["Tanvi", "KhataKhat Finserve. One director. Look at the name, dada."],
				["Adi", "...P. Pinto."],
				["Adi", "He sent Raju. Then he came with an umbrella to save me from Raju. I've been working off a debt for the man who made it."],
			]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "(call) Adi. Ganpati is in two weeks. Bappa is coming whether you are ready or not."],
				["Aai", "Bhau called. The mandal at the mills wants our troupe. Tanvi's fees are due. And you still owe me an answer."],
				["Adi", "I know, Aai. September. I'll tell you in September."],
				["Aai", "It IS September, beta. Look at the calendar. It's been September since this morning."],
			]},
		],
	}
