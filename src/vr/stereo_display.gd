extends CanvasLayer

const ViewerPanel := preload("res://src/vr/viewer_panel.gd")
const LensShader := preload("res://src/vr/lenses.gdshader")
# 162.9 mm diagonal, 2340 x 1080, measured across the full display.
const WIDTH_MM := 147.9
const FOV := 96.0

var panel := ViewerPanel.new()
var material := ShaderMaterial.new()
var eyes: Array[Camera3D] = []
var _shadows: Array[DirectionalLight3D] = []
var interface := SubViewport.new()
var hud: Hud
var _was_disabled := false
var _ipd := 0.063

func _ready() -> void:
	layer = 100
	var root := get_viewport()
	_was_disabled = root.disable_3d
	root.disable_3d = true
	# Avoid rendering the sun's cascaded shadow maps for both cameras.
	for light: DirectionalLight3D in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
		if light.shadow_enabled:
			_shadows.append(light)
			light.shadow_enabled = false
	material.shader = LensShader
	material.set_shader_parameter("half_fov_tan", tan(deg_to_rad(FOV * 0.5)))
	for side: String in ["left_view", "right_view"]:
		var view := SubViewport.new()
		view.name = side
		view.world_3d = root.world_3d
		view.gui_disable_input = true
		view.audio_listener_enable_3d = false
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.mesh_lod_threshold = 8.0
		add_child(view)
		var camera := Camera3D.new()
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		camera.fov = FOV
		view.add_child(camera)
		camera.make_current()
		eyes.append(camera)
		material.set_shader_parameter(side, view.get_texture())
	interface.disable_3d = true
	interface.transparent_bg = true
	interface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(interface)
	hud.custom_viewport = interface
	var top := CanvasLayer.new()
	top.layer = 10
	interface.add_child(top)
	top.add_child(panel)
	material.set_shader_parameter("controls", interface.get_texture())
	var screen := ColorRect.new()
	screen.material = material
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	root.size_changed.connect(_resize)
	_resize()


func _exit_tree() -> void:
	var root := get_viewport()
	if is_instance_valid(hud):
		hud.custom_viewport = root
	root.disable_3d = _was_disabled
	for light in _shadows:
		if is_instance_valid(light):
			light.shadow_enabled = true


func _resize() -> void:
	var screen := Vector2(get_window().size)
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	material.set_shader_parameter("display_mm", screen * WIDTH_MM / screen.x)
	interface.size = Vector2i(get_viewport().get_visible_rect().size.round())
	var pixels := clampi(roundi(minf(screen.x * 0.5, screen.y) * 0.75), 400, 960)
	for eye in eyes:
		(eye.get_parent() as SubViewport).size = Vector2i(pixels, pixels)


func fit(settings: Vector3i) -> void:
	panel.fit = settings
	_ipd = settings.x * 0.001
	var focal := settings.y * 0.4
	var curve := settings.z * 0.01
	material.set_shader_parameter("spacing_mm", float(settings.x))
	material.set_shader_parameter("focal_mm", focal)
	material.set_shader_parameter("curve", curve)
	# The two halves of the screen meet at the nose. Leave room for the
	# cursor at both edges even with narrow spacing and a large picture.
	var limit := (minf(settings.x, WIDTH_MM - settings.x) * 0.5 - 1.0) / focal
	var r2 := limit * limit
	var reach := limit * (1.0 + curve * r2 * (1.0 + 0.5 * r2)) - _ipd * 0.5 / 2.4
	material.set_shader_parameter("panel_width", minf(1.56, 2.0 * reach))
	panel.queue_redraw()


func setup(title: String) -> void:
	panel.title = title
	panel.queue_redraw()
	material.set_shader_parameter("setup", not title.is_empty())
	for eye in eyes:
		(eye.get_parent() as SubViewport).render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if title.is_empty() else SubViewport.UPDATE_DISABLED
		)


func follow(rig: CameraRig, head: Basis) -> void:
	# Keep the game's spring arm, collision handling and first-person eye height.
	# The separate yaw keeps walking, steering and building independent of gaze.
	var direction := Basis(Vector3.UP, rig.yaw) * head
	for i in eyes.size():
		var eye := eyes[i]
		var offset := direction.x * (i - 0.5) * _ipd
		eye.global_transform = Transform3D(direction, rig.camera.global_position + offset)
		eye.far = rig.camera.far
		eye.cull_mask = rig.camera.cull_mask
