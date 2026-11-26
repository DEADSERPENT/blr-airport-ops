class_name Hud
extends CanvasLayer
## In-game HUD. Everything is custom-drawn in the Deadserpent Studios style.

signal speed_changed(mult: int)
signal menu_requested
signal assist_changed(level: int)

var sim: Sim
var map
var root: Control
var top: TopBar
var strips: StripList
var console: ConsolePanel
var ops: OpsPanel
var hint: NextHint
var toasts: Toasts
var _mode_seen := -1
var speed := 1                 # 1 = the shift is running, 0 = held (ready screen, guide, pause menu)
var coach: Node                # the first-run guide; while it explains something it owns the keyboard
var _paint_t := 0.0
var shift_name := ""
var assist := 0


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	top = TopBar.new(self)
	strips = StripList.new(self)
	console = ConsolePanel.new(self)
	ops = OpsPanel.new(self)
	toasts = Toasts.new(self)
	hint = NextHint.new(self)
	for c in [strips, ops, console, top]:
		var gb := GlassBlur.new(2.8, 0.40)
		gb.follow = c
		root.add_child(gb)
	for c in [strips, ops, console, top, toasts, hint]:
		root.add_child(c)
	root.get_viewport().size_changed.connect(layout)
	layout()


func bind(p_sim: Sim, p_map, p_name: String) -> void:
	sim = p_sim
	map = p_map
	shift_name = p_name
	toasts.items.clear()
	strips.scroll = 0.0
	console.refresh_selection(null)
	set_speed(1)
	layout()


func layout() -> void:
	var vs := root.get_viewport_rect().size
	top.position = Vector2(16, 12)
	top.size = Vector2(vs.x - 32, 72)
	top.layout()
	strips.position = Vector2(vs.x - 376, 100)
	strips.size = Vector2(360, vs.y - 116)
	var adv := hud_mode() == 2
	ops.size = Vector2(330, 296 + (52 if adv else 0))
	ops.position = Vector2(16, vs.y - ops.size.y - 16.0)
	ops.visible = hud_mode() >= 1
	console.position = Vector2(362, vs.y - 214)
	console.size = Vector2(vs.x - 362 - 392, console.h_cur)
	console.layout()
	toasts.size = Vector2(340, 300)
	toasts.position = Vector2(16, 96)
	hint.position = Vector2(376, 98)
	hint.size = Vector2(maxf(240.0, vs.x - 392.0 - 376.0 - 16.0), 62)
	if map:
		map.margin_right = 392.0
		map.margin_left = 150.0 if hud_mode() >= 1 else 16.0


## One plain sentence about what to do next, or {} when nothing needs the player right now.
func next_hint() -> Dictionary:
	if sim == null or map == null or (not Game.setting("hints") and hud_mode() != 0):
		return {}
	var S := Sim.S
	var sel: Sim.Flight = map.selected()
	if sel != null:
		if sel.state in [S.INBOUND, S.HOLDING] and not sel.cleared:
			return {"text": "Clear %s to land." % sel.call_in, "keys": "Q / E choose a runway  ·  ENTER lets the game choose  ·  F expedite", "kind": "act"}
		if sel.state == S.READY:
			return {"text": "Send %s out." % sel.call_out, "keys": "Q / E choose a departure runway  ·  ENTER lets the game choose", "kind": "act"}
		return {}
	var waiting: Sim.Flight = null
	var ready: Sim.Flight = null
	for f in sim.flights:
		if f.state in [S.INBOUND, S.HOLDING] and not f.cleared:
			if waiting == null or (f.emergency and not waiting.emergency) or (f.emergency == waiting.emergency and f.hold_t > waiting.hold_t):
				waiting = f
		elif f.state == S.READY and ready == null:
			ready = f
	if waiting != null and waiting.emergency:
		return {"text": "MAYDAY: %s needs a runway now." % waiting.call_in, "keys": "TAB selects it, then Q / E", "kind": "bad"}
	if waiting != null and sim.airshow:
		return {"text": "Airspace is restricted: arrivals must hold.", "keys": "Send ready departures out meanwhile", "kind": "info"}
	if waiting != null:
		return {"text": "Clear %s to land." % waiting.call_in, "keys": "TAB selects it  ·  then Q / E", "kind": "act"}
	if ready != null:
		return {"text": "Send %s out." % ready.call_out, "keys": "TAB selects it  ·  then Q / E", "kind": "act"}
	return {}


## 0 Beginner (essentials only), 1 Standard, 2 Advanced (extra operational detail).
## While the first-run guide is explaining the panels, everything is shown so nothing it points at is hidden.
func hud_mode() -> int:
	if coach != null and is_instance_valid(coach):
		return 1
	return clampi(int(Game.setting("hud_mode")), 0, 2)


func cycle_mode() -> void:
	var m := (int(Game.setting("hud_mode")) + 1) % 3
	Game.set_setting("hud_mode", m)
	toasts.push("Interface: %s" % Game.HUD_MODES[m].capitalize(), "good")
	Sfx.play("tick")


func coach_blocking() -> bool:
	return coach != null and is_instance_valid(coach) and coach.has_method("blocking") and coach.blocking()


func set_speed(s: int) -> void:
	speed = s
	top.sync_buttons()
	speed_changed.emit(s)


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventJoypadButton) or not e.pressed or sim == null or not visible or coach_blocking():
		return
	if not get_tree().get_nodes_in_group("pause_open").is_empty():
		return
	match e.button_index:
		JOY_BUTTON_A: console.hotkey("auto")
		JOY_BUTTON_X: console.hotkey("rwy", 0)
		JOY_BUTTON_B: console.hotkey("rwy", 1)
		JOY_BUTTON_Y: console.hotkey("expedite")
		JOY_BUTTON_LEFT_SHOULDER: strips.step_selection(-1)
		JOY_BUTTON_RIGHT_SHOULDER: strips.step_selection(1)
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT: strips.cycle_tab()
		JOY_BUTTON_BACK, JOY_BUTTON_START: menu_requested.emit()
		_: return
	get_viewport().set_input_as_handled()


func _unhandled_key_input(e: InputEvent) -> void:
	if sim == null or not visible or not e.pressed or e.echo or coach_blocking():
		return
	if not get_tree().get_nodes_in_group("pause_open").is_empty():
		return
	var used := true
	match e.keycode:
		KEY_SPACE: menu_requested.emit()
		KEY_H: cycle_mode()
		KEY_V: console.pinned = not console.pinned
		KEY_TAB: strips.step_selection(-1 if e.shift_pressed else 1)
		KEY_DOWN: strips.step_selection(1)
		KEY_UP: strips.step_selection(-1)
		KEY_ENTER, KEY_KP_ENTER: console.hotkey("auto")
		KEY_Q: console.hotkey("rwy", 0)
		KEY_E: console.hotkey("rwy", 1)
		KEY_F: console.hotkey("expedite")
		KEY_T: strips.cycle_tab()
		KEY_ESCAPE:
			if map and map.selected_id < 0:
				menu_requested.emit()
			used = false
		_:
			used = false
	if used:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if sim == null:
		return
	var heard := false
	if hud_mode() != _mode_seen:
		_mode_seen = hud_mode()
		layout()
	for a in sim.pop_alerts():
		if hud_mode() == 0 and a.kind == "info":
			continue          # beginners see warnings and confirmations, not every status message
		toasts.push(a.text, a.kind)
		if not heard:
			heard = true
			Sfx.play("alert" if a.kind in ["warn", "bad"] else ("confirm" if a.kind == "good" else "tick"))
	toasts.tick(delta)
	top.tick(delta)
	_paint_t += delta
	top.queue_redraw()
	toasts.queue_redraw()
	if _paint_t > 0.066:
		_paint_t = 0.0
		for c in [strips, console, ops]:
			c.queue_redraw()
	console.update_buttons()


