extends ScreenBase
## Cosmetic unlocks: aircraft liveries, ground themes and trail colours. They change how the airport looks and never
## how it plays. Earn them with credits or by reaching an achievement; equip one of each kind.

var btns := {}
var b_back: GButton
const CARD_W := 360.0
const CARD_H := 190.0
const KINDS := {"livery": "AIRCRAFT LIVERY", "theme": "GROUND THEME", "trail": "AIRCRAFT TRAILS"}


func _build() -> void:
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	esc_enabled = true
	for c in Game.COSMETICS:
		var b := GButton.new("", "primary", Vector2(150, 36))
		b.font_size = 12
		var id: String = c.id
		b.pressed.connect(func():
			if Game.cosmetic_owned(id):
				Game.equip_cosmetic(id)
				Sfx.play("confirm")
			elif Game.buy_cosmetic(id):
				Game.equip_cosmetic(id)
				Sfx.play("confirm")
			else:
				Sfx.play("error")
			_sync())
		add_child(b)
		btns[id] = b
	first_focus = btns[Game.COSMETICS[0].id]
	_sync()


func _sync() -> void:
	for c in Game.COSMETICS:
		var b: GButton = btns[c.id]
		var owned := Game.cosmetic_owned(c.id)
		var on: bool = Game.cosmetic_active(c.kind) == c.id
		if owned:
			b.text = "EQUIPPED" if on else "EQUIP"
			b.disabled = false
			b.kind = "ghost" if on else "primary"
			b.toggled = on
		elif c.has("cost"):
			b.text = "BUY  ·  %d" % int(c.cost)
			b.disabled = int(c.cost) > int(Game.data.credits)
			b.kind = "primary"
			b.toggled = false
		else:
			b.text = "LOCKED"
			b.disabled = true
			b.kind = "ghost"
			b.toggled = false
	queue_redraw()


func _rect(i: int) -> Rect2:
	var cols := 4
	var gap := 14.0
	var w := minf(CARD_W, (vs.x - 128.0 - gap * (cols - 1)) / cols)
	return Rect2(64.0 + (i % cols) * (w + gap), 150.0 + (i / cols) * (CARD_H + gap), w, CARD_H)


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	for i in Game.COSMETICS.size():
		var r := _rect(i)
		btns[Game.COSMETICS[i].id].position = Vector2(r.end.x - 166.0, r.end.y - 50.0)


func _achievement_name(id: String) -> String:
	for a in Game.ACHIEVEMENTS:
		if a.id == id:
			return a.name
	return id


func _draw() -> void:
	scrim(0.93)
	header("CUSTOMISE", "Liveries, ground themes and trails. They change the look only. Equip one of each; press again to take it off.")
	var cr := "%d CREDITS" % int(Game.data.credits)
	var w := UIKit.mtext_w(cr, 14) + 56.0
	var r0 := Rect2(vs.x - w - 64.0, 36.0, w, 36.0)
	draw_colored_polygon(UIKit.chamfer(r0, 8.0), Color(0.04, 0.07, 0.12, 0.95))
	draw_polyline(UIKit.closed(UIKit.chamfer(r0, 8.0)), Color(UIKit.AMBER, 0.6), 1.5, true)
	UIKit.icon(self, "star", r0.position + Vector2(20, 18), 18, UIKit.AMBER, 1.5)
	UIKit.mtext(self, cr, r0.position + Vector2(38, 24), 14, UIKit.INK)
	for i in Game.COSMETICS.size():
		var c: Dictionary = Game.COSMETICS[i]
		var r := _rect(i)
		var on: bool = Game.cosmetic_active(c.kind) == c.id
		UIKit.panel(self, r, UIKit.GOOD if on else UIKit.ACCENT, UIKit.PANEL_HI if on else UIKit.PANEL, 12.0)
		UIKit.chip(self, KINDS[c.kind], r.position + Vector2(16, 22), UIKit.INK2, 9)
		UIKit.text(self, String(c.name).to_upper(), r.position + Vector2(16, 54), 15, UIKit.INK, true)
		UIKit.text(self, c.desc, r.position + Vector2(16, 74), 12, UIKit.INK2)
		_preview(c, Rect2(r.position + Vector2(16, 90), Vector2(r.size.x - 32.0, 34.0)))
		if not Game.cosmetic_owned(c.id) and c.has("ach"):
			UIKit.text(self, "Unlock: earn \"%s\"" % _achievement_name(String(c.ach)), Vector2(r.position.x + 16.0, r.end.y - 16.0), 11, UIKit.AMBER, true)
		elif not Game.cosmetic_owned(c.id) and int(c.cost) > int(Game.data.credits):
			UIKit.text(self, "NEED %d MORE" % (int(c.cost) - int(Game.data.credits)), Vector2(r.position.x + 16.0, r.end.y - 16.0), 11, UIKit.AMBER, true)
		elif Game.cosmetic_owned(c.id) and c.has("ach"):
			UIKit.text(self, "Unlocked by achievement", Vector2(r.position.x + 16.0, r.end.y - 16.0), 11, UIKit.GOOD, true)
	footer()


## A small swatch of what the cosmetic looks like.
func _preview(c: Dictionary, r: Rect2) -> void:
	match c.kind:
		"livery":
			var samples := [Color("2a4fd6"), Color("d9323f"), Color("22a06b"), Color("ff7a1a"), Color("5b2a86")]
			var bw := r.size.x / samples.size()
			for k in samples.size():
				draw_rect(Rect2(r.position.x + k * bw, r.position.y, bw - 4.0, r.size.y), Game.livery_color(c.id, samples[k]))
		"theme":
			var pal: Array = Game.THEME_COLORS[c.id]
			draw_rect(Rect2(r.position, Vector2(r.size.x * 0.5 - 2.0, r.size.y)), pal[0])
			draw_rect(Rect2(r.position + Vector2(r.size.x * 0.5 + 2.0, 0), Vector2(r.size.x * 0.5 - 2.0, r.size.y)), pal[1])
		"trail":
			var col: Color = Game.TRAIL_COLORS[c.id]
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			for k in 24:
				var t := float(k) / 23.0
				pts.append(r.position + Vector2(r.size.x * t, r.size.y * (0.5 + 0.3 * sin(t * 5.0))))
				cols.append(Color(col, 0.15 + 0.85 * t))
			draw_polyline_colors(pts, cols, 4.0, true)
