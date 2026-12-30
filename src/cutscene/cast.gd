class_name SceneCast
extends RefCounted
## What everybody in the story looks like, by speaker name, so the person at
## the marker, the one riding along and the one in the scene are the same
## person. Also how each of them stands and how much they use their hands.

const S1 := Color(0.62, 0.47, 0.39)
const S2 := Color(0.55, 0.40, 0.31)
const S3 := Color(0.70, 0.54, 0.45)
const S4 := Color(0.48, 0.35, 0.28)
const BLACK := Color(0.12, 0.12, 0.14)
const TAN := Color(0.2, 0.15, 0.1)
const WHITE := Color(0.92, 0.91, 0.87)
const GREY_HAIR := Color(0.66, 0.65, 0.62)

## Speakers who are never in the street: an app or a radio.
const MACHINES := ["ZipZap", "Radio", "Crowd"]

static var _outfits := {}


## Outfit spec for Humanoid.create, or {} for a name nobody has dressed
## (they get a street outfit picked by their name).
static func outfit(who: String) -> Dictionary:
	if _outfits.has(who):
		return _outfits[who]
	var o := _dress(who)
	if o.is_empty():
		o = _stranger(who)
	else:
		o["look"] = PeopleLooks.STORY[who]
	_outfits[who] = o
	return o


static func create(who: String) -> Humanoid:
	var h := Humanoid.create(0, Humanoid.adi_outfit() if who == "Adi" else outfit(who))
	h.name = "Actor_" + who.validate_node_name()
	return h


static func _o(skin: Color, top: Color, bottom: Color, hair := Color(0.08, 0.07, 0.07), shoes := TAN, accent := BLACK, idle := "") -> Dictionary:
	var o := Humanoid.outfit(skin, top, bottom)
	o["cols"][3] = hair
	o["cols"][4] = shoes
	o["cols"][5] = accent
	if idle != "":
		o["idle"] = idle
	return o


