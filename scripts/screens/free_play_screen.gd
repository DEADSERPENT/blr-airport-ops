extends ScreenBase
## Free play (game mode): choose a shift, difficulty and assist level.

var presets: Array
var sel := 0
var diff := 1
var assist := 0
var b_start: GButton
var b_back: GButton
var length := 1
var diff_btns: Array = []
var assist_btns: Array = []
var length_btns: Array = []
const DIFFS := [["RELAXED", 0.85], ["STANDARD", 1.0], ["CHAOS", 1.25]]
const ASSISTS := ["MANUAL", "DEPARTURES AUTO", "FULL AUTO"]
## Shift length in game minutes; 0 keeps the shift type's own length. At the standard pace: about 6, 13 and 21+ real minutes.
const LENGTHS := [["QUICK", 45], ["STANDARD", 90], ["FULL", 0]]


func _build() -> void:
	presets = Shifts.presets()
	assist = int(Game.data.get("assist", 0))
	b_start = btn("START SHIFT  ·  ENTER", "primary", Vector2(300, 54), func():
		Game.data.assist = assist
		Game.save()
		close({"preset": presets[sel], "difficulty": DIFFS[diff][1], "assist": assist, "length": LENGTHS[length][1]}))
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	esc_enabled = true
	primary = b_start
	b_start.font_size = 16
	for i in DIFFS.size():
		var b := btn(DIFFS[i][0], "ghost", Vector2(110, 38), func():
			diff = i
			_sync())
		b.font_size = 12
		diff_btns.append(b)
	for i in ASSISTS.size():
		var b2 := btn(ASSISTS[i], "ghost", Vector2(140, 38), func():
			assist = i
			_sync())
		b2.font_size = 12
		assist_btns.append(b2)
	for i in LENGTHS.size():
		var b3 := btn(LENGTHS[i][0], "ghost", Vector2(110, 38), func():
			length = i
			_sync())
		b3.font_size = 12
		length_btns.append(b3)
	_sync()


func _sync() -> void:
	for i in diff_btns.size():
		diff_btns[i].toggled = i == diff
	for i in assist_btns.size():
		assist_btns[i].toggled = i == assist
	for i in length_btns.size():
		length_btns[i].toggled = i == length
	queue_redraw()


func _card(i: int) -> Rect2:
	var cols := 4
	var w := minf(330.0, (vs.x - 128.0 - 3 * 16.0) / cols)
	var h := 150.0
	return Rect2(64.0 + (i % cols) * (w + 16.0), 150.0 + (i / cols) * (h + 16.0), w, h)


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	b_start.position = Vector2(vs.x - 64 - 300, vs.y - 96)
	var y := 150.0 + 2 * 166.0 + 40.0
	for i in diff_btns.size():
		diff_btns[i].position = Vector2(64 + i * 116.0, y + 24.0)
	for i in assist_btns.size():
		assist_btns[i].position = Vector2(434.0 + i * 146.0, y + 24.0)
	for i in length_btns.size():
		length_btns[i].position = Vector2(900.0 + i * 116.0, y + 24.0)


func _input(e: InputEvent) -> void:
	super(e)
	# difficulty and assist without the mouse: D / A on the keyboard, LB / X on a controller
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not e.is_echo():
		var cyc_d: bool = (e is InputEventKey and e.keycode == KEY_D) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_LEFT_SHOULDER)
		var cyc_a: bool = (e is InputEventKey and e.keycode == KEY_A) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_X)
		var cyc_l: bool = (e is InputEventKey and e.keycode == KEY_L) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_RIGHT_SHOULDER)
		if cyc_l:
			get_viewport().set_input_as_handled()
			length = (length + 1) % LENGTHS.size()
			Sfx.play("tick")
			_sync()
			return
		if cyc_d or cyc_a:
			get_viewport().set_input_as_handled()
			if cyc_d:
				diff = (diff + 1) % DIFFS.size()
			else:
				assist = (assist + 1) % ASSISTS.size()
			Sfx.play("tick")
			_sync()
			return
	var nd := nav_dir(e)
	if nd != Vector2i.ZERO:
		var d := nd.x + nd.y * 4
		if d != 0:
			get_viewport().set_input_as_handled()
			sel = clampi(sel + d, 0, presets.size() - 1)
			Sfx.play("tick")
			queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in presets.size():
			if _card(i).has_point(e.position):
				sel = i
				queue_redraw()


