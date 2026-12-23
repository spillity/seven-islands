class_name StoryGuns
extends RefCounted
## The gun strand (research/weapons, approved Dec 20 2026): guns come late
## and rare, only through Pinto. In August, after the dock, Pinto gives Adi
## a katta "for safety" and the collection at Shetty's godown goes wrong;
## in September Lobo's do-nali comes out at the mill compound. Both are
## optional: the family and Creator strands never need a gun. Killing
## anyone sets `blood_on_hands`, which the Visarjan epilogue remembers.
## Data only; act3.gd and act4.gd list these. See STORY.md.


static func _spot(id: String, east := 0.0, south := 0.0) -> Vector3:
	return Places.lane_near(MissionDefs.at(id, east, south))[0] + Vector3(0, MissionDefs.Y, 0)


## A bottle standing on an oil drum by the dock lane.
static func _bottle(id: String, east: float, south: float, side: float) -> Vector3:
	var lane: Array = Places.lane_near(MissionDefs.at(id, east, south))
	var p: Vector3 = lane[0]
	var d: Vector3 = lane[1]
	var right := d.cross(Vector3.UP).normalized()
	return p + right * side + Vector3(0, 0.95, 0)


# ---------------------------------------------------------------------------
# August: Safety Setting (Pinto at the Colaba tip, after Dock Pass)

static func safety_setting() -> Dictionary:
	var dock := _spot("colaba_tip", 34.0, 18.0)
	return {
		"id": "a3_katta", "title": "Safety Setting", "strand": "Fixer", "type": "Shootout",
		"giver": "Pinto", "start": MissionDefs.at("colaba_tip", -6.0, -8.0), "reward": 6000,
		"month": 8, "requires": ["a3_dock"],
		"steps": [
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Adi-boss. Come. Walk with me. No, slower. Walk like we're discussing the weather."],
				["Pinto", "The cartridges. Shetty from the fish dock says he paid for twelve and got eleven. Shetty is a very mathematical man."],
				["Adi", "There were twelve, Pinto. I counted. Twice. In the rain."],
				["Pinto", "I believe you. Shetty does not. So today you go collect my money from his godown, and you carry... safety."],
				["Pinto", "(He unwraps a newspaper. Inside: a short, ugly pipe of a gun with a wooden grip.)"],
				["Adi", "Pinto. That's a katta."],
				["Pinto", "It is insurance. Nobody uses insurance. You just show the insurance, and people become reasonable."],
			], "choices": [
				{"text": "\"Fine. It stays in the bag.\"", "flag": "took_katta", "rep": "Fixer"},
				{"text": "\"I'm a delivery boy, Pinto. I deliver biryani.\"", "flag": "katta_unwilling", "rep": "Home"},
			]},
			{"type": "talk", "speaker": "Pinto", "if_flag": "katta_unwilling", "lines": [
				["Pinto", "And biryani never gets you shot. This does. So keep it. For me. For my peace of mind."],
				["Adi", "(He pushes it into my bag like a tiffin. It's heavier than it looks.)"],
			]},
			{"type": "give", "gun": "katta", "rounds": 12, "text": "Pinto's katta: one shot, slow to reload"},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Lobo keeps bottles on the drums behind the fish dock. Go, say hello to the bottles. One shot, reload, breathe."],
				["Pinto", "Look down it, squeeze, load another one. And then put it away, which is my favourite part."],
			]},
			{"type": "shoot", "text": "Shoot Lobo's bottles off the oil drums", "targets": [
				{"id": "b1", "pos": _bottle("colaba_tip", 14.0, 6.0, 4.0)},
				{"id": "b2", "pos": _bottle("colaba_tip", 16.0, 7.0, 4.6)},
				{"id": "b3", "pos": _bottle("colaba_tip", 18.0, 8.0, 4.0)},
				{"id": "b4", "pos": _bottle("colaba_tip", 20.0, 9.0, 4.6)},
			]},
			{"type": "talk", "speaker": "Lobo", "lines": [
				["Lobo", "Four bottles. Not bad for a biryani boy. My name is Lobo. You never heard it."],
				["Lobo", "Pinto's friends buy from me. Better than that pipe. Revolvers, a proper pistol, the do-nali. Cash only."],
				["Adi", "I'm not... I don't need a shop, Lobo."],
				["Lobo", "Nobody needs my shop. Then one day everybody needs my shop. I'm behind the fish dock. Always."],
			], "choices": [
				{"text": "\"...Okay.\"", "flag": "met_lobo"},
			]},
			{"type": "goto", "need": "foot", "text": "Walk to Shetty's godown at the fish dock and collect Pinto's money", "pos": dock, "radius": 6.0},
			{"type": "talk", "speaker": "Shetty's man", "lines": [
				["Shetty's man", "Pinto sent a delivery boy? For Shetty's money? हा! Pinto must be very sick, or very stupid."],
				["Adi", "Eleven boxes or twelve, bhai, Pinto wants his payment. Let's all be reasonable."],
				["Shetty's man", "Reasonable? साले, I'll show you reasonable. Boys! The delivery boy has a gun, it seems!"],
			]},
			{"type": "fight", "text": "Shetty's men want their 'cartridges' back. Put them down", "pos": dock,
				"enemies": [
					{"kind": "goon_melee", "pos": _spot("colaba_tip", 44.0, 22.0)},
					{"kind": "goon_melee", "pos": _spot("colaba_tip", 40.0, 30.0)},
					{"kind": "goon_gun", "gun": "katta", "pos": _spot("colaba_tip", 52.0, 26.0)},
					{"kind": "goon_gun", "gun": "revolver", "pos": _spot("colaba_tip", 48.0, 34.0)},
				]},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "(Quiet. My ears are ringing. Somebody's still groaning behind the drums.)"],
				["Adi", "(One of them dropped a revolver. Old police issue, the paint worn off the grip. Somebody's 'lost' service gun.)"],
				["Adi", "(Pinto's money is in a biscuit tin. Of course it is.)"],
			]},
			{"type": "give", "gun": "revolver", "rounds": 12, "text": "The Inspector Special: six shots, never jams"},
			{"type": "escape", "level": 3, "text": "Half of Colaba heard that. Lose the police"},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "(phone) Adi-boss! I heard! Everybody heard! The fish heard! You are alive, yes? Both legs?"],
				["Adi", "You said nobody uses insurance, Pinto."],
				["Pinto", "And nobody does! Until the claim. This was a claim. Six thousand, your share. And you keep the revolver, it suits you."],
				["Adi", "(It doesn't suit me. My hands still haven't stopped.)"],
			], "choices": [
				{"text": "\"This was the last one, Pinto.\"", "flag": "guns_regret", "rep": "Home"},
				{"text": "\"Next time, pay me like it's a claim.\"", "flag": "guns_hungry", "rep": "Fixer"},
			]},
		],
	}


