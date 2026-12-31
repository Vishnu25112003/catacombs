class_name Weapons
extends RefCounted
## Weapon table. Speeds are px/s, times are seconds, spread is radians.
## Muzzle is how far the barrel tip sits from the hand along the aim, as the gun is drawn.
## Zoom is the strongest one: the button goes through 2x, 3x and so on up to it.

const DEFS := {
	"nailer": {"name": "Coffin Nailer", "damage": 9.0, "rate": 0.11, "mag": 28, "reserve": 112,
		"reload": 1.3, "speed": 1500.0, "spread": 0.05, "pellets": 1, "ttl": 0.9, "kick": 30.0,
		"range": 900.0, "muzzle": 40.0, "zoom": 4, "sound": "nailer", "reload_sound": "reload_nailer"},
	"scatter": {"name": "Bone Scatter", "damage": 11.0, "rate": 0.75, "mag": 5, "reserve": 20,
		"reload": 1.7, "speed": 1300.0, "spread": 0.17, "pellets": 7, "ttl": 0.34, "kick": 260.0,
		"range": 380.0, "muzzle": 34.0, "zoom": 2, "sound": "scatter", "reload_sound": "reload_scatter"},
	"taper": {"name": "Long Taper", "damage": 68.0, "rate": 1.15, "mag": 4, "reserve": 12,
		"reload": 2.0, "speed": 3400.0, "spread": 0.004, "pellets": 1, "ttl": 0.8, "kick": 180.0,
		"range": 1500.0, "muzzle": 53.0, "zoom": 7, "sound": "taper", "reload_sound": "reload_heavy"},
	"bellows": {"name": "Bellows", "damage": 5.0, "rate": 0.05, "mag": 70, "reserve": 140,
		"reload": 1.8, "speed": 620.0, "spread": 0.16, "pellets": 1, "ttl": 0.42, "kick": 12.0,
		"range": 230.0, "muzzle": 37.0, "zoom": 2, "sound": "bellows", "reload_sound": "reload_heavy", "flame": true},
	"urn": {"name": "Urn Mortar", "damage": 78.0, "rate": 0.95, "mag": 3, "reserve": 9,
		"reload": 2.1, "speed": 880.0, "spread": 0.02, "pellets": 1, "ttl": 3.0, "kick": 220.0,
		"range": 750.0, "muzzle": 35.0, "zoom": 3, "sound": "urn", "reload_sound": "reload_heavy", "gravity": 700.0, "splash": 150.0},
}

const POT := {"name": "Firepot", "sound": "throw", "damage": 85.0, "speed": 760.0, "ttl": 1.5,
	"gravity": 1100.0, "splash": 170.0, "bounces": 6}

## Everyone always carries this one. Reach is the gap between two bodies; width is the half angle of the swing.
## Touching (a gap up to "touch") kills, crouched or not. Past that, from "damage" down to "graze" at full reach.
const SNUFFER := {"name": "Candle Snuffer", "sound": "throw", "damage": 70.0, "graze": 20.0, "touch": 8.0, "reach": 50.0,
	"rate": 0.5, "width": 1.0, "push": 340.0}


static func get_def(id: String) -> Dictionary:
	return {"pot": POT, "snuffer": SNUFFER}.get(id, DEFS.get(id, {}))


static func melee_damage(gap: float) -> float:
	if gap <= SNUFFER.touch:
		return 1000.0
	return roundf(remap(gap, SNUFFER.touch, SNUFFER.reach, SNUFFER.damage, SNUFFER.graze))
