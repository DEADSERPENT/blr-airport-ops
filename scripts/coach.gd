class_name Coach
extends CanvasLayer
## First-run guided shift. It runs on top of the live game: the screen is dimmed except for the part being
## explained, a callout says what that part is and how to use it, and the guide only moves on when the player
## has really done the thing (selected a flight, cleared it to land, ...). Nothing is a separate screen.

signal finished(skipped: bool)

const DIM_SHADER := """
shader_type canvas_item;
uniform vec4 h0 = vec4(0.0);
uniform vec4 h1 = vec4(0.0);
uniform vec4 h2 = vec4(0.0);
uniform vec4 h3 = vec4(0.0);
uniform vec2 vp_size = vec2(1600.0, 900.0);
uniform float dim = 0.62;

float edge(vec2 p, vec4 h) {
	if (h.z <= 0.0) { return 1.0; }
	vec2 c = h.xy + h.zw * 0.5;
	vec2 d = abs(p - c) - h.zw * 0.5;
	float sd = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
	return smoothstep(0.0, 7.0, sd);
}

void fragment() {
	vec2 p = UV * vp_size;
	float a = dim * edge(p, h0) * edge(p, h1) * edge(p, h2) * edge(p, h3);
	COLOR = vec4(0.015, 0.02, 0.035, a);
}
"""

var hud: Hud
var map
var sim: Sim
var screens: CanvasLayer        # while any full-screen menu is open the guide steps aside

var steps: Array = []
var idx := -1
var cur: Dictionary = {}
var freeze := true              # the shift clock is held while this is true
var fid := -1                   # the flight the guide is following
var _t := 0.0
var _holds: Array = []
var _dim: ColorRect
var _mat: ShaderMaterial
var _ui: CoachUI
var _next: GButton
var _skip: GButton
var _card := Rect2()
var _entered_at := 0.0
var _done := false


func _init(p_hud: Hud, p_map, p_sim: Sim, p_screens: CanvasLayer) -> void:
	hud = p_hud
	map = p_map
	sim = p_sim
	screens = p_screens
	layer = 15


func _ready() -> void:
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DIM_SHADER
	_mat.shader = sh
	_dim = ColorRect.new()
	_dim.material = _mat
	_dim.color = Color.WHITE
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_ui = CoachUI.new()
	_ui.coach = self
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_next = GButton.new("NEXT", "primary", Vector2(128, 42))
	_skip = GButton.new("SKIP GUIDE", "ghost", Vector2(132, 42))
	_next.keyboard_focus = false
	_skip.keyboard_focus = false
	_next.font_size = 14
	_skip.font_size = 12
	_ui.add_child(_next)
	_ui.add_child(_skip)
	_next.pressed.connect(advance)
	_skip.pressed.connect(skip)
	steps = _build_steps()
	hud.coach = self
	_goto(0)


## True while the guide is explaining something and owns the keyboard (the game's hotkeys are held back).
func blocking() -> bool:
	return not _done and not cur.is_empty() and cur.kind == "info" and visible


func _input(e: InputEvent) -> void:
	if _done or not visible or not blocking():
		return
	if not (e is InputEventKey) or not e.pressed or e.is_echo():
		return
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT:
			get_viewport().set_input_as_handled()
			Sfx.play("click")
			advance()
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			skip()


func skip() -> void:
	Sfx.play("click")
	_finish(true)


func advance() -> void:
	if _done:
		return
	if idx + 1 >= steps.size():
		_finish(false)
		return
	_goto(idx + 1)


func _goto(i: int) -> void:
	idx = i
	cur = steps[i]
	_entered_at = _t
	freeze = bool(cur.get("freeze", true))
	if cur.has("enter"):
		cur.enter.call()
	Sfx.play("tick")


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	freeze = false
	Game.set_guide_done(true)
	if hud.coach == self:
		hud.coach = null
	finished.emit(skipped)
	queue_free()


