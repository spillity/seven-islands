class_name Wardrobe
extends RefCounted
## What people on the street wear, and who is out where and when.
##
## An outfit is colours, sleeve and leg length, a list of things worn over the
## body (GARMENTS), and the walks that go with it. The crowd draws one mesh per
## body that holds every garment; the shader hides what an outfit leaves out,
## so a street of sarees, uniforms and lungis is still one draw per body.
## Humanoid (the people near Adi) gets the same outfits as separate meshes.

const MAX := 8          ## outfits a body can have: three bits in the shader
const SHADES := 8       ## colours per outfit and slot

enum Tint { NONE, TOP, BOTTOM, FOREARM, SLEEVE, SHIN, ACCENT, SKIN }
enum Arms { BARE, SHORT, LONG, COAT }

# cloth colours, faded by sun and washing; nothing near a skin tone, which
# reads as bare in the evening light
const WHITES := [Color(0.92, 0.91, 0.86), Color(0.88, 0.87, 0.80), Color(0.84, 0.85, 0.84), Color(0.93, 0.89, 0.80)]
const OFFICE := [Color(0.90, 0.90, 0.88), Color(0.66, 0.74, 0.86), Color(0.78, 0.82, 0.88), Color(0.86, 0.82, 0.66),
	Color(0.58, 0.66, 0.78), Color(0.80, 0.70, 0.74), Color(0.70, 0.78, 0.72), Color(0.90, 0.86, 0.76)]
const SHIRTS := [Color(0.56, 0.62, 0.70), Color(0.36, 0.52, 0.58), Color(0.44, 0.54, 0.46), Color(0.78, 0.68, 0.48),
	Color(0.62, 0.34, 0.30), Color(0.42, 0.46, 0.58), Color(0.72, 0.70, 0.62), Color(0.60, 0.40, 0.44)]
const TEES := [Color(0.18, 0.19, 0.22), Color(0.86, 0.84, 0.78), Color(0.62, 0.28, 0.25), Color(0.30, 0.42, 0.54), Color(0.80, 0.64, 0.30), Color(0.30, 0.44, 0.36), Color(0.48, 0.48, 0.50), Color(0.48, 0.30, 0.40)]
const TROUSERS := [Color(0.22, 0.23, 0.27), Color(0.30, 0.30, 0.31), Color(0.46, 0.44, 0.40), Color(0.27, 0.30, 0.37), Color(0.17, 0.17, 0.19), Color(0.40, 0.42, 0.44)]
const JEANS := [Color(0.24, 0.32, 0.46), Color(0.34, 0.42, 0.54), Color(0.16, 0.18, 0.26), Color(0.20, 0.20, 0.22), Color(0.44, 0.50, 0.58)]
const SAREES := [Color(0.62, 0.20, 0.24), Color(0.76, 0.52, 0.20), Color(0.22, 0.40, 0.34), Color(0.46, 0.24, 0.38), Color(0.80, 0.66, 0.34), Color(0.28, 0.38, 0.54), Color(0.72, 0.44, 0.48), Color(0.44, 0.50, 0.32)]
const SUITS := [Color(0.74, 0.44, 0.46), Color(0.34, 0.50, 0.54), Color(0.82, 0.72, 0.48), Color(0.56, 0.60, 0.44), Color(0.46, 0.36, 0.50), Color(0.84, 0.50, 0.26), Color(0.86, 0.82, 0.74), Color(0.34, 0.40, 0.54)]
const BLOUSES := [Color(0.26, 0.38, 0.32), Color(0.50, 0.20, 0.24), Color(0.76, 0.62, 0.32), Color(0.26, 0.28, 0.38), Color(0.42, 0.22, 0.32), Color(0.72, 0.36, 0.18)]
const LUNGIS := [Color(0.28, 0.36, 0.54), Color(0.80, 0.78, 0.70), Color(0.44, 0.24, 0.26), Color(0.26, 0.42, 0.36), Color(0.52, 0.46, 0.38)]
const VESTS := [Color(0.86, 0.84, 0.76), Color(0.78, 0.76, 0.70), Color(0.58, 0.62, 0.66), Color(0.50, 0.58, 0.52)]
const TOWELS := [Color(0.74, 0.20, 0.16), Color(0.84, 0.52, 0.14), Color(0.80, 0.76, 0.64), Color(0.24, 0.40, 0.54)]
const BAGS := [Color(0.14, 0.15, 0.18), Color(0.18, 0.26, 0.42), Color(0.40, 0.18, 0.16), Color(0.32, 0.34, 0.30), Color(0.52, 0.36, 0.20)]
const BLACKS := [Color(0.09, 0.09, 0.10), Color(0.12, 0.11, 0.13)]
const KHAKI := [Color(0.60, 0.52, 0.36)]
const NAVY := [Color(0.15, 0.19, 0.32)]

