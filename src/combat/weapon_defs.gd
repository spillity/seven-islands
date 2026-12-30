class_name WeaponDefs
extends RefCounted
## The guns. Invented names, no real makers. In the story the first one comes
## from Pinto in August and Lobo sells the rest; Online everybody has them all
## but the katta. How a gun handles is an arcade shooter's: accurate from the
## hip on the run, holding the trigger is enough, a quick swap instead of a
## reload, and each gun changes how fast Adi moves.
##
## slot: the number key it is under (SLOTS).
## damage: per pellet on the body; head x HEAD, legs x LEGS.
## falloff: [full-damage range, zero-extra range] in metres; past the first
## the damage scales down linearly to `far_frac` at the second.
## spread: degrees off the crosshair at most, standing. bloom: what each shot
## adds to it, up to bloom_max; it is gone again in a moment.
## rpm: pulls a minute; burst: shots a pull. recoil: degrees the view jumps
## (and comes back). move: of Adi's running speed. zoom: field of view with
## the right mouse button; below SCOPED it is a telescope.
## blast (the rocket): metres round where it lands. Distances in `falloff` and
## `range` are then from there, `reach` is how far it flies, `speed` how fast.

const HEAD := 2.9
const LEGS := 0.6
const SCOPED := 25.0
const BLAST_SELF := 0.3            ## of a blast's damage to whoever fired it
const BLAST_THROW := 12.0          ## m/s it throws somebody standing on it
const SLOTS := ["", "Handguns", "Spray", "Shotguns", "Rifles", "Scope", "Heavy"]