func _process(delta: float) -> void:
	if _done or cur.is_empty():
		return
	_t += delta
	# a pause menu, settings or any full-screen menu sits above the guide: hide it until that closes
	var covered := screens != null and screens.get_child_count() > 0
	visible = not covered
	if covered:
		return
	if cur.kind != "info" and cur.has("cond") and cur.cond.call():
		if _t - _entered_at > 0.4:
			advance()
			if _done:
				return
	_holds = []
	if cur.has("rects"):
		for r in cur.rects.call():
			if r is Rect2 and r.size.x > 1.0:
				_holds.append(r)
	var vs := get_viewport().get_visible_rect().size
	_dim.size = vs
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP if cur.kind == "info" else Control.MOUSE_FILTER_IGNORE
	_mat.set_shader_parameter("vp_size", vs)
	_mat.set_shader_parameter("dim", {"info": 0.66, "do": 0.34, "watch": 0.12}[cur.kind])
	for i in 4:
		var v := Vector4.ZERO
		if i < _holds.size():
			var r: Rect2 = _holds[i].grow(6.0)
			v = Vector4(r.position.x, r.position.y, r.size.x, r.size.y)
		_mat.set_shader_parameter("h%d" % i, v)
	_layout_card(vs)
	_ui.queue_redraw()


# ------------------------------------------------------------------ callout layout

func _wrap(text: String, w: float, fs: int) -> Array:
	var lines: Array = []
	var line := ""
	for word in text.split(" "):
		var test := word if line == "" else line + " " + word
		if UIKit.text_w(test, fs) > w and line != "":
			lines.append(line)
			line = word
		else:
			line = test
	if line != "":
		lines.append(line)
	return lines


func hint_lines() -> Array:
	return _wrap(String(cur.get("hint", "")), 372.0, 12)


func card_lines() -> Array:
	return _wrap(String(cur.get("body", "")), 392.0, 14)


func _layout_card(vs: Vector2) -> void:
	var lines := card_lines()
	var h := 94.0 + lines.size() * 21.0 + 78.0
	if cur.get("hint", "") != "":
		h += 22.0 + hint_lines().size() * 17.0
	var w := 436.0
	var size := Vector2(w, h)
	var spot := Rect2()
	for r in _holds:
		spot = r if spot.size == Vector2.ZERO else spot.merge(r)
	var cands: Array = []
	if spot.size != Vector2.ZERO:
		cands = [
			Vector2(spot.end.x + 26.0, spot.position.y),
			Vector2(spot.position.x - w - 26.0, spot.position.y),
			Vector2(spot.position.x, spot.end.y + 26.0),
			Vector2(spot.position.x, spot.position.y - h - 26.0),
			Vector2(spot.get_center().x - w * 0.5, spot.end.y + 26.0),
		]
	cands.append_array([Vector2(vs.x * 0.5 - w * 0.5, 110.0), Vector2(170.0, vs.y * 0.5 - h * 0.5), Vector2(vs.x * 0.5 - w * 0.5, vs.y * 0.5 - h * 0.5)])
	var choice := Rect2(Vector2(vs.x * 0.5 - w * 0.5, 110.0), size)
	var picked := false
	for c in cands:
		var r := Rect2(c, size)
		r.position.x = clampf(r.position.x, 12.0, vs.x - w - 12.0)
		r.position.y = clampf(r.position.y, 96.0 if spot.size != Vector2.ZERO else 12.0, vs.y - h - 12.0)
		var clash := false
		for hole in _holds:
			if r.intersects(hole.grow(8.0)):
				clash = true
		if not clash:
			choice = r
			picked = true
			break
	if not picked and _holds.is_empty():
		choice = Rect2(Vector2(vs.x * 0.5 - w * 0.5, vs.y * 0.5 - h * 0.5), size)
	_card = choice
	var by := _card.end.y - 56.0
	_next.visible = cur.kind == "info"
	_next.text = String(cur.get("next", "NEXT"))
	_next.position = Vector2(_card.end.x - 18.0 - _next.size.x, by)
	_skip.position = Vector2(_card.position.x + 18.0, by)
	_skip.visible = true


func card() -> Rect2:
	return _card


func holds() -> Array:
	return _holds


func pulse() -> float:
	return 0.5 + 0.5 * sin(_t * 4.5)


func step_text() -> String:
	return "STEP %d OF %d" % [idx + 1, steps.size()]


# ------------------------------------------------------------------ rectangles in screen space

func _rwy_rects() -> Array:
	var out: Array = []
	for r in sim.rwys:
		var a: Vector2 = map.world_to_screen(r.d.a)
		var b: Vector2 = map.world_to_screen(r.d.b)
		var rc := Rect2(a, Vector2.ZERO).expand(b).grow(22.0)
		out.append(rc)
	return out


