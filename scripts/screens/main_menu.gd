extends ScreenBase
## Title screen: a bilingual airport wayfinding sign over the live attract-mode airfield.

var buttons: Array = []
var logo: StudioLogo
var _t := 0.0
var _chip_rect := Rect2()
const BOARD_W := 452.0
const BOARD_H := 246.0


func _build() -> void:
	blur_backdrop = false
	var items := [["STORY MODE", "primary", "story", "plane"], ["FREE PLAY", "ghost", "free", "taxi"], ["CAREER", "ghost", "career", "briefcase"], ["UPGRADES", "ghost", "upgrades", "star"], ["CUSTOMISE", "ghost", "customise", "gear"],
		["HOW TO PLAY", "ghost", "howto", "help"], ["SETTINGS", "ghost", "settings", "gear"], ["QUIT", "ghost", "quit", "lock"]]
	for it in items:
		var b := btn(it[0], it[1], Vector2(BOARD_W - 16.0, 48), close.bind(it[2]))
		b.font_size = 19
		b.icon_name = it[3]
		b.arrow = true
		buttons.append(b)
	first_focus = buttons[0]
	logo = StudioLogo.new()
	logo.compact = true
	add_child(logo)


func _relayout() -> void:
	var x := 64.0
	var y := _board_y() + BOARD_H + 22.0
	var step := minf(56.0, (vs.y - y - 34.0) / buttons.size())
	for i in buttons.size():
		buttons[i].position = Vector2(x, y + i * step)
		buttons[i].size.y = maxf(40.0, step - 6.0)
	logo.size = Vector2(220, 68)
	logo.position = Vector2(vs.x - 220.0 - 40.0, vs.y - 68.0 - 28.0)


func _board_y() -> float:
	return clampf(vs.y * 0.5 - 300.0, 84.0, 110.0)


func _input(e: InputEvent) -> void:
	super(e)
	if e is InputEventKey and e.pressed and not e.is_echo() and e.keycode == KEY_P and not _closing:
		get_viewport().set_input_as_handled()
		close("profile")


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _chip_rect.has_point(e.position):
		Sfx.play("click")
		close("profile")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# warm shade on the left so the sign reads over the moving map
	var gw := vs.x * 0.55
	var c0 := Color(0.055, 0.05, 0.035, 0.94)
	var c1 := Color(0.055, 0.05, 0.035, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(gw * 0.5, 0), Vector2(gw * 0.5, vs.y), Vector2(0, vs.y)]), PackedColorArray([c0, Color(c0, 0.88), Color(c0, 0.88), c0]))
	draw_polygon(PackedVector2Array([Vector2(gw * 0.5, 0), Vector2(gw, 0), Vector2(gw, vs.y), Vector2(gw * 0.5, vs.y)]), PackedColorArray([Color(c0, 0.88), c1, c1, Color(c0, 0.88)]))
	draw_rect(Rect2(0, 0, vs.x, 4), UIKit.ACCENT)
	_sign_board(Vector2(64.0, _board_y()))
	# credits tag
	var credits := int(Game.data.credits) if Game else 0
	var cr := "%d CREDITS" % credits
	var w := UIKit.mtext_w(cr, 13) + 52.0
	var r := Rect2(vs.x - w - 36.0, 28.0, w, 34.0)
	UIKit.plate(self, r, UIKit.ACCENT)
	UIKit.icon(self, "star", r.position + Vector2(20, 17), 18, Color(0.07, 0.06, 0.03), 1.6)
	UIKit.mtext(self, cr, r.position + Vector2(36, 22), 13, Color(0.07, 0.06, 0.03))
	# the player's profile: avatar, name and rank. Click it (or press P) to switch profile.
	if Game.has_profile():
		var pw := maxf(UIKit.display_w(Game.profile_name().to_upper(), 22, 1.0) + 90.0, 190.0)
		var pr := Rect2(r.position.x - pw - 14.0, 28.0, pw, 34.0)
		_chip_rect = pr
		var hot := pr.has_point(get_local_mouse_position())
		UIKit.plate(self, pr, Color(0.16, 0.18, 0.22) if hot else Color(0.10, 0.115, 0.14))
		if hot:
			draw_polyline(UIKit.closed(UIKit.chamfer(pr, 4.0)), UIKit.ACCENT, 1.5, true)
		UIKit.avatar(self, pr.position + Vector2(20, 17), 16.0, Game.profile_color(), Game.skin_of(Game.profile_name()))
		UIKit.display(self, Game.profile_name().to_upper(), pr.position + Vector2(44, 20), 20, UIKit.INK, 1.0)
		UIKit.text(self, Game.rank_info().name, pr.position + Vector2(44, 31), 8, UIKit.INK3, true)
		UIKit.text(self, "PLAYER  ·  P", pr.position + Vector2(0, pr.size.y + 14.0), 10, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_RIGHT, pr.size.x)
	UIKit.text(self, "BUILD v1.0", Vector2(36, vs.y - 18), 11, UIKit.INK2, true)


func _sign_board(p: Vector2) -> void:
	var r := Rect2(p, Vector2(BOARD_W, BOARD_H))
	UIKit.panel(self, r, UIKit.ACCENT, Color(0.045, 0.055, 0.07, 0.92), 8.0, true)
	var emblem := UIKit.art("logo_game")
	if emblem != null:
		draw_texture_rect(emblem, Rect2(p.x + BOARD_W - 124.0, p.y + 8.0, 112.0, 112.0), false)
	UIKit.tracked(self, "KEMPEGOWDA INTERNATIONAL AIRPORT", p + Vector2(28, 44), 11, UIKit.ACCENT, 3.0)
	UIKit.tracked(self, "BENGALURU  ·  BLR  ·  VOBL", p + Vector2(28, 64), 10, UIKit.INK3, 2.6)
	# the wordmark
	var big := UIKit.display(self, "BLR", p + Vector2(24, 190), 132, UIKit.INK, 2.0)
	UIKit.display(self, "AIRPORT", p + Vector2(34 + big, 142), 50, UIKit.ACCENT, 3.0)
	UIKit.display(self, "OPS", p + Vector2(34 + big, 188), 50, UIKit.INK, 3.0)
	# a dashed runway centreline and the two runway designators
	var d := 0.0
	while d < BOARD_W - 56.0:
		draw_rect(Rect2(p.x + 28.0 + d, p.y + BOARD_H - 40.0, 20.0, 3.0), Color(1, 1, 1, 0.85 - d / (BOARD_W * 1.2)))
		d += 32.0
	UIKit.mtext(self, "09L / 27R", Vector2(p.x + 28.0, p.y + BOARD_H - 14.0), 12, UIKit.INK2)
	UIKit.mtext(self, "09R / 27L", Vector2(p.x, p.y + BOARD_H - 14.0), 12, UIKit.INK2, HORIZONTAL_ALIGNMENT_RIGHT, BOARD_W - 28.0)