func fmt_dur(s: float) -> String:
	s = maxf(s, 0.0)
	return "%dm%02d" % [int(s / 60.0), int(s) % 60]


# ====================================================================== top bar

class TopBar extends Control:
	var hud: Hud
	var b_assist: GButton
	var b_menu: GButton
	var clock_row := UIKit.FlapRow.new()
	var kpi_rows: Array = [UIKit.FlapRow.new(), UIKit.FlapRow.new(), UIKit.FlapRow.new(), UIKit.FlapRow.new()]

	func tick(dt: float) -> void:
		clock_row.tick(dt)
		for k in kpi_rows:
			k.tick(dt)

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_STOP
		b_assist = GButton.new("AUTO-DISPATCH  OFF", "ghost", Vector2(196, 34))
		b_menu = GButton.new("MENU", "ghost", Vector2(70, 34))
		b_assist.font_size = 12
		b_menu.font_size = 12
		for b in [b_assist, b_menu]:
			b.keyboard_focus = false
			add_child(b)
		b_assist.pressed.connect(func():
			hud.assist = (hud.assist + 1) % 3
			sync_buttons()
			hud.assist_changed.emit(hud.assist))
		b_menu.pressed.connect(func(): hud.menu_requested.emit())

	func layout() -> void:
		var x := size.x - 12.0
		for b in [b_menu, b_assist]:
			x -= b.size.x
			b.position = Vector2(x, 19)
			x -= 8.0
		sync_buttons()

	func sync_buttons() -> void:
		b_assist.text = "AUTO-DISPATCH  " + ["OFF", "DEPARTURES", "FULL"][hud.assist]
		b_assist.toggled = hud.assist > 0
		b_assist.accent = UIKit.GOOD if hud.assist > 0 else UIKit.ACCENT

	func _kw() -> float:
		return clampf((size.x - 270.0 - 210.0 - 300.0) / 4.0, 100.0, 150.0)

	## Screen-space rectangles of the parts of the bar, used by the first-run guide.
	func part_rect(part: String) -> Rect2:
		var kw := _kw()
		var local := Rect2(Vector2.ZERO, size)
		match part:
			"clock": local = Rect2(10, 4, 232, size.y - 8)
			"kpi": local = Rect2(258, 6, kw * 4.0 - 6.0, size.y - 14)
			"weather": local = Rect2(258 + kw * 4.0 + 4.0, 6, 176, size.y - 12)
			"buttons": local = Rect2(b_assist.position.x - 6.0, 10, size.x - b_assist.position.x - 6.0, 52)
		return Rect2(position + local.position, local.size)

	func _draw() -> void:
		UIKit.panel(self, Rect2(Vector2.ZERO, size), UIKit.ACCENT, UIKit.PANEL, 14.0)
		var sim: Sim = hud.sim
		if sim == null:
			return
		var hour := sim.hour_of_day()
		var night := hour < 6.0 or hour > 19.0
		UIKit.icon(self, "moon" if night else "sun", Vector2(30, 30), 22, UIKit.AMBER if not night else UIKit.VIOLET, 1.8)
		clock_row.set_text(sim.clock_str())
		clock_row.draw(self, Vector2(56, 10), Vector2(26, 38), 28, UIKit.ACCENT)
		UIKit.text(self, "IST  ·  " + hud.shift_name.to_upper(), Vector2(58, 63), 11, UIKit.INK2, true)
		# KPI block
		var sc := sim.score_now()
		var kw := _kw()
		var x := 270.0
		var items := [["ON-TIME", sc.otp, "%d%%" % int(sc.otp), sc.otp / 100.0],
			["SATISFACTION", sc.sat, "%d%%" % int(sc.sat), sc.sat / 100.0],
			["SAFETY", sc.safety, "%d" % int(sc.safety), sc.safety / 100.0],
			["REVENUE", 70.0, "₹ %.1f L" % sc.revenue, clampf(sc.revenue / maxf(1.0, sim.dur / 3600.0 * 14.0), 0.0, 1.0)]]
		for it in items:
			draw_line(Vector2(x - 12, 14), Vector2(x - 12, 52), UIKit.LINE, 1.0)
			UIKit.tracked(self, it[0], Vector2(x, 21), 10, UIKit.INK2, 1.4)
			var col := UIKit.score_color(it[1]) if it[0] != "REVENUE" else UIKit.ACCENT
			var ki: int = items.find(it)
			kpi_rows[ki].set_text(it[2])
			kpi_rows[ki].draw(self, Vector2(x, 26), Vector2(15, 26), 19, col)
			UIKit.meter(self, Rect2(x, 58, kw - 26, 3), it[3], col)
			x += kw
		# weather chip
		var wx := x + 6.0
		draw_line(Vector2(wx - 12, 14), Vector2(wx - 12, 52), UIKit.LINE, 1.0)
		var wicon := "sun"
		var wtxt := "CLEAR"
		if sim.storm > 0.2:
			wicon = "rain"
			wtxt = "THUNDERSTORM" if sim.storm >= 0.6 else "RAIN"
		elif sim.fog > 0.2:
			wicon = "fog"
			wtxt = "FOG · LVP"
		elif night:
			wicon = "moon"
		UIKit.icon(self, wicon, Vector2(wx + 16, 34), 30, UIKit.ACCENT if sim.storm < 0.2 and sim.fog < 0.2 else UIKit.AMBER, 2.0)
		if sim.cfg.has("live_desc") and sim.storm <= 0.2 and sim.fog <= 0.2:
			wtxt = String(sim.cfg.live_desc).to_upper()
		if sim.cfg.has("live_temp"):
			wtxt += "  %d°C" % int(round(float(sim.cfg.live_temp)))
		UIKit.text(self, wtxt, Vector2(wx + 40, 31), 12, UIKit.INK, true)
		var pill := Rect2(wx + 40, 38, 118, 20)
		draw_colored_polygon(UIKit.chamfer(pill, 5.0), Color(UIKit.ACCENT, 0.14))
		draw_polyline(UIKit.closed(UIKit.chamfer(pill, 5.0)), Color(UIKit.ACCENT, 0.5), 1.0, true)
		UIKit.mtext(self, "RWY %s/%s" % [sim.rwy_label(sim.rwys[0]), sim.rwy_label(sim.rwys[1])], Vector2(pill.position.x, pill.position.y + 14), 11, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x)
		# shift progress
		var p := clampf(sim.t / sim.dur, 0.0, 1.0)
		draw_rect(Rect2(14, size.y - 5, size.x - 28, 2), Color(1, 1, 1, 0.06))
		draw_rect(Rect2(14, size.y - 5, (size.x - 28) * p, 2), UIKit.ACCENT)
		var tick := 30.0 * 60.0
		var tt := tick
		while tt < sim.dur:
			draw_line(Vector2(14 + (size.x - 28) * tt / sim.dur, size.y - 8), Vector2(14 + (size.x - 28) * tt / sim.dur, size.y - 3), Color(1, 1, 1, 0.12), 1.0)
			tt += tick


# ====================================================================== flight board

