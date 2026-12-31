class_name HumanInput
extends Node
## Fills the local player's Intent from touch sticks, or keyboard and mouse.

var me: Fighter
var touch: TouchControls
var _gun := ""
var _zoom_held := false


func _physics_process(_delta: float) -> void:
	var i := me.intent
	if me.weapon_id() != _gun or not me.alive:
		me.zoom = 1
		_gun = me.weapon_id()
	if touch.locked:
		i.move = Vector2.ZERO
		i.fire = false
		i.throw_pot = false
		i.swap = false
		i.reload = false
		i.bash = false
		return
	var zoom := touch.held("zoom") if touch.in_use else Config.key_held("zoom")
	if zoom and not _zoom_held and me.alive:
		me.zoom = me.zoom + 1 if me.zoom < Weapons.DEFS[_gun].zoom else 1
	_zoom_held = zoom
	if touch.in_use:
		i.move = touch.move
		if touch.aim.length() > 0.2:
			i.aim = _helped(touch.aim.normalized())
		elif absf(touch.move.x) > 0.3:
			i.aim = Vector2(signf(touch.move.x), 0.0)
		i.fire = touch.firing()
		i.throw_pot = touch.held("pot")
		i.swap = touch.held("swap")
		i.reload = touch.held("reload")
		i.bash = touch.held("bash")
		return
	i.move = Vector2(float(Config.key_held("right")) - float(Config.key_held("left")),
		float(Config.key_held("down")) - float(Config.key_held("up")))
	var gap := me.get_global_mouse_position() - (me.global_position + Vector2(0, -4))
	if gap.length() > 8.0:
		i.aim = gap.normalized()
	i.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Config.key_held("fire")
	i.throw_pot = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Config.key_held("pot")
	i.swap = Config.key_held("swap")
	i.reload = Config.key_held("reload")
	i.bash = Config.key_held("bash")


## A thumb is coarse: an aim close to someone is drawn most of the way onto them. Not for shots that arc.
func _helped(want: Vector2) -> Vector2:
	if not Config.aim_help or Weapons.DEFS[_gun].has("gravity"):
		return want
	var was := me.intent.aim
	me.intent.aim = want
	var who := me.in_sights(0.12)
	me.intent.aim = was
	return want.slerp((me.lead(who) - me.hand()).normalized(), 0.7) if who else want
