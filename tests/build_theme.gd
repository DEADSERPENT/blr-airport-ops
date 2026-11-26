extends SceneTree
## Builds the central UI Theme resource (res://assets/ui_theme.tres).
## Run:  godot --headless --path . --script res://tests/build_theme.gd
## Edit the colours / sizes here (or open the .tres in the Godot editor) and every standard Control follows.

const INK := Color("f1f3f7")
const INK2 := Color("b6bfcc")
const INK3 := Color("8c97a8")
const AMBER := Color("ffb400")
const FACE := Color(0.105, 0.118, 0.138, 0.96)
const FACE_HI := Color(0.17, 0.19, 0.22, 0.98)
const EDGE := Color(0.34, 0.38, 0.45, 0.9)


func _box(fill: Color, edge: Color, border: int = 1, radius: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.anti_aliasing = true
	return s


func _init() -> void:
	var t := Theme.new()
	var body: Font = load("res://assets/fonts/Barlow-Medium.ttf")
	var bold: Font = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	t.default_font = body
	t.default_font_size = 15
	# Label / RichTextLabel
	t.set_color("font_color", "Label", INK)
	t.set_font("font", "Label", body)
	t.set_font_size("font_size", "Label", 15)
	# Button
	t.set_font("font", "Button", bold)
	t.set_font_size("font_size", "Button", 17)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", INK3)
	t.set_stylebox("normal", "Button", _box(FACE, EDGE))
	t.set_stylebox("hover", "Button", _box(FACE_HI, AMBER))
	t.set_stylebox("pressed", "Button", _box(Color(AMBER, 0.25), AMBER, 2))
	t.set_stylebox("disabled", "Button", _box(Color(0.1, 0.11, 0.13, 0.9), Color(0.22, 0.24, 0.28)))
	var focus := _box(Color(0, 0, 0, 0), Color.WHITE, 2, 6)
	t.set_stylebox("focus", "Button", focus)
	# CheckButton / CheckBox follow the same text colours
	for cls in ["CheckButton", "CheckBox"]:
		t.set_font("font", cls, body)
		t.set_color("font_color", cls, INK)
		t.set_color("font_hover_color", cls, INK)
		t.set_color("font_pressed_color", cls, AMBER)
	# HSlider
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_content_margin_all(0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# panels and tooltips
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.07, 0.08, 0.095, 0.9), EDGE))
	t.set_stylebox("panel", "TooltipPanel", _box(Color(0.06, 0.07, 0.085, 0.96), AMBER))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", 13)
	# line edit
	t.set_stylebox("normal", "LineEdit", _box(Color(0.05, 0.06, 0.075), EDGE))
	t.set_stylebox("focus", "LineEdit", _box(Color(0.05, 0.06, 0.075), AMBER, 2))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", AMBER)
	var err := ResourceSaver.save(t, "res://assets/ui_theme.tres")
	print("ui_theme.tres saved: ", error_string(err))
	quit()