func _stand_rect() -> Rect2:
	var rc := Rect2()
	var first := true
	for s in sim.stands:
		var p: Vector2 = map.world_to_screen(s.ap.pos)
		if first:
			rc = Rect2(p, Vector2.ZERO)
			first = false
		else:
			rc = rc.expand(p)
	return rc.grow(34.0)


func _plane_rect(f: Sim.Flight) -> Rect2:
	var p: Vector2 = map.world_to_screen(f.pos)
	return Rect2(p - Vector2(40, 40), Vector2(80, 80))


func _flight() -> Sim.Flight:
	return sim.fmap.get(fid) if fid >= 0 else null


func _first_arrival() -> Sim.Flight:
	for f in sim.flights:
		if f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared and not f.initial:
			return f
	return null


func _strip_rect(f: Sim.Flight) -> Rect2:
	var sl = hud.strips
	if f == null:
		return Rect2()
	for r in sl.rows:
		if r.kind == "flight" and r.f == f:
			return Rect2(sl.position + Vector2(10.0, r.y), Vector2(sl.size.x - 20.0, r.h))
	return Rect2()


func _console_rect() -> Rect2:
	var c = hud.console
	var vs := get_viewport().get_visible_rect().size
	return Rect2(c.position.x, vs.y - 214.0, c.size.x, 198.0)


func _control_rect(c: Control) -> Rect2:
	return Rect2(c.position, c.size)


func _clear_rects() -> Array:
	var out := _btn_rects()
	out.append_array(_rwy_rects())
	return out


func _btn_rects() -> Array:
	var out: Array = []
	var box := Rect2()
	for b in hud.console.btns:
		if b.visible:
			var r := Rect2(hud.console.position + b.position, b.size)
			box = r if box.size == Vector2.ZERO else box.merge(r)
	if box.size != Vector2.ZERO:
		out.append(box)
	return out


# ------------------------------------------------------------------ the script of the guide

