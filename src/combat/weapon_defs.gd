class_name WeaponDefs
extends RefCounted
## The four guns (research/weapons, approved Dec 20 2026). Invented names,
## no real makers. Guns are rare and late: the first one comes from Pinto in
## August. Melee stays the main way a fight starts.
##
## damage: per pellet on the body; head x HEAD, legs x LEGS.
## falloff: [full-damage range, zero-extra range] in metres; past the first
## the damage scales down linearly to `far_frac` at the second.

const HEAD := 2.9
const LEGS := 0.6

const GUNS := {
	"katta": {
		"name": "Katta", "desc": "Country-made, one shot, slow to reload. Sometimes it just clicks.",
		"damage": 60.0, "pellets": 1, "spread": 1.6, "mag": 1, "rpm": 60.0, "reload": 2.4,
		"range": 45.0, "falloff": [12.0, 45.0], "far_frac": 0.5, "misfire": 1.0 / 12.0,
		"push": 3.0, "loud": 55.0, "price": 0, "ammo_price": 60, "ammo_pack": 6,
		"sfx": "gun_katta", "hold": "one", "recoil": 9.0,
	},
	"revolver": {
		"name": "Inspector Special", "desc": "Old six-shot revolver. Heavy trigger, never jams.",
		"damage": 45.0, "pellets": 1, "spread": 0.9, "mag": 6, "rpm": 110.0, "reload": 3.0,
		"range": 60.0, "falloff": [20.0, 60.0], "far_frac": 0.6, "misfire": 0.0,
		"push": 3.5, "loud": 60.0, "price": 9000, "ammo_price": 150, "ammo_pack": 12,
		"sfx": "gun_revolver", "hold": "one", "recoil": 7.0,
	},
	"pistol": {
		"name": "Pistol", "desc": "Plain semi-auto. Twelve in the clip. The one that does the work.",
		"damage": 35.0, "pellets": 1, "spread": 0.7, "mag": 12, "rpm": 240.0, "reload": 1.6,
		"range": 70.0, "falloff": [25.0, 70.0], "far_frac": 0.6, "misfire": 0.0,
		"push": 2.5, "loud": 60.0, "price": 25000, "ammo_price": 200, "ammo_pack": 24,
		"sfx": "gun_pistol", "hold": "one", "recoil": 5.0,
	},
	"donali": {
		"name": "Do-nali", "desc": "Double-barrel. Two shots, a big shove, useless past the next shop.",
		"damage": 15.0, "pellets": 6, "spread": 4.5, "mag": 2, "rpm": 150.0, "reload": 2.8,
		"range": 30.0, "falloff": [6.0, 30.0], "far_frac": 0.15, "misfire": 0.0,
		"push": 7.0, "loud": 70.0, "price": 18000, "ammo_price": 180, "ammo_pack": 10,
		"sfx": "gun_donali", "hold": "two", "recoil": 14.0,
	},
}

const ORDER := ["katta", "revolver", "pistol", "donali"]


static func get_def(id: String) -> Dictionary:
	return GUNS.get(id, {})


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
