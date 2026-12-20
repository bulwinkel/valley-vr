extends Node
## The Android controller works in both views. Only the single-player viewer
## pauses the game to fit the lenses or to recover a lost controller.

signal cancel_charge

const Tracking := preload("res://src/vr/head_tracking.gd")
const Stereo := preload("res://src/vr/stereo_display.gd")
const ViewerPanel := preload("res://src/vr/viewer_panel.gd")
const FIT_PATH := "user://viewer.cfg"
const DEFAULT_FIT := Vector3i(63, 100, 22)
const SNAP := PI / 6.0
const BREAK_MS := 30 * 60 * 1000
const EXIT_MS := 1500
const FINGER := 9

var hud: Hud
var rig: CameraRig
var session: Session
var tracking := Tracking.new()
var display: Stereo
var _pointer: ViewerPanel
var fit := DEFAULT_FIT
var adjusting := false
var controls := false
var pad := -1
var _starting := false
var _turn_ready := false
var _exit_at := 0
var _break_at := 0
var _help_until := 0
var _old_pitch := 0.0
var _old_distance := 0.0
var _sending_touch := false
var _was_paused := false
var _preview := not OS.has_feature("android") and OS.get_cmdline_user_args().has("--vr-preview")
var _fit_path := "user://viewer-preview.cfg" if _preview else FIT_PATH

func _ready() -> void:
	process_priority = 110 # After CameraRig and the moving rides.
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false)
	tracking.configure()
	Input.joy_connection_changed.connect(_connection)


func attach(interface: Hud) -> void:
	if is_instance_valid(hud):
		stop()
	hud = interface
	hud.vr_requested.connect(open)


func open() -> void:
	if display != null:
		return
	if session.is_networked():
		hud.announce(Text.of("vr_alone"))
		return
	_release_flat_pad()
	while hud.close_top_panel():
		pass
	_was_paused = get_tree().paused
	_old_pitch = rig.pitch
	_old_distance = rig.wanted_distance
	rig.headset = true
	rig.pitch = deg_to_rad(-16.0)
	rig.wanted_distance = CameraRig.ARM_LENGTH
	hud.headset_controls(true)
	var config := ConfigFile.new()
	fit = DEFAULT_FIT
	if config.load(_fit_path) == OK:
		var saved = config.get_value("viewer", "fit", DEFAULT_FIT)
		if saved is Vector3i:
			fit = saved.clamp(Vector3i(50, 80, 0), Vector3i(75, 120, 50))
	display = Stereo.new()
	display.hud = hud
	add_child(display)
	display.fit(fit)
	tracking.start()
	set_process(true)
	_pause(Text.of("ui_vr"))


func _pause(title: String) -> void:
	_clear_input()
	adjusting = true
	get_tree().paused = true
	hud.hide()
	display.setup(title)
	_setup_hint()


func _setup_hint() -> void:
	var hint := Text.of("vr_start")
	if not _preview:
		if Input.get_connected_joypads().is_empty():
			hint = Text.of("vr_pad")
		elif not tracking.ready:
			hint = Text.of("vr_sensor")
	_hint(hint)


func _hint(words: String) -> void:
	if display.panel.hint != words:
		display.panel.hint = words
		display.panel.queue_redraw()


func _play() -> void:
	_starting = false
	var file := ConfigFile.new()
	file.set_value("viewer", "fit", fit)
	if file.save(_fit_path) != OK:
		push_warning("Could not save VR lens settings.")
	tracking.recenter()
	adjusting = false
	_turn_ready = false
	_break_at = Time.get_ticks_msec() + BREAK_MS
	_help_until = Time.get_ticks_msec() + 6500
	display.setup("")
	_show_controls(controls)
	display.follow(rig, tracking.pose)
	get_tree().paused = _was_paused


func stop() -> void:
	if display == null:
		_release_flat_pad()
		return
	_clear_input()
	_pointer = null
	set_process(false)
	tracking.stop()
	adjusting = false
	controls = false
	pad = -1
	get_tree().paused = _was_paused
	rig.headset = false
	rig.pitch = _old_pitch
	rig.wanted_distance = _old_distance
	hud.show()
	hud.headset_controls(false)
	display.free()
	display = null


