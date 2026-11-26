extends ScreenBase
## End-of-shift results with a side-by-side Auto-Dispatch reference run on the same schedule.

var sim: Sim
var meta: Dictionary
var earned := 0
var passed := true
var ref_sim: Sim
var ref_done := false
var ref_progress := 0.0
var _t := 0.0
var b_next: GButton
var b_retry: GButton
var b_menu: GButton
var b_view: GButton
var view := 0            # 0 scores, 1 debrief (turning points + incident log)


var info: Dictionary = {}


func setup(p_sim: Sim, p_meta: Dictionary, p_earned: int, p_passed: bool, p_info: Dictionary = {}) -> void:
	info = p_info
	sim = p_sim
	meta = p_meta
	earned = p_earned
	passed = p_passed
	var cfg: Dictionary = sim.cfg.duplicate(true)
	ref_sim = Sim.new(Game.airport, cfg, sim.upg, 2, 0.0)


func _build() -> void:
	var story: bool = meta.has("goal")
	var label := "CONTINUE"
	var target := "next"
	if story and not passed:
		label = "TRY AGAIN"
		target = "retry"
	elif not story:
		label = "UPGRADES"
		target = "upgrades"
	b_next = btn(label + "  ·  ENTER", "primary", Vector2(250, 54), close.bind(target))
	primary = b_next
	b_retry = btn("RETRY", "ghost", Vector2(140, 54), close.bind("retry"))
	b_menu = btn("MENU", "ghost", Vector2(120, 54), close.bind("menu"))
	b_next.font_size = 16
	b_view = btn("DEBRIEF  ·  TAB", "ghost", Vector2(190, 54), _toggle_view)


func _relayout() -> void:
	b_menu.position = Vector2(64, vs.y - 96)
	b_retry.position = Vector2(64 + 130, vs.y - 96)
	b_next.position = Vector2(vs.x - 64 - 250, vs.y - 96)
	b_view.position = Vector2(64 + 130 + 150, vs.y - 96)


func _toggle_view() -> void:
	view = 1 - view
	b_view.text = ("SCORES  ·  TAB" if view == 1 else "DEBRIEF  ·  TAB")
	b_view.queue_redraw()
	Sfx.play("tick")


func _input(e: InputEvent) -> void:
	super(e)
	if (e is InputEventKey and e.pressed and not e.is_echo() and e.keycode == KEY_TAB) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_Y):
		get_viewport().set_input_as_handled()
		_toggle_view()


## Turning points: where the Auto-Dispatch replay of the same schedule did better than you.
func _insights() -> Array:
	var out: Array = []
	if not ref_done:
		return out
	var you: Dictionary = sim.final_scores
	var ref: Dictionary = ref_sim.final_scores
	if you.goarounds > ref.goarounds:
		out.append(["bad", "%d go-around%s vs %d for Auto-Dispatch. Check the runway is free for the whole approach before you clear; spacing grows in storm and fog." % [you.goarounds, "" if you.goarounds == 1 else "s", ref.goarounds]])
	if you.hold_min > ref.hold_min + 3.0:
		out.append(["warn", "Aircraft spent %d min more in the hold than under Auto-Dispatch. Clear arrivals as soon as a runway is free; held flights burn fuel and satisfaction." % int(you.hold_min - ref.hold_min)])
	if you.dep < ref.dep:
		out.append(["warn", "%d fewer departures than Auto-Dispatch. Flights marked READY were left waiting; give them a runway in the gaps between landings." % (ref.dep - you.dep)])
	if you.arr < ref.arr:
		out.append(["warn", "%d fewer arrivals landed. Some flights were still holding at the end of the shift." % (ref.arr - you.arr)])
	if you.otp + 3.0 < ref.otp:
		out.append(["warn", "On-time performance %d points lower. Late departures cost the most, so clear READY flights first." % int(ref.otp - you.otp)])
	if you.safety + 4.0 < ref.safety:
		out.append(["bad", "Safety %d points lower: look at the incident log for go-arounds, taxi conflicts and fuel calls." % int(ref.safety - you.safety)])
	if you.revenue + 2.0 < ref.revenue:
		out.append(["info", "Revenue ₹%.1f L lower, mostly from flights not handled or finished late." % (ref.revenue - you.revenue)])
	if out.is_empty():
		out.append(["good", "You matched or beat Auto-Dispatch on every measure. Nothing to fix here."])
	# safety and go-arounds first, then the rest; keep only the top three
	out.sort_custom(func(x, y): return ["bad", "warn", "info", "good"].find(x[0]) < ["bad", "warn", "info", "good"].find(y[0]))
	return out.slice(0, 3)


