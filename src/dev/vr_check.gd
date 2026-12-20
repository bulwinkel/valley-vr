extends SceneTree
## Drive the real game through the same HUD and gamepad events as Android.
## Use -- --vr-preview --seed=20260903 to keep the test world out of saves.

const Tracking := preload("res://src/vr/head_tracking.gd")
const PhoneVR := preload("res://src/vr/phone_vr.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not (args.has("--vr-preview") and args.has("--seed=20260903")):
		printerr("Pass -- --vr-preview --seed=20260903")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", message)


func _button(index: JoyButton, down: bool, device := 0) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = index
	event.pressed = down
	root.push_input(event, true)


func _press(index: JoyButton, device := 0) -> void:
	_button(index, true, device)
	_button(index, false, device)


func _pose_checks() -> void:
	# These rotations put the phone upright with its long edge horizontal.
	for rotation: int in [1, 3]:
		var device := Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.BACK, rotation * PI / 2)
		var pose := Tracking.screen_pose(device.get_rotation_quaternion(), rotation)
		_check(pose.is_equal_approx(Basis.IDENTITY), "level horizon in landscape %d" % rotation)
	var tracker := Tracking.new()
	var tilt := Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.BACK, 0.08)
	tracker.pose = Basis(Vector3.UP, 0.5) * tilt
	tracker.recenter()
	_check(tracker.pose.is_equal_approx(tilt), "recentre keeps head tilt and roll")


