class_name StoryAct2
extends RefCounted
## Act 2, July: Fort opens. Pinto the fixer arrives with his "settings",
## the monsoon arrives with its own, and Adi learns what fast money costs.
## Data only; MissionDefs.all() loads this file. See STORY.md.


static func missions() -> Array[Dictionary]:
	return [full_setting(), monsoon_surge(), background_artist(), tarpaulin_run(), sona_lane_switch()]


## Time for a timed run between two points: about 1 s per 8 m of street
## (straight line times 1.4 for corners) plus 25 s, rounded up to 5 s.
static func _run_time(a: Vector3, b: Vector3) -> float:
	var d := a.distance_to(b) * 1.4
	return ceilf((d / 8.0 + 25.0) / 5.0) * 5.0


# ---------------------------------------------------------------------------
# 1. Full Setting: Pinto's pitch at Flora Fountain.

static func full_setting() -> Dictionary:
	var start := MissionDefs.at("fort_fountain")
	return {
		"id": "a2_pinto", "title": "Full Setting", "strand": "Fixer", "type": "Tail",
		"giver": "Pinto", "start": start, "reward": 1500,
		"month": 7, "requires": ["a1_seacurve"],
		"steps": [
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("fort_fountain", -18.0, 14.0, 9.0), "look": MissionDefs.sight("fort_fountain"), "time": 3.5, "lines": [
					["Adi", "(July. Fort. Rain like someone left the sky's tap open.)"],
					["Adi", "(Forty thousand rupees by Visarjan. I have four hundred and twelve. And a cracked phone.)"],
				]},
				{"cam": MissionDefs.cam("fort_fountain", 4.0, 3.0, 1.6), "look": MissionDefs.at("fort_fountain", 0.0, 0.0) + Vector3(0, 1.6, 0), "lines": [
					["Pinto", "Aditya More! Delivery king of Girgaon! Come, come, under my umbrella. It's imported. From Crawford Market."],
					["Adi", "Do I know you?"],
					["Pinto", "Nobody knows Pinto. Pinto knows everybody. That is the setting."],
				]},
			]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "I heard about the KhataKhat matter. Raju. Phone snatching. Marine Drive. Very cinematic, I loved it."],
				["Adi", "How did you hear about that?"],
				["Pinto", "Arre, the whole Sea Curve heard. One aunty filmed it. It has eleven thousand views. You look tall in it."],
				["Pinto", "Listen. Forty thousand. Visarjan. Interest that grows like a मनी प्लांट. I can do a full setting."],
				["Pinto", "I talk to Raju's people, they stop the daily interest, you pay in instalments. Meanwhile you do small-small jobs for me."],
				["Adi", "What kind of jobs?"],
				["Pinto", "Delivery! Errands! Picking up, dropping off. Nothing heavy. You're a delivery boy, I'm a delivery client. Simple."],
			], "choices": [
				{"text": "\"Okay. But nothing illegal.\"", "flag": "pinto_terms", "rep": "Fixer"},
				{"text": "\"What's your cut, Pinto?\"", "flag": "pinto_wary"},
			]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Illegal, legal, these are such strong words. I prefer 'paperwork pending'."],
				["Pinto", "My cut is your happiness. Also ten percent. Mostly the happiness."],
				["Pinto", "Here. Fifteen hundred advance. Signing amount. Every big hero gets a signing amount."],
				["Adi", "(It's a lot of money for not having done anything. That's... probably fine.)"],
				["Pinto", "Now go. Rain is good for business. I'll call you. Don't save my number as Pinto. Save it as 'Plumber'."],
			]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "First errand, right now. See that man? Red file under his arm. Walk behind him. Not with him. Behind."],
				["Adi", "That's it? You're paying me to go for a walk?"],
				["Pinto", "I'm paying you to come back and say one address. If he sees you, you're a boy looking at pigeons."],
			]},
			{"type": "tail", "who": "Red File Man", "text": "Follow the man with the red file. Not too close", "near": 6.5, "far": 55.0,
				"path": Places.walk_route(start, 135.0, 5, 7), "spotted": "He clutched the file and ran into a bank. Try again, more pigeon."},
			{"type": "talk", "speaker": "Builder's son", "lines": [
				["Builder's son", "You're late. Dad hates late. Is it all there?"],
				["Red File Man", "Seventeen names, sir. Two more this week. When they can't pay, they sign the door over. Very smooth."],
				["Builder's son", "Good. Dad wants the whole building before Diwali. Not most of it. All of it."],
				["Adi", "(The builder's son. The one with the red car. Which building? Seventeen names of what?)"],
				["Adi", "(Pinto only wanted an address. I'll give him the address. I'll keep the rest.)"],
			]},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "(voice note) Adi! Where are you? Never mind, listen. I got you a day as a background extra. Azad Maidan. Mehta-sir's shoot."],
				["Juhi", "(voice note) It pays! Not much! But food! Also please don't wave at the camera. Everyone waves at the camera."],
				["Adi", "(Paid to stand around in Fort. Finally a job that matches my skills.)"],
			]},
		],
	}


