extends ScreenBase
## Choose who is playing. Each profile keeps its own credits, upgrades, story progress, rank and history.

var sel := 0
var _armed := 0.0          # >0 while a delete is waiting for its second press
var _armed_reset := 0.0    # the same for a reset
var b_reset: GButton
var b_play: GButton
var b_new: GButton
var b_del: GButton
var b_back: GButton
const COLS := 4
const CH := 176.0
const GAP := 16.0


func _build() -> void:
	esc_enabled = true
	b_play = btn("PLAY AS  ·  ENTER", "primary", Vector2(250, 54), _choose)
	b_new = btn("NEW PROFILE  ·  N", "ghost", Vector2(220, 54), _new)
	b_del = btn("DELETE  ·  DEL", "danger", Vector2(190, 54), _delete)
	b_reset = btn("RESET  ·  R", "ghost", Vector2(190, 54), _reset)
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(null))
	primary = b_play
	for i in Game.profiles().size():
		if Game.profiles()[i].id == Game.profile.get("id", ""):
			sel = i
	_sync()


func _count() -> int:
	return Game.profiles().size() + (1 if Game.profiles().size() < Game.MAX_PROFILES else 0)


func _is_new_slot() -> bool:
	return sel >= Game.profiles().size()


func _sync() -> void:
	sel = clampi(sel, 0, maxi(0, _count() - 1))
	b_play.text = "CREATE NEW  ·  ENTER" if _is_new_slot() else "PLAY AS  ·  ENTER"
	b_del.disabled = _is_new_slot()
	b_reset.disabled = _is_new_slot()
	queue_redraw()


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	b_del.position = Vector2(64 + 150 + 14, vs.y - 96)
	b_reset.position = Vector2(64 + 150 + 14 + 190 + 14 + 40, vs.y - 96)
	b_new.position = Vector2(vs.x - 64 - 250 - 14 - 220, vs.y - 96)
	b_play.position = Vector2(vs.x - 64 - 250, vs.y - 96)


func _card(i: int) -> Rect2:
	var w := minf(350.0, (vs.x - 128.0 - GAP * (COLS - 1)) / COLS)
	return Rect2(64.0 + (i % COLS) * (w + GAP), 150.0 + (i / COLS) * (CH + GAP), w, CH)


func _choose() -> void:
	if _is_new_slot():
		close({"action": "new"})
	else:
		close({"action": "switch", "id": Game.profiles()[sel].id})


func _new() -> void:
	if Game.profiles().size() >= Game.MAX_PROFILES:
		Sfx.play("error")
		return
	close({"action": "new"})


func _reset() -> void:
	if _is_new_slot():
		return
	if _armed_reset <= 0.0:
		_armed_reset = 3.0
		_armed = 0.0
		Sfx.play("alert")
		return
	_armed_reset = 0.0
	Game.reset_profile(Game.profiles()[sel].id)
	Sfx.play("click")
	_sync()


func _delete() -> void:
	if _is_new_slot():
		return
	if _armed <= 0.0:
		_armed = 3.0
		_armed_reset = 0.0
		Sfx.play("alert")
		return
	_armed = 0.0
	var pr: Dictionary = Game.profiles()[sel]
	Game.delete_profile(pr.id)
	Sfx.play("click")
	if not Game.has_profile():
		close({"action": "empty"})
		return
	_sync()


func _input(e: InputEvent) -> void:
	super(e)
	if _closing:
		return
	if e is InputEventKey and e.pressed and not e.is_echo():
		if e.keycode == KEY_N:
			get_viewport().set_input_as_handled()
			_new()
			return
		if e.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			_reset()
			return
		if e.keycode == KEY_DELETE:
			get_viewport().set_input_as_handled()
			_delete()
			return
	var nd := nav_dir(e)
	if nd != Vector2i.ZERO:
		var d := nd.x + nd.y * COLS
		sel = clampi(sel + d, 0, _count() - 1)
		_armed = 0.0
		Sfx.play("tick")
		_sync()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in _count():
			if _card(i).has_point(e.position):
				if sel == i and e.double_click:
					_choose()
				sel = i
				_armed = 0.0
				Sfx.play("tick")
				_sync()


