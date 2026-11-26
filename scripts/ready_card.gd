class_name ReadyCard
extends CanvasLayer
## Shown when a shift is loaded. The clock is held until the player presses START, so the shift never
## begins while they are still looking for the runways. The map stays fully usable behind the card.

signal started

var hud: Hud
var map
var sim: Sim
var screens: CanvasLayer
var ui: Control
var _btn: GButton
var _t := 0.0
var _go := false


func _init(p_hud: Hud, p_map, p_sim: Sim, p_screens: CanvasLayer) -> void:
	hud = p_hud
	map = p_map
	sim = p_sim
	screens = p_screens
	layer = 15


func _ready() -> void:
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_card)
	add_child(ui)
	_btn = GButton.new("START SHIFT", "primary", Vector2(210, 52))
	_btn.keyboard_focus = false
	_btn.pressed.connect(start)
	ui.add_child(_btn)


func _card_rect() -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var cx := (150.0 + vs.x - 392.0) * 0.5
	return Rect2(cx - 250.0, 128.0, 500.0, 316.0)


func _input(e: InputEvent) -> void:
	if _go or not visible:
		return
	if e is InputEventKey and e.pressed and not e.is_echo() and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		start()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A:
		get_viewport().set_input_as_handled()
		start()


func start() -> void:
	if _go:
		return
	_go = true
	Sfx.play("confirm")
	started.emit()
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	visible = screens == null or screens.get_child_count() == 0
	var r := _card_rect()
	_btn.position = Vector2(r.get_center().x - _btn.size.x * 0.5, r.end.y - 86.0)
	ui.queue_redraw()


func _first_arrival_time() -> String:
	var best := 1e9
	for f in sim.flights:
		if not f.initial:
			best = minf(best, f.sta)
	return sim.clock_str(best) if best < 1e8 else "--:--"


func _draw_card() -> void:
	var r := _card_rect()
	UIKit.panel(ui, r, UIKit.ACCENT, Color(0.055, 0.065, 0.08, 0.95), 14.0)
	UIKit.chip(ui, "SHIFT READY", Vector2(r.position.x + 24.0, r.position.y + 20.0), UIKit.GOOD, 11)
	UIKit.display(ui, String(hud.shift_name).to_upper(), Vector2(r.position.x + 24.0, r.position.y + 78.0), 34, UIKit.INK, 2.0)
	UIKit.text(ui, "Clock %s IST   ·   %d arrivals expected   ·   first around %s" % [sim.clock_str(), sim.arr_total, _first_arrival_time()], Vector2(r.position.x + 24.0, r.position.y + 108.0), 14, UIKit.INK2, true)
	var lines := [
		"The clock is held. Have a look around the airfield first.",
		"Scroll to zoom, drag to pan, HOME resets the view. TAB selects a flight.",
		"Press START when you are ready. Time eases in gently.",
	]
	var y := r.position.y + 142.0
	for l in lines:
		UIKit.text(ui, l, Vector2(r.position.x + 24.0, y + 14.0), 13, UIKit.INK3)
		y += 24.0
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	draw_hint(r, pulse)


func draw_hint(r: Rect2, pulse: float) -> void:
	UIKit.text(ui, "ENTER or SPACE", Vector2(r.position.x, r.end.y - 18.0), 11, Color(UIKit.INK3, 0.6 + 0.4 * pulse), true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
