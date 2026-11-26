extends ScreenBase
## The active profile's career record: rank, lifetime stats, story progress and recent shifts.

var b_switch: GButton
var b_back: GButton
var b_cta: GButton
var _hover := -1


func _build() -> void:
	esc_enabled = true
	b_switch = btn("SWITCH PROFILE  ·  P", "ghost", Vector2(250, 54), close.bind("profiles"))
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	b_cta = btn("START CHAPTER 1  ·  ENTER", "primary", Vector2(320, 54), close.bind("story"))
	b_cta.visible = Game.data.history.is_empty()
	if b_cta.visible:
		primary = b_cta


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	b_switch.position = Vector2(vs.x - 64 - 250, vs.y - 96)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var old := _hover
		_hover = -1
		for i in Game.ACHIEVEMENTS.size():
			if _ach_rect(i).has_point(e.position):
				_hover = i
		if old != _hover:
			queue_redraw()


func _ach_rect(i: int) -> Rect2:
	var rx := 64.0 + 340.0 + 28.0
	return Rect2(rx + i * 46.0, 150.0 + 2 * 80.0 + 18.0 + 92.0 + 22.0, 40.0, 40.0)


func _input(e: InputEvent) -> void:
	super(e)
	if e is InputEventKey and e.pressed and not e.is_echo() and e.keycode == KEY_P and not _closing:
		get_viewport().set_input_as_handled()
		close("profiles")


func _tile(r: Rect2, label: String, value: String, col: Color = UIKit.INK) -> void:
	UIKit.panel(self, r, UIKit.ACCENT, UIKit.PANEL, 10.0, false)
	UIKit.tracked(self, label, r.position + Vector2(14, 22), 10, UIKit.INK2, 2.0)
	UIKit.mtext(self, value, r.position + Vector2(14, 54), 22, col)