class StripList extends Control:
	var hud: Hud
	var scroll := 0.0
	var hover := -1
	var rows: Array = []      # drawn rows: {kind, f?, y, h, text?}
	var order: Array = []     # flights in drawn order (for keyboard stepping)
	var filter := 0           # 0 all, 1 arriving, 2 on stand, 3 departing
	var stamp_seen := {}      # flight id -> real time the CLEARED stamp landed
	const RH := 72.0
	const TABS := ["ALL", "ARRIVING", "ON STAND", "DEPARTING"]

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			hover = _row_at(e.position.y)
		elif e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP:
				scroll = maxf(0.0, scroll - 50.0)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				scroll += 50.0
			elif e.button_index == MOUSE_BUTTON_LEFT and e.position.y > 34.0 and e.position.y < 68.0:
				filter = clampi(int((e.position.x - 10.0) / ((size.x - 20.0) / TABS.size())), 0, TABS.size() - 1)
				scroll = 0.0
				Sfx.play("tick")
			elif e.button_index == MOUSE_BUTTON_LEFT:
				var i := _row_at(e.position.y)
				if i >= 0 and rows[i].kind == "flight":
					hud.map.select(rows[i].f)
			accept_event()

	func cycle_tab() -> void:
		filter = (filter + 1) % TABS.size()
		scroll = 0.0
		Sfx.play("tick")

	func step_selection(dir: int) -> void:
		if order.is_empty() or hud.map == null:
			return
		var cur := -1
		for i in order.size():
			if order[i].id == hud.map.selected_id:
				cur = i
		var nxt := 0 if cur < 0 else posmod(cur + dir, order.size())
		hud.map.select(order[nxt])
		Sfx.play("tick")
		# keep the selected strip on screen
		for r in rows:
			if r.kind == "flight" and r.f == order[nxt]:
				if r.y < 76.0:
					scroll = maxf(0.0, scroll - (76.0 - r.y))
				elif r.y + r.h > size.y - 8.0:
					scroll += r.y + r.h - (size.y - 8.0)

	func select_first_action() -> void:
		for f in hud.sim.flights:
			if hud.map.needs_action(f):
				hud.map.select(f)
				return

	func _in_filter(d: Dictionary) -> bool:
		var st: int = d.f.state
		match filter:
			1: return st in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAXI_IN]
			2: return st == Sim.S.PARKED
			3: return st in [Sim.S.READY, Sim.S.PUSHBACK, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.LINEUP, Sim.S.TAKEOFF]
		return true

	func _row_at(y: float) -> int:
		for i in rows.size():
			if y >= rows[i].y and y <= rows[i].y + rows[i].h:
				return i
		return -1

	func info(f: Sim.Flight) -> Dictionary:
		var sim: Sim = hud.sim
		var S := Sim.S
		var d := {"group": 3, "status": "", "color": UIKit.INK2, "time": "", "bar": -1.0, "bar_col": UIKit.BLUE, "key": 0.0}
		var dep_time := "STD " + sim.clock_str(f.std)
		match f.state:
			S.INBOUND, S.HOLDING:
				if not f.cleared:
					d.group = 0
					d.status = "AWAITING CLEARANCE"
					d.color = UIKit.AMBER
					d.bar = clampf(f.fuel / 3600.0, 0.0, 1.0)
					d.bar_col = UIKit.AMBER if f.fuel > 900.0 else UIKit.BAD
				else:
					d.group = 1
					d.status = "HOLD · CLEARED %s" % sim.rwy_label(sim.rwys[f.rwy])
					d.color = UIKit.BLUE
				d.time = "STA " + sim.clock_str(f.sta)
				d.key = f.sta
			S.FINAL:
				d.group = 1
				d.status = "FINAL · %s" % sim.rwy_label(sim.rwys[f.rwy], f.fsign)
				d.color = UIKit.GOOD
				d.time = "STA " + sim.clock_str(f.sta)
				d.key = f.sta
			S.ROLLOUT:
				d.group = 1
				d.status = "LANDING ROLL"
				d.color = UIKit.GOOD
				d.time = "STA " + sim.clock_str(f.sta)
				d.key = f.sta
			S.TAXI_IN:
				d.group = 1
				d.status = "TAXI → %s" % (sim.stands[f.stand].ap.name if f.stand >= 0 else "?")
				d.color = UIKit.BLUE
				d.time = "IN " + sim.clock_str(f.land_t)
				d.key = f.sta
			S.PARKED:
				d.group = 2
				var tot := 0.0
				var done := 0.0
				var waiting := ""
				for tr in f.tracks:
					for i in tr.stages.size():
						var s: Dictionary = tr.stages[i]
						tot += s.d
						done += minf(s.p, s.d)
						if i == tr.i and s.res != "" and not s.held:
							waiting = String(s.res).to_upper()
				d.bar = done / maxf(tot, 1.0)
				d.status = "TURNAROUND" if waiting == "" else "WAITING · %s" % waiting
				d.color = UIKit.INK2 if waiting == "" else UIKit.AMBER
				d.bar_col = UIKit.BLUE
				d.time = dep_time
				d.key = f.std
			S.READY:
				d.group = 0
				d.status = "READY · PUSHBACK"
				d.color = UIKit.GOOD
				d.time = dep_time
				d.key = f.std - 99999.0
			S.PUSHBACK:
				d.group = 4
				d.status = "PUSHBACK"
				d.color = UIKit.AMBER
				d.time = dep_time
				d.key = f.std
			S.TAXI_OUT:
				d.group = 4
				d.status = "TAXI → %s" % sim.rwy_label(sim.rwys[f.rwy])
				d.color = UIKit.AMBER
				d.time = dep_time
				d.key = f.std
			S.HOLD_SHORT, S.LINEUP:
				d.group = 4
				d.status = "HOLDING SHORT" if f.state == S.HOLD_SHORT else "LINING UP"
				d.color = UIKit.AMBER
				d.time = dep_time
				d.key = f.std
			S.TAKEOFF:
				d.group = 4
				d.status = "TAKEOFF"
				d.color = UIKit.GOOD
				d.time = dep_time
				d.key = f.std
			_:
				d.group = -1
		return d

	func _draw() -> void:
		var sim: Sim = hud.sim
		UIKit.panel(self, Rect2(Vector2.ZERO, size), UIKit.ACCENT, UIKit.PANEL, 14.0)
		UIKit.tracked(self, "TRAFFIC", Vector2(18, 30), 12, UIKit.INK, 3.0)
		rows.clear()
		if sim == null:
			return
		var list: Array = []
		for f in sim.flights:
			if f.state in [Sim.S.PENDING, Sim.S.DONE, Sim.S.CLIMB]:
				continue
			var d := info(f)
			if d.group < 0:
				continue
			d["f"] = f
			list.append(d)
		list.sort_custom(func(a, b):
			if a.group != b.group:
				return a.group < b.group
			return a.key < b.key)
		# tabs with live counts
		var all_n := list.size()
		var tab_w := (size.x - 20.0) / TABS.size()
		var counts_t := [all_n, 0, 0, 0]
		var saved := filter
		for ti in range(1, 4):
			filter = ti
			for d in list:
				if _in_filter(d):
					counts_t[ti] += 1
		filter = saved
		for ti in TABS.size():
			var tr := Rect2(10.0 + ti * tab_w, 38.0, tab_w - 4.0, 26.0)
			var on := ti == filter
			draw_rect(tr, Color(UIKit.ACCENT, 0.16) if on else Color(1, 1, 1, 0.04))
			draw_rect(Rect2(tr.position.x, tr.end.y - 2.0, tr.size.x, 2.0), UIKit.ACCENT if on else Color(1, 1, 1, 0.08))
			UIKit.text(self, "%s %d" % [TABS[ti], counts_t[ti]], Vector2(tr.position.x, tr.position.y + 17.0), 10, UIKit.INK if on else UIKit.INK2, true, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x)
		if filter != 0:
			list = list.filter(func(d): return _in_filter(d))
		order = list.map(func(d): return d.f)
		var heads := ["ACTION NEEDED", "ARRIVING", "ON STAND", "DEPARTING", "DEPARTING"]
		var counts := [0, 0, 0, 0, 0]
		for d in list:
			counts[d.group] += 1
		UIKit.text(self, "%d ACTIVE" % all_n, Vector2(0, 30), 11, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 18)
		var y := 76.0 - scroll
		var last := -1
		var total_h := 0.0
		for d in list:
			var gname: String = heads[d.group]
			if d.group == 4:
				gname = "DEPARTING"
			if d.group != last:
				last = d.group
				if y + 26.0 > 70.0 and y < size.y:
					UIKit.tracked(self, gname, Vector2(18, y + 16), 10, UIKit.AMBER if d.group == 0 else UIKit.INK3, 2.0)
					UIKit.text(self, str(counts[d.group]), Vector2(0, y + 16), 10, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 18)
				rows.append({"kind": "head", "y": y, "h": 24.0})
				y += 24.0
				total_h += 24.0
			rows.append({"kind": "flight", "f": d.f, "y": y, "h": RH - 6.0})
			if y + RH > 70.0 and y < size.y:
				_row(d, Rect2(10, y, size.x - 20, RH - 6.0), rows.size() - 1 == hover)
			y += RH
			total_h += RH
		var max_scroll := maxf(0.0, total_h + 60.0 - size.y)
		scroll = clampf(scroll, 0.0, max_scroll)
		if list.is_empty():
			UIKit.text(self, "No active flights", Vector2(0, size.y * 0.5), 13, UIKit.INK3, false, HORIZONTAL_ALIGNMENT_CENTER, size.x)

	func _row(d: Dictionary, r: Rect2, hov: bool) -> void:
		var f: Sim.Flight = d.f
		var sim: Sim = hud.sim
		var sel: bool = hud.map != null and hud.map.selected_id == f.id
		# the selected strip is pulled out of the rack towards the map
		var rr := Rect2(r.position + Vector2(-9.0 if sel else 0.0, 0.0), r.size + Vector2(9.0 if sel else 0.0, 0.0))
		UIKit.plate_shadow(self, rr)
		var paper := UIKit.PAPER
		var needs: bool = int(d.group) == 0
		if f.emergency:
			paper = Color("efc4b8")
		elif needs:
			paper = paper.lerp(Color("f6d98f"), 0.55)      # a warm wash marks the flights that are waiting on the player
		elif hov and not sel:
			paper = paper.lightened(0.05)
		draw_colored_polygon(UIKit.chamfer(rr, 3.0), paper)
		# airline colour tab
		draw_rect(Rect2(rr.position.x, rr.position.y, 9.0, rr.size.y), f.col)
		draw_rect(Rect2(rr.position.x + 9.0, rr.position.y, 2.0, rr.size.y), Color(0, 0, 0, 0.18))
		var is_dep: bool = f.state in [Sim.S.PARKED, Sim.S.READY, Sim.S.PUSHBACK, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.LINEUP, Sim.S.TAKEOFF]
		var cs: String = f.call_out if is_dep else f.call_in
		var x0 := rr.position.x + 22.0
		# line 1: call sign and badges on the left, the scheduled time on the right
		UIKit.mtext(self, cs, Vector2(x0, rr.position.y + 22.0), 16, UIKit.PAPER_INK)
		var cx := x0 + UIKit.mtext_w(cs, 16) + 8.0
		if f.emergency:
			cx += UIKit.chip(self, "MAYDAY" if f.medical else "FUEL", Vector2(cx, rr.position.y + 7), UIKit.BAD, 10) + 5.0
		if f.vip:
			cx += UIKit.chip(self, "VIP", Vector2(cx, rr.position.y + 7), UIKit.VIOLET, 10) + 5.0
		if f.prio >= 3 and not f.emergency:
			cx += UIKit.chip(self, "PRIORITY", Vector2(cx, rr.position.y + 7), UIKit.AMBER, 10) + 5.0
		UIKit.mtext(self, d.time, Vector2(rr.position.x, rr.position.y + 21.0), 12, UIKit.PAPER_INK2, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 9.0)
		# line 2: a filled status pill on the right (the thing to scan for), airline and type on the left
		var ic := "takeoff" if is_dep else "land"
		match f.state:
			Sim.S.PARKED:
				ic = "clock"
				for tr in f.tracks:
					if tr.i < tr.stages.size() and tr.stages[tr.i].res != "":
						ic = {"bus": "bus", "bag": "bag", "fuel": "fuel"}.get(tr.stages[tr.i].res, "clock")
			Sim.S.READY: ic = "check"
			Sim.S.PUSHBACK: ic = "tug"
			Sim.S.TAXI_OUT, Sim.S.TAXI_IN, Sim.S.HOLD_SHORT, Sim.S.LINEUP: ic = "taxi"
		var scol: Color = d.color
		var neutral: bool = scol == UIKit.INK2
		var pw := UIKit.text_w(String(d.status), 10, true) + 36.0
		var pill := Rect2(rr.end.x - pw - 9.0, rr.position.y + 29.0, pw, 20.0)
		var pill_ink := UIKit.PAPER_INK2 if neutral else Color(1, 1, 1, 0.97)
		if neutral:
			draw_polyline(UIKit.closed(UIKit.chamfer(pill, 5.0)), Color(UIKit.PAPER_INK2, 0.55), 1.2, true)
		else:
			draw_colored_polygon(UIKit.chamfer(pill, 5.0), scol.darkened(0.32))
		UIKit.icon(self, ic, pill.position + Vector2(12.0, 10.0), 13, pill_ink, 1.4)
		UIKit.text(self, String(d.status), pill.position + Vector2(24.0, 14.0), 10, pill_ink, true)
		var al: String = "%s · %s" % [f.airline, f.type]
		if UIKit.text_w(al, 12) > pill.position.x - x0 - 8.0:
			al = "%s · %s" % [f.code, f.type]
		UIKit.text(self, al, Vector2(x0, rr.position.y + 43.0), 12, UIKit.PAPER_INK2)
		# line 3: route and stand on the left, the number the bar is measuring on the right
		var route := ("BLR → %s" % f.dest) if is_dep else ("%s → BLR" % f.origin)
		if f.stand >= 0 and f.state != Sim.S.INBOUND and f.state != Sim.S.HOLDING:
			route += "  ·  " + String(sim.stands[f.stand].ap.name)
		UIKit.text(self, route, Vector2(x0, rr.position.y + 59.0), 10, UIKit.PAPER_INK2, true)
		var meter_text := ""
		var meter_col := UIKit.PAPER_INK2
		if f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared:
			var fm := int(f.fuel / 60.0)
			meter_text = "FUEL %d MIN" % fm
			meter_col = UIKit.BAD.darkened(0.2) if fm < 15 else UIKit.PAPER_INK2
		elif f.state == Sim.S.PARKED and d.bar >= 0.0:
			meter_text = "%d%% DONE" % int(d.bar * 100.0)
		if meter_text != "":
			UIKit.text(self, meter_text, Vector2(rr.position.x, rr.position.y + 59.0), 10, meter_col, true, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 9.0)
		if d.bar >= 0.0:
			UIKit.meter(self, Rect2(x0, rr.end.y - 5.0, rr.size.x - (x0 - rr.position.x) - 9.0, 3.0), d.bar, Color(d.bar_col).darkened(0.35), Color(0.2, 0.17, 0.1, 0.18))
		if sel:
			draw_polyline(UIKit.closed(UIKit.chamfer(rr, 3.0)), UIKit.PAPER_INK, 2.5, true)
		# rubber stamp once the flight has been cleared
		if f.cleared and f.state not in [Sim.S.READY, Sim.S.PARKED]:
			if not stamp_seen.has(f.id):
				stamp_seen[f.id] = Time.get_ticks_msec() / 1000.0
				Sfx.play("click")
			var age: float = Time.get_ticks_msec() / 1000.0 - float(stamp_seen[f.id])
			if Game.setting("reduce_motion"):
				age = 1.0
			var land := clampf(age / 0.16, 0.0, 1.0)
			var sc := lerpf(2.4, 1.0, land * land)
			var alpha := 0.9 * clampf(age / 0.06, 0.0, 1.0)
			var ink := Color(0.12, 0.31, 0.72, alpha)
			var sc_c := Vector2(rr.position.x + rr.size.x * 0.56, rr.position.y + 19.0)
			draw_set_transform(sc_c, -0.14, Vector2(sc, sc))
			var sr := Rect2(-38, -11, 76, 22)
			draw_polyline(UIKit.closed(UIKit.chamfer(sr, 3.0)), ink, 2.2, true)
			draw_polyline(UIKit.closed(UIKit.chamfer(sr.grow(-3.5), 2.0)), Color(ink, ink.a * 0.55), 1.0, true)
			UIKit.display(self, "CLEARED", Vector2(-30, 6), 16, ink, 0.6)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ====================================================================== selected flight console

