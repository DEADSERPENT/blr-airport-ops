extends ScreenBase
## Settings: audio (master, music, effects), display, text size and motion. Two columns.
## Mouse: click switches, drag sliders. Keyboard / controller: arrows move and adjust, Enter switches.

var rows: Array = []      # {col, group, label, hint, ctl, y}
var b_back: GButton


func _build() -> void:
	blur_backdrop = true
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	esc_enabled = true
	_slider(0, "AUDIO", "MASTER VOLUME", "Everything the game plays.", "volume")
	_slider(0, "", "MUSIC VOLUME", "The ambient score.", "music_vol")
	_slider(0, "", "EFFECTS VOLUME", "Clicks, alerts, engines and weather.", "sfx_vol")
	_switch(0, "", "MUSIC", "Background music.", "music")
	_switch(0, "", "SOUND EFFECTS", "Interface and flight sounds.", "sounds_on")
	_switch(0, "", "AMBIENT AIRFIELD", "Wind and rain under the ground picture.", "ambience")
	_switch(1, "DISPLAY", "FULLSCREEN", "Borderless window on the current monitor.", "fullscreen")
	_switch(1, "", "LARGE TEXT", "Scales the whole interface up by 30%.", "ui_large")
	_switch(1, "", "FROSTED GLASS", "Blurs the airfield behind panels. Turn off to save GPU.", "glass")
	_switch(1, "MOTION", "REDUCED MOTION", "Stops menu camera drift, board flips and stamp animation.", "reduce_motion")
	_pace_row()
	_mode_row()
	_switch(1, "", "NEXT-ACTION HINTS", "A short prompt saying what to do next. Experienced players can turn it off.", "hints")
	for r in rows:
		add_child(r.ctl)
	first_focus = rows[0].ctl


func _slider(col: int, group: String, label: String, hint: String, key: String) -> void:
	var s := GSlider.new(float(Game.setting(key)), Vector2(220, 34))
	s.changed.connect(func(v):
		Game.set_setting(key, v, false)
		Sfx.play("tick"))
	rows.append({"col": col, "group": group, "label": label, "hint": hint, "ctl": s})


## One steady pace for the whole shift. Slower gives more time to think, faster is a livelier shift.
func _pace_row() -> void:
	var b := GButton.new(Game.PACE_NAMES[clampi(int(Game.setting("pace")), 0, 2)], "ghost", Vector2(148, 34))
	b.font_size = 13
	b.pressed.connect(func():
		var n := (int(Game.setting("pace")) + 1) % Game.PACES.size()
		Game.set_setting("pace", n)
		b.text = Game.PACE_NAMES[n]
		b.queue_redraw()
		Sfx.play("tick"))
	rows.append({"col": 1, "group": "GAMEPLAY", "label": "GAME PACE", "hint": "How fast game time runs. Relaxed gives you the most time to think.", "ctl": b})


## Beginner shows only what is needed, Advanced adds operational detail. H cycles it during a shift.
func _mode_row() -> void:
	var b := GButton.new(Game.HUD_MODES[clampi(int(Game.setting("hud_mode")), 0, 2)], "ghost", Vector2(148, 34))
	b.font_size = 13
	b.pressed.connect(func():
		var n := (int(Game.setting("hud_mode")) + 1) % 3
		Game.set_setting("hud_mode", n)
		b.text = Game.HUD_MODES[n]
		b.queue_redraw()
		Sfx.play("tick"))
	rows.append({"col": 1, "group": "", "label": "INTERFACE", "hint": "Beginner: essentials only. Standard: the normal panels. Advanced: extra detail.", "ctl": b})


func _switch(col: int, group: String, label: String, hint: String, key: String) -> void:
	var cur: bool = (not Game.setting("muted")) if key == "sounds_on" else bool(Game.setting(key))
	var t := GToggle.new(cur, Vector2(108, 34))
	t.changed.connect(func(on):
		if key == "sounds_on":
			Game.set_setting("muted", not on)
		else:
			Game.set_setting(key, on))
	rows.append({"col": col, "group": group, "label": label, "hint": hint, "ctl": t})


func _panel_rect() -> Rect2:
	var w := minf(1180.0, vs.x - 128.0)
	return Rect2((vs.x - w) * 0.5, 150.0, w, 8 * 58.0 + 74.0)


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	var pr := _panel_rect()
	var colw := pr.size.x * 0.5
	var ys := [pr.position.y + 28.0, pr.position.y + 28.0]
	for r in rows:
		if r.group != "":
			ys[r.col] += 34.0
		var cx: float = pr.position.x + r.col * colw
		r["x"] = cx
		r["y"] = ys[r.col]
		r.ctl.position = Vector2(cx + colw - r.ctl.size.x - 30.0, ys[r.col] + 6.0)
		ys[r.col] += 58.0


func _draw() -> void:
	scrim(0.62)
	header("SETTINGS", "Changes apply immediately and are saved.   Up / Down move, Left / Right adjust, Enter switches.")
	var pr := _panel_rect()
	UIKit.panel(self, pr, UIKit.ACCENT, Color(0.06, 0.07, 0.09, 0.82))
	var colw := pr.size.x * 0.5
	draw_line(Vector2(pr.position.x + colw, pr.position.y + 24.0), Vector2(pr.position.x + colw, pr.end.y - 24.0), Color(1, 1, 1, 0.08), 1.0)
	for r in rows:
		var x: float = r.x
		if r.group != "":
			UIKit.tracked(self, r.group, Vector2(x + 30.0, r.y - 12.0), 12, UIKit.ACCENT, 4.0)
			draw_line(Vector2(x + 30.0, r.y - 4.0), Vector2(x + colw - 30.0, r.y - 4.0), Color(1, 1, 1, 0.12), 1.0)
		UIKit.text(self, r.label, Vector2(x + 30.0, r.y + 20.0), 16, UIKit.INK, true)
		UIKit.text(self, r.hint, Vector2(x + 30.0, r.y + 40.0), 11, UIKit.INK3, false, HORIZONTAL_ALIGNMENT_LEFT, colw - 290.0)
	footer()