## Body -> outfits. `where` weighs it by area (areas.json id) or kind of area
## (KIND), "" for anywhere else; `hours` multiplies by time of day.
const OUTFITS := {
	"male": [
		{"id": "clerk", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.LONG, "wear": ["lanyard", "backpack"],
			"walks": {"office": 4, "rush": 3, "phone": 1, "call": 1}, "where": {"business": 9, "homes": 2, "bazaar": 1.5, "works": 1.5, "": 2},
			"hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "local", "top": SHIRTS, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.SHORT, "wear": [],
			"walks": {"easy": 4, "pockets": 2, "shopping": 2, "one_pocket": 2, "swagger": 1}, "where": {"business": 3, "stroll": 3, "": 6}},
		{"id": "student", "top": TEES, "bottom": JEANS, "accent": BAGS, "arms": Arms.SHORT, "wear": ["backpack"],
			"walks": {"easy": 3, "phone": 3, "one_pocket": 2}, "where": {"churchgate": 5, "fort": 3, "marine_drive": 4, "dadar": 3, "visitors": 3, "": 1.5},
			"hours": {"22-7": 0.3}},
		{"id": "lawyer", "top": WHITES, "bottom": TROUSERS, "accent": BLACKS, "arms": Arms.COAT, "wear": ["coat"],
			"walks": {"office": 3, "rush": 2, "call": 1}, "where": {"fort": 2.0, "churchgate": 1.6, "": 0}, "hours": {"9-19": 1.5, "20-8": 0.0}},
		{"id": "guard", "top": KHAKI, "bottom": NAVY, "accent": NAVY, "arms": Arms.SHORT, "wear": ["cap"],
			"walks": {"easy": 1}, "where": {"business": 0.6, "malabar_hill": 1.5, "cuffe_parade": 1.2, "breach_candy": 1.0, "": 0.15}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": [],
			"walks": {"jog": 1}, "where": {"stroll": 3.0, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES, "arms": Arms.LONG, "wear": ["kurta", "skullcap"],
			"walks": {"easy": 3, "shopping": 1, "one_pocket": 1}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.4}},
		{"id": "visitor", "top": TEES, "bottom": KHAKI, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["backpack", "cap"],
			"walks": {"easy": 3, "phone": 3}, "where": {"visitors": 4, "fort": 1, "marine_drive": 1, "": 0}, "hours": {"21-9": 0.2}},
	],
	"male_heavy": [
		{"id": "uncle", "top": SHIRTS, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.SHORT, "wear": [],
			"walks": {"heavy": 3, "heavy_back": 3, "shopping": 2, "heavy_hot": 1}, "where": {"": 5}},
		{"id": "manager", "top": OFFICE, "bottom": TROUSERS, "accent": BLACKS, "arms": Arms.LONG, "wear": ["lanyard"],
			"walks": {"heavy": 2, "call": 3, "phone": 2}, "where": {"business": 7, "": 1}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "trader", "top": WHITES, "bottom": WHITES, "accent": BAGS, "arms": Arms.LONG, "wear": ["kurta"],
			"walks": {"heavy": 3, "call": 2, "heavy_back": 2}, "where": {"bazaar": 5, "homes": 1.5, "": 0.8}},
		{"id": "shopkeeper", "top": VESTS, "bottom": LUNGIS, "accent": TOWELS, "arms": Arms.BARE, "bare_legs": true, "wear": ["lungi", "towel"],
			"walks": {"heavy_hot": 2, "heavy": 1}, "where": {"bazaar": 2.5, "homes": 2, "works": 2, "village": 4, "business": 0.2, "stroll": 0, "": 0.6}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES, "arms": Arms.LONG, "wear": ["kurta", "skullcap"],
			"walks": {"heavy": 2, "heavy_back": 1, "shopping": 1}, "where": {"bhendi_bazaar": 8, "byculla": 1.5, "": 0.3}},
		{"id": "walker", "top": TEES, "bottom": BLACKS, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": [],
			"walks": {"heavy_hot": 2, "heavy": 2}, "where": {"stroll": 4, "homes": 0.5, "": 0.2}, "hours": {"5-9": 2.0}},
	],
	"male_thin": [
		{"id": "student", "top": TEES, "bottom": JEANS, "accent": BAGS, "arms": Arms.SHORT, "wear": ["backpack"],
			"walks": {"straps": 3, "bouncy": 2, "phone": 3, "slouch": 2}, "where": {"business": 3, "visitors": 5, "stroll": 5, "churchgate": 6, "dadar": 4, "": 3}},
		{"id": "porter", "top": VESTS, "bottom": LUNGIS, "accent": TOWELS, "arms": Arms.BARE, "bare_legs": true, "wear": ["lungi", "towel"],
			"walks": {"sackload": 6, "slouch": 1}, "where": {"kalbadevi": 7, "bhendi_bazaar": 6, "bazaar": 4, "works": 2, "byculla": 3, "village": 3, "stroll": 0, "": 0.7},
			"hours": {"6-12": 1.5, "21-5": 0.2}},
		{"id": "tiffin", "top": WHITES, "bottom": WHITES, "accent": WHITES, "arms": Arms.SHORT, "wear": ["kurta", "topi"],
			"walks": {"crate": 5, "rush": 1}, "where": {"business": 2, "churchgate": 3, "lower_parel": 2.5, "homes": 0.8, "stroll": 0, "": 0.4},
			"hours": {"10-13": 4.0, "15-19": 1.0, "20-9": 0.0}},
		{"id": "schoolboy", "top": WHITES, "bottom": NAVY, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["backpack", "tie"], "size": 0.74,
			"walks": {"bouncy": 3, "straps": 3}, "where": {"homes": 3, "bazaar": 1.5, "works": 1, "stroll": 1, "": 1.0}, "hours": {"7-9": 3.0, "13-19": 1.5, "20-6": 0.0}},
		{"id": "labourer", "top": SHIRTS, "bottom": TROUSERS, "accent": TOWELS, "arms": Arms.LONG, "wear": ["towel"],
			"walks": {"headload": 2, "slouch": 2, "rush": 1}, "where": {"works": 6, "bazaar": 4, "homes": 2, "business": 1, "stroll": 0.3, "": 2}},
		{"id": "junior", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.LONG, "wear": ["lanyard", "backpack"],
			"walks": {"rush": 4, "phone": 2, "call": 2, "straps": 2}, "where": {"business": 7, "": 1.5}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": [],
			"walks": {"jog": 1}, "where": {"stroll": 4, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
		{"id": "lad", "top": SHIRTS, "bottom": JEANS, "accent": TOWELS, "arms": Arms.SHORT, "wear": [],
			"walks": {"bouncy": 2, "pockets": 2, "slouch": 2, "phone": 2}, "where": {"": 4}},
	],
	"male_old": [
		{"id": "topi", "top": WHITES, "bottom": WHITES, "accent": WHITES, "arms": Arms.LONG, "wear": ["kurta", "topi"],
			"walks": {"old_stick": 3, "old_back": 2, "old_walk": 2}, "where": {"girgaon": 5, "homes": 4, "bazaar": 3, "dadar": 4, "": 1.5}},
		{"id": "dhoti", "top": WHITES, "bottom": WHITES, "accent": TOWELS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["lungi", "towel"],
			"walks": {"old_shuffle": 2, "old_stick": 2, "old_walk": 1}, "where": {"village": 5, "bazaar": 3, "homes": 2, "works": 2, "business": 0.3, "stroll": 0.3, "": 1}},
		{"id": "pensioner", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.SHORT, "wear": [],
			"walks": {"old_back": 4, "old_walk": 3, "old_stick": 1}, "where": {"": 5}},
		{"id": "walker", "top": TEES, "bottom": TROUSERS, "accent": NAVY, "arms": Arms.SHORT, "wear": ["cap"],
			"walks": {"old_back": 2, "old_walk": 3}, "where": {"stroll": 6, "homes": 1, "": 0.3}, "hours": {"5-9": 2.0}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES, "arms": Arms.LONG, "wear": ["kurta", "skullcap"],
			"walks": {"old_back": 2, "old_stick": 2, "old_walk": 2}, "where": {"bhendi_bazaar": 9, "byculla": 2, "": 0.3}},
	],
	"female": [
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": SAREES, "arms": Arms.SHORT, "wear": ["kurta", "dupatta", "braid"],
			"walks": {"w_easy": 4, "w_bag": 3, "w_phone": 1}, "where": {"business": 3, "": 6}},
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS, "arms": Arms.SHORT, "wear": ["long", "pallu", "bun"],
			"walks": {"saree": 5, "w_bag": 2}, "where": {"business": 1.5, "visitors": 1.5, "bazaar": 6, "homes": 5, "": 4}},
		{"id": "office", "top": SUITS, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.LONG, "wear": ["kurta", "lanyard", "tote", "bun"],
			"walks": {"w_brisk": 5, "call": 2, "w_phone": 1}, "where": {"business": 8, "": 1.2}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "college", "top": TEES, "bottom": JEANS, "accent": BAGS, "arms": Arms.SHORT, "wear": ["backpack", "braid"],
			"walks": {"w_phone": 3, "w_easy": 3, "w_brisk": 1}, "where": {"visitors": 6, "churchgate": 6, "marine_drive": 6, "dadar": 3, "business": 3, "stroll": 3, "": 1.5}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS, "arms": Arms.LONG, "wear": ["long", "scarf"],
			"walks": {"w_easy": 3, "w_bag": 2}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.35}},
		{"id": "schoolgirl", "top": WHITES, "bottom": NAVY, "accent": BAGS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["frock", "backpack", "tie", "braid"], "size": 0.78,
			"walks": {"w_easy": 1, "w_brisk": 2}, "where": {"homes": 3, "bazaar": 1.5, "stroll": 1, "": 1.0}, "hours": {"7-9": 3.0, "13-19": 1.5, "20-6": 0.0}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS, "arms": Arms.SHORT, "wear": ["braid"],
			"walks": {"jog": 1}, "where": {"stroll": 3, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
	],
	"female_heavy": [
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS, "arms": Arms.SHORT, "wear": ["long", "pallu", "bun"],
			"walks": {"saree": 3, "w_bag": 4, "heavy": 1}, "where": {"business": 2, "": 6}},
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": SAREES, "arms": Arms.SHORT, "wear": ["kurta", "dupatta", "bun"],
			"walks": {"w_bag": 3, "heavy": 2, "heavy_hot": 1}, "where": {"stroll": 5, "business": 3, "": 4}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS, "arms": Arms.LONG, "wear": ["long", "scarf"],
			"walks": {"w_bag": 3, "heavy": 1}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.35}},
		{"id": "fisherwoman", "top": BLOUSES, "bottom": SAREES, "accent": TOWELS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["lungi", "pallu", "bun"],
			"walks": {"saree_load": 5, "saree": 1}, "where": {"village": 12, "colaba": 2.5, "worli_edge": 2, "bazaar": 0.8, "": 0.2}, "hours": {"4-11": 1.6, "21-3": 0.1}},
		{"id": "office", "top": SUITS, "bottom": TROUSERS, "accent": BAGS, "arms": Arms.LONG, "wear": ["kurta", "lanyard", "tote", "bun"],
			"walks": {"heavy": 2, "w_bag": 1}, "where": {"business": 6, "": 0.8}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
	],
	"female_old": [
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS, "arms": Arms.SHORT, "wear": ["long", "pallu", "bun"],
			"walks": {"saree": 3, "old_w_waddle": 3, "w_bag": 2}, "where": {"": 6}},
		{"id": "pale_saree", "top": WHITES, "bottom": WHITES, "accent": BAGS, "arms": Arms.SHORT, "wear": ["long", "pallu", "bun"],
			"walks": {"old_walk": 3, "old_w_waddle": 2}, "where": {"girgaon": 3, "": 1.5}},
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": WHITES, "arms": Arms.LONG, "wear": ["kurta", "dupatta", "bun"],
			"walks": {"old_walk": 3, "w_bag": 2}, "where": {"stroll": 5, "": 2}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS, "arms": Arms.LONG, "wear": ["long", "scarf"],
			"walks": {"old_walk": 2, "w_bag": 2}, "where": {"bhendi_bazaar": 8, "byculla": 1.5, "": 0.3}},
		{"id": "vendor", "top": BLOUSES, "bottom": SAREES, "accent": TOWELS, "arms": Arms.SHORT, "bare_legs": true, "wear": ["lungi", "pallu", "bun"],
			"walks": {"saree_load": 5}, "where": {"village": 8, "bazaar": 3, "dadar": 3, "homes": 1.5, "works": 1, "stroll": 0.2, "": 0.4}},
	],
}