const GUNS := {
	"katta": {
		"name": "Katta", "desc": "Country-made, one shot, slow to reload. Sometimes it just clicks.",
		"slot": 1, "damage": 60.0, "pellets": 1, "spread": 1.2, "bloom": 1.0, "bloom_max": 1.5, "mag": 1,
		"rpm": 60.0, "reload": 2.0, "range": 45.0, "falloff": [12.0, 45.0], "far_frac": 0.5, "misfire": 1.0 / 12.0, "push": 3.0,
		"loud": 55.0, "price": 0, "ammo_price": 60, "ammo_pack": 6, "sfx": "gun_katta", "hold": "one", "recoil": 5.0,
		"move": 1.05, "zoom": 44.0,
	},
	"revolver": {
		"name": "Inspector Special", "desc": "Old six-shot revolver. Heavy trigger, never jams.",
		"slot": 1, "damage": 45.0, "pellets": 1, "spread": 0.35, "bloom": 0.9, "bloom_max": 1.8, "mag": 6,
		"rpm": 150.0, "reload": 2.1, "range": 80.0, "falloff": [25.0, 80.0], "far_frac": 0.6, "misfire": 0.0, "push": 3.5,
		"loud": 60.0, "price": 9000, "ammo_price": 150, "ammo_pack": 12, "sfx": "gun_revolver", "hold": "one", "recoil": 3.2,
		"move": 1.05, "zoom": 42.0,
	},
	"pistol": {
		"name": "Pistol", "desc": "Plain semi-auto. Twelve in the clip. The one that does the work.",
		"slot": 1, "damage": 35.0, "pellets": 1, "spread": 0.3, "bloom": 0.45, "bloom_max": 1.6, "mag": 12,
		"rpm": 300.0, "reload": 1.3, "range": 70.0, "falloff": [25.0, 70.0], "far_frac": 0.6, "misfire": 0.0, "push": 2.5,
		"loud": 60.0, "price": 25000, "ammo_price": 200, "ammo_pack": 24, "sfx": "gun_pistol", "hold": "one", "recoil": 1.6,
		"move": 1.1, "zoom": 42.0,
	},
	"machhar": {
		"name": "Machhar", "desc": "Mosquito: tiny, never stops, stings a hundred times. Get close.",
		"slot": 2, "damage": 12.0, "pellets": 1, "spread": 0.8, "bloom": 0.22, "bloom_max": 2.4, "mag": 32,
		"rpm": 900.0, "reload": 1.5, "range": 45.0, "falloff": [14.0, 45.0], "far_frac": 0.45, "misfire": 0.0, "push": 1.0,
		"loud": 55.0, "price": 32000, "ammo_price": 300, "ammo_pack": 64, "sfx": "gun_machhar", "hold": "one", "recoil": 0.55,
		"move": 1.1, "zoom": 44.0,
	},
	"donali": {
		"name": "Do-nali", "desc": "Double-barrel. Two shots, a big shove, useless past the next shop.",
		"slot": 3, "damage": 15.0, "pellets": 6, "spread": 4.2, "bloom": 0.0, "bloom_max": 0.0, "mag": 2,
		"rpm": 190.0, "reload": 2.1, "range": 30.0, "falloff": [6.0, 30.0], "far_frac": 0.15, "misfire": 0.0, "push": 7.0,
		"loud": 70.0, "price": 18000, "ammo_price": 180, "ammo_pack": 10, "sfx": "gun_donali", "hold": "two", "recoil": 6.0,
		"move": 1.0, "zoom": 46.0,
	},
	"dhamaka": {
		"name": "Dhamaka", "desc": "Pump shotgun. Six big bangs, then feed it again.",
		"slot": 3, "damage": 11.0, "pellets": 8, "spread": 3.3, "bloom": 0.0, "bloom_max": 0.0, "mag": 6,
		"rpm": 85.0, "reload": 2.2, "range": 36.0, "falloff": [9.0, 36.0], "far_frac": 0.2, "misfire": 0.0, "push": 7.0,
		"loud": 70.0, "price": 28000, "ammo_price": 260, "ammo_pack": 18, "sfx": "gun_dhamaka", "hold": "two", "recoil": 4.5,
		"move": 1.0, "zoom": 46.0,
	},
	"sarkari": {
		"name": "Sarkari Rifle", "desc": "Government issue, somehow not with the government. Good at everything.",
		"slot": 4, "damage": 19.0, "pellets": 1, "spread": 0.35, "bloom": 0.16, "bloom_max": 1.5, "mag": 30,
		"rpm": 560.0, "reload": 1.8, "range": 120.0, "falloff": [40.0, 120.0], "far_frac": 0.6, "misfire": 0.0, "push": 2.0,
		"loud": 70.0, "price": 45000, "ammo_price": 400, "ammo_pack": 60, "sfx": "gun_sarkari", "hold": "two", "recoil": 0.8,
		"move": 0.97, "zoom": 36.0,
	},
	"teen_patti": {
		"name": "Teen Patti", "desc": "Three cards at a time. Put all three in the same place.",
		"slot": 4, "damage": 22.0, "pellets": 1, "spread": 0.2, "bloom": 0.14, "bloom_max": 1.0, "mag": 24,
		"rpm": 150.0, "burst": 3, "reload": 1.8, "range": 140.0, "falloff": [50.0, 140.0], "far_frac": 0.65, "misfire": 0.0,
		"push": 2.0, "loud": 70.0, "price": 52000, "ammo_price": 400, "ammo_pack": 48, "sfx": "gun_teen_patti", "hold": "two",
		"recoil": 0.9, "move": 0.97, "zoom": 32.0,
	},
	"doorbeen": {
		"name": "Doorbeen", "desc": "A telescope with a gun under it. One shot, from three buildings away.",
		"slot": 5, "damage": 85.0, "pellets": 1, "spread": 2.6, "bloom": 0.0, "bloom_max": 0.0, "mag": 5,
		"rpm": 50.0, "reload": 2.4, "range": 240.0, "falloff": [150.0, 240.0], "far_frac": 0.8, "misfire": 0.0, "push": 5.0,
		"loud": 80.0, "price": 60000, "ammo_price": 500, "ammo_pack": 15, "sfx": "gun_doorbeen", "hold": "two", "recoil": 5.0,
		"move": 0.92, "zoom": 13.0,
	},
	"ladi": {
		"name": "Ladi", "desc": "Like the ten-thousand string at Diwali. Heavy, loud, takes a moment to catch.",
		"slot": 6, "damage": 14.0, "pellets": 1, "spread": 1.1, "bloom": 0.05, "bloom_max": 1.4, "mag": 100,
		"rpm": 900.0, "spin": 0.35, "reload": 3.4, "range": 90.0, "falloff": [25.0, 90.0], "far_frac": 0.5, "misfire": 0.0,
		"push": 1.5, "loud": 80.0, "price": 90000, "ammo_price": 900, "ammo_pack": 100, "sfx": "gun_ladi", "hold": "hip",
		"recoil": 0.5, "move": 0.78, "zoom": 44.0,
	},
	"rocket": {
		"name": "Diwali Rocket", "desc": "Not from the legal stall. Jump and shoot your feet if you want to fly.",
		"slot": 6, "damage": 95.0, "pellets": 1, "spread": 0.2, "bloom": 0.0, "bloom_max": 0.0, "mag": 3,
		"rpm": 70.0, "reload": 2.6, "range": 5.5, "falloff": [1.2, 5.5], "far_frac": 0.2, "misfire": 0.0, "blast": 5.5,
		"speed": 36.0, "reach": 120.0, "push": 9.0, "loud": 90.0, "price": 75000, "ammo_price": 1200, "ammo_pack": 6,
		"sfx": "gun_rocket", "hold": "high", "recoil": 4.0, "move": 0.88, "zoom": 42.0,
	},
}

## By number key, and within one from the plainest up.
const ORDER := ["katta", "revolver", "pistol", "machhar", "donali", "dhamaka", "sarkari", "teen_patti", "doorbeen", "ladi", "rocket"]


static func get_def(id: String) -> Dictionary:
	return GUNS.get(id, {})


static func is_blast(id: String) -> bool:
	return get_def(id).has("blast")


static func is_scoped(id: String) -> bool:
	return float(get_def(id).get("zoom", 90.0)) < SCOPED


## Metres its shots go.
static func reach(id: String) -> float:
	var g := get_def(id)
	return float(g.get("reach", g.get("range", 0.0)))


## Damage of one pellet at `dist` metres on body part `part` (head, body, legs).
static func damage(id: String, dist: float, part := "body") -> float:
	var g := get_def(id)
	if g.is_empty() or dist > float(g.range):
		return 0.0
	var f: Array = g.falloff
	var k := 1.0
	if dist > float(f[0]):
		var t := clampf((dist - float(f[0])) / maxf(float(f[1]) - float(f[0]), 0.01), 0.0, 1.0)
		k = lerpf(1.0, float(g.far_frac), t)
	var dmg := float(g.damage) * k
	match part:
		"head": dmg *= HEAD
		"legs": dmg *= LEGS
	return dmg


## Body part from the hit height above the feet (people are 1.7 m).
static func part_at(height: float) -> String:
	if height > 1.45:
		return "head"
	if height > 0.85:
		return "body"
	return "legs"
