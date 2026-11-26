class_name GSlider
extends Control
## Instrument-style slider. Drag with the mouse or use Left / Right when focused.

signal changed(value: float)

var value := 0.5: set = _set_value
var step := 0.05
var _drag := false
var _mouse_focus := false


func _init(p_value: float = 0.5, p_size: Vector2 = Vector2(260, 34)) -> void:
	value = p_value
	custom_minimum_size = p_size
	size = p_size
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	focus_entered.connect(queue_redraw)
	focus_exited.connect(func():
		_mouse_focus = false
		queue_redraw())


func _set_value(v: float) -> void:
	value = clampf(v, 0.0, 1.0)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed:
			_mouse_focus = true
			_set_from_x(e.position.x)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_set_from_x(e.position.x)
		accept_event()
	elif (e is InputEventKey or e is InputEventJoypadButton) and e.pressed:
		var d := 0.0
		if e.is_action_pressed("ui_left"):
			d = -step
		elif e.is_action_pressed("ui_right"):
			d = step
		elif e is InputEventKey and e.keycode == KEY_HOME:
			d = -1.0
		elif e is InputEventKey and e.keycode == KEY_END:
			d = 1.0
		if d != 0.0:
			value += d
			Sfx.play("tick")
			changed.emit(value)
			accept_event()


func _set_from_x(x: float) -> void:
	var v := clampf((x - 12.0) / (size.x - 24.0), 0.0, 1.0)
	if absf(v - value) > 0.001:
		value = v
		changed.emit(value)


func _draw() -> void:
	var cy := size.y * 0.5
	var track := Rect2(12, cy - 3, size.x - 24, 6)
	draw_rect(track, Color(1, 1, 1, 0.10))
	draw_rect(Rect2(track.position, Vector2(track.size.x * value, track.size.y)), UIKit.ACCENT)
	for i in 11:
		draw_line(Vector2(track.position.x + track.size.x * i / 10.0, cy + 8), Vector2(track.position.x + track.size.x * i / 10.0, cy + 12), Color(1, 1, 1, 0.22), 1.0)
	var kx := track.position.x + track.size.x * value
	draw_colored_polygon(UIKit.chamfer(Rect2(kx - 7, cy - 11, 14, 22), 3.0), UIKit.PAPER)
	draw_polyline(UIKit.closed(UIKit.chamfer(Rect2(kx - 7, cy - 11, 14, 22), 3.0)), Color(0.07, 0.06, 0.04), 1.5, true)
	draw_line(Vector2(kx, cy - 6), Vector2(kx, cy + 6), Color(0.07, 0.06, 0.04), 1.5)
	if has_focus() and not _mouse_focus:
		UIKit.focus_ring(self, Rect2(Vector2.ZERO, size).grow(-3.0))
