extends ScreenBase
## New profile: type a name, pick an avatar colour. Used on a fresh install (cannot be skipped)
## and when adding another profile. Fully keyboard operable; a controller can step through name ideas.

var text := ""
var color_idx := 0
var first_run := false
var cancelable := true
var err := ""
var _idea := -1
var _t := 0.0
var b_ok: GButton
var b_roll: GButton
var b_back: GButton
var b_prev: GButton
var b_next: GButton


func _build() -> void:
	esc_enabled = cancelable
	b_ok = btn("CREATE PROFILE  ·  ENTER", "primary", Vector2(330, 54), _confirm)
	b_roll = btn("RANDOM NAME  ·  TAB", "ghost", Vector2(240, 54), _roll)
	b_ok.font_size = 15
	b_roll.font_size = 15
	# Space must type a space here, so these buttons are mouse-only; the keys above do the same jobs
	b_ok.focus_mode = Control.FOCUS_NONE
	b_roll.focus_mode = Control.FOCUS_NONE
	b_prev = btn("<", "ghost", Vector2(54, 64), _step_idea.bind(-1))
	b_next = btn(">", "ghost", Vector2(54, 64), _step_idea.bind(1))
	b_prev.font_size = 24
	b_next.font_size = 24
	b_prev.focus_mode = Control.FOCUS_NONE
	b_next.focus_mode = Control.FOCUS_NONE
	if cancelable:
		b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
		b_back.focus_mode = Control.FOCUS_NONE
	_roll()


func _panel() -> Rect2:
	var w := minf(880.0, vs.x - 128.0)
	return Rect2((vs.x - w) * 0.5, maxf(70.0, vs.y * 0.5 - 270.0), w, 500.0)


func _field() -> Rect2:
	var p := _panel()
	return Rect2(p.position.x + 380.0, p.position.y + 170.0, p.size.x - 380.0 - 30.0 - 128.0, 64.0)


func _relayout() -> void:
	var p := _panel()
	var f := _field()
	b_prev.position = Vector2(f.end.x + 10.0, f.position.y)
	b_next.position = Vector2(f.end.x + 70.0, f.position.y)
	b_ok.position = Vector2(p.end.x - 330.0 - 30.0, p.end.y - 82.0)
	b_roll.position = Vector2(p.end.x - 330.0 - 30.0 - 240.0 - 14.0, p.end.y - 82.0)
	if b_back != null:
		b_back.position = Vector2(64, vs.y - 96)


func _swatch(i: int) -> Rect2:
	var f := _field()
	return Rect2(f.position.x + i * 46.0, f.end.y + 68.0, 36.0, 36.0)


func _roll() -> void:
	var pool: Array = []
	for n in Game.NAME_IDEAS:
		if not Game.name_taken(n):
			pool.append(n)
	if pool.is_empty():
		pool = Game.NAME_IDEAS
	text = pool[randi() % pool.size()]
	err = ""
	Sfx.play("tick")
	queue_redraw()


func _step_idea(d: int) -> void:
	_idea = posmod(_idea + d, Game.NAME_IDEAS.size())
	text = Game.NAME_IDEAS[_idea]
	err = ""
	Sfx.play("tick")


func _confirm() -> void:
	err = Game.name_error(text)
	if err != "":
		Sfx.play("error")
		queue_redraw()
		return
	Sfx.play("confirm")
	close({"name": Game.clean_name(text), "color": color_idx})