func _process(delta: float) -> void:
	if _armed_reset > 0.0:
		_armed_reset -= delta
		b_reset.text = "PRESS AGAIN TO RESET"
		b_reset.size.x = 260.0
		if _armed_reset <= 0.0:
			b_reset.text = "RESET  ·  R"
			b_reset.size.x = 190.0
		queue_redraw()
	if _armed > 0.0:
		_armed -= delta
		b_del.text = "PRESS AGAIN TO DELETE"
		b_del.size.x = 250.0
		if _armed <= 0.0:
			b_del.text = "DELETE  ·  DEL"
			b_del.size.x = 190.0
		queue_redraw()


func _draw() -> void:
	scrim(0.88)
	header("PROFILES", "Each profile keeps its own credits, upgrades, story progress and career record.")
	for i in _count():
		var r := _card(i)
		var selected := i == sel
		if i >= Game.profiles().size():
			UIKit.panel(self, r, UIKit.INK3, UIKit.PANEL_HI if selected else UIKit.PANEL, 12.0, false)
			if selected:
				UIKit.focus_ring(self, r)
			draw_arc(r.get_center() + Vector2(0, -12), 30.0, 0, TAU, 32, UIKit.INK2, 2.0, true)
			draw_line(r.get_center() + Vector2(-13, -12), r.get_center() + Vector2(13, -12), UIKit.INK2, 3.0)
			draw_line(r.get_center() + Vector2(0, -25), r.get_center() + Vector2(0, 1), UIKit.INK2, 3.0)
			UIKit.text(self, "NEW PROFILE", Vector2(r.position.x, r.get_center().y + 54.0), 15, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			continue
		var pr: Dictionary = Game.profiles()[i]
		var prog: Dictionary = pr.progress
		var col: Color = Game.color_of(pr)
		var active: bool = pr.id == Game.profile.get("id", "")
		UIKit.panel(self, r, col, UIKit.PANEL_HI if selected else UIKit.PANEL, 12.0, true)
		if selected:
			UIKit.focus_ring(self, r)
		UIKit.avatar(self, r.position + Vector2(50, 64), 36.0, col, Game.skin_of(String(pr.name)))
		var nm: String = String(pr.name).to_upper()
		var fs := 26
		while fs > 14 and UIKit.display_w(nm, fs, 1.0) > r.size.x - 112.0:
			fs -= 2
		UIKit.display(self, nm, r.position + Vector2(96, 52), fs, UIKit.INK, 1.0)
		UIKit.text(self, Game.rank_info(int(prog.xp)).name, r.position + Vector2(96, 74), 11, col, true)
		if active:
			UIKit.chip(self, "ACTIVE", r.position + Vector2(r.size.x - 70.0, 12.0), UIKit.GOOD, 10)
		UIKit.mtext(self, "%d CREDITS" % int(prog.credits), r.position + Vector2(18, 120), 13, UIKit.ACCENT)
		UIKit.text(self, "%d / 7 chapters cleared  ·  %d shifts" % [Game.chapters_cleared(prog), int(prog.stats.shifts)], r.position + Vector2(18, 142), 12, UIKit.INK2, true)
		var last := int(prog.get("last_played", 0))
		var when := "never played" if last == 0 else "last played " + Time.get_date_string_from_unix_time(last)
		UIKit.text(self, when, r.position + Vector2(18, 162), 11, UIKit.INK3)
	if _armed_reset > 0.0 and not _is_new_slot():
		UIKit.text(self, "Resetting %s starts them over: credits back to %d, upgrades, story and history cleared." % [Game.profiles()[sel].name, Game.WELCOME_CREDITS], Vector2(64, 150.0 + 2.0 * (CH + GAP) + 18.0), 14, UIKit.AMBER, true)
	elif _armed > 0.0 and not _is_new_slot():
		UIKit.text(self, "Deleting %s removes their credits, upgrades and history for good." % Game.profiles()[sel].name, Vector2(64, 150.0 + 2.0 * (CH + GAP) + 18.0), 14, UIKit.BAD, true)
	else:
		var hx := 64.0
		var hy := 150.0 + 2.0 * (CH + GAP) + 6.0
		for k in [["← ↑ ↓ →", "choose"], ["ENTER", "play as"], ["N", "new"], ["R", "reset"], ["DEL", "delete"]]:
			hx += UIKit.keycap(self, k[0], Vector2(hx, hy), 12) + 6.0
			UIKit.text(self, k[1], Vector2(hx, hy + 20.0), 12, UIKit.INK2, true)
			hx += UIKit.text_w(k[1], 12, true) + 22.0
	footer()
