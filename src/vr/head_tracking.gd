extends RefCounted
## Absolute orientation, independent of the game's frame rate. Android supplies
## east, north, up in the device's natural axes, even in reverse landscape.

const ROTATION_VECTOR := 11 # Sensor.TYPE_ROTATION_VECTOR
const SENSOR_LANDSCAPE := 6 # ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE

var _display: JavaObject
var _manager: JavaObject
var _proxy: JavaObject
var _reader: Samples
var _centre := Basis.IDENTITY
var pose := Basis.IDENTITY
var ready := false

# The sensor callback runs on Android's UI thread. Copy the quaternion before
# Android recycles the event. Never read nodes or change the scene on that thread.
class Samples:
	var _values: JavaObject
	var _read: JavaObject
	var _array: JavaClass
	var _lock := Mutex.new()
	var _last := Quaternion(0, 0, 0, 0)
	var _time := 0

	func _init() -> void:
		var classes := JavaClassWrapper.wrap("java.lang.Class")
		_array = JavaClassWrapper.wrap("java.lang.reflect.Array")
		_values = classes.forName("android.hardware.SensorEvent").getField("values")
		# Object.get shadows Field.get in release builds. Resolve the Java method once.
		_read = classes.forName("java.lang.reflect.Field").getMethod("get",
			[classes.forName("java.lang.Object")])

	func onAccuracyChanged(_sensor, _accuracy) -> void:
		pass

	func onSensorChanged(event) -> void:
		var data = _read.invoke(_values, [event])
		if data == null or _array.getLength(data) < 4:
			return
		var sample := Quaternion(_array.getFloat(data, 0), _array.getFloat(data, 1),
			_array.getFloat(data, 2), _array.getFloat(data, 3))
		if not sample.is_finite() or absf(sample.length_squared() - 1.0) > 0.01:
			return
		_lock.lock()
		_last = sample
		_time = Time.get_ticks_msec()
		_lock.unlock()

	func latest() -> Quaternion:
		_lock.lock()
		var result := _last if Time.get_ticks_msec() - _time < 1000 else Quaternion(0, 0, 0, 0)
		_lock.unlock()
		return result


func configure() -> void:
	if not Engine.has_singleton("AndroidRuntime"):
		return
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return
	# Godot exports USER_LANDSCAPE, which respects rotation lock. Only this
	# activity should auto-rotate, without changing the phone's preferences.
	activity.setRequestedOrientation(SENSOR_LANDSCAPE)
	_display = activity.getWindowManager().getDefaultDisplay()
	_manager = activity.getSystemService("sensor")


func start() -> void:
	if _manager == null or _proxy != null:
		return
	var sensor = _manager.getDefaultSensor(ROTATION_VECTOR)
	if sensor == null:
		return
	_reader = Samples.new()
	_proxy = JavaClassWrapper.create_proxy(_reader, ["android.hardware.SensorEventListener"])
	if _proxy == null or not _manager.registerListener(_proxy, sensor, 10000):
		_proxy = null
		_reader = null


func stop() -> void:
	if _proxy != null:
		_manager.unregisterListener(_proxy)
	_proxy = null
	_reader = null
	ready = false


func poll() -> void:
	if _reader == null:
		return
	var sample := _reader.latest()
	ready = sample.length_squared() > 0.0
	if ready:
		# A 180-degree change never triggers a window resize.
		pose = _centre * screen_pose(sample, _display.getRotation())


static func screen_pose(sample: Quaternion, rotation: int) -> Basis:
	var east_up_south := Basis(Vector3.RIGHT, -PI / 2.0)
	return east_up_south * Basis(sample.normalized()) * Basis(Vector3.BACK, -rotation * PI / 2.0)


func recenter() -> void:
	# Only choose a new heading. Preserve the real horizon and head tilt.
	var back := Vector2(pose.z.x, pose.z.z)
	if back.length_squared() > 0.001:
		var change := Basis(Vector3.UP, -atan2(back.x, back.y))
		_centre = change * _centre
		pose = change * pose