func _exit_tree() -> void:
	tracking.stop()
	if pad != -1:
		_move(Vector2.ZERO)
	if display != null:
		get_tree().paused = _was_paused


func _connection(device: int, connected: bool) -> void:
	if connected or device != pad:
		return
	if display == null:
		_release_flat_pad()
	else:
		pad = -1
		_pause(Text.of("vr_resume"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if display == null:
			_release_flat_pad()
			return
		_pause(Text.of("vr_resume"))
		tracking.stop()
	elif display != null and (what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN):
		tracking.start()


func _release_flat_pad() -> void:
	if pad == -1:
		return
	_clear_input()
	if controls:
		_show_controls(false)
	pad = -1
	set_process(false)


func _input(event: InputEvent) -> void:
	if _sending_touch:
		return
	if display == null:
		# Leave the touchscreen and keyboard alone until a stick moves or a
		# button is pressed. A real finger hands control straight back.
		if event is InputEventScreenTouch and event.pressed:
			_release_flat_pad()
			return
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
			open()
			get_viewport().set_input_as_handled()
			return
		if pad == -1:
			var moved: bool = (event is InputEventJoypadMotion
				and event.axis <= JOY_AXIS_RIGHT_Y and absf(event.axis_value) > 0.18)
			if not moved and not (event is InputEventJoypadButton and event.pressed):
				return
			pad = event.device
			set_process(true)
		if event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton:
		if pad == -1 or event.device == pad:
			_button(event.button_index, event.pressed, event.device)
		get_viewport().set_input_as_handled()
	elif display != null and (event is InputEventScreenTouch or event is InputEventScreenDrag
			or event is InputEventMouse or event is InputEventJoypadMotion):
		# Physical taps leave setup. Only the controller can touch the game
		# after the phone is in the viewer.
		if adjusting and event is InputEventScreenTouch and event.pressed:
			stop()
		get_viewport().set_input_as_handled()


func _button(button: int, down: bool, device: int) -> void:
	if button == JOY_BUTTON_START:
		if display == null:
			return
		if down:
			if not adjusting:
				_pause(Text.of("vr_resume"))
			_exit_at = Time.get_ticks_msec() + EXIT_MS
		else:
			_exit_at = 0
		return
	if adjusting:
		if button == JOY_BUTTON_A:
			var can_play := _preview or (tracking.ready and device in Input.get_connected_joypads())
			if down and can_play:
				pad = device
				_starting = true
			elif not down and _starting and can_play and device == pad:
				_play() # Release Cross before unpausing so it cannot also jump.
		elif down and button == JOY_BUTTON_B:
			stop()
		elif down:
			_adjust(button)
		return
	if display == null and not controls and hud.gamepad_blocked():
		if down and (button == JOY_BUTTON_B or (button == JOY_BUTTON_A and hud.look_offer_open())):
			hud.close_top_panel()
		return
	if button == JOY_BUTTON_A:
		if controls:
			_touch(down)
		elif down:
			hud.jump_pressed.emit()
	elif down and not (controls and _pointer.pressing):
		match button:
			JOY_BUTTON_RIGHT_STICK:
				if display != null:
					tracking.recenter()
			JOY_BUTTON_Y:
				_show_controls(not controls)
			JOY_BUTTON_B:
				if hud.is_asking():
					hud.stop_asking()
					hud.refused.emit()
				elif not hud.close_top_panel():
					_show_controls(false)
			JOY_BUTTON_X:
				hud.view_toggled.emit()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				rig.snap_turn(SNAP if button == JOY_BUTTON_LEFT_SHOULDER else -SNAP)


func _adjust(button: int) -> void:
	match button:
		JOY_BUTTON_DPAD_LEFT: fit.x = maxi(fit.x - 1, 50)
		JOY_BUTTON_DPAD_RIGHT: fit.x = mini(fit.x + 1, 75)
		JOY_BUTTON_DPAD_UP: fit.y = mini(fit.y + 2, 120)
		JOY_BUTTON_DPAD_DOWN: fit.y = maxi(fit.y - 2, 80)
		JOY_BUTTON_LEFT_SHOULDER: fit.z = maxi(fit.z - 2, 0)
		JOY_BUTTON_RIGHT_SHOULDER: fit.z = mini(fit.z + 2, 50)
		JOY_BUTTON_X: fit = DEFAULT_FIT
		_: return
	display.fit(fit)


func _show_controls(showing: bool) -> void:
	controls = showing
	if display != null:
		hud.visible = showing
		_pointer = display.panel
		_pointer.controls = showing
		_pointer.queue_redraw()
	elif showing:
		hud.headset_controls(true)
		_pointer = ViewerPanel.new()
		_pointer.controls = true
		hud.add_child(_pointer)
	elif _pointer != null:
		_pointer.queue_free()
		_pointer = null
		hud.headset_controls(false)
	_turn_ready = false
	if showing:
		_pointer.cursor = get_viewport().get_visible_rect().size * 0.5
		hud.announce(Text.of("vr_pointer"), 4.0)


func _clear_input() -> void:
	_starting = false
	_exit_at = 0
	cancel_charge.emit()
	if _pointer != null and _pointer.pressing:
		_touch(false, true)
	_move(Vector2.ZERO)


# Send the same press, drag, release and cancellation events as the touchscreen.
# This also keeps the original hold-to-buy and hold-to-remove safeguards.
func _touch(down: bool, cancel := false) -> void:
	if _pointer.pressing == down:
		return
	_pointer.pressing = down
	_pointer.queue_redraw()
	var tap := InputEventScreenTouch.new()
	tap.index = FINGER
	tap.position = _pointer.cursor
	tap.pressed = down
	tap.canceled = cancel
	_send(tap)


func _send(event: InputEvent) -> void:
	_sending_touch = true
	get_viewport().push_input(event, true)
	_sending_touch = false


func _point(stick: Vector2, delta: float) -> void:
	if stick.is_zero_approx():
		return
	var size := get_viewport().get_visible_rect().size
	var old := _pointer.cursor
	var speed := size.y * 1.5 * stick.length()
	var point := (old + stick * speed * delta).clamp(Vector2.ZERO, size - Vector2.ONE)
	_pointer.cursor = point
	_pointer.queue_redraw()
	if _pointer.pressing:
		var drag := InputEventScreenDrag.new()
		drag.index = FINGER
		drag.position = point
		drag.relative = point - old
		drag.screen_relative = drag.relative
		_send(drag)


static func _stick(device: int, x: JoyAxis, y: JoyAxis) -> Vector2:
	var raw := Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y))
	return raw.normalized() * clampf((raw.length() - 0.18) / 0.82, 0.0, 1.0)


