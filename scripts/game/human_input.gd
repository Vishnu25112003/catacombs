class_name HumanInput
extends Node
## Fills the local player's Intent from touch sticks, or keyboard and mouse.

var me: Fighter
var touch: TouchControls


func _physics_process(_delta: float) -> void:
	var i := me.intent
	if touch.locked:
		i.move = Vector2.ZERO
		i.fire = false
		i.throw_pot = false
		i.swap = false
		i.reload = false
		i.bash = false
		return
	if touch.in_use:
		i.move = touch.move
		if touch.aim.length() > 0.2:
			i.aim = touch.aim.normalized()
		elif absf(touch.move.x) > 0.3:
			i.aim = Vector2(signf(touch.move.x), 0.0)
		i.fire = touch.firing()
		i.throw_pot = touch.held("pot")
		i.swap = touch.held("swap")
		i.reload = touch.held("reload")
		i.bash = touch.held("bash")
		return
	i.move = Vector2(
		float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT)),
		float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP) or _key(KEY_SPACE)))
	var gap := me.get_global_mouse_position() - (me.global_position + Vector2(0, -4))
	if gap.length() > 8.0:
		i.aim = gap.normalized()
	i.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	i.throw_pot = _key(KEY_G) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	i.swap = _key(KEY_Q)
	i.reload = _key(KEY_R)
	i.bash = _key(KEY_F)


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)
