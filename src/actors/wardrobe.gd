class_name Wardrobe
extends RefCounted
## What people on the street wear, and who is out where and when.
##
## An outfit is colours and the walks that go with them; the clothes are the
## painted look "<body>.<id>" (PeopleLooks, tools/art/people/looks.py). The
## crowd and the people near Adi wear the same ones.

const SHADES := 8       ## colours per outfit and slot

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
const SNEAKERS := [Color(0.88, 0.87, 0.84), Color(0.72, 0.72, 0.72), Color(0.24, 0.26, 0.32), Color(0.84, 0.82, 0.76)]
const LEATHERS := [Color(0.25, 0.18, 0.12), Color(0.16, 0.12, 0.10), Color(0.36, 0.25, 0.16), Color(0.12, 0.11, 0.12)]
const SPORTY := ["student", "runner", "visitor", "college", "walker"]
const BLACK_HAIR := [Color(0.10, 0.08, 0.08), Color(0.08, 0.07, 0.07), Color(0.13, 0.09, 0.07), Color(0.10, 0.08, 0.08), Color(0.09, 0.08, 0.09), Color(0.24, 0.21, 0.20)]
const GREYS := [Color(0.66, 0.65, 0.62), Color(0.76, 0.75, 0.72), Color(0.50, 0.48, 0.46), Color(0.34, 0.32, 0.31)]
const BLACKS := [Color(0.09, 0.09, 0.10), Color(0.12, 0.11, 0.13)]
const KHAKI := [Color(0.60, 0.52, 0.36)]
const NAVY := [Color(0.15, 0.19, 0.32)]

