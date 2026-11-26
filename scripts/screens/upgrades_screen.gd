extends ScreenBase
## Spend credits on airport upgrades. Upgrades persist across story and free play.

var buy_btns := {}
var b_back: GButton
var flash := {}
const CARD_W := 520.0
const CARD_H := 156.0


func _build() -> void:
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	esc_enabled = true
	for u in Game.UPGRADES:
		var b := GButton.new("", "primary", Vector2(140, 36))
		b.font_size = 12
		var id: String = u.id
		b.pressed.connect(func():
			if Game.buy(id):
				flash[id] = 1.0
				Sfx.play("confirm")
				_sync()
			else:
				Sfx.play("error"))
		add_child(b)
		buy_btns[u.id] = b
	first_focus = buy_btns[Game.UPGRADES[0].id]
	_sync()


func _sync() -> void:
	for u in Game.UPGRADES:
		var b: GButton = buy_btns[u.id]
		var c := Game.next_cost(u.id)
		if c < 0:
			b.text = "MAXED"
			b.disabled = true
			b.kind = "ghost"
		else:
			b.text = "BUY  ·  %d" % c
			b.disabled = c > int(Game.data.credits)
			b.kind = "primary"
	queue_redraw()


func _rect(i: int) -> Rect2:
	var cols := 3
	var gap := 16.0
	var w := minf(CARD_W, (vs.x - 128.0 - gap * 2.0) / cols)
	return Rect2(64.0 + (i % cols) * (w + gap), 150.0 + (i / cols) * (CARD_H + gap), w, CARD_H)


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	for i in Game.UPGRADES.size():
		var r := _rect(i)
		buy_btns[Game.UPGRADES[i].id].position = Vector2(r.end.x - 156.0, r.end.y - 52.0)


func _process(delta: float) -> void:
	for k in flash.keys():
		flash[k] = maxf(0.0, flash[k] - delta * 2.0)
	queue_redraw()


func _draw() -> void:
	scrim(0.93)
	header("UPGRADES", "Credits come from finished shifts: rating x 1.3 + revenue x 0.5, scaled by difficulty and assist, plus a bonus the first time you clear a chapter.")
	var cr := "%d CREDITS" % int(Game.data.credits)
	var w := UIKit.mtext_w(cr, 14) + 56.0
	var r0 := Rect2(vs.x - w - 64.0, 36.0, w, 36.0)
	draw_colored_polygon(UIKit.chamfer(r0, 8.0), Color(0.04, 0.07, 0.12, 0.95))
	draw_polyline(UIKit.closed(UIKit.chamfer(r0, 8.0)), Color(UIKit.AMBER, 0.6), 1.5, true)
	UIKit.icon(self, "star", r0.position + Vector2(20, 18), 18, UIKit.AMBER, 1.5)
	UIKit.mtext(self, cr, r0.position + Vector2(38, 24), 14, UIKit.INK)
	for i in Game.UPGRADES.size():
		var u: Dictionary = Game.UPGRADES[i]
		var r := _rect(i)
		var lvl := Game.level(u.id)
		var f: float = flash.get(u.id, 0.0)
		UIKit.panel(self, r, UIKit.GOOD if f > 0.0 else UIKit.ACCENT, UIKit.PANEL_HI if f > 0.0 else UIKit.PANEL, 12.0)
		draw_circle(r.position + Vector2(44, 52), 28.0, Color(UIKit.ACCENT, 0.10))
		draw_arc(r.position + Vector2(44, 52), 28.0, 0, TAU, 32, Color(UIKit.ACCENT, 0.6), 1.5, true)
		UIKit.icon(self, u.icon, r.position + Vector2(44, 52), 30, UIKit.ACCENT, 1.8)
		UIKit.text(self, String(u.name).to_upper(), r.position + Vector2(88, 40), 15, UIKit.INK, true)
		_wrap(u.desc, r.position + Vector2(88, 62), r.size.x - 108.0, 12, UIKit.INK2)
		for p in u.max:
			var pr := Rect2(r.position.x + 20 + p * 22.0, r.end.y - 30.0, 18, 8)
			draw_rect(pr, UIKit.ACCENT if p < lvl else Color(1, 1, 1, 0.06))
			if p >= lvl:
				draw_rect(pr, Color(1, 1, 1, 0.35), false, 1.0)
		UIKit.mtext(self, "LV %d/%d" % [lvl, u.max], Vector2(r.position.x + 20, r.end.y - 40.0), 11, UIKit.INK2)
		var need := Game.next_cost(u.id)
		if need > int(Game.data.credits):
			UIKit.text(self, "NEED %d MORE" % (need - int(Game.data.credits)), Vector2(r.end.x - 156.0, r.end.y - 58.0), 10, UIKit.AMBER, true, HORIZONTAL_ALIGNMENT_CENTER, 140.0)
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
