class_name GToggle
extends Control
## Switch with ON / OFF legends. Click, or Enter / Space when focused.

signal changed(on: bool)

var on := false: set = _set_on
var _mouse_focus := false
var _pos := 0.0           # animated knob position 0..1


func _init(p_on: bool = false, p_size: Vector2 = Vector2(108, 34)) -> void:
	on = p_on
	_pos = 1.0 if p_on else 0.0
	custom_minimum_size = p_size
	size = p_size
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	focus_entered.connect(queue_redraw)
	focus_exited.connect(func():
		_mouse_focus = false
		queue_redraw())


func _set_on(v: bool) -> void:
	on = v
	queue_redraw()


func _process(delta: float) -> void:
	var target := 1.0 if on else 0.0
	if Game.setting("reduce_motion"):
		_pos = target
	else:
		_pos = move_toward(_pos, target, delta * 9.0)
	queue_redraw()


func toggle() -> void:
	on = not on
	Sfx.play("click")
	changed.emit(on)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_mouse_focus = true
		toggle()
		accept_event()
	elif (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not e.is_echo() and e.is_action_pressed("ui_accept"):
		toggle()
		accept_event()


func _draw() -> void:
	var r := Rect2(Vector2(0, 3), size - Vector2(0, 6))
	var face := Color(UIKit.ACCENT, 0.9).lerp(Color(0.12, 0.13, 0.16), 1.0 - _pos)
	draw_colored_polygon(UIKit.chamfer(r, 4.0), face)
	draw_polyline(UIKit.closed(UIKit.chamfer(r, 4.0)), UIKit.ACCENT if on else Color(0.34, 0.38, 0.45), 1.5, true)
	var kw := r.size.x * 0.5 - 4.0
	var kx := lerpf(r.position.x + 3.0, r.end.x - kw - 3.0, _pos)
	draw_colored_polygon(UIKit.chamfer(Rect2(kx, r.position.y + 3.0, kw, r.size.y - 6.0), 3.0), UIKit.PAPER if on else Color(0.32, 0.35, 0.42))
	UIKit.text(self, "ON", Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 5.0), 12, Color(0.08, 0.07, 0.03, 0.9 * _pos), true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x * 0.5)
	UIKit.text(self, "OFF", Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + 5.0), 12, Color(UIKit.INK3, 1.0 - _pos), true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x * 0.5)
	if has_focus() and not _mouse_focus:
		UIKit.focus_ring(self, r)
