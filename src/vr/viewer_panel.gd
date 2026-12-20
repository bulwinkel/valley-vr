extends Control
## Draw once in normal screen coordinates. The lens shader places this layer in both eyes.

const DARK := Color("0b162b")
const MINT := Color("85f5d7")
const SUN := Color("ffcc7a")
const DIM := Color("c5d7ef")
var title := ""
var hint := ""
var fit := Vector3i.ZERO
var cursor := Vector2.ZERO
var pressing := false
var controls := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _text(at: Vector2, words: String, pixels: int, colour: Color, width := 1220.0) -> void:
	var font := ThemeDB.fallback_font
	var length := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var scaled := mini(pixels, floori(pixels * width / maxf(1.0, length)))
	draw_string(font, at - Vector2(width * 0.5, 0), words, HORIZONTAL_ALIGNMENT_CENTER,
		width, scaled, colour)


func _draw() -> void:
	if not title.is_empty():
		_calibration()
	elif controls:
		draw_circle(cursor, 17.0, DARK, true, -1.0, true)
		draw_circle(cursor, 15.0, SUN if pressing else MINT, false, 5.0, true)
		draw_circle(cursor, 4.0, Color.WHITE, true, -1.0, true)
	elif not hint.is_empty():
		var centre := size * Vector2(0.5, 0.16)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(DARK, 0.85)
		style.set_corner_radius_all(26)
		var width := minf(size.x * 0.76, ThemeDB.fallback_font.get_string_size(hint,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x + 72.0)
		draw_style_box(style, Rect2(centre - Vector2(width, 66) * 0.5, Vector2(width, 66)))
		_text(centre + Vector2(0, 13), hint, 37, Color.WHITE, width - 50.0)


func _calibration() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	draw_set_transform(size * 0.5, 0, Vector2.ONE * minf(size.x / 1390.0, size.y / 720.0))
	for x in range(-960, 961, 80):
		draw_line(Vector2(x, -360), Vector2(x, 360), Color("162b42"), 2)
	for y in range(-320, 321, 80):
		draw_line(Vector2(-960, y), Vector2(960, y), Color("162b42"), 2)
	_text(Vector2(0, -246), title, 64, Color.WHITE)
	_text(Vector2(0, -180), Text.of("vr_align"), 43, DIM)
	draw_circle(Vector2.ZERO, 100, MINT, false, 6, true)
	draw_circle(Vector2.ZERO, 66, Color.WHITE, false, 3, true)
	draw_circle(Vector2.ZERO, 10, SUN, true, -1, true)
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(axis * 24, axis * 123, MINT, 3, true)
	for side: int in [-1, 1]:
		var x := side * 385.0
		_text(Vector2(x, -50), Text.of("vr_spacing" if side < 0 else "vr_size"), 36, DIM, 350)
		_text(Vector2(x, 20), "%d mm" % fit.x if side < 0 else "%d%%" % fit.y, 60, MINT)
		_text(Vector2(x, 83), "◀   ▶" if side < 0 else "▲   ▼", 37, Color.WHITE)
	_text(Vector2(0, 182), Text.format("vr_adjust", [fit.z]), 37, DIM)
	_text(Vector2(0, 257), hint, 48, SUN)
	_text(Vector2(0, 323), Text.of("vr_exit"), 35, DIM)
