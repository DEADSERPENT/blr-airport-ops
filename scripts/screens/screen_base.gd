class_name ScreenBase
extends Control
## Shared behaviour for full-screen menus: fade, layout hook, button helper, headers.

signal done(result)

var vs := Vector2(1600, 900)
var _closing := false
var blur_backdrop := true        # frosted blur of the live airfield behind full-screen menus
var esc_enabled := false
var esc_result = null
var primary: GButton           # Enter triggers this when no button has keyboard focus
var first_focus: Control       # grabbed once the screen is built


var _stick := Vector2i.ZERO


## One direction step from arrows, the D-pad, or a flick of the left stick (edge-triggered).
func nav_dir(e: InputEvent) -> Vector2i:
	if e is InputEventJoypadMotion:
		var ax: int = e.axis
		if ax != JOY_AXIS_LEFT_X and ax != JOY_AXIS_LEFT_Y:
			return Vector2i.ZERO
		var v := 0
		if absf(e.axis_value) > 0.6:
			v = 1 if e.axis_value > 0.0 else -1
		var old := _stick
		if ax == JOY_AXIS_LEFT_X:
			_stick.x = v
			return Vector2i(v, 0) if (v != 0 and old.x != v) else Vector2i.ZERO
		_stick.y = v
		return Vector2i(0, v) if (v != 0 and old.y != v) else Vector2i.ZERO
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not e.is_echo():
		if e.is_action_pressed("ui_left"): return Vector2i(-1, 0)
		if e.is_action_pressed("ui_right"): return Vector2i(1, 0)
		if e.is_action_pressed("ui_up"): return Vector2i(0, -1)
		if e.is_action_pressed("ui_down"): return Vector2i(0, 1)
	return Vector2i.ZERO


func _input(e: InputEvent) -> void:
	if _closing or not (e is InputEventKey or e is InputEventJoypadButton) or not e.pressed or e.is_echo():
		return
	if esc_enabled and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play("click")
		close(esc_result)
	elif primary != null and e.is_action_pressed("ui_accept"):
		var fo := get_viewport().gui_get_focus_owner()
		if fo is GButton or fo is GToggle or fo is GSlider:
			return
		get_viewport().set_input_as_handled()
		if not primary.disabled:
			Sfx.play("click")
			primary.pressed.emit()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var calm: bool = Game.setting("reduce_motion")
	modulate.a = 1.0 if calm else 0.0
	if not calm:
		create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	get_viewport().size_changed.connect(_do_layout)
	_build()
	if blur_backdrop:
		var gb := GlassBlur.new(3.2, 0.50)
		gb.set_anchors_preset(Control.PRESET_FULL_RECT)
		gb.show_behind_parent = true   # the screen draws its own content before its children, so the blur must sit behind it
		gb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(gb)
		move_child(gb, 0)
	_do_layout()
	if first_focus != null:
		first_focus.grab_focus.call_deferred()


func _do_layout() -> void:
	vs = get_viewport_rect().size
	# the screen container has no size of its own, so each screen fills the viewport explicitly;
	# a 0x0 screen never receives mouse clicks (profile chip, story and profile cards)
	position = Vector2.ZERO
	size = vs
	_relayout()
	queue_redraw()


func _build() -> void:
	pass


func _relayout() -> void:
	pass


func btn(text: String, kind: String, sz: Vector2, cb: Callable) -> GButton:
	var b := GButton.new(text, kind, sz)
	b.pressed.connect(cb)
	add_child(b)
	return b


func close(result = null) -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.18)
	tw.tween_callback(func():
		done.emit(result)
		queue_free())


func scrim(strength: float = 0.82) -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.015, 0.03, 0.06, strength))


func header(title: String, sub: String = "", y: float = 56.0) -> void:
	var fs := 44
	var w := UIKit.display(self, title, Vector2(64, y + 4.0), fs, UIKit.INK, 3.0)
	draw_rect(Rect2(64, y + 14.0, 72, 3), UIKit.ACCENT)
	draw_line(Vector2(144, y + 15.5), Vector2(vs.x - 64.0, y + 15.5), Color(1, 1, 1, 0.10), 1.0)
	if sub != "":
		UIKit.text(self, sub, Vector2(64, y + 44), 15, UIKit.INK2, true)


func footer() -> void:
	pass
