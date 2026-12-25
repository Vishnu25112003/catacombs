extends Node
## Starts the game the way a player does. With a folder it takes pictures instead, one
## every 0.2 s of the show, and boot.png: copy that to assets/ when the ring or the icon changes.
## Usage: godot res://tests/loading.tscn [-- <folder>]

var fails := 0


func _ready() -> void:
	# If this fails, an autoload or Look names a class that pulls in the match: players then stare at a still picture.
	for file in ["assets/art/room_0.jpg", "assets/art/fighter_body.png", "assets/art/menu.jpg", "scripts/game/match.gd"]:
		_check("%s waits for the loading screen" % file, not ResourceLoader.has_cached("res://" + file))
	if not OS.get_cmdline_user_args().is_empty():
		_pictures(OS.get_cmdline_user_args()[0])
		return
	var screen: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	get_tree().root.add_child.call_deferred(screen)
	get_tree().set_deferred("current_scene", screen)
	await screen.ready
	var began := Time.get_ticks_msec()
	var before := 0.0
	var steady := true
	var steps := {}
	while is_instance_valid(screen) and Time.get_ticks_msec() - began < 15000:
		steady = steady and screen.shown >= before
		before = screen.shown
		steps[screen._lit.size()] = true
		await get_tree().process_frame
	var took := (Time.get_ticks_msec() - began) / 1000.0
	print("loading took %.1f s" % took)
	_check("progress never goes back and ends full", steady and before == 1.0)
	_check("the candles light one by one", steps.size() >= 10)
	_check("the menu follows", get_tree().current_scene.scene_file_path == "res://scenes/menu.tscn" and took > 4.0 and took < 8.0)
	_check("something in it has focus", get_viewport().gui_get_focus_owner() != null)
	_check("the match is ready", ResourceLoader.has_cached("res://scenes/match.tscn") and ResourceLoader.has_cached("res://assets/art/room_0.jpg"))
	get_tree().quit(1 if fails else 0)


func _pictures(out: String) -> void:
	var file: String = ProjectSettings.get_setting("application/run/main_scene")
	var square := SubViewport.new()
	square.size = Vector2i(720, 720)
	square.transparent_bg = true
	square.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(square)
	var still: Control = load(file).instantiate()
	square.add_child(still)
	still.set_process(false)
	still.get_child(0).hide()
	still._dark.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	square.get_texture().get_image().save_png(out + "/boot.png")
	still.free()
	square.free()
	for shape in [Vector2i(1280, 720), Vector2i(1605, 720), Vector2i(1280, 960)]:
		var vp := SubViewport.new()
		vp.size = shape
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var screen: Control = load(file).instantiate()
		vp.add_child(screen)
		screen.set_process(false)
		for i in (12 if shape.x == 1280 and shape.y == 720 else 1):
			for k in (2 if vp.size == Vector2i(1280, 720) else 18):
				screen._t += 0.1
				screen.shown = clampf((screen._t - screen.FIRST) / screen.SHORTEST, 0.0, 1.0)
				while screen._lit.size() < int(screen.shown * screen.CANDLES + 0.001):
					screen._lit.append(screen._t)
			screen._place()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s/loading_%d_%d_%02d.png" % [out, shape.x, shape.y, i])
		vp.free()
	get_tree().quit()


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	fails += int(not good)