# ---------------------------------------------------------------------------
# 2. Monsoon Surge: two rain deliveries, then Raju collects.

static func monsoon_surge() -> Dictionary:
	var hub := MissionDefs.at("the_terminus")
	var drop1 := MissionDefs.at("oval_maidan", 10.0, -15.0)
	var drop2 := MissionDefs.at("nariman_point", -12.0, 0.0)
	return {
		"id": "a2_monsoon", "light": "dusk", "weather": {"rain": 1.0}, "title": "Monsoon Surge", "strand": "Rider", "type": "Run",
		"giver": "ZipZap", "start": hub, "reward": 380,
		"month": 7, "requires": ["a2_pinto"],
		"steps": [
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "🌧️ MONSOON SURGE IS LIVE! Earn 1.8x* on every order. (*Terms apply. Terms are also wet.)"],
				["ZipZap", "NEW ORDER: 4 hot corn bhutta + 1 umbrella. Office near the Oval. Promise: 'Faster than the flood.'"],
				["Adi", "The app has promised the customer that I can outrun water. Great. Great company."],
			]},
			{"type": "goto", "need": "vehicle", "text": "Get on a bike or scooter (any traffic two-wheeler will do)", "pos": hub, "radius": 14.0},
			{"type": "run", "late": "Too late. The customer cancelled.", "need": "vehicle", "text": "Deliver the bhutta to the office by the Oval before it goes soggy", "pos": drop1, "radius": 8.0, "time": _run_time(hub, drop1),
				"banter": [
					["ZipZap", "Rider, you have stopped smiling. Smiling improves ratings."],
					["Adi", "There is a fish on the road. An actual fish."],
					["ZipZap", "Fish are not part of this order."],
				]},
			{"type": "talk", "speaker": "Peon", "lines": [
				["Peon", "Sir, sir, wait. The umbrella. You brought the umbrella in the rain. Without an umbrella?"],
				["Adi", "It was for the customer! It's not mine to open!"],
				["Peon", "This is the most honest thing I've seen in Fort since 1998. Five stars. Also take one bhutta."],
			]},
			{"type": "talk", "speaker": "ZipZap", "lines": [
				["ZipZap", "BACK-TO-BACK BONUS UNLOCKED! Order: 1 cutting chai, 1 phone charger, 'please hurry, meeting'. Nariman Point, 21st floor."],
				["Adi", "Nariman Point in this rain. The sea's going to be in the lobby."],
			]},
			{"type": "run", "late": "Too late. The customer cancelled.", "need": "vehicle", "text": "Race the rain to Nariman Point", "pos": drop2, "radius": 9.0, "time": _run_time(drop1, drop2) + 15.0,
				"load": {"name": "cutting chai", "meter": "SPILLED", "fragile": 1.0, "tip": 60, "lost": "The chai is in your shoe. The kitchen is making another. Go again."}},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("nariman_point", -22.0, 8.0, 4.0), "look": MissionDefs.sight("nariman_point"), "time": 3.0, "lines": [
					["Adi", "(Delivered. Charger, chai, both dry. I am the only dry thing on this whole island.)"],
				]},
				{"cam": MissionDefs.cam("nariman_point", -14.0, -6.0, 1.7), "look": MissionDefs.at("nariman_point", -12.0, 0.0) + Vector3(0, 1.4, 0), "lines": [
					["Raju", "Hero! Such a nice evening for a ride. Sea, rain, romance. And instalments."],
					["Adi", "Raju. How are you even here?"],
					["Raju", "KhataKhat app has your live location, boss. You gave permission. Page forty-two of the terms."],
				]},
			]},
			{"type": "talk", "speaker": "Raju", "lines": [
				["Raju", "Your friend Pinto called my manager. Very nice man. Very loud. So: instalments. First one, two thousand. Today."],
				["Adi", "Two thousand?! I just got fifteen hundred from... I mean, I have, like, exactly that and some bhutta."],
				["Raju", "Perfect! Pay the two, keep the bhutta. I'm a reasonable monster."],
				["Adi", "अबे, at least say thank you."],
				["Raju", "Thank you for choosing KhataKhat. Your trust is our interest. Literally."],
			]},
			{"type": "pay", "amount": 2000, "text": "Pay Raju the first instalment: ₹2,000"},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "(Thirty-eight thousand to go. My wallet now has the energy of a wet biscuit.)"],
				["ZipZap", "Great job, rider! Your surge earnings will be credited in 3-5 working monsoons."],
			]},
		],
	}


