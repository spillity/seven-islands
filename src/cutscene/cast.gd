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
	o["detail"] = "full"
	if o.get("bun", false) and not o.has("hair_style"):
		o["hair_style"] = "short"      # pinned up: no loose hair under the bun
	_outfits[who] = o
	return o


static func create(who: String) -> Humanoid:
	var h := Humanoid.create(0, Humanoid.adi_outfit() if who == "Adi" else outfit(who))
	h.name = "Actor_" + who.validate_node_name()
	return h


static func _o(skin: Color, top: Color, bottom: Color, opts: Dictionary, hair := Color(0.08, 0.07, 0.07), shoes := Color(0.2, 0.15, 0.1), accent := BLACK) -> Dictionary:
	var o := Humanoid.outfit(skin, top, bottom, opts)
	o["cols"][3] = hair
	o["cols"][4] = shoes
	o["cols"][5] = accent
	return o


static func _dress(who: String) -> Dictionary:
	match who:
		"Juhi":
			return Humanoid.friend_outfit()
		"Pinto":        # shiny blue blazer, black shirt look, slick hair, moustache
			return _o(S1, Color(0.16, 0.26, 0.66), BLACK, {"sleeves": "long", "face": "face_mo", "beard": 0.55, "scarf": false,
				"hair_volume": 0.02, "idle": "idle", "body": "male_thin"}, Color(0.05, 0.04, 0.04), Color(0.5, 0.34, 0.14))
		"Raju":         # KhataKhat recovery agent: red riding jacket, black jeans, stubble
			return _o(S2, Color(0.74, 0.12, 0.12), Color(0.16, 0.17, 0.22), {"sleeves": "long", "bottom_tile": "denim", "beard": 0.9,
				"body": "male_strong", "hair_volume": 0.016})
		"Havaldar Shinde", "Constable":   # khaki uniform and cap
			return _o(S2 if who == "Constable" else S1, Color(0.66, 0.54, 0.34), Color(0.62, 0.50, 0.32), {"cap": true, "face": "face_mo",
				"body": "male_heavy" if who == "Havaldar Shinde" else "male", "beard": 0.35}, Color(0.12, 0.11, 0.1), Color(0.28, 0.16, 0.08), Color(0.52, 0.40, 0.24))
		"Rhea":         # influencer: pale pink top, white trousers, sunglasses hair
			return _o(S3, Color(0.93, 0.70, 0.76), Color(0.93, 0.92, 0.90), {"face": "face_f", "braid": false, "lip": 0.75}, Color(0.26, 0.15, 0.09), Color(0.95, 0.95, 0.93))
		"Salim-chacha": # old taxi driver: white kurta, grey beard, skull cap
			return _o(S2, Color(0.92, 0.91, 0.87), Color(0.86, 0.84, 0.78), {"body": "male_old", "kurta": true, "hem": 0.5, "cap": false, "beard": 1.0,
				"idle": "idle_back"}, Color(0.80, 0.79, 0.76))
		"Mehta-sir":    # film director: black tee, scarf, cargo trousers, cap
			return _o(S3, BLACK, Color(0.44, 0.38, 0.28), {"scarf": true, "cap": true, "beard": 0.8, "body": "male_heavy"}, Color(0.35, 0.34, 0.33), Color(0.2, 0.14, 0.1), Color(0.62, 0.16, 0.14))
		"Uncle":        # Joshi-kaka: vest and checked lungi
			return _o(S1, Color(0.93, 0.92, 0.88), Color(0.36, 0.44, 0.62), {"body": "male_old", "sleeves": "none", "bottom_tile": "plaid", "kurta": true, "hem": 0.12,
				"hair_style": "none"}, GREY_HAIR)
		"Casting guy":  # tired man, printed shirt, lanyard energy
			return _o(S3, Color(0.86, 0.60, 0.30), Color(0.30, 0.30, 0.34), {"top_tile": "plaid", "beard": 0.7, "body": "male_heavy"})
		"Builder's boy", "Builder's son":  # shiny shirt
			return _o(S3, Color(0.52, 0.22, 0.58), Color(0.90, 0.88, 0.84), {"body": "male_thin", "sleeves": "long", "beard": 0.2, "hair_volume": 0.024}, BLACK, Color(0.95, 0.95, 0.93))
		"Jeweller":
			return _o(S3, Color(0.95, 0.93, 0.86), Color(0.95, 0.93, 0.86), {"body": "male_heavy", "kurta": true, "hem": 0.5, "face": "face_mo"}, Color(0.3, 0.3, 0.3))
		"Ramesh":
			return _o(S2, Color(0.30, 0.44, 0.34), Color(0.30, 0.28, 0.26), {"body": "male_thin", "beard": 0.25})
		"Peon":
			return _o(S2, Color(0.60, 0.68, 0.78), Color(0.24, 0.26, 0.34), {"body": "male_old", "face": "face_mo"}, GREY_HAIR)
		"Spot boy":
			return _o(S4, Color(0.24, 0.52, 0.64), Color(0.32, 0.36, 0.48), {"body": "male_thin", "bottom_tile": "denim"})
		"Banker":
			return _o(S3, Color(0.88, 0.90, 0.94), Color(0.20, 0.21, 0.28), {"body": "female", "face": "face_f", "sleeves": "long", "bun": true, "tote": true}, BLACK, BLACK)
		"Foreigner Aunty":
			return _o(Color(0.92, 0.74, 0.66), Color(0.50, 0.72, 0.70), Color(0.86, 0.80, 0.68), {"body": "female_heavy", "face": "face_f", "tote": true, "hair_style": "short"},
				Color(0.80, 0.70, 0.50), Color(0.6, 0.45, 0.3), Color(0.75, 0.45, 0.25))
		"Old Lady":
			return _o(S1, Color(0.44, 0.52, 0.40), Color(0.44, 0.52, 0.40), {"body": "female_old", "face": "face_f", "kurta": true, "hem": 0.1, "sash": true, "bun": true}, GREY_HAIR)
		"Auntie":
			return _o(S1, Color(0.16, 0.46, 0.44), Color(0.16, 0.46, 0.44), {"body": "female_heavy", "face": "face_f", "kurta": true, "hem": 0.1, "sash": true, "bun": true})
		"Fruitwala":
			return _o(S4, Color(0.72, 0.36, 0.42), Color(0.34, 0.30, 0.44), {"body": "female", "face": "face_f", "kurta": true, "hem": 0.12, "bun": true})
		"Watchman":
			return _o(S2, Color(0.34, 0.42, 0.56), Color(0.24, 0.26, 0.34), {"body": "male_old", "cap": true, "face": "face_mo"}, GREY_HAIR, BLACK, Color(0.24, 0.30, 0.44))
		"Official":
			return _o(S3, Color(0.86, 0.88, 0.88), Color(0.36, 0.33, 0.30), {"body": "male_heavy", "face": "face_mo"})
		"Rider":
			return _o(S2, Color(0.95, 0.46, 0.12), Color(0.16, 0.16, 0.2), {"backpack": true, "beard": 0.5}, BLACK, BLACK, Color(0.95, 0.46, 0.12))
		"Tourist girl":
			return _o(S3, Color(0.96, 0.78, 0.30), Color(0.30, 0.42, 0.62), {"body": "female", "face": "face_f", "bottom_tile": "denim", "tote": true, "lip": 0.6})
		"Red File Man":     # Pinto's clerk: nervous, buttoned up, a red file under his arm
			return _o(S3, Color(0.90, 0.88, 0.76), Color(0.33, 0.28, 0.24), {"body": "male_thin", "sleeves": "long", "face": "face_mo", "hair_volume": 0.012})
		"Runaway Bride":    # red wedding outfit, gold sash
			return _o(S3, Color(0.78, 0.07, 0.12), Color(0.78, 0.07, 0.12), {"body": "female", "face": "face_f", "kurta": true, "hem": 0.1, "sash": true, "bun": true, "lip": 0.9},
				BLACK, Color(0.9, 0.7, 0.2), Color(0.98, 0.76, 0.22))
		"Doorman":          # the hotel's white coat, red band and cap
			return _o(S2, Color(0.94, 0.93, 0.89), Color(0.94, 0.93, 0.89), {"body": "male_heavy", "sleeves": "long", "kurta": true, "hem": 0.42, "sash": true, "cap": true, "face": "face_mo", "beard": 0.9},
				Color(0.2, 0.18, 0.17), BLACK, Color(0.66, 0.08, 0.10))
		"Kit Man":          # the visitors' kit man: team green tracksuit
			return _o(S3, Color(0.09, 0.36, 0.25), Color(0.10, 0.12, 0.14), {"body": "male_heavy", "sleeves": "long", "cap": true, "beard": 0.5}, BLACK, Color(0.92, 0.92, 0.9), Color(0.09, 0.36, 0.25))
		"Dhobi-mama":       # runs the open-air laundry: vest, lungi, forearms
			return _o(S4, Color(0.92, 0.92, 0.90), Color(0.22, 0.40, 0.58), {"body": "male_strong", "sleeves": "none", "bottom_tile": "plaid", "kurta": true, "hem": 0.12, "face": "face_mo"}, GREY_HAIR)
		"Captain":          # the visitors' captain, dressed as a wedding band
			return _o(S3, Color(0.72, 0.09, 0.11), Color(0.93, 0.92, 0.88), {"body": "male_strong", "sleeves": "long", "kurta": true, "hem": 0.55, "sash": true, "beard": 0.8}, BLACK, BLACK, Color(0.98, 0.76, 0.20))
		"Team Manager":     # the same, one size too small, with the hat
			return _o(S1, Color(0.72, 0.09, 0.11), Color(0.93, 0.92, 0.88), {"body": "male_heavy", "sleeves": "long", "kurta": true, "hem": 0.55, "sash": true, "cap": true, "face": "face_mo"}, GREY_HAIR, BLACK, Color(0.98, 0.76, 0.20))
		"Aai":          # Adi's mum: maroon saree, hair pinned up and going grey
			var o := Humanoid.giver_outfit_base("Aai")
			o["body"] = "female_heavy"
			o["cols"][3] = Color(0.30, 0.28, 0.27)
			return o
	return Humanoid.giver_outfit_base(who)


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