func _build_steps() -> Array:
	var west: bool = sim.dir_sign > 0
	var rw0: String = sim.rwy_label(sim.rwys[0])
	var rw1: String = sim.rwy_label(sim.rwys[1]) if sim.rwys.size() > 1 else rw0
	var first_time := sim.clock_str(_first_sta())
	return [
		{"kind": "info", "title": "WELCOME TO THE CHAIR",
			"body": "This is your live control room. The shift clock is held while I show you around, so take your time. You will clear a real aircraft to land in about two minutes. ENTER, SPACE or the NEXT button moves on.",
			"next": "SHOW ME AROUND", "rects": func(): return []},
		{"kind": "info", "title": "THE AIRFIELD",
			"body": "The two long strips are the runways, %s and %s today. Aircraft arrive from the %s and leave the runway towards the terminals. Scroll to zoom, drag to pan, press HOME to bring the whole airfield back." % [rw0, rw1, "west (left)" if west else "east (right)"],
			"rects": func(): return _rwy_rects()},
		{"kind": "info", "title": "STANDS",
			"body": "Every aircraft needs a parking stand. Orange squares are CONTACT stands: a jet bridge, no bus needed, happier passengers. Blue squares are REMOTE stands and need a bus. The game picks the nearest free stand; you can click a free one to choose another.",
			"rects": func(): return [_stand_rect()]},
		{"kind": "info", "title": "THE CLOCK",
			"body": "Airport time in IST and the name of this shift. The thin line along the bottom of this panel shows how far through the shift you are. Your scores are counted over the whole shift.",
			"rects": func(): return [hud.top.part_rect("clock")]},
		{"kind": "info", "title": "YOUR FOUR SCORES",
			"body": "ON-TIME: flights within 15 minutes of schedule. SATISFACTION: passengers, hurt by waiting, go-arounds and remote stands. SAFETY: starts at 100 and drops for go-arounds and conflicts. REVENUE: landing fees and passengers. Green is good, red needs attention.",
			"rects": func(): return [hud.top.part_rect("kpi")]},
		{"kind": "info", "title": "WEATHER AND RUNWAYS",
			"body": "The sky over the field and the runway pair in use right now. Storms, fog and a wind shift change the rules: wider spacing, a ground stop for the crews, or the runways swapping direction. Warnings appear here and in the messages on the left.",
			"rects": func(): return [hud.top.part_rect("weather")]},
		{"kind": "info", "title": "AUTO-DISPATCH AND MENU",
			"body": "AUTO-DISPATCH is a built-in assistant. Departures mode sends ready flights out for you; Full mode runs the whole shift. Leave it OFF while you learn. MENU (also SPACE or ESC) pauses the shift and opens options and controls.",
			"rects": func(): return [hud.top.part_rect("buttons")]},
		{"kind": "info", "title": "THE TRAFFIC BOARD",
			"body": "Every flight is a strip. An AMBER stripe means it needs you now: an arrival waiting for a runway, or a departure that is ready. Tabs filter arriving, on stand and departing flights. Click a strip, or press TAB, to select that flight.",
			"rects": func(): return [_control_rect(hud.strips)]},
		{"kind": "info", "title": "GROUND CREWS",
			"body": "Buses, baggage trains, fuel trucks and tugs are shared by every aircraft on the apron. If a pool is empty, aircraft wait. Remote stands need buses, contact stands do not. Credits from finished shifts buy more crews in Upgrades.",
			"rects": func(): return [_control_rect(hud.ops)]},
		{"kind": "info", "title": "THE CONTROL PANEL",
			"body": "Select a flight and this panel slides up with its fuel, schedule and your options: LAND buttons for each runway (keys Q and E), AUTO to let the game choose (ENTER), and EXPEDITE (F) to push one flight to the front. You have a few expedite tokens each shift.",
			"rects": func(): return [_console_rect()]},
		{"kind": "watch", "title": "FIRST CALL INCOMING", "freeze": false,
			"body": "The shift clock is running now. The first aircraft will call in on its own in a moment: watch the traffic board.",
			"rects": func(): return [_control_rect(hud.strips)],
			"cond": func(): return _first_arrival() != null},
		{"kind": "do", "title": "SELECT THE ARRIVAL", "freeze": true,
			"body": "An aircraft is inbound and waiting for you. Select it.",
			"hint": "Click the amber strip, click the aircraft on the map, or press TAB.",
			"enter": func(): fid = _first_arrival().id if _first_arrival() != null else fid,
			"rects": func(): return [_strip_rect(_flight()), _plane_rect(_flight())] if _flight() != null else [],
			"cond": func(): return map.selected_id == fid},
		{"kind": "do", "title": "CLEAR IT TO LAND", "freeze": true,
			"body": "Give it a runway. A flight lands only when its runway will be free, so held flights circle and burn fuel: do not leave them waiting.",
			"hint": "Press a LAND button, click a runway on the map, or press Q or E. ENTER picks the best one.",
			"rects": _clear_rects,
			"cond": func(): return _flight() == null or _flight().cleared},
		{"kind": "watch", "title": "WATCH IT LAND", "freeze": false,
			"body": "It flies the approach, lands, vacates the runway and taxis to its stand by itself. Watch the white ribbon and the runway colour: green means reserved for a landing, amber means occupied.",
			"rects": func(): return [_plane_rect(_flight())] if _flight() != null else [],
			"cond": func(): return _flight() == null or _flight().state in [Sim.S.TAXI_IN, Sim.S.PARKED, Sim.S.DONE]},
		{"kind": "info", "title": "TAXI AND TURNAROUND",
			"body": "On the ground it follows the real BLR taxiways to its stand. Once parked, the crews start the turnaround: passengers off, cleaning, fuel and bags, boarding. The strip shows its progress. When it is finished the strip turns READY.",
			"rects": func(): return [_plane_rect(_flight()), _control_rect(hud.strips)] if _flight() != null else [_control_rect(hud.strips)]},
		{"kind": "info", "title": "SENDING FLIGHTS OUT",
			"body": "A READY flight waits for you. Select it and press a DEPART button (Q or E). A tug pushes it back, it taxis to the runway and takes off when there is a gap: about 25 seconds after each landing or takeoff. Use the gaps between landings.",
			"rects": func(): return [_control_rect(hud.strips), _console_rect()]},
		{"kind": "info", "title": "YOU HAVE THE CHAIR",
			"body": "That is everything: select, clear, watch the crews, send them out. Keep arrivals moving, stay safe, and the rest follows. MENU then HOW TO PLAY has every key whenever you need it. Good luck, Duty Manager.",
			"next": "START THE SHIFT", "rects": func(): return []},
	]