func _move(stick: Vector2) -> void:
	_axis(InputActions.MOVE_LEFT, -stick.x)
	_axis(InputActions.MOVE_RIGHT, stick.x)
	_axis(InputActions.MOVE_FORWARD, -stick.y)
	_axis(InputActions.MOVE_BACK, stick.y)


func _axis(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _steer(turn: float) -> void:
	if absf(turn) < 0.25:
		_turn_ready = true
	elif _turn_ready and absf(turn) > 0.65:
		rig.snap_turn(-signf(turn) * SNAP)
		_turn_ready = false


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if display != null:
		if _exit_at > 0 and now >= _exit_at:
			stop()
			return
		tracking.poll()
		if adjusting:
			_setup_hint()
			return
		if now >= _break_at or (not _preview and not tracking.ready):
			_pause(Text.of("vr_break" if now >= _break_at else "vr_resume"))
			return
	elif get_tree().paused or (not controls and hud.gamepad_blocked()):
		_move(Vector2.ZERO)
		return
	if hud.is_asking() and not controls:
		_show_controls(true)
	_move(_stick(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y))
	var right := _stick(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if controls:
		_point(right, minf(delta, 0.05))
	elif display == null:
		if not right.is_zero_approx():
			rig.orbit(right * Vector2(375.0, 250.0) * minf(delta, 0.05))
	else:
		_steer(right.x)
		_hint(Text.of("vr_help") if now < _help_until else hud.current_message())
	if display != null:
		display.follow(rig, tracking.pose)
