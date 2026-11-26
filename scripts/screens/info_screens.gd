extends ScreenBase
## Small modal screens: pause menu and how-to-play. Set `mode` before adding to the tree.

var mode := "pause"
var buttons: Array = []


func _build() -> void:
	if mode == "pause":
		for it in [["RESUME", "primary", "resume"], ["RESTART SHIFT", "ghost", "restart"], ["CONTROLS AND LEGEND", "ghost", "howto"], ["SETTINGS", "ghost", "settings"], ["QUIT TO MENU", "danger", "menu"]]:
			var b := btn(it[0], it[1], Vector2(300, 50), close.bind(it[2]))
			buttons.append(b)
		esc_enabled = true
		esc_result = "resume"
		first_focus = buttons[0]
	else:
		var b2 := btn("GOT IT  ·  ESC", "primary", Vector2(220, 50), close.bind("back"))
		buttons.append(b2)
		esc_enabled = true
		esc_result = "back"
		first_focus = b2
		primary = b2


func _relayout() -> void:
	if mode == "pause":
		for i in buttons.size():
			buttons[i].position = Vector2(vs.x * 0.5 - 150.0, vs.y * 0.5 - 90.0 + i * 60.0)
	else:
		buttons[0].position = Vector2(vs.x - 64.0 - 220.0, vs.y - 96.0)


func _draw() -> void:
	scrim(0.78 if mode == "pause" else 0.94)
	if mode == "pause":
		var r := Rect2(vs.x * 0.5 - 190.0, vs.y * 0.5 - 190.0, 380.0, 440.0)
		UIKit.panel(self, r, UIKit.ACCENT)
		UIKit.display(self, "PAUSED", Vector2(vs.x * 0.5 - 62.0, r.position.y + 62.0), 44, UIKit.INK, 4.0)
		return
	header("HOW TO PLAY", "You are the Duty Manager at Kempegowda International Airport.")
	var left_w := minf(820.0, vs.x * 0.55)
	var steps := [
		["1", "Clear arrivals", "Click an aircraft on the board or the map, then a runway. It lands and taxis to a stand automatically."],
		["2", "Choose stands", "Click a free stand to override the pick. Contact stands skip buses and keep passengers happy."],
		["3", "Watch the crews", "Turnarounds need buses, baggage trains, fuel trucks and tugs. Upgrades add more."],
		["4", "Send departures out", "When a flight is ready, give it a runway. Gaps between landings are your windows."],
		["5", "Handle disruptions", "Storms, fog, birds, VIPs, wind shifts and emergencies change the rules mid-shift."],
	]
	var y := 160.0
	for st in steps:
		var r2 := Rect2(64, y, left_w, 62.0)
		UIKit.panel(self, r2, UIKit.ACCENT, UIKit.PANEL, 10.0, false)
		UIKit.mtext(self, st[0], Vector2(86, y + 44), 34, UIKit.ACCENT)
		UIKit.text(self, String(st[1]).to_upper(), Vector2(136, y + 25), 15, UIKit.INK, true)
		UIKit.text(self, st[2], Vector2(136, y + 47), 13, UIKit.INK2)
		y += 70.0
	# control rows: keyboard, dispatch keys, controller
	var ky := y + 8.0
	var rows := [
		["KEYBOARD", [["SPACE", "pause menu"], ["HOME", "reset view"], ["ESC", "back"]]],
		["DISPATCH", [["TAB", "flights"], ["Q", ""], ["E", "runway"], ["ENTER", "auto"], ["F", "expedite"], ["T", "traffic tab"]]],
		["CONTROLLER", [["A", "auto"], ["X", ""], ["B", "runway"], ["Y", "expedite"], ["LB", ""], ["RB", "flights"], ["START", "pause menu"]]],
	]
	for row in rows:
		UIKit.tracked(self, row[0], Vector2(64, ky + 22.0), 10, UIKit.INK3, 2.5)
		var kx := 160.0
		for kk in row[1]:
			kx += UIKit.keycap(self, kk[0], Vector2(kx, ky + 4.0), 12) + 5.0
			if kk[1] != "":
				UIKit.text(self, kk[1], Vector2(kx + 2.0, ky + 23.0), 12, UIKit.INK2, true)
				kx += UIKit.text_w(kk[1], 12, true) + 20.0
		ky += 38.0
	UIKit.text(self, "Mouse: scroll to zoom  ·  drag to pan  ·  click a flight, then a runway or a free stand  ·  right-click to deselect.   Stick: left pans, right zooms.", Vector2(64, ky + 14.0), 12, UIKit.INK3, true)
	# visual legend
	var lx := 64.0 + left_w + 28.0
	var lp := Rect2(lx, 160.0, vs.x - lx - 64.0, 400.0)
	UIKit.panel(self, lp, UIKit.AMBER)
	UIKit.tracked(self, "MAP LEGEND", lp.position + Vector2(22, 38), 12, UIKit.INK, 3.0)
	var ly := lp.position.y + 70.0
	var items := [
		["ring", UIKit.BLUE, "Arriving aircraft", "land"],
		["ring", UIKit.AMBER, "Departing aircraft", "takeoff"],
		["ring", UIKit.BAD, "Emergency", "warn"],
		["ring", UIKit.VIOLET, "VIP flight", "star"],
		["dot", Color(0.95, 0.5, 0.08), "Free contact stand (jet bridge)"],
		["dot", Color(0.12, 0.4, 0.8), "Free remote stand (needs a bus)"],
		["bar", UIKit.GOOD, "Runway: aircraft on final"],
		["bar", UIKit.AMBER, "Runway: occupied"],
		["bar", UIKit.BAD, "Runway: closed"],
	]
	for it in items:
		var c := Vector2(lp.position.x + 34.0, ly)
		match it[0]:
			"ring":
				draw_arc(c, 9.0, 0, TAU, 20, it[1], 2.5, true)
				UIKit.icon(self, it[3], c, 13, it[1], 1.2)
			"dot":
				draw_circle(c, 6.0, it[1])
				draw_arc(c, 10.0, 0, TAU, 16, Color(it[1], 0.5), 1.5, true)
			"bar":
				draw_rect(Rect2(c.x - 14.0, c.y - 4.0, 28.0, 8.0), Color(it[1], 0.85))
		UIKit.text(self, it[2], Vector2(lp.position.x + 62.0, ly + 5.0), 13, UIKit.INK, true)
		ly += 36.0
	footer()