func _draw_details(left: Rect2) -> void:
	var rx := left.end.x + 32.0
	var right := Rect2(rx, 150, vs.x - rx - 64.0, vs.y - 150 - 124)
	UIKit.panel(self, right, UIKit.ACCENT)
	var col_w := (right.size.x - 84.0) * 0.5
	var lx := right.position.x + 28.0
	UIKit.tracked(self, "WHERE AUTO-DISPATCH GAINED", Vector2(lx, right.position.y + 44.0), 12, UIKit.INK, 3.0)
	var y := right.position.y + 80.0
	if not ref_done:
		UIKit.text(self, "Replaying your shift with Auto-Dispatch…  %d%%" % int(ref_progress * 100.0), Vector2(lx, y), 14, UIKit.AMBER, true)
	for it in _insights():
		var c: Color = {"bad": UIKit.BAD, "warn": UIKit.AMBER, "good": UIKit.GOOD, "info": UIKit.INK2}.get(it[0], UIKit.INK2)
		draw_rect(Rect2(lx, y - 13.0, 4.0, 4.0), c)
		y = _wrap_h(it[1], Vector2(lx + 14.0, y), col_w - 14.0, 13, UIKit.INK) + 16.0
	# incident log
	var ix := right.position.x + 28.0 + col_w + 28.0
	UIKit.tracked(self, "INCIDENT LOG", Vector2(ix, right.position.y + 44.0), 12, UIKit.INK, 3.0)
	var iy := right.position.y + 80.0
	var shown := 0
	var events: Array = sim.log.filter(func(l): return l.kind in ["bad", "warn"])
	if events.is_empty():
		UIKit.text(self, "No incidents. A clean shift.", Vector2(ix, iy), 13, UIKit.GOOD, true)
	for i in range(maxi(0, events.size() - 14), events.size()):
		var ev: Dictionary = events[i]
		var c2: Color = UIKit.BAD if ev.kind == "bad" else UIKit.AMBER
		UIKit.mtext(self, sim.clock_str(ev.t), Vector2(ix, iy), 12, c2)
		var yy := _wrap_h(ev.text, Vector2(ix + 54.0, iy), col_w - 54.0, 12, UIKit.INK2)
		iy = maxf(yy, iy) + 12.0
		shown += 1
		if iy > right.end.y - 24.0:
			break


func _wrap_h(text: String, p: Vector2, w: float, fs: int, col: Color) -> float:
	var line := ""
	var y := 0.0
	for word in text.split(" "):
		var t := (line + " " + word).strip_edges()
		if UIKit.text_w(t, fs) > w and line != "":
			UIKit.text(self, line, p + Vector2(0, y), fs, col)
			y += fs + 5.0
			line = word
		else:
			line = t
	if line != "":
		UIKit.text(self, line, p + Vector2(0, y), fs, col)
	return p.y + y


func _process(delta: float) -> void:
	_t += delta
	if not ref_done and ref_sim != null:
		var n := 0
		while not ref_sim.over and n < 700:
			ref_sim.step(0.5)
			n += 1
		ref_progress = clampf(ref_sim.t / ref_sim.dur, 0.0, 1.0)
		if ref_sim.over:
			ref_done = true
	queue_redraw()