func _draw() -> void:
	scrim(0.9)
	header("CAREER", "Your record as a Duty Manager. Everything here belongs to this profile.")
	var d: Dictionary = Game.data
	var st: Dictionary = d.stats
	var col: Color = Game.profile_color()
	# ---- left: who you are
	var left := Rect2(64, 150, 340, vs.y - 150 - 124)
	UIKit.panel(self, left, col)
	UIKit.avatar(self, left.position + Vector2(left.size.x * 0.5, 100), 66.0, col, Game.skin_of(Game.profile_name()))
	var nm: String = Game.profile_name().to_upper()
	var fs := 38
	while fs > 18 and UIKit.display_w(nm, fs, 1.5) > left.size.x - 40.0:
		fs -= 2
	UIKit.display(self, nm, Vector2(left.position.x + (left.size.x - UIKit.display_w(nm, fs, 1.5)) * 0.5, left.position.y + 204.0), fs, UIKit.INK, 1.5)
	var rk: Dictionary = Game.rank_info()
	UIKit.text(self, rk.name, Vector2(left.position.x, left.position.y + 232.0), 14, col, true, HORIZONTAL_ALIGNMENT_CENTER, left.size.x)
	var bar := Rect2(left.position.x + 24.0, left.position.y + 252.0, left.size.x - 48.0, 8.0)
	UIKit.meter(self, bar, rk.frac, col)
	if rk.max:
		UIKit.text(self, "Highest rank reached", Vector2(left.position.x, left.position.y + 282.0), 12, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_CENTER, left.size.x)
	else:
		UIKit.mtext(self, "%d / %d XP" % [rk.xp, rk.next_xp], Vector2(left.position.x + 24.0, left.position.y + 282.0), 12, UIKit.INK2)
		UIKit.text(self, "next: " + String(rk.next_name), Vector2(left.position.x, left.position.y + 282.0), 12, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_RIGHT, left.size.x - 24.0)
	UIKit.mtext(self, "%d CREDITS" % int(d.credits), Vector2(left.position.x, left.position.y + 322.0), 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, left.size.x)
	# rating trend of the last shifts
	var hist: Array = d.history
	if hist.size() >= 2 and left.size.y > 420.0:
		UIKit.tracked(self, "RATING TREND", Vector2(left.position.x + 24.0, left.position.y + 362.0), 10, UIKit.INK3, 2.0)
		var pts := PackedVector2Array()
		var from := maxi(0, hist.size() - 12)
		var span := maxi(1, hist.size() - from - 1)
		for i in range(from, hist.size()):
			pts.append(Vector2(left.position.x + 24.0 + (left.size.x - 48.0) * float(i - from) / span, left.position.y + 410.0 - 36.0 * clampf(float(hist[i].rating) / 100.0, 0.0, 1.0)))
		draw_polyline(pts, col, 2.0, true)
		for p in pts:
			draw_circle(p, 3.0, col)
	# ---- right: totals
	var rx := left.end.x + 28.0
	var rw := vs.x - rx - 64.0
	var tw := (rw - 2 * 14.0) / 3.0
	var mins := int(st.minutes)
	var tiles := [["SHIFTS PLAYED", str(int(st.shifts))], ["FLIGHTS HANDLED", str(int(st.arrivals) + int(st.departures))], ["TIME ON DUTY", "%dh %02dm" % [mins / 60, mins % 60]],
		["BEST RATING", "%.1f" % float(st.best_rating)], ["S GRADES", str(int(st.s_grades))], ["GO-AROUNDS", str(int(st.goarounds))]]
	for i in tiles.size():
		_tile(Rect2(rx + (i % 3) * (tw + 14.0), 150.0 + (i / 3) * 80.0, tw, 66.0), tiles[i][0], tiles[i][1], UIKit.INK if i != 4 else UIKit.ACCENT)
	# ---- story progress
	var sy := 150.0 + 2 * 80.0 + 18.0
	UIKit.tracked(self, "STORY PROGRESS", Vector2(rx, sy + 12.0), 11, UIKit.INK2, 3.0)
	var cw := (rw - 6 * 10.0) / 7.0
	for i in 7:
		var cr := Rect2(rx + i * (cw + 10.0), sy + 24.0, cw, 44.0)
		var cid := str(i + 1)
		var unlocked: bool = i + 1 <= int(d.story_unlocked)
		var g: String = d.story_best.get(cid, "")
		var cleared: bool = d.story_stats.get(cid, {}).get("cleared", false)
		draw_colored_polygon(UIKit.chamfer(cr, 4.0), Color(0.07, 0.08, 0.1, 0.9))
		draw_polyline(UIKit.closed(UIKit.chamfer(cr, 4.0)), UIKit.GOOD if cleared else (UIKit.ACCENT if unlocked else Color(1, 1, 1, 0.12)), 1.5, true)
		UIKit.mtext(self, "%02d" % (i + 1), cr.position + Vector2(8, 18), 12, UIKit.INK if unlocked else UIKit.INK3)
		if g != "":
			UIKit.text(self, g, cr.position + Vector2(0, 38), 20, UIKit.grade_color(g), true, HORIZONTAL_ALIGNMENT_RIGHT, cr.size.x - 8.0)
		elif not unlocked:
			UIKit.icon(self, "lock", cr.position + Vector2(cr.size.x - 18, 26), 16, UIKit.INK3, 1.4)
	# ---- achievements
	var ay := sy + 92.0
	var got := 0
	for dd in Game.ACHIEVEMENTS:
		if d.achievements.has(dd.id):
			got += 1
	UIKit.tracked(self, "ACHIEVEMENTS  %d / %d" % [got, Game.ACHIEVEMENTS.size()], Vector2(rx, ay + 12.0), 11, UIKit.INK2, 3.0)
	for i in Game.ACHIEVEMENTS.size():
		var dd: Dictionary = Game.ACHIEVEMENTS[i]
		var ar := _ach_rect(i)
		var have: bool = d.achievements.has(dd.id)
		draw_colored_polygon(UIKit.chamfer(ar, 4.0), Color(0.07, 0.08, 0.1, 0.9))
		draw_polyline(UIKit.closed(UIKit.chamfer(ar, 4.0)), Color(UIKit.ACCENT, 0.9) if have else Color(1, 1, 1, 0.1), 1.5, true)
		UIKit.icon(self, dd.icon, ar.get_center(), 30, Color(1, 1, 1, 1.0 if have else 0.22))
	if _hover >= 0:
		var hd: Dictionary = Game.ACHIEVEMENTS[_hover]
		UIKit.text(self, "%s: %s" % [hd.name, hd.desc], Vector2(rx + 11 * 46.0 + 12.0, ay + 62.0), 12, UIKit.INK, true)
	# ---- recent shifts
	var ty := sy + 170.0
	UIKit.tracked(self, "RECENT SHIFTS", Vector2(rx, ty + 12.0), 11, UIKit.INK2, 3.0)
	var cols := [["DATE", 0.0], ["SHIFT", 0.15], ["MODE", 0.50], ["GRADE", 0.62], ["RATING", 0.72], ["SAFETY", 0.83], ["CREDITS", 0.93]]
	for c in cols:
		UIKit.text(self, c[0], Vector2(rx + rw * c[1], ty + 40.0), 10, UIKit.INK3, true)
	draw_line(Vector2(rx, ty + 46.0), Vector2(rx + rw, ty + 46.0), Color(1, 1, 1, 0.12), 1.0)
	var room := int((left.end.y - (ty + 52.0)) / 24.0)
	if hist.is_empty():
		UIKit.text(self, "No flight log yet. Your first shift is waiting in the AOCC.", Vector2(rx, ty + 84.0), 14, UIKit.INK2, true)
		b_cta.position = Vector2(rx, ty + 112.0)
	var shown := 0
	for i in range(hist.size() - 1, -1, -1):
		if shown >= room:
			break
		var h: Dictionary = hist[i]
		var yy := ty + 68.0 + shown * 24.0
		if shown % 2 == 0:
			draw_rect(Rect2(rx - 6.0, yy - 15.0, rw + 12.0, 22.0), Color(1, 1, 1, 0.03))
		var dt := Time.get_datetime_dict_from_unix_time(int(h.t))
		UIKit.mtext(self, "%02d %s" % [dt.day, ["", "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"][dt.month]], Vector2(rx + rw * cols[0][1], yy), 11, UIKit.INK2)
		var ttl: String = String(h.title)
		UIKit.text(self, ttl, Vector2(rx + rw * cols[1][1], yy), 12, UIKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, rw * 0.34)
		UIKit.text(self, "%s%s" % [h.mode, "" if h.passed else " · MISSED"], Vector2(rx + rw * cols[2][1], yy), 11, UIKit.INK2 if h.passed else UIKit.AMBER, true)
		UIKit.text(self, h.grade, Vector2(rx + rw * cols[3][1], yy + 1), 15, UIKit.grade_color(h.grade), true)
		UIKit.mtext(self, "%.1f" % float(h.rating), Vector2(rx + rw * cols[4][1], yy), 12, UIKit.INK)
		UIKit.mtext(self, str(int(h.safety)), Vector2(rx + rw * cols[5][1], yy), 12, UIKit.INK)
		UIKit.mtext(self, "+%d" % int(h.credits), Vector2(rx + rw * cols[6][1], yy), 12, UIKit.ACCENT)
		shown += 1
	footer()