# ---------------------------------------------------------------------------
# 3. Background Artist: one day as an extra at Mehta-sir's shoot.

static func background_artist() -> Dictionary:
	var start := MissionDefs.at("azad_maidan", -32.0, 10.0)      # out on the grass, where the set stands
	var corner := MissionDefs.at("fort_fountain", -10.0, 8.0)
	return {
		"id": "a2_extra", "weather": {"rain": 0.55}, "dressing": "film_set", "title": "Background Artist", "strand": "Extra", "type": "Shoot",
		"giver": "Mehta-sir", "start": start, "reward": 350,
		"month": 7, "requires": ["a2_pinto"],
		"steps": [
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("azad_maidan", -20.0, 26.0, 6.0), "look": start + Vector3(-6, 1.4, 0), "time": 3.0, "lines": [
					["Adi", "(A film set. Lights, tarps, forty people holding umbrellas over one camera. The camera is the only VIP.)"],
				]},
				{"cam": MissionDefs.cam("azad_maidan", -29.0, 7.0, 1.6), "look": start + Vector3(0, 1.5, 0), "lines": [
					["Juhi", "You came! And you wore the teal shirt. Of course you wore the teal shirt."],
					["Juhi", "Mehta-sir is having a day. The lead is stuck at Bandra, the rain is 'off-continuity', and the tea is late."],
					["Mehta-sir", "WHO is this. Is this the extra? Why is the extra so recognisable. Juhi, why is he so teal."],
				]},
			]},
			{"type": "talk", "speaker": "Mehta-sir", "lines": [
				["Mehta-sir", "Listen, boy. You are 'Office Man Number Four'. You walk from the bus stop to the gate. That's your whole arc."],
				["Mehta-sir", "No looking at the camera. No smiling. No waving to your mummy. You are sad. You have a job."],
				["Adi", "Sir, I have a job. I'm a delivery rider. I am extremely qualified to look sad."],
				["Mehta-sir", "Good. Use that. Marks are taped on the ground. Hit them. ACTION in thirty seconds."],
			]},
			{"type": "run", "late": "CUT! You missed your mark. From the top.", "need": "foot", "text": "Hit mark one: the bus stop", "pos": MissionDefs.at("azad_maidan", -40.0, 36.0), "radius": 3.0, "time": 30.0},
			{"type": "run", "late": "CUT! The light's gone and so is the mood. Again.", "need": "foot", "text": "Hit mark two: walk to the gate, looking sad", "pos": MissionDefs.at("azad_maidan", -27.0, 8.0), "radius": 3.0, "time": 25.0},
			{"type": "talk", "speaker": "Mehta-sir", "lines": [
				["Mehta-sir", "CUT! Who sneezed? Who sneezed on my emotional long shot?"],
				["Adi", "That was... me. Sir. The rain went up my nose."],
				["Juhi", "(whispering) Say it was a character choice. Say Office Man Four has allergies."],
			], "choices": [
				{"text": "\"It was a character choice. He has allergies.\"", "flag": "extra_bluffed", "rep": "Extra"},
				{"text": "\"Sorry, sir. My mistake. Again?\"", "flag": "extra_owned_up", "rep": "Extra"},
			]},
			{"type": "talk", "speaker": "Mehta-sir", "lines": [
				["Mehta-sir", "Fine. FINE. Take two. And someone get me chai before I start directing the clouds."],
				["Spot boy", "Sir, chai is stuck at the Terminus. The tea-boy's cycle chain broke."],
				["Mehta-sir", "Then I'm making a silent film. Starring my headache."],
				["Juhi", "Adi. You're a delivery rider. There's a tapri by the Terminus. Ninety seconds. Save my career."],
			]},
			{"type": "run", "late": "CUT! No chai, no shot. Again.", "need": "any", "text": "Fetch the chai kettle from the Terminus", "pos": MissionDefs.at("the_terminus", 8.0, 6.0), "radius": 6.0, "time": _run_time(start, MissionDefs.at("the_terminus", 8.0, 6.0)) + 10.0},
			{"type": "run", "late": "CUT! The chai's cold and so is the director. Again.", "need": "any", "text": "Get the chai back to the set while it's hot", "pos": MissionDefs.at("azad_maidan", -25.0, 8.0), "radius": 5.0, "time": _run_time(start, MissionDefs.at("the_terminus", 8.0, 6.0)) + 20.0,
				"load": {"name": "adrak chai", "meter": "SPILLED", "fragile": 0.9, "tip": 50, "lost": "Forty people watched the kettle roll away. Fill it again."}},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("azad_maidan", -34.0, 14.0, 2.2), "look": MissionDefs.at("azad_maidan", -25.0, 8.0) + Vector3(0, 1.5, 0), "lines": [
					["Mehta-sir", "...Who brought this. Who brought adrak chai, in a kettle, in the rain, in under two minutes?"],
					["Juhi", "Office Man Number Four, sir."],
					["Mehta-sir", "Office Man Four is promoted to Office Man Two. He gets a line. The line is 'Hmm.'"],
				]},
				{"cam": MissionDefs.cam("azad_maidan", -20.0, 24.0, 3.0), "look": start + Vector3(-6, 1.4, 0), "time": 3.5, "lines": [
					["Mehta-sir", "ROLLING. ACTION!"],
					["Adi", "Hmm."],
					["Mehta-sir", "...CUT. That was the best 'Hmm' I've heard this year. Print it. Somebody print it."],
				]},
			]},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Juhi", "Don't sit down. The stunt double has looked at the wet road and remembered he has a family."],
				["Mehta-sir", "Office Man Two! You ride for a living. The hero races to the hospital. Bus stop, corner, gate. One take. Don't die, I have no insurance."],
				["Adi", "Do I still say 'Hmm'?"],
				["Mehta-sir", "Say it with your EYES."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "motorbike", "bring": "motorbike", "text": "Get on the hero's motorbike", "pos": MissionDefs.at("azad_maidan", 8.0, -4.0), "radius": 14.0},
			{"type": "run", "late": "CUT! That was a stroll, not a chase. Again.", "need": "vehicle", "vehicle": "motorbike", "text": "ACTION! Take it flat out to the far corner", "pos": corner, "radius": 9.0, "time": _run_time(start, corner) - 9.0,
				"banter": [["Mehta-sir", "(megaphone) FASTER! Your wife is having TWINS!"], ["Adi", "I'm twenty-one!"]]},
			{"type": "run", "late": "CUT! The camera got bored. Again.", "need": "vehicle", "vehicle": "motorbike", "text": "Back past the camera to the gate. Don't look at it", "pos": MissionDefs.at("azad_maidan", -14.0, 6.0), "radius": 9.0, "time": _run_time(start, corner) - 9.0,
				"banter": [["Mehta-sir", "(megaphone) CRY! The hero is CRYING!"], ["Adi", "It's rain, sir!"], ["Mehta-sir", "(megaphone) EVEN BETTER!"]]},
			{"type": "talk", "speaker": "Juhi", "lines": [
				["Mehta-sir", "Cut. Print. I am not crying. It is the generator smoke."],
				["Juhi", "You know you saved the whole schedule, right? Mehta-sir asked my name. My NAME, Adi."],
				["Adi", "So now you're Assistant Director Juhi?"],
				["Juhi", "Now I'm 'chai girl's friend'. But it's a start. Hey... what was that guy in the shiny blazer doing by the gate?"],
				["Adi", "Pinto? Nothing. He's... a client. Delivery client."],
				["Juhi", "Mm-hmm. Your 'Hmm' was better acting than that."],
			], "choices": [
				{"text": "\"I'll tell you about him. Soon. Promise.\"", "flag": "told_juhi_pinto", "rep": "Extra"},
				{"text": "\"Relax, it's just odd jobs.\"", "flag": "hid_pinto"},
			]},
		],
	}