func _char_ok(ch: String) -> bool:
	var c: int = ch.unicode_at(0)
	return (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch in [" ", "-", "'", "."]


func _input(e: InputEvent) -> void:
	if _closing:
		return
	super(e)
	if e is InputEventKey and e.pressed:
		var handled := true
		match e.keycode:
			KEY_BACKSPACE:
				text = text.left(maxi(0, text.length() - 1))
			KEY_ENTER, KEY_KP_ENTER:
				if not e.is_echo():
					_confirm()
			KEY_TAB:
				if not e.is_echo():
					_roll()
			KEY_LEFT:
				if not e.is_echo():
					color_idx = posmod(color_idx - 1, Game.AVATAR_COLORS.size())
					Sfx.play("tick")
			KEY_RIGHT:
				if not e.is_echo():
					color_idx = posmod(color_idx + 1, Game.AVATAR_COLORS.size())
					Sfx.play("tick")
			KEY_UP:
				if not e.is_echo():
					_step_idea(-1)
			KEY_DOWN:
				if not e.is_echo():
					_step_idea(1)
			KEY_ESCAPE:
				handled = false
			_:
				handled = false
				var code: int = e.unicode
				if code == 0 and e.keycode >= KEY_A and e.keycode <= KEY_Z:
					code = e.keycode + (0 if e.shift_pressed else 32)
				elif code == 0 and e.keycode >= KEY_0 and e.keycode <= KEY_9:
					code = e.keycode
				if code >= 32 and code != 127 and text.length() < Game.NAME_MAX:
					var ch := String.chr(code)
					if _char_ok(ch):
						text += ch
						handled = true
		if handled:
			get_viewport().set_input_as_handled()
			if e.keycode not in [KEY_ENTER, KEY_KP_ENTER]:
				err = ""
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A:
				_confirm()
			JOY_BUTTON_Y:
				_roll()
		get_viewport().set_input_as_handled()
	else:
		var nd := nav_dir(e)
		if nd.x != 0:
			color_idx = posmod(color_idx + nd.x, Game.AVATAR_COLORS.size())
			Sfx.play("tick")
		elif nd.y != 0:
			_step_idea(nd.y)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in Game.AVATAR_COLORS.size():
			if _swatch(i).has_point(e.position):
				color_idx = i
				Sfx.play("tick")
				queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	scrim(0.8)
	var p := _panel()
	var col: Color = Game.AVATAR_COLORS[color_idx]
	UIKit.panel(self, p, col)
	var title := "WELCOME ABOARD" if first_run else "NEW PROFILE"
	UIKit.display(self, title, Vector2(p.position.x + 32.0, p.position.y + 68.0), 46, UIKit.INK, 3.0)
	var sub := "Create your Duty Manager profile." if first_run else "Add another player to this computer."
	UIKit.text(self, sub, Vector2(p.position.x + 34.0, p.position.y + 98.0), 15, UIKit.INK2, true)
	# left: the character
	var ac := Vector2(p.position.x + 190.0, p.position.y + 250.0)
	UIKit.avatar(self, ac, 104.0, col, Game.skin_of(text))
	UIKit.text(self, "TRAINEE CONTROLLER", Vector2(p.position.x, p.position.y + 392.0), 13, col, true, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	UIKit.mtext(self, "+%d CREDITS TO START" % Game.WELCOME_CREDITS, Vector2(p.position.x, p.position.y + 414.0), 12, UIKit.INK2, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	# right: name, colour
	var f := _field()
	UIKit.tracked(self, "YOUR NAME", Vector2(f.position.x, f.position.y - 12.0), 11, UIKit.INK2, 3.0)
	draw_colored_polygon(UIKit.chamfer(f, 5.0), Color(0.03, 0.04, 0.055, 0.95))
	draw_polyline(UIKit.closed(UIKit.chamfer(f, 5.0)), Color(col, 0.9), 2.0, true)
	UIKit.display(self, text.to_upper(), Vector2(f.position.x + 18.0, f.position.y + 47.0), 38, UIKit.INK, 1.5)
	if fmod(_t, 1.0) < 0.55:
		var cw := UIKit.display_w(text.to_upper(), 38, 1.5)
		draw_rect(Rect2(f.position.x + 20.0 + cw, f.position.y + 14.0, 3, 38), col)
	UIKit.mtext(self, "%d/%d" % [text.length(), Game.NAME_MAX], Vector2(f.position.x, f.end.y + 18.0), 11, UIKit.INK3, HORIZONTAL_ALIGNMENT_RIGHT, f.size.x)
	if err != "":
		UIKit.text(self, err, Vector2(f.position.x, f.end.y + 18.0), 13, UIKit.BAD, true)
	else:
		UIKit.text(self, "Used in briefings, debriefs and your career record.", Vector2(f.position.x, f.end.y + 18.0), 13, UIKit.INK2)
	UIKit.tracked(self, "AVATAR COLOUR", Vector2(f.position.x, f.end.y + 54.0), 11, UIKit.INK2, 3.0)
	for i in Game.AVATAR_COLORS.size():
		var sr := _swatch(i)
		draw_colored_polygon(UIKit.chamfer(sr, 5.0), Game.AVATAR_COLORS[i])
		if i == color_idx:
			UIKit.focus_ring(self, sr)
	# keyboard hints sit below the panel, never on it
	var hy := p.end.y + 24.0
	var hx := p.position.x
	for kk in [["ENTER", "create"], ["TAB", "random name"], ["↑ ↓", "name ideas"], ["← →", "colour"]]:
		hx += UIKit.keycap(self, kk[0], Vector2(hx, hy), 12) + 6.0
		UIKit.text(self, kk[1], Vector2(hx, hy + 20.0), 12, UIKit.INK2, true)
		hx += UIKit.text_w(kk[1], 12, true) + 22.0
	UIKit.text(self, "Type with the keyboard, or use the buttons and the mouse.", Vector2(hx + 10.0, hy + 20.0), 12, UIKit.INK3)
	footer()