class ConsolePanel extends Control:
	var hud: Hud
	var btns: Array = []
	var mode := ""
	var f: Sim.Flight
	var slide := 0.0
	var pinned := false          # the player asked for the full panel even when no decision is needed
	var h_cur := 74.0            # animated height: 74 compact, 198 expanded

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_STOP
		for i in 4:
			var b := GButton.new("", "primary", Vector2(150, 54))
			b.keyboard_focus = false
			b.visible = false
			b.pressed.connect(_pressed.bind(i))
			add_child(b)
			btns.append(b)

	func layout() -> void:
		pass

	func refresh_selection(sel: Sim.Flight) -> void:
		f = sel

	func _process(delta: float) -> void:
		var target := 1.0 if (hud.map != null and hud.map.selected() != null) else 0.0
		slide = move_toward(slide, target, delta * 6.0)
		visible = slide > 0.01
		modulate.a = slide
		# the full panel opens when the selected flight needs a decision, when pinned, or while the guide explains it;
		# otherwise a one-line summary leaves the map clear
		var sel: Sim.Flight = hud.map.selected() if hud.map != null else null
		var want_full: bool = pinned or _needs_decision(sel) or (hud.coach != null and is_instance_valid(hud.coach))
		h_cur = move_toward(h_cur, 198.0 if want_full else 74.0, delta * 900.0)
		size.y = h_cur
		if hud.size_ok():
			position.y = hud.root.get_viewport_rect().size.y - h_cur - 16.0 + (1.0 - slide) * 30.0

	func _needs_decision(fl: Sim.Flight) -> bool:
		return fl != null and ((fl.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not fl.cleared) or fl.state == Sim.S.READY)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not _needs_decision(f):
			pinned = not pinned
			Sfx.play("tick")
			accept_event()

	## Which shared crew a turnaround is waiting for, e.g. "WAITING: NO FUEL TRUCK AVAILABLE". Empty if nothing is waiting.
	func _waiting_reason(fl: Sim.Flight) -> String:
		var sim: Sim = hud.sim
		for tr in fl.tracks:
			if tr.i < tr.stages.size():
				var s: Dictionary = tr.stages[tr.i]
				if s.res != "" and not s.held:
					var nm: String = {"bus": "BUS", "bag": "BAGGAGE TRAIN", "fuel": "FUEL TRUCK"}.get(s.res, "CREW")
					var broken: bool = int(sim.broken.get(s.res, 0)) > 0
					return "WAITING: NO %s AVAILABLE%s" % [nm, " (ONE IS OUT OF SERVICE)" if broken else ""]
		return ""

	func _stage_count(fl: Sim.Flight, ti: int) -> String:
		if ti >= fl.tracks.size():
			return ""
		var tr: Dictionary = fl.tracks[ti]
		return "%d/%d" % [mini(int(tr.i), tr.stages.size()), tr.stages.size()]

	## The compact bar: who it is and what it is doing, in two lines.
	func _draw_compact(is_dep: bool) -> void:
		var S := Sim.S
		var sim: Sim = hud.sim
		draw_rect(Rect2(0, 12, 4, 50), f.col.lightened(0.3))
		var cs: String = f.call_out if is_dep else f.call_in
		UIKit.mtext(self, cs, Vector2(20, 34), 22, UIKit.INK)
		var cx := 30.0 + UIKit.mtext_w(cs, 22)
		if f.emergency:
			cx += UIKit.chip(self, "MAYDAY" if f.medical else "MIN FUEL", Vector2(cx, 16), UIKit.BAD, 11) + 6.0
		if f.vip:
			cx += UIKit.chip(self, "VIP", Vector2(cx, 16), UIKit.VIOLET, 11) + 6.0
		var route := ("BLR → %s" % f.dest) if is_dep else ("%s → BLR" % f.origin)
		UIKit.text(self, "%s  ·  %s  ·  %d pax  ·  %s" % [f.airline, f.type, f.pax, route], Vector2(20, 58), 12, UIKit.INK2, true)
		var line := ""
		var col := UIKit.INK
		match f.state:
			S.PARKED:
				var why := _waiting_reason(f)
				line = "TURNAROUND  ·  PASSENGER %s  ·  GROUND %s" % [_stage_count(f, 0), _stage_count(f, 1)]
				if why != "":
					line = why
					col = UIKit.AMBER
			S.INBOUND, S.HOLDING:
				line = "CLEARED  ·  WAITING FOR A SLOT" if f.cleared else "AWAITING CLEARANCE"
			S.FINAL, S.ROLLOUT, S.TAXI_IN:
				line = _state(f) + ("  →  stand %s" % sim.stands[f.stand].ap.name if f.stand >= 0 else "")
				col = UIKit.GOOD
			_:
				line = _state(f) + "  ·  STD %s" % sim.clock_str(f.std)
				col = UIKit.AMBER
		UIKit.text(self, line, Vector2(cx + 8.0, 33), 13, col, true)
		# a small chevron says the panel can be opened
		var cxp := size.x - 24.0
		draw_colored_polygon(PackedVector2Array([Vector2(cxp - 7, 36), Vector2(cxp + 7, 36), Vector2(cxp, 26)]), Color(UIKit.INK3, 0.9))
		UIKit.text(self, "click for details", Vector2(size.x - 150.0, 58), 10, UIKit.INK3, false, HORIZONTAL_ALIGNMENT_RIGHT, 126.0)


	func _pressed(i: int) -> void:
		var b: GButton = btns[i]
		perform(String(b.get_meta("act", "")), int(b.get_meta("arg", 0)))

	func hotkey(kind: String, arg: int = 0) -> void:
		var sim: Sim = hud.sim
		var sel: Sim.Flight = hud.map.selected() if hud.map else null
		if sel == null:
			if kind == "auto":
				hud.strips.select_first_action()
			return
		var arriving: bool = sel.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not sel.cleared
		match kind:
			"auto":
				if arriving:
					perform("auto_arr", 0)
				elif sel.state == Sim.S.READY:
					perform("auto_dep", 0)
			"rwy":
				if arg < sim.rwys.size():
					if arriving:
						perform("land", arg)
					elif sel.state == Sim.S.READY:
						perform("depart", arg)
			"expedite":
				perform("expedite", 0)

	func perform(act: String, arg: int) -> void:
		var sim: Sim = hud.sim
		var fl: Sim.Flight = hud.map.selected() if hud.map else null
		if fl == null or sim == null:
			return
		match act:
			"land":
				var r: Sim.Rwy = sim.rwys[arg]
				if sim.cmd_clear_arrival(fl, r.idx):
					sim.alert("%s cleared to land RWY %s." % [fl.call_in, sim.rwy_label(r)], "good")
					Sfx.play("confirm")
				else:
					Sfx.play("error")
			"depart":
				var r2: Sim.Rwy = sim.rwys[arg]
				if sim.cmd_clear_departure(fl, r2.idx):
					sim.alert("%s pushing back for RWY %s." % [fl.call_out, sim.rwy_label(r2)], "good")
					Sfx.play("confirm")
				else:
					Sfx.play("error")
			"auto_arr":
				Dispatcher._clear_arrival(sim, fl)
				Sfx.play("confirm")
			"auto_dep":
				Dispatcher._clear_departure(sim, fl)
				Sfx.play("confirm")
			"expedite":
				if sim.cmd_expedite(fl):
					sim.alert("%s expedited." % fl.call_in, "info")
					Sfx.play("confirm")
				else:
					Sfx.play("error")

	func _queue(r: Sim.Rwy) -> int:
		var n := 0
		for o in hud.sim.flights:
			if o.rwy == r.idx and o.state in [Sim.S.HOLDING, Sim.S.INBOUND, Sim.S.FINAL, Sim.S.PUSHBACK, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.LINEUP] and o.cleared:
				n += 1
		return n

	func update_buttons() -> void:
		var sim: Sim = hud.sim
		f = hud.map.selected() if hud.map else null
		for b in btns:
			b.visible = false
		if f == null or sim == null:
			return
		var S := Sim.S
		var bx := size.x - 14.0
		var list: Array = []
		if f.state in [S.INBOUND, S.HOLDING] and not f.cleared:
			for r in sim.rwys:
				list.append(["LAND " + sim.rwy_label(r), "%s · queue %d" % ["Q" if r.idx == 0 else "E", _queue(r)], "land", r.idx, "ghost", r.closed_until > sim.t])
			list.append(["AUTO", "ENTER · best", "auto_arr", 0, "primary", false])
		elif f.state == S.READY:
			for r in sim.rwys:
				list.append(["DEPART " + sim.rwy_label(r), "%s · queue %d" % ["Q" if r.idx == 0 else "E", _queue(r)], "depart", r.idx, "ghost", false])
			list.append(["AUTO", "ENTER · best", "auto_dep", 0, "primary", false])
		if f.prio < 3 and not f.emergency and f.state != S.CLIMB and sim.tokens > 0 and f.state in [S.INBOUND, S.HOLDING, S.PARKED, S.READY]:
			list.append(["EXPEDITE", "F · %d left" % sim.tokens, "expedite", 0, "ghost", false])
		var n := mini(list.size(), 4)
		var x := size.x - 14.0 - 152.0
		for i in n:
			var it: Array = list[i]
			var b: GButton = btns[i]
			b.visible = true
			b.text = it[0]
			b.sub = it[1]
			b.kind = it[4]
			b.accent = {"primary": UIKit.ACCENT, "amber": UIKit.AMBER, "good": UIKit.GOOD, "ghost": UIKit.INK2}[it[4]]
			b.disabled = it[5]
			b.size = Vector2(142, 52)
			b.position = Vector2(size.x - 14.0 - (n - i) * 148.0, size.y - 66.0)
			b.set_meta("act", it[2])
			b.set_meta("arg", it[3])
			b.queue_redraw()

	func _draw() -> void:
		var sim: Sim = hud.sim
		if sim == null or f == null:
			return
		UIKit.panel(self, Rect2(Vector2.ZERO, size), UIKit.ACCENT, UIKit.PANEL, 14.0)
		var S := Sim.S
		var is_dep: bool = f.state in [S.PARKED, S.READY, S.PUSHBACK, S.TAXI_OUT, S.HOLD_SHORT, S.LINEUP, S.TAKEOFF, S.CLIMB]
		if h_cur < 150.0:
			_draw_compact(is_dep)
			return
		if not _needs_decision(f):
			# the full panel is open by choice: a chevron points down to close it
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 31, 22), Vector2(size.x - 17, 22), Vector2(size.x - 24, 32)]), Color(UIKit.INK3, 0.9))
		draw_rect(Rect2(0, 14, 4, 54), f.col.lightened(0.3))
		var cs: String = f.call_out if is_dep else f.call_in
		UIKit.mtext(self, cs, Vector2(20, 40), 26, UIKit.INK)
		var cx := 28.0 + UIKit.mtext_w(cs, 26)
		if f.emergency:
			cx += UIKit.chip(self, "MAYDAY" if f.medical else "MIN FUEL", Vector2(cx, 20), UIKit.BAD, 12) + 6.0
		if f.vip:
			cx += UIKit.chip(self, "VIP", Vector2(cx, 20), UIKit.VIOLET, 12) + 6.0
		var route := ("BLR → %s" % f.dest) if is_dep else ("%s → BLR" % f.origin)
		UIKit.text(self, "%s  ·  %s  ·  %s" % [f.airline, f.type, route], Vector2(20, 62), 13, UIKit.INK2, true)
		UIKit.text(self, "%d pax  ·  %s" % [f.pax, "INTERNATIONAL" if f.intl else "DOMESTIC"], Vector2(20, 80), 13, UIKit.INK2, true)
		draw_line(Vector2(20, 92), Vector2(size.x - 20, 92), UIKit.LINE, 1.0)
		var y := 114.0
		match f.state:
			S.INBOUND, S.HOLDING:
				var fuel_min := f.fuel / 60.0
				UIKit.text(self, "HOLD %s" % hud.fmt_dur(f.hold_t), Vector2(20, y), 13, UIKit.INK, true)
				UIKit.text(self, "FUEL %d MIN" % int(fuel_min), Vector2(130, y), 13, UIKit.AMBER if fuel_min > 15.0 else UIKit.BAD, true)
				UIKit.meter(self, Rect2(20, y + 10, 200, 4), f.fuel / 3600.0, UIKit.AMBER if fuel_min > 15.0 else UIKit.BAD)
				var st := "Auto stand on clearance"
				if f.stand >= 0:
					var sd: Dictionary = sim.stands[f.stand].ap
					st = "Stand %s (%s)" % [sd.name, "contact" if sd.contact else "remote"]
				UIKit.text(self, st, Vector2(20, y + 34), 12, UIKit.INK2, true)
				UIKit.text(self, "Click a runway or a stand on the map.", Vector2(20, y + 52), 12, UIKit.INK2)
			S.FINAL, S.ROLLOUT, S.TAXI_IN:
				var sd2: String = sim.stands[f.stand].ap.name if f.stand >= 0 else "none"
				UIKit.text(self, "%s  →  stand %s" % [_state(f), sd2], Vector2(20, y), 14, UIKit.GOOD, true)
				UIKit.text(self, "Click another free stand on the map to change it.", Vector2(20, y + 22), 12, UIKit.INK2)
			S.PARKED:
				_turn(Vector2(20, 104))
			S.READY:
				var late: float = sim.t - f.std
				UIKit.text(self, "READY FOR PUSHBACK", Vector2(20, y), 14, UIKit.GOOD, true)
				UIKit.text(self, ("%s late" % hud.fmt_dur(late)) if late > 0.0 else "On schedule", Vector2(20, y + 22), 12, UIKit.AMBER if late > 0.0 else UIKit.INK2, true)
			_:
				UIKit.text(self, _state(f), Vector2(20, y), 14, UIKit.AMBER, true)
				UIKit.text(self, "STD %s" % sim.clock_str(f.std), Vector2(20, y + 22), 12, UIKit.INK2, true)

	func _state(fl: Sim.Flight) -> String:
		return String(Sim.S.keys()[fl.state]).replace("_", " ")

	func _turn(p: Vector2) -> void:
		var sim: Sim = hud.sim
		var names := ["PASSENGER", "GROUND"]
		var w := minf((size.x - 40.0 - 300.0) * 0.5, 230.0)
		for ti in f.tracks.size():
			var tr: Dictionary = f.tracks[ti]
			var x := p.x + ti * (w + 18.0)
			UIKit.tracked(self, names[ti], Vector2(x, p.y + 8), 10, UIKit.INK3, 2.0)
			var sw: float = (w - 8.0) / tr.stages.size()
			for i in tr.stages.size():
				var s: Dictionary = tr.stages[i]
				var rx: float = x + i * (sw + 4.0)
				var prog: float = clampf(s.p / s.d, 0.0, 1.0)
				var col := UIKit.GOOD if prog >= 1.0 else (UIKit.ACCENT if i == tr.i and (s.res == "" or s.held) else (UIKit.AMBER if i == tr.i else UIKit.INK3))
				draw_rect(Rect2(rx, p.y + 18, sw, 36), Color(col, 0.10))
				draw_rect(Rect2(rx, p.y + 18, 2, 36), col)
				UIKit.text(self, s.n, Vector2(rx + 8, p.y + 34), 10, col, true)
				var tag := ""
				if s.res != "" and i == tr.i and prog < 1.0:
					tag = (String(s.res).to_upper() + (" ●" if s.held else " …"))
				UIKit.text(self, tag, Vector2(rx + 8, p.y + 47), 9, UIKit.INK2, true)
				UIKit.meter(self, Rect2(rx, p.y + 54, sw, 2), prog, col)
		var lightning_note := ""
		if sim.lightning:
			lightning_note = "RAMP CLOSED — LIGHTNING"
		elif sim.t < sim.nh44_until:
			lightning_note = "BOARDING SLOWED — NH44 TRAFFIC"
		var why := _waiting_reason(f)
		if lightning_note != "":
			UIKit.text(self, lightning_note, Vector2(p.x, p.y + 78), 11, UIKit.AMBER, true)
		elif why != "":
			UIKit.text(self, why, Vector2(p.x, p.y + 78), 11, UIKit.AMBER, true)
		else:
			UIKit.text(self, "STD %s" % sim.clock_str(f.std), Vector2(p.x, p.y + 78), 11, UIKit.INK2, true)


