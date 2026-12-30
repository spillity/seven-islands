class_name StoryMatch
extends RefCounted
## September, the Harbour Cup final: Adi goes back to Pinto as his partner to
## catch him, swaps the visitors' kit at the open-air laundry, drives their
## team bus everywhere but the ground, turns it round, and the city says
## thank you. Between "Balcony" and "Visarjan" (act 4). The teams and the
## stadium are invented, and the visitors are only ever "the visitors".

const CAUGHT := "Pinto put down his juice. \"Partner. Say that again. Slowly.\" You laugh too long, go down for air and come back up."
const LIVE := "\"No comment,\" says Pinto, and the camera light goes off. Make him talk. Again!"


static func missions() -> Array[Dictionary]:
	return [yes_partner(), kit_bag(), wrong_bus(), open_top()]


static func _time(a: Vector3, b: Vector3, speed := 8.0, spare := 25.0) -> float:
	return ceilf((a.distance_to(b) * 1.4 / speed + spare) / 5.0) * 5.0


# ---------------------------------------------------------------------------
# 1. Yes, Partner: a bluff across Pinto's new desk.

static func yes_partner() -> Dictionary:
	var office := MissionDefs.at("nariman_point", 6.0, 4.0)
	return {
		"id": "a4_yes", "title": "Yes, Partner", "strand": "Fixer", "type": "Bluff",
		"giver": "Havaldar Shinde", "start": MissionDefs.at("tapri", -5.0, 3.0), "reward": 500,
		"month": 9, "requires": ["a4_aai"],
		"steps": [
			{"type": "talk", "speaker": "Havaldar Shinde", "lines": [
				["Havaldar Shinde", "So. KhataKhat belongs to Pinto. He lends to nineteen doors in your building, they can't pay, the builder gets the building. Very neat. I hate neat."],
				["Tanvi", "Then arrest him, Shinde-kaka!"],
				["Havaldar Shinde", "For what? A loan with small letters? He'll bring four lawyers and a cake. I need him to say it. In his own mouth. While doing something bigger."],
				["Adi", "He told me there's something bigger. \"September. The big one.\" He thinks I'm his partner."],
				["Pandu-kaka", "Beta, all your life you have said yes to everybody. Now say it once on purpose."],
				["Tanvi", "Shirt pocket. Phone recording. Don't touch it, don't look at it, and don't do your lying face."],
				["Adi", "I don't have a lying face."],
				["Tanvi", "That one. That's the one."],
			]},
			{"type": "goto", "need": "any", "text": "Go to Pinto's new office at Nariman Point", "pos": office, "radius": 7.0,
				"banter": [
					["Adi", "(Yes, Pinto. Of course, Pinto. Partner. ...God, I'm good at this. That's the worst part.)"],
				]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "PARTNER! My office is up there. Twenty-first floor! You can see everybody who owes me money. It's called a panorama. But the lift is dead, so today my office is this juice stall."],
				["Pinto", "Sit. Juice? Sit. Now, before I open my heart, small-small questions. It's only a formality. I ask everybody. Two people failed."],
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 9.0, "spotted": CAUGHT, "lines": [
				["Pinto", "In August you called me names at the fountain. In September you come with a smile. What happened to your principles?"],
			], "choices": [
				{"text": "\"They're still there. They just don't pay the fees.\"", "sus": 0.0, "then": [["Pinto", "Ha! Principles on pause. That's the healthiest thing you have ever said."]]},
				{"text": "\"I love you, Pinto. I always loved you.\"", "sus": 0.55, "then": [["Pinto", "...That is too much, partner. Even my mother doesn't say that."]]},
				{"text": "\"What principles?\"", "sus": 0.3, "then": [["Pinto", "Hm. The ones you shouted at me. In front of the pigeons."]]},
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 8.0, "spotted": CAUGHT, "lines": [
				["Pinto", "Your friend the Havaldar. Shinde. He drinks chai at your tapri every morning. What do you two talk about?"],
			], "choices": [
				{"text": "\"Nothing. Never met him. Who's Shinde?\"", "sus": 0.6, "then": [["Pinto", "He lives in your building, partner. On the second floor. With a parrot."]]},
				{"text": "\"His knees. His parrot. His knees again.\"", "sus": 0.0, "then": [["Pinto", "That parrot! It knows my ringtone. Okay. Okay, good."]]},
				{"text": "\"You, mostly.\"", "sus": 0.35, "then": [["Pinto", "...Me? HA! Me! Very funny. Don't do that again, I have pressure."]]},
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 7.0, "spotted": CAUGHT, "lines": [
				["Pinto", "And that light, in your pocket. The small red one. What is that?"],
			], "choices": [
				{"text": "\"What light? There's no light. Where's the light?\"", "sus": 0.6, "then": [["Pinto", "The one you are covering with your hand."]]},
				{"text": "\"It's... my heart. It's a heart thing.\"", "sus": 0.4, "then": [["Pinto", "Twenty-one years old with a red light in the heart. This generation eats too much maida."]]},
				{"text": "\"ZipZap. They track when I sit down. If I sit nine minutes, I get a fine.\"", "sus": 0.0, "then": [["Pinto", "NINE minutes! Beautiful! Why didn't I think of that? I'm putting it in my app."]]},
			]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Adi", "Your app?"],
				["Pinto", "Our app, partner. KhataKhat! It's my child. Now listen. The Harbour Cup final. Sagar Stadium. Our boys against the visitors. The whole city will stop breathing."],
				["Pinto", "And the whole city has a Lucky Slip on it. Fifty rupees, five hundred, five thousand. No money? No problem! KhataKhat gives a loan. Khat, khat."],
				["Pinto", "Our boys win, some people win. The visitors win, some people win. But if there is NO match? If the visitors don't come? Read the small letters."],
				["Adi", "\"In case of forfeit, all stakes remain with the house.\""],
				["Pinto", "And I am the house! Every slip in the city. And every loan is still a loan. In one evening, nobody loses a match and everybody loses a door."],
				["Adi", "(Nineteen doors was only the practice.)"],
				["Pinto", "Two small settings. One: their kit is being washed at Kapda Ghat. It should get lost. Two: their bus needs a driver. You drive, no?"],
				["Pinto", "And because you are my partner, here. One slip. It says FORFEIT. There is only one of these in the whole city. It pays two lakh rupees."],
			], "choices": [
				{"text": "Take the slip. \"Partners.\" (Two lakh rupees is a real number.)", "flag": "bet_forfeit"},
				{"text": "\"Keep it. Partners don't need paper.\"", "flag": "no_slip", "rep": "Home"},
			]},
			{"type": "goto", "need": "any", "text": "Take the recording to Shinde at the tapri", "pos": MissionDefs.at("tapri", -5.0, 3.0), "radius": 8.0},
			{"type": "talk", "speaker": "Havaldar Shinde", "lines": [
				["Tanvi", "I've played it nine times. Listen. \"KhataKhat is my GRRRRRRRR. And I am the GRRRRRRRR.\""],
				["Adi", "The juicer. He was making juice the entire time."],
				["Havaldar Shinde", "No court in the world will accept a mixer-grinder as a witness."],
				["Adi", "Then he has to say it somewhere without a juicer. Somewhere loud, with everybody listening."],
				["Pandu-kaka", "And until then?"],
				["Adi", "Until then I'm his partner. I'll steal the kit. I'll drive the bus. And I'll make sure neither of them gets lost."],
				["Havaldar Shinde", "I didn't hear that. I'm drinking chai. It's a very loud chai."],
			]},
		],
	}


