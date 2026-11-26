extends ScreenBase
## Story mode: chapter select as a 4x2 grid, fully keyboard driven.

var chapters: Array
var sel := 0
var b_start: GButton
var b_back: GButton
const COLS := 4
const CH := 196.0
const GAP := 16.0


func _build() -> void:
	chapters = Shifts.story()
	sel = clampi(int(Game.data.story_unlocked) - 1, 0, chapters.size() - 1)
	b_start = btn("START CHAPTER  ·  ENTER", "primary", Vector2(300, 54), _start)
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	b_start.font_size = 15
	esc_enabled = true
	primary = b_start


func _start() -> void:
	if _unlocked(sel):
		close({"chapter": chapters[sel]})


func _unlocked(i: int) -> bool:
	return i + 1 <= int(Game.data.story_unlocked)


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	b_start.position = Vector2(vs.x - 64 - 300, vs.y - 96)
	b_start.disabled = not _unlocked(sel)


func _card(i: int) -> Rect2:
	var w := minf(350.0, (vs.x - 128.0 - GAP * (COLS - 1)) / COLS)
	return Rect2(64.0 + (i % COLS) * (w + GAP), 150.0 + (i / COLS) * (CH + GAP), w, CH)


func _input(e: InputEvent) -> void:
	super(e)
	var nd := nav_dir(e)
	if nd != Vector2i.ZERO:
		var d := nd.x + nd.y * COLS
		if d != 0:
			get_viewport().set_input_as_handled()
			sel = clampi(sel + d, 0, chapters.size() - 1)
			b_start.disabled = not _unlocked(sel)
			Sfx.play("tick")
			queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in chapters.size():
			if _card(i).has_point(e.position):
				if sel == i and e.double_click:
					_start()
				sel = i
				b_start.disabled = not _unlocked(sel)
				Sfx.play("tick")
				queue_redraw()


func _draw() -> void:
	scrim(0.9)
	header("STORY MODE", "Your career in the Airport Operations Control Centre.")
	for i in chapters.size():
		_draw_card(i)
	# keyboard hints
	var hx := 64.0
	var hy := 150.0 + 2.0 * (CH + GAP) + 18.0
	hx += UIKit.keycap(self, "← ↑ ↓ →", Vector2(hx, hy), 12) + 8.0
	UIKit.text(self, "choose a chapter", Vector2(hx, hy + 20.0), 12, UIKit.INK2, true)
	hx += UIKit.text_w("choose a chapter", 12, true) + 26.0
	hx += UIKit.keycap(self, "ENTER", Vector2(hx, hy), 12) + 8.0
	UIKit.text(self, "start", Vector2(hx, hy + 20.0), 12, UIKit.INK2, true)
	_draw_briefing(Rect2(64.0, hy + 46.0, vs.x - 128.0, vs.y - 112.0 - (hy + 46.0)))
	footer()


const EVENT_NAMES := {"storm": "Thunderstorm", "fog": "Fog", "birds": "Bird strike", "wind": "Wind shift", "airshow": "Air show",
		"vip": "VIP arrival", "emergency": "Medical emergency", "fuel": "Low-fuel arrival", "nh44": "NH44 traffic jam"}


## Shift briefing for the highlighted chapter: conditions, hazards in order, goals and best result.
func _draw_briefing(r: Rect2) -> void:
	if r.size.y < 70.0:
		return
	var ch: Dictionary = chapters[sel]
	var cfg: Dictionary = ch.cfg
	draw_rect(r, Color(0.06, 0.07, 0.09, 0.72))
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), UIKit.ACCENT)
	UIKit.tracked(self, "SHIFT BRIEFING", r.position + Vector2(20, 24), 11, UIKit.ACCENT, 4.0)
	UIKit.display(self, "%02d  %s" % [int(ch.id), String(ch.title).to_upper()], r.position + Vector2(20, 56), 26, UIKit.INK, 2.0)
	var cols := [["DURATION", "%d MIN" % int(cfg.duration_min)], ["TRAFFIC", "%d / HR" % int(cfg.arrivals_per_hr)], ["WIND", "FROM %s" % String(cfg.get("wind", "E"))],
			["GOAL", "%d  ·  SAFETY %d" % [int(ch.goal), int(ch.goal_safety)]]]
	var best: String = Game.data.story_best.get(str(ch.id), "")
	cols.append(["BEST", best if best != "" else "NOT YET"])
	var x := r.position.x + 330.0
	for c in cols:
		UIKit.tracked(self, c[0], Vector2(x, r.position.y + 24.0), 10, UIKit.INK3, 3.0)
		UIKit.mtext(self, c[1], Vector2(x, r.position.y + 50.0), 16, UIKit.INK)
		x += 150.0 if c[0] != "GOAL" else 210.0
	var line := ""
	var hz := []
	for ev in cfg.get("events", []):
		hz.append("%s +%dm" % [EVENT_NAMES.get(ev.type, String(ev.type).capitalize()), int(ev.at)])
	if cfg.get("rand_events", false):
		hz.append("random events")
	line = "  ·  ".join(hz) if not hz.is_empty() else "No scheduled hazards. Normal operations."
	UIKit.tracked(self, "HAZARDS", Vector2(r.position.x + 330.0, r.position.y + 84.0), 10, UIKit.INK3, 3.0)
	UIKit.text(self, line, Vector2(r.position.x + 330.0, r.position.y + 106.0), 13, UIKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 360.0)