## Kind of area, for `where`.
const KIND := {
	"fort": "business", "ballard": "business", "churchgate": "business", "nariman_point": "business",
	"lower_parel": "business", "prabhadevi": "business", "kalbadevi": "bazaar", "bhendi_bazaar": "bazaar", "dadar": "bazaar",
	"girgaon": "homes", "tardeo": "homes", "byculla": "homes", "worli_edge": "homes", "worli_blocks": "homes", "mahalaxmi": "works",
	"colaba": "visitors", "causeway": "visitors",
	"marine_drive": "stroll", "breach_candy": "stroll", "malabar_hill": "stroll", "cuffe_parade": "stroll", "worli_seaface": "stroll",
	"worli_village": "village",
}

## How full the footpaths are, 1 = a market street at its busiest.
const BUSY := {
	"kalbadevi": 1.0, "bhendi_bazaar": 1.0, "dadar": 1.0, "causeway": 0.95, "churchgate": 0.85, "girgaon": 0.85, "fort": 0.8,
	"marine_drive": 0.6, "lower_parel": 0.75, "byculla": 0.75, "colaba": 0.65, "worli_seaface": 0.65, "worli_village": 0.65, "tardeo": 0.6,
	"mahalaxmi": 0.55, "nariman_point": 0.55, "prabhadevi": 0.55, "worli_blocks": 0.5, "worli_edge": 0.45, "cuffe_parade": 0.4,
	"breach_candy": 0.4, "ballard": 0.35, "malabar_hill": 0.25,
}