## Colours by name; the clothes themselves are the look (PeopleLooks.STORY).
static func _dress(who: String) -> Dictionary:
	match who:
		"Juhi":
			return _o(Color(0.60, 0.45, 0.37), Color(0.84, 0.40, 0.26), Color(0.93, 0.91, 0.85), Color(0.1, 0.08, 0.08), Color(0.40, 0.26, 0.16), Color(0.24, 0.30, 0.52))
		"Pinto":        # shiny blue blazer, black shirt look, slick hair, moustache
			return _o(S1, Color(0.16, 0.26, 0.66), BLACK, Color(0.05, 0.04, 0.04), Color(0.5, 0.34, 0.14))
		"Raju":         # KhataKhat recovery agent: red riding jacket, black jeans, stubble
			return _o(S2, Color(0.74, 0.12, 0.12), Color(0.16, 0.17, 0.22))
		"Havaldar Shinde", "Constable":   # khaki uniform and cap
			return _o(S2 if who == "Constable" else S1, Color(0.66, 0.54, 0.34), Color(0.62, 0.50, 0.32), Color(0.12, 0.11, 0.1), Color(0.28, 0.16, 0.08), Color(0.52, 0.40, 0.24))
		"Rhea":         # influencer: pale pink top, white trousers, sunglasses hair
			return _o(S3, Color(0.93, 0.70, 0.76), Color(0.93, 0.92, 0.90), Color(0.26, 0.15, 0.09), Color(0.95, 0.95, 0.93))
		"Salim-chacha": # old taxi driver: white kurta, grey beard, skull cap
			return _o(S2, Color(0.92, 0.91, 0.87), Color(0.86, 0.84, 0.78), Color(0.80, 0.79, 0.76), TAN, WHITE, "idle_back")
		"Mehta-sir":    # film director: black tee, scarf, cargo trousers, cap
			return _o(S3, BLACK, Color(0.44, 0.38, 0.28), Color(0.35, 0.34, 0.33), Color(0.2, 0.14, 0.1), Color(0.62, 0.16, 0.14))
		"Uncle":        # Joshi-kaka: vest and checked lungi
			return _o(S1, Color(0.93, 0.92, 0.88), Color(0.36, 0.44, 0.62), GREY_HAIR)
		"Casting guy":  # tired man, printed shirt, lanyard energy
			return _o(S3, Color(0.86, 0.60, 0.30), Color(0.30, 0.30, 0.34))
		"Builder's boy", "Builder's son":  # shiny shirt
			return _o(S3, Color(0.52, 0.22, 0.58), Color(0.90, 0.88, 0.84), BLACK, Color(0.95, 0.95, 0.93))
		"Jeweller":
			return _o(S3, Color(0.95, 0.93, 0.86), Color(0.95, 0.93, 0.86), Color(0.3, 0.3, 0.3))
		"Ramesh":
			return _o(S2, Color(0.30, 0.44, 0.34), Color(0.30, 0.28, 0.26))
		"Peon":
			return _o(S2, Color(0.60, 0.68, 0.78), Color(0.24, 0.26, 0.34), GREY_HAIR)
		"Spot boy":
			return _o(S4, Color(0.24, 0.52, 0.64), Color(0.32, 0.36, 0.48))
		"Banker":
			return _o(S3, Color(0.88, 0.90, 0.94), Color(0.20, 0.21, 0.28), BLACK, BLACK)
		"Foreigner Aunty":
			return _o(Color(0.92, 0.74, 0.66), Color(0.50, 0.72, 0.70), Color(0.86, 0.80, 0.68),
				Color(0.80, 0.70, 0.50), Color(0.6, 0.45, 0.3), Color(0.75, 0.45, 0.25))
		"Old Lady":
			return _o(S1, Color(0.44, 0.52, 0.40), Color(0.44, 0.52, 0.40), GREY_HAIR)
		"Auntie":
			return _o(S1, Color(0.16, 0.46, 0.44), Color(0.16, 0.46, 0.44))
		"Fruitwala":
			return _o(S4, Color(0.72, 0.36, 0.42), Color(0.34, 0.30, 0.44))
		"Watchman":
			return _o(S2, Color(0.34, 0.42, 0.56), Color(0.24, 0.26, 0.34), GREY_HAIR, BLACK, Color(0.24, 0.30, 0.44))
		"Official":
			return _o(S3, Color(0.86, 0.88, 0.88), Color(0.36, 0.33, 0.30))
		"Rider":
			return _o(S2, Color(0.95, 0.46, 0.12), Color(0.16, 0.16, 0.2), BLACK, BLACK, Color(0.95, 0.46, 0.12))
		"Green Rider":      # the rival app's rider: the same kit in their green
			return _o(S2, Color(0.12, 0.58, 0.28), Color(0.16, 0.16, 0.2), BLACK, BLACK, Color(0.12, 0.58, 0.28))
		"Tourist girl":
			return _o(S3, Color(0.96, 0.78, 0.30), Color(0.30, 0.42, 0.62))
		"Red File Man":     # Pinto's clerk: nervous, buttoned up, a red file under his arm
			return _o(S3, Color(0.90, 0.88, 0.76), Color(0.33, 0.28, 0.24))
		"Runaway Bride":    # red wedding outfit, gold sash
			return _o(S3, Color(0.78, 0.07, 0.12), Color(0.78, 0.07, 0.12),
				BLACK, Color(0.9, 0.7, 0.2), Color(0.98, 0.76, 0.22))
		"Doorman":          # the hotel's white coat, red band and cap
			return _o(S2, Color(0.94, 0.93, 0.89), Color(0.94, 0.93, 0.89),
				Color(0.2, 0.18, 0.17), BLACK, Color(0.66, 0.08, 0.10))
		"Kit Man":          # the visitors' kit man: team green tracksuit
			return _o(S3, Color(0.09, 0.36, 0.25), Color(0.10, 0.12, 0.14), BLACK, Color(0.92, 0.92, 0.9), Color(0.09, 0.36, 0.25))
		"Dhobi-mama":       # runs the open-air laundry: vest, lungi, forearms
			return _o(S4, Color(0.92, 0.92, 0.90), Color(0.22, 0.40, 0.58), GREY_HAIR)
		"Captain":          # the visitors' captain, dressed as a wedding band
			return _o(S3, Color(0.72, 0.09, 0.11), Color(0.93, 0.92, 0.88), BLACK, BLACK, Color(0.98, 0.76, 0.20))
		"Team Manager":     # the same, one size too small, with the hat
			return _o(S1, Color(0.72, 0.09, 0.11), Color(0.93, 0.92, 0.88), GREY_HAIR, BLACK, Color(0.98, 0.76, 0.20))
		"Aai":          # Adi's mum: maroon saree, hair pinned up and going grey
			return _o(Color(0.62, 0.46, 0.37), Color(0.60, 0.16, 0.26), Color(0.60, 0.16, 0.26), Color(0.30, 0.28, 0.27), Color(0.35, 0.22, 0.14))
		"Pandu-kaka":   # tapri owner: white vest, grey hair and moustache, checked lungi, red towel
			return _o(S2, Color(0.90, 0.88, 0.82), Color(0.36, 0.46, 0.62), Color(0.62, 0.62, 0.60), Color(0.30, 0.22, 0.15), Color(0.74, 0.20, 0.16))
		"Tanvi":        # creator friend: mustard top, jeans, ponytail, white sneakers
			return _o(Color(0.68, 0.52, 0.43), Color(0.86, 0.70, 0.24), Color(0.30, 0.36, 0.58), BLACK, Color(0.95, 0.95, 0.93), Color(0.20, 0.20, 0.24))
		"Bhau":         # dhol pathak lead: white kurta-pyjama, saffron scarf
			return _o(Color(0.52, 0.38, 0.30), Color(0.95, 0.92, 0.84), Color(0.95, 0.92, 0.84), BLACK, TAN, Color(0.95, 0.52, 0.12))
		"ZipZap":       # delivery rider: orange tee, dark trousers, orange cap, delivery bag
			return _o(Color(0.60, 0.45, 0.36), Color(0.95, 0.46, 0.12), Color(0.16, 0.16, 0.2), BLACK, TAN, Color(0.95, 0.46, 0.12))
	return {}


static func _stranger(who: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = who.hash()
	return Humanoid.street_outfit(rng.randi() % 12, rng)


## 0 = keeps their hands down, 1 = talks with everything.
static func energy(who: String) -> float:
	return float({"Aai": 0.75, "Tanvi": 0.8, "Juhi": 0.9, "Pinto": 1.0, "Raju": 0.95, "Bhau": 0.6, "Pandu-kaka": 0.6, "Mehta-sir": 1.0, "Rhea": 0.9,
		"Adi": 0.65, "Havaldar Shinde": 0.45, "Salim-chacha": 0.5, "Old Lady": 0.3, "Official": 0.35}.get(who, 0.6))


## The pose they fall back to while others talk (an Acting.POSES name).
static func rest_pose(who: String) -> String:
	return str({"Aai": "hips", "Raju": "", "Pinto": "clasp", "Bhau": "cross", "Havaldar Shinde": "back", "Constable": "hips", "Mehta-sir": "hips",
		"Salim-chacha": "back", "Uncle": "back", "Jeweller": "clasp", "Official": "clasp", "Casting guy": "cross", "Watchman": "back"}.get(who, ""))