## Body -> outfits. `where` weighs it by area (areas.json id) or kind of area
## (KIND), "" for anywhere else; `hours` multiplies by time of day.
const OUTFITS := {
	"male": [
		{"id": "clerk", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"office": 4, "rush": 3, "phone": 1, "call": 1}, "where": {"business": 9, "homes": 2, "bazaar": 1.5, "works": 1.5, "": 2},
			"hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "local", "top": SHIRTS, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"easy": 4, "pockets": 2, "shopping": 2, "one_pocket": 2, "swagger": 1}, "where": {"business": 3, "stroll": 3, "": 6}},
		{"id": "student", "top": TEES, "bottom": JEANS, "accent": BAGS,
			"walks": {"easy": 3, "phone": 3, "one_pocket": 2}, "where": {"churchgate": 5, "fort": 3, "marine_drive": 4, "dadar": 3, "visitors": 3, "": 1.5},
			"hours": {"22-7": 0.3}},
		{"id": "lawyer", "top": WHITES, "bottom": TROUSERS, "accent": BLACKS,
			"walks": {"office": 3, "rush": 2, "call": 1}, "where": {"fort": 2.0, "churchgate": 1.6, "": 0}, "hours": {"9-19": 1.5, "20-8": 0.0}},
		{"id": "guard", "top": KHAKI, "bottom": NAVY, "accent": NAVY,
			"walks": {"easy": 1}, "where": {"business": 0.6, "malabar_hill": 1.5, "cuffe_parade": 1.2, "breach_candy": 1.0, "": 0.15}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS,
			"walks": {"jog": 1}, "where": {"stroll": 3.0, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES,
			"walks": {"easy": 3, "shopping": 1, "one_pocket": 1}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.4}},
		{"id": "visitor", "top": TEES, "bottom": KHAKI, "accent": BAGS,
			"walks": {"easy": 3, "phone": 3}, "where": {"visitors": 4, "fort": 1, "marine_drive": 1, "": 0}, "hours": {"21-9": 0.2}},
	],
	"male_heavy": [
		{"id": "uncle", "top": SHIRTS, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"heavy": 3, "heavy_back": 3, "shopping": 2, "heavy_hot": 1}, "where": {"": 5}},
		{"id": "manager", "top": OFFICE, "bottom": TROUSERS, "accent": BLACKS,
			"walks": {"heavy": 2, "call": 3, "phone": 2}, "where": {"business": 7, "": 1}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "trader", "top": WHITES, "bottom": WHITES, "accent": BAGS,
			"walks": {"heavy": 3, "call": 2, "heavy_back": 2}, "where": {"bazaar": 5, "homes": 1.5, "": 0.8}},
		{"id": "shopkeeper", "top": VESTS, "bottom": LUNGIS, "accent": TOWELS,
			"walks": {"heavy_hot": 2, "heavy": 1}, "where": {"bazaar": 2.5, "homes": 2, "works": 2, "village": 4, "business": 0.2, "stroll": 0, "": 0.6}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES,
			"walks": {"heavy": 2, "heavy_back": 1, "shopping": 1}, "where": {"bhendi_bazaar": 8, "byculla": 1.5, "": 0.3}},
		{"id": "walker", "top": TEES, "bottom": BLACKS, "accent": BAGS,
			"walks": {"heavy_hot": 2, "heavy": 2}, "where": {"stroll": 4, "homes": 0.5, "": 0.2}, "hours": {"5-9": 2.0}},
	],
	"male_thin": [
		{"id": "student", "top": TEES, "bottom": JEANS, "accent": BAGS,
			"walks": {"straps": 3, "bouncy": 2, "phone": 3, "slouch": 2}, "where": {"business": 3, "visitors": 5, "stroll": 5, "churchgate": 6, "dadar": 4, "": 3}},
		{"id": "porter", "top": VESTS, "bottom": LUNGIS, "accent": TOWELS,
			"walks": {"sackload": 6, "slouch": 1}, "where": {"kalbadevi": 7, "bhendi_bazaar": 6, "bazaar": 4, "works": 2, "byculla": 3, "village": 3, "stroll": 0, "": 0.7},
			"hours": {"6-12": 1.5, "21-5": 0.2}},
		{"id": "tiffin", "top": WHITES, "bottom": WHITES, "accent": WHITES,
			"walks": {"crate": 5, "rush": 1}, "where": {"business": 2, "churchgate": 3, "lower_parel": 2.5, "homes": 0.8, "stroll": 0, "": 0.4},
			"hours": {"10-13": 4.0, "15-19": 1.0, "20-9": 0.0}},
		{"id": "schoolboy", "top": WHITES, "bottom": NAVY, "accent": BAGS, "size": 0.74,
			"walks": {"bouncy": 3, "straps": 3}, "where": {"homes": 3, "bazaar": 1.5, "works": 1, "stroll": 1, "": 1.0}, "hours": {"7-9": 3.0, "13-19": 1.5, "20-6": 0.0}},
		{"id": "labourer", "top": SHIRTS, "bottom": TROUSERS, "accent": TOWELS,
			"walks": {"headload": 2, "slouch": 2, "rush": 1}, "where": {"works": 6, "bazaar": 4, "homes": 2, "business": 1, "stroll": 0.3, "": 2}},
		{"id": "junior", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"rush": 4, "phone": 2, "call": 2, "straps": 2}, "where": {"business": 7, "": 1.5}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS,
			"walks": {"jog": 1}, "where": {"stroll": 4, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
		{"id": "lad", "top": SHIRTS, "bottom": JEANS, "accent": TOWELS,
			"walks": {"bouncy": 2, "pockets": 2, "slouch": 2, "phone": 2}, "where": {"": 4}},
	],
	"male_old": [
		{"id": "topi", "top": WHITES, "bottom": WHITES, "accent": WHITES,
			"walks": {"old_stick": 3, "old_back": 2, "old_walk": 2}, "where": {"girgaon": 5, "homes": 4, "bazaar": 3, "dadar": 4, "": 1.5}},
		{"id": "dhoti", "top": WHITES, "bottom": WHITES, "accent": TOWELS,
			"walks": {"old_shuffle": 2, "old_stick": 2, "old_walk": 1}, "where": {"village": 5, "bazaar": 3, "homes": 2, "works": 2, "business": 0.3, "stroll": 0.3, "": 1}},
		{"id": "pensioner", "top": OFFICE, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"old_back": 4, "old_walk": 3, "old_stick": 1}, "where": {"": 5}},
		{"id": "walker", "top": TEES, "bottom": TROUSERS, "accent": NAVY,
			"walks": {"old_back": 2, "old_walk": 3}, "where": {"stroll": 6, "homes": 1, "": 0.3}, "hours": {"5-9": 2.0}},
		{"id": "kurta_cap", "top": WHITES, "bottom": WHITES, "accent": WHITES,
			"walks": {"old_back": 2, "old_stick": 2, "old_walk": 2}, "where": {"bhendi_bazaar": 9, "byculla": 2, "": 0.3}},
	],
	"female": [
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": SAREES,
			"walks": {"w_easy": 4, "w_bag": 3, "w_phone": 1}, "where": {"business": 3, "": 6}},
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS,
			"walks": {"saree": 5, "w_bag": 2}, "where": {"business": 1.5, "visitors": 1.5, "bazaar": 6, "homes": 5, "": 4}},
		{"id": "office", "top": SUITS, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"w_brisk": 5, "call": 2, "w_phone": 1}, "where": {"business": 8, "": 1.2}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
		{"id": "college", "top": TEES, "bottom": JEANS, "accent": BAGS,
			"walks": {"w_phone": 3, "w_easy": 3, "w_brisk": 1}, "where": {"visitors": 6, "churchgate": 6, "marine_drive": 6, "dadar": 3, "business": 3, "stroll": 3, "": 1.5}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS,
			"walks": {"w_easy": 3, "w_bag": 2}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.35}},
		{"id": "schoolgirl", "top": WHITES, "bottom": NAVY, "accent": BAGS, "size": 0.78,
			"walks": {"w_easy": 1, "w_brisk": 2}, "where": {"homes": 3, "bazaar": 1.5, "stroll": 1, "": 1.0}, "hours": {"7-9": 3.0, "13-19": 1.5, "20-6": 0.0}},
		{"id": "runner", "top": TEES, "bottom": BLACKS, "accent": BAGS,
			"walks": {"jog": 1}, "where": {"stroll": 3, "": 0}, "hours": {"5-9": 3.0, "9-16": 0.1, "22-5": 0.0}},
	],
	"female_heavy": [
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS,
			"walks": {"saree": 3, "w_bag": 4, "heavy": 1}, "where": {"business": 2, "": 6}},
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": SAREES,
			"walks": {"w_bag": 3, "heavy": 2, "heavy_hot": 1}, "where": {"stroll": 5, "business": 3, "": 4}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS,
			"walks": {"w_bag": 3, "heavy": 1}, "where": {"bhendi_bazaar": 9, "byculla": 2, "mahalaxmi": 1.5, "": 0.35}},
		{"id": "fisherwoman", "top": BLOUSES, "bottom": SAREES, "accent": TOWELS,
			"walks": {"saree_load": 5, "saree": 1}, "where": {"village": 12, "colaba": 2.5, "worli_edge": 2, "bazaar": 0.8, "": 0.2}, "hours": {"4-11": 1.6, "21-3": 0.1}},
		{"id": "office", "top": SUITS, "bottom": TROUSERS, "accent": BAGS,
			"walks": {"heavy": 2, "w_bag": 1}, "where": {"business": 6, "": 0.8}, "hours": {"8-11": 2.0, "17-21": 2.0, "21-7": 0.2}},
	],
	"female_old": [
		{"id": "saree", "top": BLOUSES, "bottom": SAREES, "accent": BAGS,
			"walks": {"saree": 3, "old_w_waddle": 3, "w_bag": 2}, "where": {"": 6}},
		{"id": "pale_saree", "top": WHITES, "bottom": WHITES, "accent": BAGS,
			"walks": {"old_walk": 3, "old_w_waddle": 2}, "where": {"girgaon": 3, "": 1.5}},
		{"id": "salwar", "top": SUITS, "bottom": SUITS, "accent": WHITES,
			"walks": {"old_walk": 3, "w_bag": 2}, "where": {"stroll": 5, "": 2}},
		{"id": "burqa", "top": BLACKS, "bottom": BLACKS, "accent": BLACKS,
			"walks": {"old_walk": 2, "w_bag": 2}, "where": {"bhendi_bazaar": 8, "byculla": 1.5, "": 0.3}},
		{"id": "vendor", "top": BLOUSES, "bottom": SAREES, "accent": TOWELS,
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


## The colours an outfit comes in, for a slot: skin, top, bottom, hair, shoes
## or accent.
static func colours(body: String, o: Dictionary, slot: String) -> Array:
	match slot:
		"skin":
			return Humanoid.SKINS
		"hair":
			return GREYS if body.ends_with("_old") else BLACK_HAIR
		"shoes":
			return SNEAKERS if o.id in SPORTY else LEATHERS
	return o[slot]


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
	return dressed(CAST[v % CAST.size()][0], CAST[v % CAST.size()][1], rng)


## Any outfit of a body as a Humanoid outfit, in colours of its own.
static func dressed(body: String, id: String, rng: RandomNumberGenerator) -> Dictionary:
	var w := find(body, id)
	var c := []
	for slot: String in ["skin", "top", "bottom", "hair", "shoes", "accent"]:
		var some := colours(body, w, slot)
		c.append(some[rng.randi() % some.size()])
	var o := Humanoid.outfit(c[0], c[1], c[2], {"body": body, "job": id, "look": "%s.%s" % [body, id]})
	for k in range(3, 6):
		o["cols"][k] = c[k]
	o["walk"] = pick_walk(w, rng)
	o["prop"] = Gait.style(o.walk).prop
	return o