## Skirts and drapes over the legs: hem height in metres, tint.
const SKIRTS := {"long": [0.12, Tint.BOTTOM], "kurta": [0.50, Tint.TOP], "lungi": [0.30, Tint.BOTTOM], "frock": [0.48, Tint.BOTTOM]}
## Cloth laid over the body: tint, metres off it.
const DRAPES := {"pallu": [Tint.BOTTOM, 0.022], "dupatta": [Tint.ACCENT, 0.026], "towel": [Tint.ACCENT, 0.024], "coat": [Tint.ACCENT, 0.022],
	"scarf": [Tint.ACCENT, 0.032], "skullcap": [Tint.ACCENT, 0.024], "tie": [Tint.BOTTOM, 0.018],
	"lanyard": [Tint.NONE, 0.018]}
## Things built of simple solids: tint.
const SOLIDS := {"backpack": Tint.ACCENT, "tote": Tint.ACCENT, "cap": Tint.ACCENT, "topi": Tint.ACCENT,
	"bun": Tint.NONE, "braid": Tint.NONE}


static func of(body: String) -> Array:
	return OUTFITS.get(body, OUTFITS["male"])


## How likely an outfit is in an area at an hour.
static func weight(o: Dictionary, area: String, hour: float) -> float:
	var w: Dictionary = o.where
	var n: float = w.get(area, w.get(KIND.get(area, ""), w.get("", 1.0)))
	for span: String in o.get("hours", {}):
		var ab := span.split_floats("-")
		var inside := hour >= ab[0] and hour < ab[1] if ab[0] < ab[1] else hour >= ab[0] or hour < ab[1]
		if inside:
			n *= float(o.hours[span])
	return n


