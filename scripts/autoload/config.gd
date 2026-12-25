extends Node
## Player choices, kept between sessions.

const PATH := "user://settings.cfg"
const SKILLS := ["Gentle", "Fair", "Fierce"]

## Where each touch control sits: x from the left safe edge, or from the right one when
## negative; y up from the bottom; z its size.
const CONTROLS := {
	"move": Vector3(160, 150, 1), "aim": Vector3(-160, 170, 1), "pot": Vector3(-330, 80, 1),
	"swap": Vector3(-70, 340, 1), "reload": Vector3(-170, 340, 1), "bash": Vector3(-330, 195, 1),
}
const CONTROL_SIZES := Vector2(0.7, 1.6)

var controls := CONTROLS.duplicate()
var opponents := 4
var player_name := ""
var skill := 1
var rules := Rules.normal()
var sound := true
var music := true
var shake := true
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
		for id in CONTROLS:
			var spot: Variant = f.get_value("controls", id, CONTROLS[id])
			if spot is Vector3 and spot.is_finite():
				controls[id] = Vector3(spot.x, spot.y, clampf(spot.z, CONTROL_SIZES.x, CONTROL_SIZES.y))
		music = bool(f.get_value("device", "music", true))
		sound = bool(f.get_value("device", "sound", true))
		shake = bool(f.get_value("device", "shake", true))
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
	for id in controls:
		f.set_value("controls", id, controls[id])
	f.save(PATH)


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
