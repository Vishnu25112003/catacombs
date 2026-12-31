class_name MapArt
extends Node3D
## The ossuary as a lit 3D set behind the flat play plane (z = 0, one unit per game unit).
## The camera is slanted so that plane lands exactly where Camera2D draws it: aiming, physics
## and every sprite stay 2D, while floors gain depth and the far wall slides behind them.
## After changing SOLIDS or LAMPS, run the room job in art/build_art.py or the set will not match.

const EYE := 1800.0  # distance to the play plane; smaller leans the view more
const RISE := 230.0  # how far the eye sits above the top of the view, so floors always show their tops
const NEAR := 1500.0
const FAR := 2600.0
const SET := preload("res://assets/art/room.obj")
const SKINS := {
	"room_0": preload("res://assets/art/room_0.jpg"), "room_1": preload("res://assets/art/room_1.jpg"),
	"faces": preload("res://assets/art/faces.jpg"), "props": preload("res://assets/art/props.png"),
}
const LAMP_Z := -139.0

var _camera := Camera3D.new()


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	# With smoothed 3D edges, PowerVR phones never clear the last frame, so everything drawn piles up.
	if RenderingServer.get_video_adapter_name().contains("PowerVR"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	var room := MeshInstance3D.new()
	room.mesh = SET
	for i in SET.get_surface_count():
		var id: String = ["room_0", "room_1", "faces", "props"][i]
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/set_cutout.gdshader") if id == "props" else preload("res://shaders/set.gdshader")
		paint.set_shader_parameter("skin", SKINS[id])
		room.set_surface_override_material(i, paint)
	add_child(room)
	_add_lamps()
	_add_water()
	_camera.projection = Camera3D.PROJECTION_FRUSTUM
	add_child(_camera)
	_camera.make_current()
	# Camera2D settles after every _process, so read it at the last moment before drawing.
	RenderingServer.frame_pre_draw.connect(_follow)


func _add_lamps() -> void:
	# Only as far out as the glow can be seen: its last stretch and a square's corners would cost and show nothing.
	var disc := PackedVector3Array()
	for i in 24:
		for p in [Vector2.ZERO, Vector2.from_angle(TAU * i / 24.0), Vector2.from_angle(TAU * (i + 1) / 24.0)]:
			disc.append(Vector3(p.x, p.y, 0.0) * 175.0)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = disc
	var glow := ArrayMesh.new()
	glow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	_at_lamps(glow, preload("res://shaders/lamp.gdshader"))
	var flame := QuadMesh.new()
	flame.size = Vector2(14.4, 24.0)
	flame.center_offset = Vector3(0.0, 10.4, 0.0)
	var fire := _at_lamps(flame, preload("res://shaders/lamp_fire.gdshader"))
	fire.set_shader_parameter("body", Look.FLAME_BODY)
	fire.set_shader_parameter("core", Look.FLAME_CORE)


## One of these at every lamp.
func _at_lamps(mesh: Mesh, shader: Shader) -> ShaderMaterial:
	var lamps := MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	lamps.mesh = mesh
	lamps.instance_count = CryptMap.LAMPS.size()
	for i in CryptMap.LAMPS.size():
		var p := CryptMap.LAMPS[i]
		lamps.set_instance_transform(i, Transform3D(Basis(), Vector3(p.x, 8.0 - p.y, LAMP_Z)))
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = lamps
	node.material_override = paint
	add_child(node)
	return paint


func _add_water() -> void:
	var r := CryptMap.WATER
	var top := PlaneMesh.new()
	top.size = Vector2(r.size.x, 340)
	top.center_offset = Vector3(r.get_center().x, -r.position.y, -160)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/water_top.gdshader")
	paint.set_shader_parameter("noise", Look.noise())
	var node := MeshInstance3D.new()
	node.mesh = top
	node.material_override = paint
	add_child(node)


func _follow() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	var mid := view.get_center()
	var wide := Match.ZOOM / get_viewport().get_canvas_transform().get_scale().x  # stand further back when zoomed out, or the floors would tilt up
	var eye := EYE * wide
	var lift := view.size.y * 0.5 + RISE * wide
	var k := NEAR / EYE
	RenderingServer.camera_set_frustum(_camera.get_camera_rid(), view.size.y * k, Vector2(0, -lift * k), NEAR * wide, eye + FAR - EYE)
	RenderingServer.camera_set_transform(_camera.get_camera_rid(), Transform3D(Basis(), Vector3(mid.x, lift - mid.y, eye)))