func _first_sta() -> float:
	var best := 1e9
	for f in sim.flights:
		if not f.initial:
			best = minf(best, f.sta)
	return best if best < 1e8 else 0.0


# ====================================================================== drawing

class CoachUI extends Control:
	var coach: Coach

	func _draw() -> void:
		if coach == null or coach.cur.is_empty():
			return
		var cur: Dictionary = coach.cur
		var p := coach.pulse()
		var holds: Array = coach.holds()
		for h in holds:
			var r: Rect2 = h.grow(7.0)
			draw_rect(r, Color(UIKit.ACCENT, 0.05 + 0.05 * p))
			draw_rect(r, Color(UIKit.ACCENT, 0.55 + 0.45 * p), false, 2.2)
			var l := minf(18.0, minf(r.size.x, r.size.y) * 0.4)
			for sx in [0.0, 1.0]:
				for sy in [0.0, 1.0]:
					var c := Vector2(r.position.x + r.size.x * sx, r.position.y + r.size.y * sy)
					var dx := -1.0 if sx > 0.5 else 1.0
					var dy := -1.0 if sy > 0.5 else 1.0
					draw_polyline(PackedVector2Array([c + Vector2(dx * l, 0), c, c + Vector2(0, dy * l)]), Color.WHITE, 3.0)
		var cr: Rect2 = coach.card()
		# a leader line from the callout to the thing it talks about
		if not holds.is_empty():
			var target: Rect2 = holds[0]
			var from := Vector2(clampf(target.get_center().x, cr.position.x, cr.end.x), clampf(target.get_center().y, cr.position.y, cr.end.y))
			var to := Vector2(clampf(from.x, target.position.x, target.end.x), clampf(from.y, target.position.y, target.end.y))
			if from.distance_to(to) > 14.0:
				draw_line(from, to, Color(UIKit.ACCENT, 0.9), 2.0, true)
				var d := (to - from).normalized()
				var n := d.orthogonal()
				draw_colored_polygon(PackedVector2Array([to, to - d * 12.0 + n * 6.0, to - d * 12.0 - n * 6.0]), UIKit.ACCENT)
		UIKit.panel(self, cr, UIKit.ACCENT, Color(0.055, 0.065, 0.08, 0.97), 14.0)
		var kind_col: Color = UIKit.ACCENT if cur.kind == "info" else (UIKit.GOOD if cur.kind == "do" else UIKit.BLUE)
		var chip := {"info": "GUIDE", "do": "YOUR TURN", "watch": "WATCH"}[cur.kind] as String
		UIKit.chip(self, chip, Vector2(cr.position.x + 20.0, cr.position.y + 16.0), kind_col, 10)
		UIKit.tracked(self, coach.step_text(), Vector2(cr.end.x - 128.0, cr.position.y + 28.0), 10, UIKit.INK3, 2.0)
		UIKit.display(self, String(cur.title), Vector2(cr.position.x + 20.0, cr.position.y + 66.0), 26, UIKit.INK, 1.5)
		var y := cr.position.y + 94.0
		for line in coach.card_lines():
			UIKit.text(self, line, Vector2(cr.position.x + 20.0, y + 14.0), 14, UIKit.INK2)
			y += 21.0
		if String(cur.get("hint", "")) != "":
			var hl: Array = coach.hint_lines()
			var hr := Rect2(cr.position.x + 18.0, y + 8.0, cr.size.x - 36.0, 14.0 + hl.size() * 17.0)
			draw_rect(hr, Color(UIKit.GOOD, 0.14))
			draw_rect(Rect2(hr.position, Vector2(3.0, hr.size.y)), UIKit.GOOD)
			for i in hl.size():
				UIKit.text(self, hl[i], Vector2(hr.position.x + 12.0, hr.position.y + 19.0 + i * 17.0), 12, UIKit.INK, true)
		if cur.kind != "info":
			UIKit.text(self, "The guide continues when you do it.", Vector2(cr.position.x + 160.0, cr.end.y - 30.0), 11, UIKit.INK3)