func _draw() -> void:
	scrim(0.93)
	var sc: Dictionary = sim.final_scores
	header("SHIFT COMPLETE", String(meta.title).to_upper())
	# left: grade card
	var left := Rect2(64, 150, 360, vs.y - 150 - 124)
	UIKit.panel(self, left, UIKit.grade_color(sc.grade))
	var gc := UIKit.grade_color(sc.grade)
	var k := clampf(_t / 0.7, 0.0, 1.0)
	var ease_k := 1.0 - pow(1.0 - k, 3.0)
	var c := left.position + Vector2(left.size.x * 0.5, 150.0)
	draw_circle(c, 96.0 * ease_k, Color(gc, 0.08))
	draw_arc(c, 92.0 * ease_k, 0, TAU, 64, gc, 4.0, true)
	draw_arc(c, 80.0 * ease_k, -0.4, TAU * 0.6, 40, Color(gc, 0.4), 2.0, true)
	UIKit.text(self, sc.grade, c + Vector2(-80, 48) , maxi(1, int(130.0 * ease_k)), gc, true, HORIZONTAL_ALIGNMENT_CENTER, 160)
	var overall: float = sc.overall * clampf(_t / 1.2, 0.0, 1.0)
	UIKit.text(self, "%.1f" % overall, left.position + Vector2(0, 300), 44, UIKit.INK, true, HORIZONTAL_ALIGNMENT_CENTER, left.size.x)
	UIKit.tracked(self, "OVERALL RATING", left.position + Vector2(left.size.x * 0.5 - 70, 326), 10, UIKit.INK2, 3.0)
	var y := left.position.y + 366.0
	if meta.has("goal"):
		var ok_o: bool = sc.overall >= meta.goal
		var ok_s: bool = sc.safety >= meta.goal_safety
		UIKit.icon(self, "check" if ok_o else "warn", Vector2(left.position.x + 36, y), 20, UIKit.GOOD if ok_o else UIKit.BAD, 1.6)
		UIKit.text(self, "Rating %d  (%d needed)" % [int(sc.overall), meta.goal], Vector2(left.position.x + 60, y + 5), 13, UIKit.INK, true)
		UIKit.icon(self, "check" if ok_s else "warn", Vector2(left.position.x + 36, y + 32), 20, UIKit.GOOD if ok_s else UIKit.BAD, 1.6)
		UIKit.text(self, "Safety %d  (%d needed)" % [int(sc.safety), meta.goal_safety], Vector2(left.position.x + 60, y + 37), 13, UIKit.INK, true)
		y += 70.0
	UIKit.icon(self, "star", Vector2(left.position.x + 36, y), 20, UIKit.AMBER, 1.6)
	UIKit.text(self, "+%d CREDITS" % earned, Vector2(left.position.x + 60, y + 6), 15, UIKit.AMBER, true)
	# achievements unlocked by this shift, pinned to the bottom of the card
	var al: Array = info.get("achievements", [])
	for ai in al.size():
		var def: Dictionary = {}
		for dd in Game.ACHIEVEMENTS:
			if dd.id == al[ai]:
				def = dd
		if def.is_empty():
			continue
		var ay := left.end.y - 34.0 - (al.size() - 1 - ai) * 40.0
		UIKit.icon(self, def.icon, Vector2(left.position.x + 40.0, ay), 32, UIKit.INK)
		UIKit.text(self, "ACHIEVEMENT", Vector2(left.position.x + 66.0, ay - 6.0), 9, UIKit.GOOD, true)
		UIKit.text(self, def.name, Vector2(left.position.x + 66.0, ay + 10.0), 14, UIKit.INK, true)
	# where the credits came from
	var by := y + 30.0
	for ln in info.get("breakdown", {}).get("lines", []):
		UIKit.text(self, ln[0], Vector2(left.position.x + 24.0, by), 12, UIKit.INK2, true)
		UIKit.mtext(self, ln[1], Vector2(left.position.x, by), 12, UIKit.INK, HORIZONTAL_ALIGNMENT_RIGHT, left.size.x - 24.0)
		by += 20.0
	if info.has("rank") and by < left.end.y - 60.0:
		by += 12.0
		draw_line(Vector2(left.position.x + 24.0, by - 12.0), Vector2(left.end.x - 24.0, by - 12.0), Color(1, 1, 1, 0.12), 1.0)
		var rk: Dictionary = info.rank
		if info.get("rank_up", false):
			UIKit.text(self, "RANK UP", Vector2(left.position.x + 24.0, by + 4.0), 12, UIKit.GOOD, true)
			UIKit.text(self, String(rk.name), Vector2(left.position.x + 24.0, by + 24.0), 15, UIKit.GOOD, true)
		else:
			UIKit.text(self, "%s  +%d XP" % [Game.profile_name().to_upper(), int(info.get("xp_gain", 0))], Vector2(left.position.x + 24.0, by + 4.0), 12, UIKit.INK, true)
			UIKit.meter(self, Rect2(left.position.x + 24.0, by + 14.0, left.size.x - 48.0, 6.0), rk.frac, Game.profile_color())
			UIKit.text(self, String(rk.name), Vector2(left.position.x + 24.0, by + 38.0), 11, UIKit.INK2, true)
	if view == 1:
		_draw_details(left)
		footer()
		return
	# right: KPI comparison
	var rx := left.end.x + 32.0
	var right := Rect2(rx, 150, vs.x - rx - 64.0, vs.y - 150 - 124)
	UIKit.panel(self, right, UIKit.ACCENT)
	UIKit.tracked(self, "YOU  VS  AUTO-DISPATCH", right.position + Vector2(28, 44), 13, UIKit.INK, 3.0)
	var rf: Dictionary = ref_sim.final_scores if ref_done else {}
	if ref_done:
		UIKit.text(self, "Same shift, same disruptions", Vector2(0, right.position.y + 44), 11, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_RIGHT, right.size.x - 28)
	else:
		UIKit.text(self, "Running reference shift…  %d%%" % int(ref_progress * 100.0), Vector2(0, right.position.y + 44), 11, UIKit.AMBER, true, HORIZONTAL_ALIGNMENT_RIGHT, right.size.x - 28)
	var rows := [["ON-TIME PERFORMANCE", "otp", 100.0, "%d%%"], ["PASSENGER SATISFACTION", "sat", 100.0, "%d%%"],
		["SAFETY", "safety", 100.0, "%d"], ["REVENUE  (₹ LAKH)", "revenue", maxf(1.0, sim.dur / 3600.0 * 14.0), "%.1f"]]
	var yy := right.position.y + 96.0
	var bw := right.size.x - 56.0
	for row in rows:
		var key: String = row[1]
		var mx: float = row[2]
		var v: float = sc[key] * clampf(_t / 1.0, 0.0, 1.0)
		var col := UIKit.score_color(sc[key] / mx * 100.0) if key != "revenue" else UIKit.AMBER
		UIKit.tracked(self, row[0], Vector2(right.position.x + 28, yy), 10, UIKit.INK2, 2.0)
		UIKit.text(self, row[3] % v, Vector2(right.position.x + 28, yy + 34), 28, col, true)
		var br := Rect2(right.position.x + 28, yy + 46, bw, 8)
		UIKit.meter(self, br, v / mx, col)
		if ref_done:
			var rv: float = rf[key]
			var mxp := br.position.x + bw * clampf(rv / mx, 0.0, 1.0)
			draw_colored_polygon(PackedVector2Array([Vector2(mxp, br.position.y - 4), Vector2(mxp + 6, br.position.y + 4), Vector2(mxp, br.position.y + 12), Vector2(mxp - 6, br.position.y + 4)]), UIKit.INK)
			UIKit.text(self, ("AUTO " + row[3]) % rv, Vector2(0, yy + 34), 13, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_RIGHT, right.size.x - 28 + (right.position.x * 0.0))
		yy += 92.0
	var stats := [["ARRIVALS", str(sc.arr)], ["DEPARTURES", str(sc.dep)], ["GO-AROUNDS", str(sc.goarounds)], ["HOLDING", "%d min" % int(sc.hold_min)]]
	var sx := right.position.x + 28
	for s in stats:
		UIKit.tracked(self, s[0], Vector2(sx, yy + 10), 9, UIKit.INK3, 2.0)
		UIKit.text(self, s[1], Vector2(sx, yy + 36), 20, UIKit.INK, true)
		sx += (bw) / 4.0
	if ref_done:
		var d: float = sc.overall - rf.overall
		var msg := "You out-flew Auto-Dispatch by %.1f points." % d if d >= 0.0 else "Auto-Dispatch edged you by %.1f points." % -d
		UIKit.text(self, msg, Vector2(right.position.x + 28, right.end.y - 22), 14, UIKit.GOOD if d >= 0.0 else UIKit.AMBER, true)
	footer()