# ---------------------------------------------------------------------------
# September: Mill Compound (Pinto at the mills, the builder's crew)

static func mill_compound() -> Dictionary:
	var gate := _spot("mills", -34.0, 22.0)
	return {
		"id": "a4_mill", "title": "Mill Compound", "strand": "Fixer", "type": "Shootout",
		"giver": "Pinto", "start": Places._street_point(MapData.get_map(), MissionDefs.at("mills", 18.0, -14.0)), "reward": 9000,
		"month": 9, "requires": ["a3_katta", "a3_cost"], "until": "a4_bus",
		"steps": [
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "Big setting. Biggest. The builder who wants Pandu-kaka's tapri? His crew has sat down in the old mill compound."],
				["Pinto", "They've locked Bhau's mandal dhols inside. 'Rent', they say. Ten days to Visarjan and the dhols are hostages."],
				["Adi", "So call the police. Call Shinde-kaka."],
				["Pinto", "Shinde-kaka cannot be called for a builder, Adi. Shinde-kaka has a family. Lobo, show him."],
				["Lobo", "Do-nali. Two barrels, ten rounds. Up close it ends arguments. Past the next shop it's a firecracker."],
			], "choices": [
				{"text": "\"For the dhols. Then I'm done.\"", "flag": "mill_for_bhau", "rep": "Dhol"},
				{"text": "\"For the money. Say the number again.\"", "flag": "mill_for_money", "rep": "Fixer"},
			]},
			{"type": "give", "gun": "donali", "rounds": 10, "text": "Lobo's do-nali: two shots, a big shove"},
			{"type": "goto", "need": "foot", "text": "Go in through the old mill gate", "pos": gate, "radius": 6.0},
			{"type": "talk", "speaker": "Builder's man", "lines": [
				["Builder's man", "The ZipZap boy from the reel! Want a selfie? Sir is building a tower here. Forty floors. Infinity pool."],
				["Adi", "I want the dhols, bhai. That's all. Open the shed."],
				["Builder's man", "अबे, the dhols stay till Pandu signs. Boys, the hero wants to play dhol!"],
			]},
			{"type": "fight", "text": "The builder's crew is not opening the shed. Put them down", "pos": gate,
				"enemies": [
					{"kind": "goon_melee", "pos": _spot("mills", -44.0, 26.0)},
					{"kind": "goon_melee", "pos": _spot("mills", -40.0, 34.0)},
					{"kind": "goon_melee", "pos": _spot("mills", -50.0, 30.0)},
					{"kind": "goon_gun", "gun": "pistol", "pos": _spot("mills", -56.0, 36.0)},
					{"kind": "goon_gun", "gun": "katta", "pos": _spot("mills", -52.0, 20.0)},
				]},
			{"type": "talk", "speaker": "Adi", "lines": [
				["Adi", "(The shed door gives on the third kick. Twelve dhols, tarps over them, one with a dent.)"],
				["Adi", "(Bhau will say the dent gives it character. Bhau will also ask where the dent came from.)"],
			]},
			{"type": "escape", "level": 3, "text": "Sirens on Mill Road. Lose them before you go near the mandal"},
			{"type": "talk", "speaker": "Pinto", "lines": [
				["Pinto", "(phone) The builder called me. Personally! Crying! He says the mill is 'not suitable' now. I love the word suitable."],
				["Pinto", "Nine thousand, partner. You see? You and me, we make settings that make the city move."],
				["Adi", "I moved twelve dhols, Pinto. The city didn't move. Some men just stopped."],
				["Pinto", "Poetry! Keep the do-nali. Visarjan is coming. Everybody should have a hobby."],
			]},
		],
	}
