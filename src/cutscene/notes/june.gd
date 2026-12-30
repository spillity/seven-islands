extends RefCounted
## Stage directions for the June missions (mission_defs.gd). See SceneBook.

const NOTES := {
	"home_1": {
		"Adi. Sit. No phone": {"hold": {"Adi": "phone"}, "pose": {"Adi": "phone", "Aai": "hips"}, "look": {"Adi": [0.0, 0.3, 0.9]},
			"act": [[0.1, "point"], [1.2, "finger"]], "acts": {"Adi": [[1.5, "recoil"]]}, "shot": [[0.0, "master"], [1.6, "ots Aai"]], "after": 0.5},
		"I'm sitting, Aai": {"hold": {"Adi": ""}, "pose": {"Adi": ""}, "act": [[0.1, "stop"], [1.4, "shrug"]], "shot": "medium"},
		"Two years you watched": {"act": [[0.2, "count"], [2.0, "beat"], [3.6, "point"]], "acts": {"Adi": [[4.0, "sigh"]]},
			"shot": [[0.0, "ots"], [3.0, "close Adi"], [4.8, "medium Aai"]]},
		"Tanvi's fees are due": {"act": [[0.2, "open"], [2.2, "finger"], [4.0, "chop"]], "acts": {"Adi": [[3.4, "look_down"]]},
			"shot": [[0.0, "close"], [2.6, "ots Aai"], [4.4, "close Aai"]]},
		"By Visarjan. Done": {"act": [[0.0, "nod"], [0.8, "wave_off"]], "shot": "ots"},
		"You say yes to everything": {"act": [[0.1, "shake"], [1.3, "point"]], "acts": {"Adi": [[1.8, "scratch"]]}, "shot": [[0.0, "close"], [1.9, "two"]], "after": 0.5},
		"Late again, delivery boy": {"pose": {"Juhi": "cross"}, "act": [[0.2, "shake"], [1.6, "tilt"], [3.0, "open"]], "acts": {"Adi": [[1.4, "scratch"]]},
			"shot": [[0.0, "master"], [2.0, "ots Juhi"]]},
		"I have a helmet": {"hold": {"Adi": "helmet"}, "act": "give", "shot": "medium"},
		"You have a helmet-shaped": {"pose": {"Juhi": "hip"}, "act": [[0.1, "laugh"], [1.7, "wave_off"]], "shot": [[0.0, "close"], [2.0, "two"]]},
	},
	"rider_1": {
		"NEW ORDER": {"shot": [[0.0, "hands Adi"], [1.8, "medium Adi"], [4.6, "close Adi"]]},
		"Ten minutes in app": {"act": [[0.2, "shake"], [1.8, "sigh"]], "shot": "three", "sfx": "phone_notify"},
		"Chai is hot": {"marks": {"Uncle": [0.7, 0.0]}, "hold": {"Uncle": "chai"}, "act": [[0.2, "nod"], [1.4, "shake"], [2.6, "count"]],
			"shot": [[0.0, "master"], [2.0, "ots Uncle"]]},
		"Five stars. My mother": {"act": [[0.1, "nod"], [1.0, "heart"]], "shot": [[0.0, "medium"], [1.8, "close"]]},
	},
	"dhol_1": {
		"Our second dhol fainted": {"pose": {"Bhau": "cross"}, "act": [[0.2, "shake"], [1.5, "wipe"], [2.8, "point"]], "acts": {"Adi": [[3.0, "look_down"]]},
			"shot": [[0.0, "wide"], [1.9, "ots Bhau"]]},
		"I've never played": {"act": [[0.1, "stop"], [1.2, "shake"]], "shot": "medium"},
		"Nobody has, the first time": {"pose": {"Bhau": ""}, "hold": {"Bhau": "sticks"}, "act": [[0.2, "open_l"], [1.6, "beat"], [3.0, "beat"]],
			"acts": {"Adi": [[3.4, "nod"]]}, "shot": [[0.0, "close"], [1.8, "three Bhau"], [3.6, "close Adi"]]},
		"Not bad. Not good": {"hold": {"Adi": "sticks"}, "pose": {"Bhau": "hips"}, "act": [[0.1, "wobble"], [1.4, "shake"], [2.4, "finger"]],
			"acts": {"Adi": [[0.2, "pant"]]}, "shot": [[0.0, "master"], [1.8, "ots Bhau"]]},
	},
}