# ====================================================================== runways + resources

class OpsPanel extends Control:
	var hud: Hud
	var patrol: Array = []

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_STOP
		for i in 2:
			var b := GButton.new("BIRD PATROL", "danger", Vector2(104, 24))
			b.keyboard_focus = false
			b.font_size = 10
			b.visible = false
			b.pressed.connect(func():
				if hud.sim:
					hud.sim.cmd_patrol(hud.sim.rwys[i]))
			add_child(b)
			patrol.append(b)

	func _draw() -> void:
		var sim: Sim = hud.sim
		UIKit.panel(self, Rect2(Vector2.ZERO, size), UIKit.ACCENT, UIKit.PANEL, 14.0)
		UIKit.tracked(self, "RUNWAYS", Vector2(18, 28), 11, UIKit.INK, 3.0)
		if sim == null:
			return
		var y := 40.0
		for r in sim.rwys:
			var st := "IDLE"
			var col := UIKit.INK2
			if r.closed_until > sim.t:
				st = "CLOSED · %s %s" % ["BIRDS ON RUNWAY" if r.closed_reason == "BIRDS" else r.closed_reason, hud.fmt_dur(r.closed_until - sim.t)]
				col = UIKit.BAD
			elif r.occupant != -1:
				st = "OCCUPIED"
				col = UIKit.AMBER
			elif r.reserved != -1:
				st = "AIRCRAFT ON FINAL"
				col = UIKit.GOOD
			elif sim.airshow:
				st = "ARRIVALS HELD"
				col = UIKit.AMBER
			elif r.sep_until > sim.t:
				st = "AIRCRAFT SPACING · %ds" % int(ceil(r.sep_until - sim.t))
				col = UIKit.INK2
			draw_rect(Rect2(14, y, size.x - 28, 36), Color(1, 1, 1, 0.035))
			draw_rect(Rect2(14, y, 3, 36), col)
			UIKit.text(self, sim.rwy_label(r), Vector2(26, y + 25), 18, UIKit.INK, true)
			UIKit.text(self, st, Vector2(98, y + 23), 11, col, true)
			var show: bool = r.closed_until > sim.t and r.closed_reason == "BIRDS"
			patrol[r.idx].visible = show
			patrol[r.idx].position = Vector2(size.x - 14.0 - 106.0, y + 6.0)
			y += 42.0
		UIKit.tracked(self, "GROUND CREWS", Vector2(18, y + 20), 11, UIKit.INK, 3.0)
		y += 32.0
		var names := {"bus": "BUS", "bag": "BAG", "fuel": "FUEL", "tug": "TUG"}
		var waiting := {"bus": 0, "bag": 0, "fuel": 0}
		for f in sim.flights:
			if f.state == Sim.S.PARKED:
				for tr in f.tracks:
					if tr.i < tr.stages.size():
						var s: Dictionary = tr.stages[tr.i]
						if s.res != "" and not s.held:
							waiting[s.res] += 1
		var x := 14.0
		for k in ["bus", "bag", "fuel", "tug"]:
			var capk: int = sim.cap[k] - sim.broken[k]
			var u: int = sim.used[k]
			var free := capk - u
			var col2 := UIKit.GOOD if free > 1 else (UIKit.AMBER if free == 1 else UIKit.BAD)
			var cell := Rect2(x, y, 72.0, 64.0)
			draw_rect(cell, Color(col2, 0.10 if free > 0 else 0.20))
			draw_rect(Rect2(cell.position, Vector2(cell.size.x, 2.0)), col2)
			UIKit.icon(self, k, Vector2(x + 22.0, y + 27.0), 26, col2, 1.7)
			UIKit.mtext(self, "%d/%d" % [u, capk], Vector2(x + 38.0, y + 32.0), 13, UIKit.INK)
			if waiting.get(k, 0) > 0:
				UIKit.text(self, "+%d waiting" % waiting[k], Vector2(x, y + 55.0), 9, UIKit.AMBER, true, HORIZONTAL_ALIGNMENT_CENTER, cell.size.x)
			else:
				UIKit.text(self, names[k], Vector2(x, y + 55.0), 9, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_CENTER, cell.size.x)
			x += 78.0
		y += 76.0
		if hud.hud_mode() == 2:
			var spacing := 1.0 + 0.7 * sim.storm + 0.5 * sim.fog
			var held := 0
			for f in sim.flights:
				if f.state == Sim.S.HOLDING:
					held += 1
			var xr: Array = [["SEPARATION", "x%.2f  ·  %ds after landing" % [spacing, int(22.0 * spacing)]], ["IN THE HOLD", "%d aircraft  ·  %d min total" % [held, int(sim.hold_total / 60.0)]]]
			for row2 in xr:
				var pr2 := Rect2(14.0, y, size.x - 28.0, 22.0)
				draw_rect(pr2, Color(UIKit.BLUE, 0.08))
				UIKit.text(self, row2[0], Vector2(22.0, y + 15.0), 10, UIKit.INK2, true)
				UIKit.mtext(self, row2[1], Vector2(pr2.position.x, y + 15.0), 11, UIKit.INK, HORIZONTAL_ALIGNMENT_RIGHT, pr2.size.x - 8.0)
				y += 26.0
		var free_st := sim.free_stands().size()
		for row in [["star", UIKit.AMBER, "EXPEDITE TOKENS", "%d" % sim.tokens], ["stand", UIKit.ACCENT if free_st > 3 else UIKit.AMBER, "STANDS FREE", "%d / %d" % [free_st, sim.stands.size()]]]:
			var pr := Rect2(14.0, y, size.x - 28.0, 22.0)
			draw_rect(pr, Color(1, 1, 1, 0.045))
			UIKit.icon(self, row[0], Vector2(28.0, y + 11.0), 16, row[1], 1.4)
			UIKit.text(self, row[2], Vector2(46.0, y + 15.0), 10, UIKit.INK2, true)
			UIKit.mtext(self, row[3], Vector2(pr.position.x, y + 15.0), 12, UIKit.INK, HORIZONTAL_ALIGNMENT_RIGHT, pr.size.x - 8.0)
			y += 26.0