# ---------------------------------------------------------------------------
# 4. Tarpaulin Run: get the tarps to the tapri before the downpour.

static func tarpaulin_run() -> Dictionary:
	var tapri := MissionDefs.at("tapri")
	var hub := MissionDefs.at("zipzap_hub")
	return {
		"id": "a2_tarp", "weather": {"rain": 0.0}, "title": "Tarpaulin Run", "strand": "Tapri", "type": "Drive",
		"giver": "Pandu-kaka", "start": tapri, "reward": 260,
		"month": 7, "requires": ["a2_pinto"],
		"steps": [
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "Adi, look at the sky. Black like my first wife's temper. The big one is coming tonight."],
				["Pandu-kaka", "Forty years, my tapri has never closed for rain. But the old tarp is more hole than tarp."],
				["Pandu-kaka", "New tarps are sitting at the ZipZap godown. The tempo is parked there. Bring them before the sky opens."],
				["Adi", "Kaka, I can't drive a tempo."],
				["Pandu-kaka", "Can you drive a scooter? A tempo is a scooter that ate well. Go."],
			]},
			{"type": "goto", "need": "vehicle", "vehicle": "tempo", "text": "Get in the delivery tempo at the ZipZap dark store", "pos": hub, "radius": 14.0},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "(Tarps loaded. Also two crates of bun that nobody asked about. Kaka said 'bring everything'.)"],
				["Builder's boy", "(on the phone, across the road) Yes sir, he's taking the tempo now. Yes sir, the tapri. Yes, tonight."],
				["Adi", "(The unpaid intern again. With a new shiny shirt. Interesting.)"],
			]},
			{"type": "run", "weather": {"rain": 0.3}, "need": "vehicle", "vehicle": "tempo", "text": "Drive the tarps to Pandu-kaka before the downpour", "pos": tapri, "radius": 10.0, "time": _run_time(hub, tapri) + 20.0,
				"banter": [
					["Pandu-kaka", "(call) Adi, one drop fell on my nose. ONE. Where are you?"],
					["Adi", "Kaka, a tempo is not a scooter that ate well. A tempo is a building that walks."],
					["Pandu-kaka", "(call) Then walk it FASTER!"],
				]},
			{"type": "cutscene", "weather": {"rain": 1.0}, "shots": [
				{"cam": MissionDefs.cam("tapri", -12.0, 10.0, 5.0), "look": MissionDefs.sight("tapri"), "time": 3.0, "lines": [
					["Pandu-kaka", "Tie it there! No, THERE. The bamboo, Adi, the bamboo! Not my head!"],
				]},
				{"cam": MissionDefs.cam("tapri", 14.0, -10.0, 2.0), "look": MissionDefs.at("tapri", 20.0, -14.0) + Vector3(0, 1.5, 0), "lines": [
					["Adi", "Kaka. Two men by the lamp post. Measuring tape. In the rain."],
					["Pandu-kaka", "Builder's men. They come to measure my spot every week. Like a tailor making a coffin."],
				]},
			]},
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "Let them measure. Here comes the rain... and here comes the whole road, running to the only dry roof on it. Ours."],
				["Pandu-kaka", "Adi! Wash your hands. I pour, you make. Forty wet people, two hands, one rule: nobody waits."],
			]},
			{"type": "serve", "text": "Everyone is under Kaka's new tarp. Make each cup the way they ask", "pos": tapri, "orders": 9, "seconds": 15.0, "pass": 0.55,
				"who": ["Uncle", "Rider", "Auntie", "Banker", "Constable", "Peon", "Old Lady", "Fruitwala", "Builder's man"], "fail": "Three people went across the road to a coffee machine. Kaka is not looking at you. Again."},
			{"type": "talk", "speaker": "Pandu-kaka", "lines": [
				["Pandu-kaka", "Did you see? The last cup went to the man with the measuring tape. He drank it. He said, 'Boss, this is good.' He rolled up his tape."],
				["Adi", "So chai solves everything?"],
				["Pandu-kaka", "Chai solves until Monday. On Monday he'll be back. Sit. Your bun maska is getting cold."],
				["Adi", "Kaka... if someone offered you money to make the builder problem go away, would you take it?"],
				["Pandu-kaka", "Beta, money that comes fast always leaves faster. And it takes something with it when it goes."],
			], "choices": [
				{"text": "\"I'll remember that, Kaka.\"", "flag": "kaka_warning", "rep": "Tapri"},
				{"text": "\"Hypothetically. Just asking.\"", "flag": "kaka_shrugged"},
			]},
		],
	}