# ---------------------------------------------------------------------------
# 2. Kit Bag: the open-air laundry, a washing rhythm, a swap, a wet getaway.

static func kit_bag() -> Dictionary:
	var ghat := MissionDefs.at("kapda_ghat")
	var home := MissionDefs.at("adi_chawl")
	return {
		"id": "a4_kit", "title": "Kit Bag", "strand": "Fixer", "type": "Heist",
		"giver": "Dhobi-mama", "start": ghat, "reward": 900,
		"month": 9, "requires": ["a4_yes"],
		"steps": [
			{"type": "talk", "speaker": "Dhobi-mama", "lines": [
				["Dhobi-mama", "Stop. Who are you? Nobody walks into Kapda Ghat without a bundle on the head. Four hundred stones, four hundred families. Which stone is yours?"],
				["Adi", "I'm... new. I'm here to learn. Washing is my dream."],
				["Dhobi-mama", "Hah! Washing is nobody's dream. Stone eleven is free, his back has gone. Show me your arms. ...Those are arms?"],
				["Dhobi-mama", "Slap, then dip. Slap, dip. You wash with the whole line or you don't wash. The line has one heartbeat. If you break it, you go home."],
			]},
			{"type": "rhythm", "text": "Wash with the line: slap, dip", "title": "Stone eleven", "parade": {"kind": "wash", "who": ["Washer", "Dhobi-mama", "Adi", "Washer 2", "Washer 3"]}, "labels": ["SLAP", "DIP"], "sounds": ["wash_slap", "wash_dip"], "bpm": 106.0, "bars": 9, "pass": 0.58,
				"fail": "Four hundred people stopped and looked at stone eleven. Dhobi-mama points at the stone. Again."},
			{"type": "talk", "speaker": "Dhobi-mama", "lines": [
				["Dhobi-mama", "Hm! The arms are useless but the ears are good. You play dhol?"],
				["Adi", "How did you know?"],
				["Dhobi-mama", "You were washing that bedsheet in seven beats. Go, drink water. And don't go near the green bags. Those are the visitors' whites, for the final. That man guards them like eggs."],
				["Kit Man", "Eleven shirts. Eleven trousers. One lucky sock. I have counted them four times. I will count them again."],
				["Adi", "(Next to the green bag, another green bag. 'Rajkamal Brass Band, Weddings and Functions.' Oh no. Oh, that's too good.)"],
			]},
			{"type": "sneak", "who": "Kit Man", "item": "bag", "pos": ghat, "seconds": 6.0, "nerve": 0.55, "text": "Swap the two green bags: hold SPACE to pull, let go before he turns", "fail": "\"Eleven shirts, eleven trousers, and one HAND.\" You say you were checking the zip. Again."},
			{"type": "talk", "speaker": "Kit Man", "lines": [
				["Kit Man", "...ten, eleven. Correct. Wait. Why does this shirt have gold rope on the shoulder?"],
				["Kit Man", "Why does this trouser have a STRIPE? Why is there a TRUMPET?"],
				["Dhobi-mama", "Stone eleven! Where is stone eleven going? Why is stone eleven RUNNING?"],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "bring": "tempo", "text": "Jump in the laundry tempo", "pos": ghat, "radius": 16.0},
			{"type": "run", "need": "vehicle", "vehicle": "tempo", "text": "The whites are wet and hanging in the back. Get them to Aai before Pinto's men 'help'", "pos": home, "radius": 12.0, "time": _time(ghat, home, 9.0, 45.0), "pursuit": 1,
				"load": {"name": "visitors' whites", "meter": "MUDDY", "fragile": 0.35, "tip": 200, "lost": "Eleven white shirts, one brown puddle. Back to stone eleven. Again!"},
				"late": "Pinto's men got to the bag first. Again!", "boxed": "Pinto's men took the bag \"for safe keeping\". Again!",
				"banter": [
					["Pinto", "(call) Partner! Is it lost? Tell me it is lost. I sent my boys to collect it from you, so it is DOUBLE lost."],
					["Adi", "Very lost, Pinto! So lost! I'm... losing it right now!"],
					["Pinto", "(call) Why are my boys saying you are driving away from them?"],
					["Adi", "It's a one-way, Pinto! You know this city!"],
				]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Aditya. Why are there eleven strange men's trousers on my line?"],
				["Adi", "Aai, I can explain. There's a cricket team, and a loan app, and a trumpet."],
				["Aai", "Did I ask? The collar is grey. Who washed this, a buffalo? Give. By tomorrow it will be so white that the ball will get lost in it."],
				["Tanvi", "Dada, so what are the visitors going to wear?"],
				["Adi", "Until tomorrow evening? Gold rope. Red stripes. Epaulettes."],
				["Aai", "At least somebody will look nice."],
			]},
		],
	}