func _draw() -> void:
	scrim(0.9)
	header("FREE PLAY", "Real time, real weather, real crowd. Pick a shift type. Your upgrades carry over from story mode.")
	# this week's challenges
	var ws := Game.weekly_state()
	var wx := 64.0
	UIKit.tracked(self, "THIS WEEK", Vector2(wx, 134), 10, UIKit.INK3, 2.5)
	wx += 96.0
	for w in Challenges.weekly(Game.current_week()):
		var done: bool = ws.done.has(w.id)
		var label: String = "%s%s: %s" % ["✓ " if done else "", w.name, w.desc]
		UIKit.text(self, label, Vector2(wx, 134), 11, UIKit.GOOD if done else UIKit.INK2, true)
		wx += UIKit.text_w(label, 11, true) + 24.0
	UIKit.text(self, "+%d each" % Challenges.WEEKLY_REWARD, Vector2(0, 134), 11, UIKit.ACCENT, true, HORIZONTAL_ALIGNMENT_RIGHT, vs.x - 64.0)
	for i in presets.size():
		var p: Dictionary = presets[i]
		var r := _card(i)
		var s := i == sel
		UIKit.panel(self, r, UIKit.ACCENT if s else UIKit.INK3, UIKit.PANEL_HI if s else UIKit.PANEL, 12.0, s)
		if s:
			draw_polyline(UIKit.closed(UIKit.chamfer(r, 12.0)), Color(UIKit.ACCENT, 0.9), 2.0, true)
		UIKit.text(self, p.name.to_upper(), r.position + Vector2(16, 34), 17, UIKit.INK, true)
		var tc: Color = {"Easy": UIKit.GOOD, "Medium": UIKit.ACCENT, "Hard": UIKit.AMBER, "Extreme": UIKit.BAD, "Random": UIKit.VIOLET}.get(p.tag, UIKit.ACCENT)
		UIKit.chip(self, p.tag.to_upper(), r.position + Vector2(16, 46), tc, 10)
		_wrap(p.desc, r.position + Vector2(16, 90), r.size.x - 32.0, 12, UIKit.INK2)
		var hr := int(p.start_hour)
		UIKit.text(self, "%02d:%02d  ·  %d MIN" % [hr, int((p.start_hour - hr) * 60.0), p.duration_min], r.position + Vector2(16, r.size.y - 14), 11, UIKit.INK3, true)
	var y := 150.0 + 2 * 166.0 + 40.0
	UIKit.tracked(self, "DIFFICULTY", Vector2(64, y + 14), 11, UIKit.INK2, 3.0)
	UIKit.tracked(self, "AUTO-DISPATCH ASSIST", Vector2(434, y + 14), 11, UIKit.INK2, 3.0)
	UIKit.tracked(self, "SHIFT LENGTH", Vector2(900, y + 14), 11, UIKit.INK2, 3.0)
	# live consequences of the current choices
	var p2: Dictionary = presets[sel]
	var diffs := ["15% fewer flights and calmer disruptions.", "Standard traffic and disruptions.", "25% more flights and more disruptions."]
	var assists := ["You clear every arrival and departure yourself.", "Auto-Dispatch handles pushback and runway choice for departures.", "Auto-Dispatch runs the whole shift. Good for watching and learning."]
	var mins: int = LENGTHS[length][1] if int(LENGTHS[length][1]) > 0 else int(p2.duration_min)
	var arrivals := int(round(float(p2.arrivals_per_hr) * float(mins) / 60.0 * DIFFS[diff][1] * float(p2.get("difficulty", 1.0))))
	var sy := y + 88.0
	draw_rect(Rect2(64, sy - 6, vs.x - 128.0, 1), UIKit.LINE)
	UIKit.mtext(self, "~%d ARRIVALS  ·  %d MIN SHIFT  ·  ABOUT %d MIN TO PLAY" % [arrivals, mins, int(round(float(mins) / Game.time_scale()))], Vector2(64, sy + 22), 13, UIKit.ACCENT)
	UIKit.text(self, diffs[diff] + "  " + assists[assist], Vector2(64, sy + 46), 13, UIKit.INK2, true)
	var hx := 64.0
	hx += UIKit.keycap(self, "← ↑ ↓ →", Vector2(hx, sy + 66.0), 12) + 8.0
	UIKit.text(self, "choose a shift", Vector2(hx, sy + 86.0), 12, UIKit.INK2, true)
	hx += UIKit.text_w("choose a shift", 12, true) + 24.0
	hx += UIKit.keycap(self, "D", Vector2(hx, sy + 66.0), 12) + 8.0
	UIKit.text(self, "difficulty", Vector2(hx, sy + 86.0), 12, UIKit.INK2, true)
	hx += UIKit.text_w("difficulty", 12, true) + 24.0
	hx += UIKit.keycap(self, "A", Vector2(hx, sy + 66.0), 12) + 8.0
	UIKit.text(self, "assist", Vector2(hx, sy + 86.0), 12, UIKit.INK2, true)
	hx += UIKit.text_w("assist", 12, true) + 24.0
	hx += UIKit.keycap(self, "L", Vector2(hx, sy + 66.0), 12) + 8.0
	UIKit.text(self, "length", Vector2(hx, sy + 86.0), 12, UIKit.INK2, true)
	hx += UIKit.text_w("length", 12, true) + 24.0
	hx += UIKit.keycap(self, "ENTER", Vector2(hx, sy + 66.0), 12) + 8.0
	UIKit.text(self, "start shift", Vector2(hx, sy + 86.0), 12, UIKit.INK2, true)
	footer()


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