# ---------------------------------------------------------------------------
# 5. Sona Lane Switch (tentpole): the "harmless" necklace swap.

static func sona_lane_switch() -> Dictionary:
	var lane := MissionDefs.at("kalbadevi")
	var shop := MissionDefs.at("kalbadevi", -14.0, 8.0)
	return {
		"id": "a2_sona", "title": "Sona Lane Switch", "strand": "Fixer", "type": "Heist",
		"giver": "Pinto", "start": lane, "reward": 12000,
		"month": 7, "requires": ["a2_pinto", "a2_extra"], "advance_month": 8,
		"steps": [
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("kalbadevi", 18.0, -16.0, 7.0), "look": MissionDefs.sight("kalbadevi"), "time": 3.0, "lines": [
					["Adi", "(Kalbadevi. Gold lane. Every shop is 'Shree Something Jewellers' and every uncle is watching every other uncle.)"],
				]},
				{"cam": MissionDefs.cam("kalbadevi", 3.0, 3.0, 1.6), "look": lane + Vector3(0, 1.6, 0), "lines": [
					["Pinto", "Aditya! My star! Okay. Simple setting. Very simple. So simple it's almost boring."],
					["Pinto", "My client, a very respectable aunty, gave her necklace to that shop for polish. The shop gave back a fake."],
					["Pinto", "She is too shy to fight. So: we swap. Her fake for her real. We are basically returning property. Like a courier."],
					["Adi", "Pinto, that sounds a lot like stealing a necklace."],
				]},
				{"cam": MissionDefs.cam("kalbadevi", -6.0, 2.0, 2.0), "look": shop + Vector3(0, 1.4, 0), "lines": [
					["Pinto", "Stealing is when it's not yours. This is HERS. I have a photocopy of the receipt. Look. It's blurry, but it's a receipt."],
					["Pinto", "Twelve thousand, Aditya. Twelve. For fifteen minutes. That's thirty percent of Raju, gone."],
				]},
			]},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "You go in, you ask to see gold chains. You're getting married, you're nervous, you're cute. Distract the jeweller."],
				["Pinto", "When he turns to the back cupboard, you put this box where that box is. Same velvet, same size. Swap."],
				["Adi", "And if he notices?"],
				["Pinto", "Then you run, and you don't know me. I'll be at the corner pretending to buy bananas."],
			], "choices": [
				{"text": "\"Fine. Fifteen minutes. Then I'm out.\"", "flag": "sona_agreed", "rep": "Fixer"},
				{"text": "\"If this goes wrong, I'm telling them everything.\"", "flag": "sona_reluctant"},
			]},
			{"type": "goto", "need": "foot", "text": "Walk into the jeweller's shop", "pos": shop, "radius": 3.0},
			{"type": "talk", "speaker": "Jeweller", "lines": [
				["Jeweller", "Come, come, beta. Sit. Water? Chai? You are looking for...?"],
				["Adi", "Gold chain, uncle. For my... wedding. My own wedding. Which is happening. To a girl."],
			]},
			{"type": "talk", "speaker": "Jeweller", "timer": 9.0, "spotted": "\"Beta, I have sold to nine thousand grooms. You are not one.\" Go out, breathe, come in again.", "lines": [
				["Jeweller", "Congratulations! When is the date?"],
			], "choices": [
				{"text": "\"The auspicious one, uncle. The pandit is still fighting my mother about it.\"", "sus": 0.0, "then": [["Jeweller", "Ha! The mother always wins. Good, good."]]},
				{"text": "\"Tomorrow.\"", "sus": 0.45, "then": [["Jeweller", "Tomorrow! And you come today? ...In those shoes?"]]},
				{"text": "\"Umm. Which dates are free?\"", "sus": 0.6, "then": [["Jeweller", "Free? Beta, it's a wedding, not a dentist."]]},
			]},
			{"type": "talk", "speaker": "Jeweller", "timer": 8.0, "spotted": "\"Beta, I have sold to nine thousand grooms. You are not one.\" Go out, breathe, come in again.", "lines": [
				["Jeweller", "And what does she like? Simple, heavy, temple design, modern?"],
			], "choices": [
				{"text": "\"Modern. No, simple. No, all of them?\"", "sus": 0.45, "then": [["Jeweller", "All of them. Hm. Have you met this girl?"]]},
				{"text": "\"Heavy. Her mother is very... heavy-duty.\"", "flag": "sona_mother_bit", "sus": 0.0, "then": [["Jeweller", "Ahh, I understand completely. I also have a mother-in-law."]]},
				{"text": "\"Uncle, is that the cricket? Who's batting?\"", "flag": "sona_cricket", "sus": 0.25, "then": [["Jeweller", "Rain has stopped play. Nobody is batting. Focus, beta."]]},
			]},
			{"type": "talk", "speaker": "Jeweller", "timer": 7.0, "spotted": "\"Beta, I have sold to nine thousand grooms. You are not one.\" Go out, breathe, come in again.", "lines": [
				["Jeweller", "And what is her good name?"],
			], "choices": [
				{"text": "\"Shree... Jewellers. Shreeja! Shreeja.\"", "sus": 0.55, "then": [["Jeweller", "Shreeja. The same as my signboard. What a coincidence."]]},
				{"text": "\"I get too shy to say it in front of gold, uncle.\"", "flag": "sona_shy", "sus": 0.0, "then": [["Jeweller", "Arre, look at him! Red like a tomato! In my time also we were like this."]]},
				{"text": "\"Why, do you know her father?\"", "sus": 0.4, "then": [["Jeweller", "I know every father, beta. That is my business."]]},
			]},
			{"type": "talk", "speaker": "Jeweller", "lines": [
				["Jeweller", "Wait, wait. The best pieces I keep at the back. One minute."],
				["Adi", "(He's turned around. The velvet box is right there. My hand is sweating like it's doing a ZipZap surge shift.)"],
			]},
			{"type": "sneak", "who": "Jeweller", "item": "velvet", "shop": "सोना चांदी · SONA JEWELLERS", "pos": shop, "seconds": 5.0, "nerve": 0.35, "text": "Hold SPACE to reach for the box. Let go before he turns round", "fail": "\"Beta, why is your hand in my counter?\" You drop a coin and look for it. Try again."},
			{"type": "talk", "speaker": "Jeweller", "lines": [
				["Adi", "(Swap. Done. Oh god. Done.)"],
				["Jeweller", "Here! Twenty-two carat, look at the shine. Beta? Why are you standing up?"],
				["Adi", "I just remembered... she's allergic. To gold. Very rare condition. Bye, uncle!"],
				["Jeweller", "Allergic to... WAIT. That box is lighter. RAMESH! RAMESH, STOP THAT BOY!"],
			]},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("kalbadevi", -20.0, 14.0, 2.4), "look": shop + Vector3(0, 1.4, 0), "time": 2.5, "lines": [
					["Ramesh", "OYE! TEAL SHIRT! RUKO!"],
					["Adi", "Why did I wear the teal shirt. Why do I ALWAYS wear the teal shirt."],
				]},
			]},
			{"type": "chase", "text": "The real necklace is in the shop boy's hand; he grabbed it off the counter. Get it back and get out of the lane", "speed": 5.0, "catch": 2.2, "lose": 60.0,
				"path": Places.street_route(MissionDefs.at("kalbadevi"), 450.0, 27)},
			{"type": "talk", "speaker": "Ramesh", "lines": [
				["Ramesh", "Arre, take it, take it! I get paid nine thousand a month, I'm not dying for a chain!"],
				["Adi", "Sorry, bhai. Genuinely. It's... complicated."],
				["Ramesh", "Everything is complicated with you people. Sethji already called the police, by the way."],
			]},
			{"type": "escape", "level": 2, "text": "The police are combing the market. Lose them"},
			{"type": "goto", "need": "any", "text": "Meet Pinto behind the dark store", "pos": MissionDefs.at("zipzap_hub", 18.0, -12.0), "radius": 6.0},
			{"type": "cutscene", "shots": [
				{"cam": MissionDefs.cam("zipzap_hub", 12.0, -6.0, 2.0), "look": MissionDefs.at("zipzap_hub", 18.0, -12.0) + Vector3(0, 1.5, 0), "lines": [
					["Pinto", "Aditya! Hero! I watched from the banana stall. The running! The jumping! Mehta-sir should cast you."],
					["Adi", "There was a chase, Pinto. There were POLICE. You said it was the owner's own necklace."],
					["Pinto", "And it is! It is the owner's. The owner is just... a different person than the jeweller thinks. Ownership is a journey."],
				]},
				{"cam": MissionDefs.cam("zipzap_hub", 22.0, -9.0, 1.4), "look": MissionDefs.at("zipzap_hub", 18.0, -12.0) + Vector3(0, 1.2, 0), "lines": [
					["Pinto", "Here. Twelve thousand. Count it. Actually don't count it here, there's a CCTV on that pole. Count it emotionally."],
					["Pinto", "Next month, Colaba. One big setting. Docks, cargo, very professional. You'll wear a collar."],
					["Adi", "(Twelve thousand rupees. In my hand. Warm. Like it's been somewhere it shouldn't.)"],
				]},
			]},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "(Aai is still awake, sitting with Tanvi's fee receipt and a calculator.)"],
				["Adi", "(Or... I keep it. Rent a better bike. Do double the deliveries. Pay it all off at once, later.)"],
				["Adi", "(Nobody would know where it came from either way.)"],
			], "choices": [
				{"text": "Give Aai ₹10,000 for the debt", "flag": "paid_debt_part", "rep": "Home"},
				{"text": "Keep the cut for now", "flag": "kept_cut", "rep": "Fixer"},
			]},
			{"type": "pay", "if_flag": "paid_debt_part", "amount": 10000, "text": "Hand Aai ₹10,000 for the KhataKhat debt"},
			{"type": "talk", "if_flag": "paid_debt_part", "speaker": "Aai", "lines": [
				["Aai", "Ten thousand? Adi. Where is this from?"],
				["Adi", "Overtime, Aai. Monsoon surge. And a film shoot. I said 'Hmm' on camera."],
				["Aai", "...Hmm. Okay. I'll put it with Tanvi's file. Eat something. You look like you ran from somebody."],
				["Tanvi", "(from inside) Dada, I'm paying you back. Every rupee. I'm making a reel about it. Not about YOU. About debt."],
			]},
			{"type": "talk", "if_flag": "kept_cut", "speaker": "Adi", "lines": [
				["Adi", "(I'll tell her. Later. After Colaba. When it's a full amount and not a weird amount.)"],
				["Aai", "(text) Beta, dinner is in the dabba. Tanvi slept crying again. Come home safe."],
				["Adi", "(The money sits in my bag like a second, heavier backpack.)"],
			]},
		],
	}