# ---------------------------------------------------------------------------
# 3. The Wrong Bus: waste their time, then win it back.

static func wrong_bus() -> Dictionary:
	var hotel := MissionDefs.at("waterfront_palace", 0.0, 6.0)
	var gate := MissionDefs.at("stadium")
	return {
		"id": "a4_bus", "light": "dusk", "title": "The Wrong Bus", "strand": "Fixer", "type": "Tentpole",
		"giver": "Pinto", "start": hotel, "reward": 5000,
		"month": 9, "requires": ["a4_kit"],
		"steps": [
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Partner! Big day! Smell the air. That's money, and a little bit of fish."],
				["Pinto", "Their real driver won a free holiday to Lonavala. From me. So you are the driver. Here is your cap. Don't lose the cap, it's rented."],
				["Pinto", "Toss is at six. If they are not on the ground by six-thirty: forfeit. So drive them. Show them our beautiful city. ALL of it. Only not the stadium."],
				["Adi", "And if they ask why we're not there yet?"],
				["Pinto", "Say 'traffic'. In this city nobody has ever questioned that word."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "team_bus", "bring": "team_bus", "text": "Get in the visitors' team bus", "pos": hotel, "radius": 18.0},
			{"type": "talk", "speaker": "Captain", "lines": [
				["Captain", "Good evening, driver. Before you say anything, yes. We know how we look."],
				["Team Manager", "Our kit went to the laundry as cricket whites and came back as a WEDDING. I have a trumpet, driver. Nobody can tell me why I have a trumpet."],
				["Adi", "It suits you, sir. The gold rope is very... leadership."],
				["Captain", "My grandmother was born in this city. All my life she told me about it. This is the first time I'm seeing it. Is the ground far?"],
				["Adi", "Not far, sir. Just... traffic."],
			]},
			{"type": "stall", "need": "vehicle", "vehicle": "team_bus", "minutes": 26.0, "text": "Waste their time and don't let them notice. Keep moving, never the same road twice.", "spotted": "\"Driver, we have seen this pigeon before.\" They're calling a taxi. Again!",
				"banter": [
					["Team Manager", "Shouldn't we be there by now? It says eleven minutes on my phone."],
					["Adi", "That's phone minutes, sir. Bombay minutes are bigger."],
				],
				"spots": [
					{"name": "the Causeway", "pos": MissionDefs.at("colaba_causeway"), "minutes": 6.0, "lines": [
						["Adi", "On your left, the Causeway! You can buy a watch, a carpet and another watch that is the first watch!"],
						["Captain", "My grandmother bought her wedding bangles here! Slow down, driver, slow down!"]]},
					{"name": "Flora Fountain", "pos": MissionDefs.at("fort_fountain"), "minutes": 6.0, "lines": [
						["Adi", "The fountain, sir! One hundred and fifty years old. The water is newer."],
						["Team Manager", "People are taking photos of us. They think we're a band. Somebody asked our rate."]]},
					{"name": "Nariman Point", "pos": MissionDefs.at("nariman_point"), "minutes": 6.0, "lines": [
						["Adi", "Here the city ends and the sea begins. Every evening they fight about it."],
						["Captain", "She used to sit there. On that wall. She said, 'When you go, sit there for me.'"]]},
					{"name": "The Terminus", "pos": MissionDefs.at("the_terminus"), "minutes": 6.0, "lines": [
						["Adi", "The Terminus! Three million people a day, and every one of them is late!"],
						["Team Manager", "So are WE, driver!"]]},
				]},
			{"type": "talk", "speaker": "Captain", "lines": [
				["Radio", "...forty thousand people at Sagar Stadium and still no sign of the visitors. If they are not here by six-thirty, it is a forfeit, and every Lucky Slip in the city goes to the house..."],
				["Radio", "...we have Pandurang from Girgaon on the line. Uncle, did you buy a slip?"],
				["Pandu-kaka", "(on the radio) My whole lane did. Five hundred each, on loan. For the building. We thought, one time, let us be lucky."],
				["Captain", "Driver? Why have you stopped?"],
				["Adi", "(Kaka. The Shindes. The riders. The peon with the umbrella. They all bought one. Every person who was ever nice to me.)"],
			], "choices": [
				{"text": "\"Sir, I'm not your driver. I'm the reason you're late. Hold on to something.\"", "flag": "told_visitors", "rep": "Home"},
				{"text": "\"I know a short cut, sir. It's... not a road. Hold on to something.\"", "flag": "short_cut", "rep": "Rider"},
			]},
			{"type": "talk", "speaker": "Captain", "if_flag": "told_visitors", "lines": [
				["Captain", "...You stole our kit? And our evening?"],
				["Adi", "Your kit is at my mother's house, sir. It has never been so clean. And I can give you back the evening, if I drive like an idiot."],
				["Captain", "How long do we have?"],
				["Adi", "In real life, no chance. But I'm a ZipZap rider, sir. I have a ten-minute promise."],
				["Captain", "Boys! Seat belts! And somebody hold that trumpet!"],
			]},
			{"type": "talk", "speaker": "Team Manager", "if_flag": "short_cut", "lines": [
				["Team Manager", "What do you mean, not a road?"],
				["Adi", "It's more of a suggestion, sir. Ten-minute promise!"],
				["Captain", "Boys! Seat belts! And somebody hold that trumpet!"],
			]},
			{"type": "run", "need": "vehicle", "vehicle": "team_bus", "text": "TEN-MINUTE PROMISE: get the visitors to Sagar Stadium. Pinto's cars will try to stop you", "pos": gate, "radius": 17.0, "time": 180.0, "pursuit": 3,
				"late": "Six thirty-one. Forfeit. Pinto is dancing. Again!", "boxed": "Pinto's cars boxed the bus in. Six-thirty came and went. Again!",
				"banter": [
					["Pinto", "(call) Partner, my men say the bus is going TOWARDS the stadium. Tell me you are lost."],
					["Adi", "I was, Pinto! For three months! Now I know exactly where I'm going!"],
					["Pinto", "(call) STOP HIM! Stop that bus! Scratch it! It's insured! STOP HIM!"],
					["Captain", "They're ramming us! Driver, they're RAMMING us!"],
					["Adi", "That's how we say hello, sir! Lean left! Everybody LEAN!"],
					["Rider", "(call) Bhai, we see you! Riders' group is at every signal from Fort to the ground. All green for you. GO!"],
					["Team Manager", "(blowing the trumpet) MOVE! MOVE! WEDDING COMING THROUGH!"],
				]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("stadium", -10.0, 8.0, 2.4), "look": MissionDefs.sight("stadium"), "lines": [
					["Official", "Six twenty-nine! They're here! The visitors are HERE! ...Why are the visitors a brass band?"],
					["Aai", "Move, move. Excuse me. Eleven shirts, eleven trousers, one lucky sock. Ironed. Which one of you is so thin? You, eat something after."],
					["Captain", "Madam... these are whiter than when they were new."],
				]},
				{"cam": MissionDefs.cam("stadium", 5.0, 6.0, 1.7), "look": MissionDefs.sight("stadium"), "lines": [
					["Pinto", "Stop! Stop everything! That boy is a thief! He stole their kit, he stole their bus! Six twenty-nine is practically six-thirty!"],
					["Rhea", "Oh my god, hi! You're the shiny blazer guy! We're live, by the way. Like, one point four million people. Say hi!"],
					["Adi", "(No juicer. Everybody listening. Come on, Pinto. Do what you love most. Talk.)"],
				]},
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 9.0, "spotted": LIVE, "lines": [
				["Pinto", "I am only a concerned citizen! A cricket lover! I have nothing to do with any slips!"],
			], "choices": [
				{"text": "\"He's right, Rhea. He's nobody. The real owner of KhataKhat is a genius.\"", "sus": 0.0, "then": [["Pinto", "Well. Nobody is a strong word. ...Genius? Who said genius?"]]},
				{"text": "\"He did it! He did everything! Arrest him!\"", "sus": 0.5, "then": [["Pinto", "See? Emotional. The boy needs sleep. Next question."]]},
				{"text": "\"Pinto, please confess.\"", "sus": 0.6, "then": [["Pinto", "Confess what, beta? That I love cricket?"]]},
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 8.0, "spotted": LIVE, "lines": [
				["Pinto", "Whoever this owner is, I'm sure he is a... a very handsome businessman."],
			], "choices": [
				{"text": "\"I heard he's from Pune.\"", "sus": 0.0, "then": [["Pinto", "PUNE?! That app was made in BOMBAY! By ONE man! On a borrowed laptop!"]]},
				{"text": "\"Is it you?\"", "sus": 0.5, "then": [["Pinto", "Ha ha ha. No."]]},
				{"text": "\"I heard he's a fraud.\"", "sus": 0.3, "then": [["Pinto", "A fraud is a man who gets caught, beta. I hear this one is very careful."]]},
			]},
			{"type": "talk", "speaker": "Pinto", "timer": 7.0, "spotted": LIVE, "lines": [
				["Pinto", "Every slip, every loan, every door in that building, one brain! You think a man from Pune can do that?"],
			], "choices": [
				{"text": "\"Which building, Pinto?\"", "sus": 0.45, "then": [["Pinto", "What building? I didn't say building."]]},
				{"text": "\"No. I think his boss did it. The builder. He's the clever one.\"", "sus": 0.0, "then": [["Pinto", "The BUILDER?! The builder can't open a PDF! It was ME! I am KhataKhat! I am the HOUSE! ME! PINTO!"]]},
				{"text": "\"Can you say that slower?\"", "sus": 0.5, "then": [["Pinto", "...Why slower?"]]},
			]},
			{"type": "talk", "speaker": "Havaldar Shinde", "lines": [
				["Rhea", "...And that's a clip."],
				["Raju", "Boss? You're the boss? I've been working for YOU? You fined me for a toilet break!"],
				["Havaldar Shinde", "Pinto-saab. Forty thousand witnesses and no juicer. Come. My jeep has a very nice view. Panorama."],
				["Pinto", "Partner! Aditya! We had a setting!"],
				["Adi", "We did, Pinto. Someone always pays. You taught me that."],
			]},
			{"type": "talk", "speaker": "Adi", "if_flag": "bet_forfeit", "lines": [
				["Adi", "(The slip is still in my pocket. FORFEIT. Two lakh rupees. That was the fees, the loan, the roof. That was everything.)"],
				["Adi", "(It tears very easily, for such an expensive piece of paper.)"],
			]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("stadium", -24.0, 20.0, 9.0), "look": MissionDefs.sight("stadium") + Vector3(0, 6, 0), "time": 3.0, "lines": [
					["Radio", "Last ball! They need two to win! He hits it, they're running, here comes the throw... ONE run! It's a TIE! The Harbour Cup final is a TIE!"],
				]},
				{"cam": MissionDefs.cam("stadium", 4.0, 5.0, 1.7), "look": MissionDefs.sight("stadium"), "lines": [
					["Tanvi", "Dada! DADA! The slips! There's no box for a tie! The rules say if nobody wins, every slip is paid back!"],
					["Pandu-kaka", "Everybody? The whole lane?"],
					["Tanvi", "The whole CITY, kaka!"],
					["Captain", "Driver! Where's our driver? Lift him up, boys! This man stole my trousers and saved my match!"],
				]},
			]},
		],
	}


