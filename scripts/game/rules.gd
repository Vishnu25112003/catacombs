class_name Rules
extends RefCounted
## What a host can change about a match. Rules travel as {option id: value}.

const ENDLESS := 0  # as a boost
const LIMITLESS := 0  # as a number of minutes
const UNLIMITED := 0  # as a number of players
const OPTIONS := {
	"players": {"title": "Max players", "hint": "How many can be in the room", "values": [2, 3, 4, 5, 6, 7, 8, 12, 16, 24, 32, UNLIMITED], "normal": UNLIMITED},
	"minutes": {"title": "Match length", "hint": "Most kills at the bell wins", "values": [2, 3, 4, 5, 8, 10, 15, 20, 30, 45, 60, 90, 120, LIMITLESS], "normal": 4},
	"gravity": {"title": "Gravity", "hint": "When low, push down to dive", "values": [0, 25, 50, 75, 100, 125, 150, 200], "normal": 100},
	"boost": {"title": "Boost", "hint": "How long you can keep flying", "values": [25, 50, 100, 150, 200, 300, ENDLESS], "normal": 100},
	"drops": {"title": "Weapon drops", "hint": "How fast weapons come back", "values": [0, 50, 100, 200, 400], "normal": 100},
	"weapon": {"title": "First weapon", "hint": "Everyone starts with it", "values": ["nailer", "scatter", "taper", "bellows", "urn"], "normal": "nailer"},
	"special": {"title": "Special", "hint": "A power everyone gets", "values": ["none", "healing", "reload", "damage"], "normal": "none"},
}
const SPECIALS := {"none": "None", "healing": "Self healing", "reload": "Fast reload", "damage": "Double damage"}


static func normal() -> Dictionary:
	return clean({})


## Rules arrive from saved files and from other devices: anything unknown becomes normal.
static func clean(raw: Dictionary) -> Dictionary:
	var out := {}
	for id in OPTIONS:
		var v: Variant = raw.get(id)
		out[id] = v if OPTIONS[id].values.has(v) else OPTIONS[id].normal
	return out


static func text(id: String, v: Variant) -> String:
	match id:
		"players" when v == UNLIMITED: return "Unlimited"
		"players": return str(v)
		"minutes" when v == LIMITLESS: return "No limit"
		"minutes": return "%d min" % v
		"boost" when v == ENDLESS: return "Endless"
		"drops" when v == 0: return "Off"
		"weapon": return Weapons.DEFS[v].name
		"special": return SPECIALS[v]
	return "%d%%" % v


## The length, then everything that is not normal.
static func summary(rules: Dictionary) -> String:
	var parts := PackedStringArray(["no time limit" if rules.minutes == LIMITLESS else text("minutes", rules.minutes)])
	for id in ["gravity", "boost", "drops", "weapon", "special"]:
		if rules[id] != OPTIONS[id].normal:
			var value := text(id, rules[id])
			parts.append(value if id in ["weapon", "special"] else "%s %s" % [OPTIONS[id].title.to_lower(), value.to_lower()])
	return ", ".join(parts)
