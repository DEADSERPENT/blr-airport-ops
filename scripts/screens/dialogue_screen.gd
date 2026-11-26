extends ScreenBase
## Cinematic dialogue: letterbox bars, portrait, typewriter text.

var lines: Array = []
var title := ""
var idx := 0
var chars := 0.0
var b_skip: GButton
var _bars := 0.0


func setup(p_lines: Array, p_title: String) -> void:
	lines = []
	for l in p_lines:
		lines.append([l[0], String(l[1]).replace("{name}", Game.profile_name())])
	title = p_title


func _build() -> void:
	b_skip = btn("SKIP  ·  ESC", "ghost", Vector2(120, 34), close.bind(null))
	esc_enabled = true
	b_skip.font_size = 12


func _relayout() -> void:
	b_skip.position = Vector2(vs.x - 120 - 36, 28)


func _process(delta: float) -> void:
	_bars = move_toward(_bars, 1.0, delta * 2.2)
	var full: int = String(lines[idx][1]).length() if idx < lines.size() else 0
	chars = minf(chars + delta * 58.0, float(full))
	queue_redraw()


func _input(e: InputEvent) -> void:
	super(e)
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not e.is_echo() and e.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()


func _advance() -> void:
	if idx >= lines.size():
		return
	var full: int = String(lines[idx][1]).length()
	if chars < full:
		chars = float(full)
		return
	idx += 1
	chars = 0.0
	if idx >= lines.size():
		close(true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.01, 0.02, 0.04, 0.55))
	var bar_h := 96.0 * _bars
	draw_rect(Rect2(0, 0, vs.x, bar_h), Color.BLACK)
	draw_rect(Rect2(0, vs.y - bar_h, vs.x, bar_h), Color.BLACK)
	draw_line(Vector2(0, bar_h), Vector2(vs.x, bar_h), Color(UIKit.ACCENT, 0.5), 1.0)
	UIKit.tracked(self, title.to_upper(), Vector2(48, 58), 16, UIKit.INK2, 5.0)
	if idx >= lines.size():
		return
	var who: String = lines[idx][0]
	var ch: Dictionary = Shifts.CHARS[who]
	var col: Color = ch.color
	var scrim_top := vs.y - 96.0 - 360.0
	draw_polygon(PackedVector2Array([Vector2(0, scrim_top), Vector2(vs.x, scrim_top), Vector2(vs.x, vs.y - 96.0), Vector2(0, vs.y - 96.0)]),
		PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.01, 0.02, 0.04, 0.88), Color(0.01, 0.02, 0.04, 0.88)]))
	var box := Rect2(vs.x * 0.5 - 520.0, vs.y - 96.0 - 230.0, 1040.0, 200.0)
	box.position.x = maxf(box.position.x, 24.0)
	box.size.x = minf(box.size.x, vs.x - 48.0)
	UIKit.panel(self, box, col, Color(0.03, 0.05, 0.09, 0.95), 16.0)
	# portrait: the character's 3D bust
	var pc := Vector2(box.position.x + 88.0, box.position.y + box.size.y * 0.5)
	var skin: int = {"meera": 1, "arjun": 3, "ravi": 2, "kavya": 0, "you": Game.skin_of(Game.profile_name())}.get(who, 1)
	UIKit.avatar(self, pc, 70.0, col, skin)
	UIKit.text(self, String(ch.name).to_upper(), Vector2(box.position.x + 176.0, box.position.y + 40.0), 20, UIKit.INK, true)
	UIKit.text(self, String(ch.role).to_upper(), Vector2(box.position.x + 176.0, box.position.y + 62.0), 11, col, true)
	_reveal(String(lines[idx][1]), int(chars), Vector2(box.position.x + 176.0, box.position.y + 98.0), box.size.x - 220.0, 17, UIKit.INK)
	UIKit.mtext(self, "%d / %d" % [idx + 1, lines.size()], Vector2(box.position.x + 22.0, box.end.y - 16.0), 13, UIKit.INK2)
	if chars >= String(lines[idx][1]).length():
		var blink := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.006)
		var kx := box.end.x - 22.0 - 270.0
		UIKit.text(self, "CONTINUE", Vector2(kx, box.end.y - 14.0), 12, Color(UIKit.ACCENT, blink), true)
		kx += 80.0
		kx += UIKit.keycap(self, "SPACE", Vector2(kx, box.end.y - 30.0), 11) + 6.0
		kx += UIKit.keycap(self, "ENTER", Vector2(kx, box.end.y - 30.0), 11) + 8.0
		UIKit.text(self, "or click", Vector2(kx, box.end.y - 14.0), 11, UIKit.INK2, true)


func _wrap(text: String, p: Vector2, w: float, fs: int, col: Color) -> void:
	var line := ""
	var y := 0.0
	for word in text.split(" "):
		var t := (line + " " + word).strip_edges()
		if UIKit.text_w(t, fs) > w and line != "":
			UIKit.text(self, line, p + Vector2(0, y), fs, col)
			y += fs + 8.0
			line = word
		else:
			line = t
	if line != "":
		UIKit.text(self, line, p + Vector2(0, y), fs, col)


## Lays the whole line out first, then shows only the first `count` characters, so words
## never jump to the next line while they are being typed.
func _reveal(text: String, count: int, p: Vector2, w: float, fs: int, col: Color) -> void:
	var lines_out: Array = []
	var line := ""
	for word in text.split(" "):
		var t := (line + " " + word).strip_edges()
		if UIKit.text_w(t, fs) > w and line != "":
			lines_out.append(line)
			line = word
		else:
			line = t
	if line != "":
		lines_out.append(line)
	var left := count
	var y := 0.0
	for l in lines_out:
		if left <= 0:
			break
		UIKit.text(self, String(l).left(left), p + Vector2(0, y), fs, col)
		left -= String(l).length() + 1
		y += fs + 8.0
