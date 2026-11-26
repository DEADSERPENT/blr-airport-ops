extends ScreenBase
## A yes / no question. Enter or Y confirms, Esc or N cancels; buttons work with the mouse.
## Focus starts on the safe answer, so an accidental Enter never destroys anything.

var title := "ARE YOU SURE?"
var body := ""
var yes_text := "YES"
var no_text := "NO"
var danger := true
var b_yes: GButton
var b_no: GButton


func _build() -> void:
	esc_enabled = true
	esc_result = false
	b_yes = btn(yes_text + "  \u00b7  Y", "danger" if danger else "primary", Vector2(250, 54), close.bind(true))
	b_no = btn(no_text + "  \u00b7  N", "ghost", Vector2(250, 54), close.bind(false))
	first_focus = b_no


func _panel() -> Rect2:
	return Rect2(vs.x * 0.5 - 330.0, vs.y * 0.5 - 125.0, 660.0, 250.0)


func _relayout() -> void:
	var p := _panel()
	b_no.position = Vector2(p.position.x + 40.0, p.end.y - 84.0)
	b_yes.position = Vector2(p.end.x - 250.0 - 40.0, p.end.y - 84.0)


func _input(e: InputEvent) -> void:
	super(e)
	if e is InputEventKey and e.pressed and not e.is_echo() and not _closing:
		if e.keycode == KEY_Y:
			get_viewport().set_input_as_handled()
			Sfx.play("click")
			close(true)
		elif e.keycode == KEY_N:
			get_viewport().set_input_as_handled()
			Sfx.play("click")
			close(false)


func _draw() -> void:
	scrim(0.82)
	var p := _panel()
	UIKit.panel(self, p, UIKit.BAD if danger else UIKit.ACCENT)
	UIKit.icon(self, "warn" if danger else "shield", Vector2(p.position.x + 70.0, p.position.y + 78.0), 64, UIKit.INK)
	UIKit.display(self, title, Vector2(p.position.x + 130.0, p.position.y + 70.0), 40, UIKit.INK, 3.0)
	var line := ""
	var y := 0.0
	for word in body.split(" "):
		var t := (line + " " + word).strip_edges()
		if UIKit.text_w(t, 15) > p.size.x - 170.0 and line != "":
			UIKit.text(self, line, Vector2(p.position.x + 132.0, p.position.y + 106.0 + y), 15, UIKit.INK2)
			y += 22.0
			line = word
		else:
			line = t
	if line != "":
		UIKit.text(self, line, Vector2(p.position.x + 132.0, p.position.y + 106.0 + y), 15, UIKit.INK2)