# ====================================================================== next-action hint

class NextHint extends Control:
	var hud: Hud
	var _t := 0.0

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		var h: Dictionary = hud.next_hint()
		visible = not h.is_empty() and hud.visible and not hud.coach_blocking()
		if visible:
			queue_redraw()

	func _draw() -> void:
		var h: Dictionary = hud.next_hint()
		if h.is_empty():
			return
		var col: Color = {"act": UIKit.ACCENT, "bad": UIKit.BAD, "info": UIKit.BLUE}.get(h.kind, UIKit.ACCENT)
		var keys := String(h.get("keys", ""))
		var w := minf(maxf(UIKit.text_w(String(h.text), 14, true), UIKit.text_w(keys, 11, true)) + 40.0, size.x)
		var r := Rect2(0, 0, w, 62)
		var pulse := 0.5 + 0.5 * sin(_t * 3.5)
		UIKit.panel(self, r, col, Color(0.055, 0.065, 0.08, 0.95), 10.0, false)
		draw_rect(Rect2(0, 0, 4, r.size.y), Color(col, 0.55 + 0.45 * pulse))
		UIKit.tracked(self, "NEXT ACTION", Vector2(18, 20), 9, col, 2.5)
		UIKit.text(self, String(h.text), Vector2(18, 40), 14, UIKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, w - 30.0)
		if keys != "":
			UIKit.text(self, keys, Vector2(18, 56), 11, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_LEFT, w - 30.0)


