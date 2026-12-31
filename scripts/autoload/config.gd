extends Node
## Player choices, kept between sessions.

const PATH := "user://settings.cfg"
const SKILLS := ["Gentle", "Fair", "Fierce"]

## Where each touch control sits: x from the left safe edge, or from the right one when
## negative; y up from the bottom; z its size.
const CONTROLS := {
	"move": Vector3(160, 150, 1), "aim": Vector3(-160, 170, 1), "pot": Vector3(-330, 80, 1),
	"swap": Vector3(-70, 340, 1), "reload": Vector3(-170, 340, 1), "bash": Vector3(-330, 195, 1),
	"zoom": Vector3(-272, 300, 1),
}
const CONTROL_SIZES := Vector2(0.5, 2.0)
## Keyboard: physical keys for each action, so they stay put on any layout. The left mouse
## button always fires and the right one always throws, whatever is set here.
const KEYS := {
	"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP, KEY_SPACE], "down": [KEY_S, KEY_DOWN],
	"fire": [], "pot": [KEY_G], "swap": [KEY_Q], "reload": [KEY_R], "bash": [KEY_F], "zoom": [KEY_Z],
}

var controls := CONTROLS.duplicate()
var keys := KEYS.duplicate(true)
var opponents := 4
var player_name := ""
var skill := 1
var rules := Rules.normal()
var sound := true
var music := true
var shake := true
var aim_help := true  # on touch only
## Controls newer than the saved layout: TouchControls finds each a free place.
var unplaced: Array[String] = []
## Tests set this to imitate a phone with a camera cutout.
var fake_insets := Vector2.ZERO


func _ready() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		opponents = clampi(int(f.get_value("match", "opponents", 4)), 1, 7)
		player_name = str(f.get_value("match", "name", "")).left(12)
		skill = clampi(int(f.get_value("match", "skill", 1)), 0, 2)
		for id in Rules.OPTIONS:
			rules[id] = f.get_value("match", id, rules[id])
		rules = Rules.clean(rules)
		for id: String in CONTROLS:
			if f.has_section("controls") and not f.has_section_key("controls", id):
				unplaced.append(id)
			var spot: Variant = f.get_value("controls", id, CONTROLS[id])
			if spot is Vector3 and spot.is_finite():
				controls[id] = Vector3(spot.x, spot.y, clampf(spot.z, CONTROL_SIZES.x, CONTROL_SIZES.y))
		for id in KEYS:
			var held: Variant = f.get_value("keys", id, KEYS[id])
			if held is Array and held.all(func(k): return k is int and k > 0 and k != KEY_ESCAPE):
				keys[id] = held
			if not f.has_section_key("keys", id) and keys[id].any(func(k): return keys.keys().any(func(o): return o != id and k in keys[o])):
				keys[id] = []  # a new action never takes a key the player gave to another
		music = bool(f.get_value("device", "music", true))
		sound = bool(f.get_value("device", "sound", true))
		shake = bool(f.get_value("device", "shake", true))
		aim_help = bool(f.get_value("device", "aim_help", true))
	apply()


func apply() -> void:
	AudioServer.set_bus_mute(0, not sound)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Music"), not music)


func save() -> void:
	apply()
	var f := ConfigFile.new()
	f.set_value("match", "opponents", opponents)
	f.set_value("match", "skill", skill)
	f.set_value("match", "name", player_name)
	for id in rules:
		f.set_value("match", id, rules[id])
	f.set_value("device", "sound", sound)
	f.set_value("device", "music", music)
	f.set_value("device", "shake", shake)
	f.set_value("device", "aim_help", aim_help)
	for id in controls:
		f.set_value("controls", id, controls[id])
	for id in keys:
		f.set_value("keys", id, keys[id])
	f.save(PATH)


## Gives an action this one key, taking it from any other action that had it.
func bind_key(action: String, key: Key) -> void:
	for id in keys:
		keys[id] = keys[id].filter(func(k): return k != key)
	keys[action] = [key]


func key_held(action: String) -> bool:
	return keys[action].any(func(k): return Input.is_physical_key_pressed(k))


## Notch and rounded-corner insets in viewport units: x = left, y = right.
func side_insets(view: Vector2) -> Vector2:
	if not OS.has_feature("mobile"):
		return fake_insets
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0.0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := view.x / win.x
	return Vector2(maxf(0.0, safe.position.x), maxf(0.0, win.x - safe.end.x)) * k