# ---------------------------------------------------------------------------
# 4. Open Top: the city says thank you.

static func open_top() -> Dictionary:
	return {
		"id": "a4_parade", "light": "dusk", "title": "Open Top", "strand": "Home", "type": "Parade",
		"giver": "Juhi", "start": MissionDefs.at("nariman_point", -4.0, 0.0), "reward": 0,
		"month": 9, "requires": ["a4_bus"], "sets": ["hero"],
		"steps": [
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Don't be angry. I told you it was a small thing. It's... grown."],
				["Adi", "Juhi, why is Marine Drive closed? Marine Drive is never closed. It wasn't closed for the flood."],
				["Juhi", "The city wanted to give both teams a parade. One bus, both teams, because it was a tie. Open top. And the visitors' captain said he's not climbing up without his driver."],
				["Adi", "So I'm driving."],
				["Juhi", "No, idiot. Somebody ELSE is driving."],
				["Aai", "I ironed your teal shirt. Don't argue. Go up. Hold the railing. Smile like a human."],
			]},
			{"type": "rhythm", "text": "OPEN TOP: play the dhol for the whole city", "title": "Mumbai!", "bpm": 108.0, "bars": 18, "pass": 0.4, "fail": "Even the crowd wants you to have another go. From the top!",
				"parade": {"kind": "bus", "from": MissionDefs.at("sea_flat"), "to": MissionDefs.at("chowpatty"), "banner": "DUS MINUTE!  ·  THANK YOU, ADI",
					"who": ["Adi", "Juhi", "Captain", "Tanvi", "Pandu-kaka", "Team Manager", "Rider", "Dhobi-mama"]},
				"banter": [
					["Crowd", "Dus minute! Dus minute! Dus minute!"],
					["Tanvi", "Dada, that's YOU! They're shouting for YOU!"],
					["Old Lady", "That's Salim's boy! He drove me on a Tuesday!"],
					["Runaway Bride", "BHAIYA! I'm still married! THANK YOU!"],
					["Crowd", "Adi! Adi! Adi! Adi!"],
					["Captain", "In my country they throw flowers at the players. Here they are throwing them at the driver."],
					["Adi", "I've ridden down this road a thousand times. Nobody ever looked up from their phone."],
					["Juhi", "They're looking now."],
				]},
			{"type": "talk", "speaker": "Aai", "lines": [
				["Aai", "Forty thousand people shouted my son's name today. I shouted it more than all of them, every morning, for twenty-one years. Nobody gave ME a bus."],
				["Adi", "Come up, Aai. There's space."],
				["Captain", "Madam, for the woman who washed our shirts, there's a throne."],
				["Aai", "...Is the railing clean?"],
				["Tanvi", "She's crying. Aai's crying! Somebody film it!"],
				["Aai", "It's the diesel. And Adi? A parade is one day. Visarjan is also one day. You still owe me an answer."],
			]},
		],
	}