# ====================================================================== toasts

class Toasts extends Control:
	## Short-lived updates. At most two are on screen; the rest wait in a queue. A critical alert (kind "bad")
	## shows at once, stays longer, and pushes out the oldest routine message if the stack is full.
	const MAX_SHOWN := 2
	const LIFE := {"info": 6.0, "good": 6.0, "warn": 8.0, "bad": 16.0}
	var hud: Hud
	var items: Array = []     # on screen: {text, kind, age, life}
	var queue: Array = []     # waiting: {text, kind}

	func _init(h: Hud) -> void:
		hud = h
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func push(text: String, kind: String) -> void:
		var it := {"text": text, "kind": kind, "age": 0.0, "life": LIFE.get(kind, 6.0)}
		if kind == "bad":
			items.push_front(it)
			while items.size() > MAX_SHOWN:
				var drop := -1
				for k in range(items.size() - 1, -1, -1):
					if items[k].kind != "bad":
						drop = k
						break
				items.remove_at(drop if drop >= 0 else items.size() - 1)
		elif items.size() < MAX_SHOWN:
			items.push_front(it)
		else:
			queue.append({"text": text, "kind": kind})
			while queue.size() > 5:
				queue.pop_front()

	func tick(delta: float) -> void:
		for it in items:
			it.age += delta
		items = items.filter(func(it): return it.age < it.life)
		while items.size() < MAX_SHOWN and not queue.is_empty():
			var q: Dictionary = queue.pop_front()
			items.push_front({"text": q.text, "kind": q.kind, "age": 0.0, "life": LIFE.get(q.kind, 6.0)})

	func _draw() -> void:
		var y := 0.0
		for it in items:
			var col: Color = {"info": UIKit.ACCENT, "good": UIKit.GOOD, "warn": UIKit.AMBER, "bad": UIKit.BAD}.get(it.kind, UIKit.ACCENT)
			var a := clampf(minf(it.age / 0.25, (it.life - it.age) / 0.8), 0.0, 1.0)
			var slide := (1.0 - clampf(it.age / 0.25, 0.0, 1.0)) * -14.0
			var lines: Array = _wrap(it.text, size.x - 76.0, 13)
			var h := 20.0 + lines.size() * 17.0
			var r := Rect2(Vector2(0, y + slide), Vector2(size.x, h))
			var poly := UIKit.chamfer(r, 8.0)
			draw_colored_polygon(poly, Color(0.04, 0.06, 0.11, 0.93 * a))
			draw_polyline(UIKit.closed(poly), Color(col, 0.5 * a), 1.0, true)
			draw_rect(Rect2(r.position, Vector2(4, h)), Color(col, a))
			UIKit.icon(self, "warn" if it.kind in ["warn", "bad"] else ("check" if it.kind == "good" else "plane"), r.position + Vector2(30, h * 0.5), 20, Color(col, a), 1.6)
			for i in lines.size():
				UIKit.text(self, lines[i], r.position + Vector2(52, 24 + i * 17), 13, Color(UIKit.INK, a), i == 0 and it.kind == "bad")
			y += h + 6.0
		if not queue.is_empty():
			UIKit.text(self, "+%d more" % queue.size(), Vector2(8, y + 12), 10, Color(UIKit.INK3, 0.9), true)

	func _wrap(text: String, w: float, fs: int) -> Array:
		var out: Array = []
		var line := ""
		for word in text.split(" "):
			var t := (line + " " + word).strip_edges()
			if UIKit.text_w(t, fs) > w and line != "":
				out.append(line)
				line = word
			else:
				line = t
		if line != "":
			out.append(line)
		return out


func size_ok() -> bool:
	return root != null and root.is_inside_tree()
