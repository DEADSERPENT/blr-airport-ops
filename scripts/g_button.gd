class_name GButton
extends Control
## Instrument-key button: flat graphite or amber key that rises on hover and sinks when pressed,
## with a white keyboard focus ring. Enter / Space activate it when focused.

signal pressed

var text := ""
var sub := ""
var kind := "primary"          # primary | ghost | danger | good | amber
var accent := UIKit.ACCENT
var font_size := 15
var disabled := false: set = _set_disabled
var toggled := false: set = _set_toggled
var icon_name := ""
var arrow := false              # draws a direction arrow on the right, like a wayfinding sign
var hover := 0.0:
	set(v):
		hover = v
		queue_redraw()
var down := false
var keyboard_focus := true      # false for HUD buttons so hotkeys keep working
var _mouse_focus := false
var _tw: Tween


func _init(p_text: String = "", p_kind: String = "primary", p_size: Vector2 = Vector2(160, 44)) -> void:
	text = p_text
	kind = p_kind
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	match kind:
		"danger": accent = UIKit.BAD
		"good": accent = UIKit.GOOD
		"amber": accent = UIKit.AMBER


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL if keyboard_focus else Control.FOCUS_NONE
	mouse_entered.connect(func():
		_anim(1.0)
		if not disabled:
			Sfx.play("hover"))
	mouse_exited.connect(func():
		down = false
		_anim(0.0))
	focus_entered.connect(func():
		if not _mouse_focus:
			Sfx.play("tick")
		queue_redraw())
	focus_exited.connect(func():
		_mouse_focus = false
		queue_redraw())


func _set_disabled(v: bool) -> void:
	disabled = v
	mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
	queue_redraw()


func _set_toggled(v: bool) -> void:
	toggled = v
	queue_redraw()


func _anim(to: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "hover", to, 0.10)


func _gui_input(e: InputEvent) -> void:
	if disabled:
		if e is InputEventMouseButton and e.pressed:
			Sfx.play("error")
		return
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not e.is_echo() and e.is_action_pressed("ui_accept"):
		Sfx.play("click")
		pressed.emit()
		accept_event()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_mouse_focus = true
			down = true
			queue_redraw()
			accept_event()
		elif down:
			down = false
			queue_redraw()
			if Rect2(Vector2.ZERO, size).has_point(e.position):
				Sfx.play("click")
				pressed.emit()
			accept_event()


func _draw() -> void:
	# a flat key: it rises 1px on hover and sinks 2px when pressed
	var dy := 2.0 if down else (-1.0 * hover)
	var face_r := Rect2(Vector2(0, 2.0 + dy), size - Vector2(0, 3.0))
	var primary := kind == "primary"
	var colored := kind in ["danger", "good", "amber"]
	var outline := toggled and kind == "ghost"
	var face := Color(0.105, 0.118, 0.138, 0.96)
	var ink := UIKit.INK
	var sub_col := UIKit.INK3
	var edge := Color(0.34, 0.38, 0.45, 0.9)
	if primary:
		face = UIKit.ACCENT.lerp(Color.WHITE, 0.12 * hover)
		ink = Color(0.08, 0.07, 0.03)
		sub_col = Color(0.30, 0.22, 0.04)
		edge = Color(0.62, 0.42, 0.0)
	elif colored:
		face = accent.lerp(Color.WHITE, 0.10 * hover)
		ink = Color.WHITE if kind == "danger" else Color(0.07, 0.07, 0.05)
		sub_col = Color(1, 1, 1, 0.75) if kind == "danger" else Color(0.15, 0.15, 0.1, 0.85)
		edge = accent.darkened(0.35)
	elif outline:
		face = Color(UIKit.ACCENT, 0.16)
		ink = UIKit.ACCENT
		edge = UIKit.ACCENT
	else:
		face = face.lerp(Color(0.17, 0.19, 0.22, 0.98), hover)
		if hover > 0.01:
			edge = edge.lerp(Color(UIKit.ACCENT, 0.9), hover)
	if disabled:
		face = Color(0.10, 0.11, 0.13, 0.9)
		ink = UIKit.INK3
		sub_col = UIKit.INK3
		edge = Color(0.22, 0.24, 0.28)
	draw_colored_polygon(UIKit.chamfer(Rect2(Vector2(0, 4.0), size - Vector2(0, 3.0)), 4.0), Color(0, 0, 0, 0.5))
	draw_colored_polygon(UIKit.chamfer(face_r, 4.0), face)
	draw_polyline(UIKit.closed(UIKit.chamfer(face_r, 4.0)), edge, 1.5, true)
	if has_focus() and not _mouse_focus and not disabled:
		UIKit.focus_ring(self, face_r)
	var f := font_size
	var cy := face_r.position.y + face_r.size.y * 0.5
	var x_off := 0.0
	if arrow:
		UIKit.icon(self, "arrow", Vector2(size.x - 34.0, cy), 28, ink, 2.0)
	if icon_name != "":
		x_off = 18.0
		UIKit.icon(self, icon_name, Vector2(34.0, cy), 34, ink, 1.8)
	if sub != "":
		UIKit.text(self, text, Vector2(x_off, cy - 1.0), f, ink, true, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UIKit.text(self, sub, Vector2(x_off, cy + 15.0), int(f * 0.78), sub_col, true, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	else:
		UIKit.text(self, text, Vector2(x_off, cy + f * 0.36), f, ink, true, HORIZONTAL_ALIGNMENT_CENTER, size.x)