func _draw_card(i: int) -> void:
	var ch: Dictionary = chapters[i]
	var r := _card(i)
	var unlocked := _unlocked(i)
	var best: String = Game.data.story_best.get(str(ch.id), "")
	var selected := i == sel
	if selected:
		var cc := r.get_center()
		draw_set_transform(cc * -0.02, 0.0, Vector2(1.02, 1.02))
	# explicit card states: locked (dim, flat) / available / completed (green tick) / selected (cyan frame)
	var tick := UIKit.INK3
	if unlocked:
		tick = UIKit.GOOD if best != "" else UIKit.ACCENT
	if selected:
		for g in 4:
			draw_polyline(UIKit.closed(UIKit.chamfer(r.grow(2.0 + g * 3.0), 12.0)), Color(UIKit.ACCENT, 0.16 - g * 0.035), 3.0, true)
	UIKit.panel(self, r, tick, UIKit.PANEL_HI if selected else UIKit.PANEL, 12.0, unlocked)
	_atmosphere(r, ch, 1.0 if unlocked else 0.4)
	if selected:
		draw_polyline(UIKit.closed(UIKit.chamfer(r, 12.0)), Color(UIKit.ACCENT, 0.95), 2.0, true)
	var a := 1.0 if unlocked else 0.55
	UIKit.mtext(self, "%02d" % ch.id, r.position + Vector2(16, 52), 38, Color(UIKit.ACCENT if unlocked else UIKit.INK3, a))
	# title always fits on one line
	var title: String = String(ch.title).to_upper()
	var fs := 17
	while fs > 11 and UIKit.text_w(title, fs, true) > r.size.x - 34.0:
		fs -= 1
	UIKit.text(self, title, r.position + Vector2(16, 82), fs, Color(UIKit.INK, a), true)
	UIKit.text(self, String(ch.date).to_upper(), r.position + Vector2(16, 101), 11, Color(UIKit.INK2, a), true)
	_wrap(ch.blurb, r.position + Vector2(16, 124), r.size.x - 32.0, 12, Color(UIKit.INK2, a))
	# disruption icons, large enough to read
	var ix := r.position.x + 16.0
	var seen := {}
	for ev in ch.cfg.get("events", []):
		if seen.has(ev.type):
			continue
		seen[ev.type] = true
		var ic: String = {"storm": "rain", "fog": "fog", "birds": "bird", "wind": "wind", "airshow": "warn", "vip": "star", "emergency": "warn", "fuel": "fuel", "nh44": "bus"}.get(ev.type, "warn")
		UIKit.icon(self, ic, Vector2(ix + 11, r.end.y - 50), 22, Color(UIKit.AMBER, a), 1.6)
		ix += 30.0
	# bottom line: goal, or what unlocks the chapter
	if unlocked:
		UIKit.mtext(self, "GOAL %d  ·  SAFETY %d" % [ch.goal, ch.goal_safety], r.position + Vector2(16, r.size.y - 14), 11, Color(UIKit.INK2, a))
	else:
		UIKit.icon(self, "lock", r.position + Vector2(r.size.x - 28, 30), 22, UIKit.INK3, 1.6)
		UIKit.text(self, "LOCKED  ·  FINISH CHAPTER %d" % (int(ch.id) - 1), r.position + Vector2(16, r.size.y - 14), 11, UIKit.INK3, true)
	if best != "":
		var gc := UIKit.grade_color(best)
		var c := r.position + Vector2(r.size.x - 36, 38)
		draw_arc(c, 20, 0, TAU, 28, gc, 2.5, true)
		UIKit.text(self, best, c + Vector2(-20, 10), 26, gc, true, HORIZONTAL_ALIGNMENT_CENTER, 40)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Faint weather artwork inside each chapter card: rain streaks, fog bands, or a radar sweep.
func _atmosphere(r: Rect2, ch: Dictionary, k: float) -> void:
	var kinds := {}
	for ev in ch.cfg.get("events", []):
		kinds[ev.type] = true
	var top := r.position.y + 10.0
	if kinds.has("storm"):
		for i in 16:
			var x := r.position.x + 14.0 + i * (r.size.x - 28.0) / 16.0
			var y := top + float((i * 37) % 22)
			draw_line(Vector2(x, y), Vector2(x - 7.0, y + 30.0), Color(UIKit.BLUE, 0.20 * k), 1.4, true)
	elif kinds.has("fog"):
		for j in 4:
			var y2 := top + 8.0 + j * 17.0
			draw_line(Vector2(r.position.x + 12.0 + j * 9.0, y2), Vector2(r.end.x - 12.0 - (3 - j) * 14.0, y2), Color(0.8, 0.85, 0.9, 0.10 * k), 7.0, true)
	else:
		var c := Vector2(r.end.x - 34.0, r.position.y + 40.0)
		for rr in [14.0, 26.0, 38.0]:
			draw_arc(c, rr, PI, TAU, 24, Color(UIKit.ACCENT, 0.10 * k), 1.2, true)
		draw_line(c, c + Vector2.from_angle(-PI * 0.3) * 38.0, Color(UIKit.ACCENT, 0.22 * k), 1.4, true)


func _wrap(text: String, p: Vector2, w: float, fs: int, col: Color) -> void:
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