## Share of the crowd that is out in an area at an hour.
static func busy(area: String, hour: float) -> float:
	var day := 1.0
	if hour < 6.0:
		day = 0.12
	elif hour < 9.0:
		day = lerpf(0.4, 1.0, (hour - 6.0) / 3.0)
	elif hour > 21.0:
		day = lerpf(1.0, 0.25, (hour - 21.0) / 3.0)
	return float(BUSY.get(area, 0.7)) * day


static func pick(body: String, area: String, hour: float, rng: RandomNumberGenerator) -> int:
	var list := of(body)
	var total := 0.0
	for o: Dictionary in list:
		total += weight(o, area, hour)
	var roll := rng.randf() * total
	for i in list.size():
		roll -= weight(list[i], area, hour)
		if roll <= 0.0:
			return i
	return 0


static func pick_walk(o: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k: String in o.walks:
		total += float(o.walks[k])
	var roll := rng.randf() * total
	for k: String in o.walks:
		roll -= float(o.walks[k])
		if roll <= 0.0:
			return k
	return o.walks.keys()[0]


## Which outfits of a body wear a garment, one bit each.
static func mask(body: String, garment: String) -> int:
	var m := 0
	var list := of(body)
	for i in list.size():
		if garment in list[i].wear:
			m |= 1 << i
	return m


## SHADES colours per outfit in a row, for the crowd shader.
static func shades(body: String, slot: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	var list := of(body)
	for i in MAX:
		var cols: Array = list[i][slot] if i < list.size() else WHITES
		for k in SHADES:
			var c: Color = cols[k % cols.size()]
			out.append(Vector3(c.r, c.g, c.b))
	return out


static func modes(body: String, slot: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var list := of(body)
	for i in MAX:
		out.append(int(list[i].get(slot, 0)) if i < list.size() else 0)
	return out


# ------------------------------------------------------------------ cloth over the body

## Signed distance inside a piece of cloth (> 0 = covered), metres-ish.
## Rest pose, facing -Z; -X is the person's left.
static func _inside(g: String, p: Vector3, hd: Array, eye_y: float) -> float:
	var hips: Vector3 = hd[1]
	var chest: Vector3 = hd[3]
	var neck: Vector3 = hd[4]
	var top: float = hd[11].y                          # shoulder joint
	var mid_z: float = (chest.z + hd[11].z) * 0.5
	var front := p.z < mid_z
	match g:
		"pallu":
			# from the right hip across the front, over the left shoulder, down the back
			var t := (p.y - hips.y) / (top - hips.y)
			if front:
				var right := lerpf(0.24, -0.035, clampf(t, 0.0, 1.1))
				var left := lerpf(-0.06, -0.22, smoothstep(0.05, 0.75, t))
				return minf(minf(right - p.x, p.x - left), neck.y + 0.0 - p.y)
			return minf(minf(-0.02 - p.x, p.x + 0.21), neck.y - p.y)
		"dupatta":
			if front:
				var u := chest.y - 0.09 + 8.0 * p.x * p.x
				return minf(0.055 - absf(p.y - u) / (1.0 + 4.0 * absf(p.x)), 0.17 - absf(p.x))
			return minf(0.045 - absf(absf(p.x) - 0.10), neck.y - p.y)
		"towel":
			var low := hips.y + 0.22 if front else hips.y + 0.12
			return minf(0.05 - absf(p.x + 0.105), p.y - low)
		"coat":
			if front:
				var open := 0.10 * clampf((p.y - hips.y - 0.10) / (neck.y - hips.y - 0.10), 0.0, 1.0)
				return minf(absf(p.x) - open, neck.y - 0.01 - p.y)
			return neck.y + 0.02 - p.y
		"tie":
			return minf(0.024 - absf(p.x), minf(p.y - chest.y + 0.12, neck.y - 0.02 - p.y)) if front else -1.0
		"lanyard":
			if not front:
				return -1.0
			var card := minf(0.028 - absf(p.x), 0.04 - absf(p.y - chest.y + 0.13))
			return maxf(card, minf(0.006 - absf(absf(p.x) - (p.y - chest.y + 0.09) * 0.33), minf(p.y - chest.y + 0.10, neck.y - p.y)))
		"scarf":
			if p.y < top - 0.10:
				return -0.1
			# everything but an oval for the face
			var fx := p.x / 0.062
			var fy := (p.y - eye_y + 0.025) / 0.085
			var face := (sqrt(fx * fx + fy * fy) - 1.0) * 0.06
			return minf(face if p.z < hd[5].z - 0.02 else 1.0, p.y - (top - 0.10))
		"skullcap":
			return p.y - (eye_y + 0.062 + (0.02 if p.z < hd[5].z else 0.0))
	return -1.0


const _TORSO := [1, 2, 3, 6, 10]

## Triangles of a piece of cloth: the body's own surface, cut to shape and
## lifted off it. [[position, normal, {bone: weight}], ...], clockwise fronts.
static func drape(body: String, level: String, g: String, splits: int) -> Array:
	var part: Dictionary = PeopleMesh.data(body, level).parts.body
	var hd: Array = PeopleMesh.heads(body)
	var eye: Dictionary = PeopleMesh.data(body, level).parts.eye_l
	var eye_y: float = eye.verts.reduce(func(a: float, v: Array) -> float: return a + v[1], 0.0) / eye.verts.size()
	var lift: float = DRAPES[g][1] + 0.011
	var bones := [4, 5, 3, 6, 7, 10, 11] if g == "scarf" else ([5] if g == "skullcap" else _TORSO + [4, 7, 11])
	var smooth: Array = part.get("smooth", [])
	var vs := []
	for i in part.verts.size():
		var p := Vector3(part.verts[i][0], part.verts[i][1], part.verts[i][2])
		var n := Vector3(part.normals[i][0], part.normals[i][1], part.normals[i][2])
		var bw := {}
		for j in part.bones[i].size():
			if float(part.weights[i][j]) > 0.0:
				bw[int(part.bones[i][j])] = float(part.weights[i][j])
		if not smooth.is_empty() and g != "scarf" and g != "skullcap":
			var q := p.lerp(Vector3(smooth[i][0], smooth[i][1], smooth[i][2]), 0.7)
			var sink := (q - p).dot(n)
			p = q + n * (-0.014 - sink) if sink < -0.014 else q
		vs.append([p, n, bw, int(part.bones[i][0]) in bones])
	var out := []
	for tri: Array in part.tris:
		if not (vs[tri[0]][3] and vs[tri[1]][3] and vs[tri[2]][3]):
			continue
		_split([vs[tri[0]], vs[tri[2]], vs[tri[1]]], splits, func(t: Array) -> void: _clip(t, g, hd, eye_y, lift, out))
	return out


## How finely the body's triangles are cut first: small things and the plain
## far body need it, a big drape on the fuller body does not.
static func splits(g: String, level: String) -> int:
	return 1 if level == "_crowd" or g in ["lanyard", "tie"] else 0


static func _split(t: Array, n: int, done: Callable) -> void:
	if n == 0:
		done.call(t)
		return
	var a := _mid(t[0], t[1], 0.5)
	var b := _mid(t[1], t[2], 0.5)
	var c := _mid(t[2], t[0], 0.5)
	for s: Array in [[t[0], a, c], [a, t[1], b], [c, b, t[2]], [a, b, c]]:
		_split(s, n - 1, done)


static func _mid(a: Array, b: Array, t: float) -> Array:
	return PeopleMesh._mix([a[0], a[1], a[2], 0.0], [b[0], b[1], b[2], 0.0], t)


static func _clip(t: Array, g: String, hd: Array, eye_y: float, lift: float, out: Array) -> void:
	var d := t.map(func(v: Array) -> float: return _inside(g, v[0], hd, eye_y))
	if d.max() <= 0.0:
		return
	var poly := []
	for i in 3:
		var j := (i + 1) % 3
		if d[i] > 0.0:
			poly.append(t[i])
		if (d[i] > 0.0) != (d[j] > 0.0):
			poly.append(_mid(t[i], t[j], d[i] / (d[i] - d[j])))
	for i in range(1, poly.size() - 1):
		for v: Array in [poly[0], poly[i], poly[i + 1]]:
			out.append([v[0] + v[1] * lift, v[1], v[2]])


# ------------------------------------------------------------------ solid things

## Slot 5 is the accent colour, 3 hair, 1 a pale card.
static func solid(bb: BodyBuilder, g: String, hd: Array[Vector3]) -> void:
	var o := {"cap": false, "bun": false, "braid": false, "scarf": false, "sash": false, "backpack": false, "tote": false, "top_tile": "cloth"}
	match g:
		"topi":
			# the folded white cap: a boat on the crown, a little forward
			var c := hd[5] + Vector3(0, 0.115, 0.03)
			var R := BodyBuilder
			bb.loft([R.ring(c, 0.082, 0.108, {5: 1.0}), R.ring(c + Vector3(0, 0.055, 0.005), 0.062, 0.104, {5: 1.0}),
				R.ring(c + Vector3(0, 0.082, 0.008), 0.016, 0.092, {5: 1.0})], [5, 5], [["cloth", 0.2], ["cloth", 0.2]], false, true)
		_:
			o[g] = true
			Humanoid._build_extras(bb, o, hd)


# ------------------------------------------------------------------ people near Adi

## Which street people Humanoid keeps ready: [body, outfit id].
const CAST := [
	["male", "clerk"], ["female", "saree"], ["male_thin", "student"], ["male_heavy", "uncle"], ["female", "salwar"], ["male_old", "topi"],
	["female_heavy", "saree"], ["male_thin", "porter"], ["female_old", "saree"], ["male", "local"], ["female", "college"], ["male_thin", "junior"],
	["male", "kurta_cap"], ["female", "office"], ["male_thin", "labourer"], ["male_heavy", "manager"], ["female", "burqa"], ["male_old", "pensioner"],
	["female_heavy", "fisherwoman"], ["male_thin", "tiffin"], ["female_old", "vendor"], ["male", "student"], ["female_heavy", "salwar"], ["male_thin", "lad"],
	["male", "lawyer"], ["male_heavy", "trader"], ["male", "visitor"], ["male_old", "walker"], ["male_heavy", "shopkeeper"], ["female_heavy", "burqa"],
]


static func find(body: String, id: String) -> Dictionary:
	for o: Dictionary in of(body):
		if o.id == id:
			return o
	return {}


## The CAST number nearest to an outfit of a body.
static func cast_of(body: String, id: String) -> int:
	var same := -1
	for i in CAST.size():
		if CAST[i][0] == body:
			if CAST[i][1] == id:
				return i
			if same < 0:
				same = i
	return maxi(same, 0)


## Whom of CAST to meet in an area: `now` while they fit there, else another.
static func suited(now: int, area: String, hour: float, rng: RandomNumberGenerator) -> int:
	var w := PackedFloat32Array()
	var total := 0.0
	var top := 0.0
	for c: Array in CAST:
		var n := weight(find(c[0], c[1]), area, hour)
		w.append(n)
		total += n
		top = maxf(top, n)
	if w[now % CAST.size()] > top * 0.3:
		return now
	var roll := rng.randf() * total
	for i in CAST.size():
		roll -= w[i]
		if roll <= 0.0:
			return i
	return now


## A Humanoid outfit for one of CAST.
static func spec(v: int, rng: RandomNumberGenerator) -> Dictionary:
	var body: String = CAST[v % CAST.size()][0]
	var w := find(body, CAST[v % CAST.size()][1])
	var some := func(a: Array) -> Color: return a[rng.randi() % a.size()]
	var skin: Color = Humanoid.SKINS[rng.randi() % Humanoid.SKINS.size()]
	var opts := {"body": body, "face": "face_f" if body.begins_with("female") else ("face_mo" if body in ["male_old", "male_heavy"] or rng.randf() < 0.4 else "face_m"),
		"sleeves": ["none", "short", "long", "long"][int(w.arms)], "wear": [], "job": w.id}
	for g: String in w.wear:
		if SKIRTS.has(g):
			opts["kurta"] = true
			opts["hem"] = SKIRTS[g][0]
			opts["skirt_slot"] = 1 if SKIRTS[g][1] == Tint.TOP else 2
		elif DRAPES.has(g) or g == "topi":
			opts["wear"].append(g)
		else:
			opts[g] = true
	if w.id in ["local", "labourer"] and rng.randf() < 0.6:
		opts["top_tile"] = "plaid"
	if w.id in ["porter", "shopkeeper"]:
		opts["bottom_tile"] = "plaid"
	elif w.id in ["student", "college", "lad"]:
		opts["bottom_tile"] = "denim"
	var o := Humanoid.outfit(skin, some.call(w.top), some.call(w.bottom), opts)
	o.cols[5] = some.call(w.accent)
	o["bare_legs"] = w.get("bare_legs", false)
	o["coat"] = int(w.arms) == Arms.COAT
	if body.ends_with("_old"):
		o.cols[3] = Color(0.66, 0.65, 0.62) if rng.randf() < 0.7 else Color(0.2, 0.18, 0.17)
	o["walk"] = pick_walk(w, rng)
	o["prop"] = Gait.style(o.walk).prop
	return o


## Adds one of DRAPES or the caps and cards to a person being built.
static func add_to(st: SurfaceTool, bb: BodyBuilder, g: String, o: Dictionary, level: String, hd: Array[Vector3]) -> void:
	if SOLIDS.has(g):
		solid(bb, g, hd)
		return
	var col: Color = {Tint.BOTTOM: o.cols[2], Tint.ACCENT: o.cols[5]}.get(DRAPES[g][0], Color(0.9, 0.9, 0.86))
	col.a = 1.0
	st.set_custom(0, Color(0, 0, 0, 0))
	for v: Array in drape(o.body, level, g, splits(g, level)):
		var bi := PackedInt32Array(v[2].keys())
		var bw := PackedFloat32Array(v[2].values())
		while bi.size() < 4:
			bi.append(0)
			bw.append(0.0)
		st.set_color(col)
		st.set_normal(v[1])
		st.set_uv(Vector2(v[0].x + v[0].z, -v[0].y) / 0.24)
		st.set_uv2(MeshBuilder.encode_tile("cloth"))
		st.set_bones(bi)
		st.set_weights(bw)
		st.add_vertex(v[0])