func _run() -> void:
	_pose_checks()
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 500:
		await process_frame
		if game._world_ready:
			break
	if not game._world_ready or game.phone_vr == null:
		printerr("The world or the controller failed to start")
		quit(1)
		return
	var vr: PhoneVR = game.phone_vr
	var hud: Hud = game.hud
	var rig: CameraRig = game.camera_rig
	vr._fit_path = "user://vr-check-%d.cfg" % OS.get_process_id()
	var fit_path := vr._fit_path
	hud.close_look_offer()
	await process_frame
	game.session.role = Session.Role.HOSTING
	_press(JOY_BUTTON_START)
	_check(vr.display == null and not paused, "a host cannot pause multiplayer to enter VR")
	game.session.role = Session.Role.ALONE
	_press(JOY_BUTTON_A)
	_check(game.player._buffered_jump > 0.0, "Cross jumps in the normal view")
	hud._toggle_menu()
	_press(JOY_BUTTON_Y)
	_check(not vr.controls, "a settings panel keeps game controls inactive")
	_press(JOY_BUTTON_B)
	_check(not hud.a_panel_is_open(), "Circle closes the settings panel")
	# This menu stays open until the player walks away.
	hud.set_cafe_menu_open(true, false, 0)
	_press(JOY_BUTTON_Y)
	_check(vr.controls and hud.visible, "Triangle can reach the cafe menu in normal play")
	hud.set_cafe_menu_open(false, false, 0)
	if not vr.controls:
		quit(1)
		return
	vr._pointer.cursor = hud._build_button.get_global_rect().get_center()
	_press(JOY_BUTTON_A)
	_check(game.build_mode.active, "the normal view pointer opens the build palette")
	_press(JOY_BUTTON_A)
	_check(not game.build_mode.active, "the pointer can close the palette")
	rig.pitch = -0.17
	var distance := rig.wanted_distance
	_press(JOY_BUTTON_START)
	_check(paused and vr.adjusting and not vr.controls, "Options leaves the pointer and pauses for fit")
	_check(root.disable_3d and vr.display.eyes.size() == 2, "two eyes replace the single render")
	_check(hud.custom_viewport == vr.display.interface, "both eyes share the same interface")
	_press(JOY_BUTTON_DPAD_LEFT)
	_press(JOY_BUTTON_DPAD_UP)
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	_check(vr.fit == Vector3i(62, 102, 24), "D-pad and shoulder buttons adjust the lenses")
	vr.display.fit(Vector3i(50, 120, 0))
	_check(vr.display.material.get_shader_parameter("panel_width") <= 1.0, "the menu fits the narrowest lens setting")
	_press(JOY_BUTTON_X)
	_check(vr.fit == PhoneVR.DEFAULT_FIT, "Square resets the fit")
	_press(JOY_BUTTON_DPAD_RIGHT)
	vr._preview = false
	_press(JOY_BUTTON_A)
	_check(paused and vr.adjusting, "an unavailable sensor or controller blocks the start")
	vr._preview = true
	game.player._buffered_jump = 0.0
	_button(JOY_BUTTON_A, true)
	_check(paused and vr.adjusting, "Cross must be released before the world starts")
	_button(JOY_BUTTON_A, false)
	_check(not paused and not vr.adjusting and is_zero_approx(game.player._buffered_jump), "starting does not jump")
	await process_frame
	var left: Camera3D = vr.display.eyes[0]
	var right: Camera3D = vr.display.eyes[1]
	var baseline := right.global_position - left.global_position
	_check(baseline.is_equal_approx(left.global_basis.x * 0.064), "camera spacing follows the fitted lenses")
	_check(left.global_basis.is_equal_approx(right.global_basis), "the eye cameras stay parallel")
	var yaw := rig.yaw
	vr._steer(0.0)
	vr._steer(0.9)
	vr._steer(0.9)
	_check(is_equal_approx(rig.yaw, yaw - PI / 6.0), "holding the right stick makes one 30 degree turn")
	vr._steer(0.0)
	vr._steer(-0.9)
	_check(is_equal_approx(rig.yaw, yaw), "centering the stick arms another turn")
	vr.tracking.pose = Basis(Vector3.UP, 0.8)
	_press(JOY_BUTTON_RIGHT_STICK)
	_check(vr.tracking.pose.is_equal_approx(Basis.IDENTITY) and is_equal_approx(rig.yaw, yaw), "R3 never steers the player")
	var first := rig.first_person
	_press(JOY_BUTTON_X, 1)
	_check(rig.first_person == first, "a second controller cannot steer the session")
	_press(JOY_BUTTON_X)
	_check(rig.first_person != first, "Square switches camera in play")
	_press(JOY_BUTTON_A)
	_check(game.player._buffered_jump > 0.0, "Cross jumps in VR")
	_press(JOY_BUTTON_Y)
	vr._pointer.cursor = hud._build_button.get_global_rect().get_center()
	_press(JOY_BUTTON_A)
	_check(game.build_mode.active and vr.controls, "the stereo pointer operates a real action button")
	_press(JOY_BUTTON_A)
	_button(JOY_BUTTON_A, true)
	vr._move(Vector2(0.0, -1.0))
	_check(Input.is_action_pressed(InputActions.MOVE_FORWARD), "the left stick starts movement")
	vr._connection(0, false)
	_check(paused and vr.adjusting and not vr._pointer.pressing, "disconnect cancels a held pointer")
	_check(not Input.is_action_pressed(InputActions.MOVE_FORWARD), "disconnect releases movement")
	_press(JOY_BUTTON_A, 1)
	_check(vr.pad == 1 and not paused, "a replacement controller can resume")
	_press(JOY_BUTTON_START, 1)
	_press(JOY_BUTTON_B, 1)
	_check(not paused and not root.disable_3d and hud.visible and hud.custom_viewport == root, "exit restores the HUD and world")
	_check(not rig.headset and is_equal_approx(rig.pitch, -0.17) and rig.wanted_distance == distance, "exit restores the camera")
	hud._toggle_menu()
	hud.find_child("VRMode", true, false).pressed.emit()
	_check(vr.adjusting and vr.fit.x == 64, "the settings button restores saved lens spacing")
	_press(JOY_BUTTON_A)
	vr._preview = false
	vr._process(0.01)
	_check(paused and vr.adjusting, "stale sensor data pauses VR")
	vr._preview = true
	_press(JOY_BUTTON_A)
	vr._break_at = 0
	vr._process(0.01)
	_check(paused and vr.adjusting and vr.display.panel.title == Text.of("vr_break"), "a break pauses the world")
	_button(JOY_BUTTON_START, true)
	vr._exit_at = 1
	vr._process(0.01)
	_check(vr.display == null and not paused, "holding Options leaves VR")
	_press(JOY_BUTTON_START)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	root.push_input(tap, true)
	_check(vr.display == null and not paused, "a tap leaves setup without a controller")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fit_path))
	game._silence_every_player()
	game.queue_free()
	for i in 5:
		await process_frame
	print("Phone viewer: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
