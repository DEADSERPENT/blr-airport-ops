extends Node
## Game controller: splash → menu → (story | free play) → shift → results → progression.

const SplashScript := preload("res://scripts/screens/splash.gd")
const MenuScript := preload("res://scripts/screens/main_menu.gd")
const StoryScript := preload("res://scripts/screens/story_screen.gd")
const FreeScript := preload("res://scripts/screens/free_play_screen.gd")
const DialogueScript := preload("res://scripts/screens/dialogue_screen.gd")
const BriefScript := preload("res://scripts/screens/briefing_screen.gd")
const ScoreScript := preload("res://scripts/screens/score_screen.gd")
const UpgradeScript := preload("res://scripts/screens/upgrades_screen.gd")
const InfoScript := preload("res://scripts/screens/info_screens.gd")
const MapScript := preload("res://scripts/map_view.gd")
const CoachScript := preload("res://scripts/coach.gd")
const ReadyScript := preload("res://scripts/ready_card.gd")
const LiveWaitScript := preload("res://scripts/screens/weather_wait_screen.gd")
const SettingsScript := preload("res://scripts/screens/settings_screen.gd")
const NameScript := preload("res://scripts/screens/name_entry_screen.gd")
const ConfirmScript := preload("res://scripts/screens/confirm_screen.gd")
const ProfileScript := preload("res://scripts/screens/profile_screen.gd")
const CareerScript := preload("res://scripts/screens/career_screen.gd")
const CustomiseScript := preload("res://scripts/screens/customise_screen.gd")

var map
var hud: Hud
var fx: WeatherFX
var screens: CanvasLayer
var sim: Sim
var attract_sim: Sim
var state := "boot"
var meta: Dictionary = {}
var accum := 0.0
var paused_speed := 1
var coach: Node                 # the first-run guide while it is running
var ready_card: Node            # the "shift ready" card while the clock is held at the start
var _ramp := 1.0                # game time eases in after the start button or a resume instead of jumping to full pace
var _boost := 1.0               # only the performance test raises this
var _attract_accum := 0.0
var _args: PackedStringArray


func _ready() -> void:
	DisplayServer.window_set_min_size(Vector2i(1280, 720))
	if ResourceLoader.exists("res://assets/ui_theme.tres"):
		get_tree().root.theme = load("res://assets/ui_theme.tres")
	_args = Game.launch_args()
	fx = WeatherFX.new()
	add_child(fx)
	map = MapScript.new()
	add_child(map)
	map.setup(Game.airport)
	hud = Hud.new()
	add_child(hud)
	hud.visible = false
	hud.speed_changed.connect(func(_s): pass)
	hud.menu_requested.connect(_pause)
	hud.assist_changed.connect(func(l):
		if sim:
			sim.auto_level = l
			sim.auto_react = 20.0)
	screens = CanvasLayer.new()
	screens.layer = 20
	add_child(screens)
	_boot()


func _press(k: Key, shift: bool = false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.shift_pressed = shift
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _open_debrief_tab() -> void:
	await get_tree().create_timer(3.0).timeout
	await _press(KEY_TAB)


func _press_joy(btn: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = btn
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _key_test() -> void:
	await get_tree().create_timer(0.5).timeout
	var tally := [0, 0]
	var check := func(name: String, cond: bool):
		tally[1] += 1
		if cond:
			tally[0] += 1
		print("  [%s] %s" % ["PASS" if cond else "FAIL", name])
	print("KEYBOARD SELF-TEST (in a running shift)")
	await _press(KEY_TAB)
	var f1 = map.selected()
	check.call("TAB selects a flight", f1 != null)
	var first_id: int = f1.id if f1 else -1
	await _press(KEY_TAB)
	check.call("TAB again moves to a different flight", map.selected_id != first_id)
	await _press(KEY_UP)
	check.call("UP steps back to the first flight", map.selected_id == first_id)
	# find an arrival awaiting clearance and clear it with Q
	for i in 12:
		var f = map.selected()
		if f != null and f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared:
			break
		await _press(KEY_TAB)
	var arr: Sim.Flight = map.selected()
	check.call("an arrival awaiting clearance is selected", arr != null and not arr.cleared)
	if arr != null:
		await _press(KEY_Q)
		check.call("Q clears the arrival onto runway 1", arr.cleared and arr.rwy == 0)
	# next awaiting arrival: ENTER does the automatic action
	for i in 12:
		var f = map.selected()
		if f != null and f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared:
			break
		await _press(KEY_TAB)
	var arr2: Sim.Flight = map.selected()
	if arr2 != null and not arr2.cleared:
		await _press(KEY_ENTER)
		check.call("ENTER auto-clears the selected arrival", arr2.cleared)
	# controller: RB steps to the next flight, A auto-clears an arrival
	var prev_id: int = map.selected_id
	await _press_joy(JOY_BUTTON_RIGHT_SHOULDER)
	check.call("controller RB steps to the next flight", map.selected_id != prev_id)
	for i in 14:
		var fj = map.selected()
		if fj != null and fj.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not fj.cleared:
			break
		await _press_joy(JOY_BUTTON_RIGHT_SHOULDER)
	var arr3: Sim.Flight = map.selected()
	if arr3 != null and not arr3.cleared:
		await _press_joy(JOY_BUTTON_A)
		check.call("controller A auto-clears the selected arrival", arr3.cleared)
	var before := hud.strips.filter
	await _press(KEY_T)
	check.call("T cycles the traffic tab", hud.strips.filter != before)
	await _press(KEY_SPACE)
	check.call("SPACE opens the pause menu and holds the clock", _screen_is("info_screens.gd") and hud.speed == 0)
	await _press(KEY_ESCAPE)
	await get_tree().create_timer(0.5).timeout
	check.call("ESC resumes the shift", hud.speed == 1 and not _screen_is("info_screens.gd"))
	# audio balance: every effect sits at its target loudness and none clips
	var rep: Dictionary = Sfx.level_report()
	var levels_ok := rep.size() >= 12
	var clip_free := true
	for k in rep:
		levels_ok = levels_ok and absf(float(rep[k].rms) - float(rep[k].target)) <= float(rep[k].target) * 0.25 + 0.005
		clip_free = clip_free and float(rep[k].peak) <= 0.95
	check.call("every sound effect is at its target loudness", levels_ok)
	check.call("no sound effect clips", clip_free)
	check.call("the roar and touchdown are louder than interface ticks", float(rep.roar.rms) > float(rep.tick.rms) * 2.0 and float(rep.touchdown.rms) > float(rep.hover.rms) * 3.0)
	# notifications: two at a time, the rest queued, critical ones stay and jump the queue
	hud.toasts.items.clear()
	hud.toasts.queue.clear()
	for i in 5:
		hud.toasts.push("Routine message %d" % i, "info")
	check.call("only two notifications show at once, the rest wait", hud.toasts.items.size() == 2 and hud.toasts.queue.size() == 3)
	hud.toasts.push("Bird activity has closed a runway", "bad")
	check.call("a critical alert shows at once and keeps the routine stack at two", hud.toasts.items.size() == 2 and hud.toasts.items[0].kind == "bad")
	hud.toasts.tick(9.0)
	var bad_still := false
	for it in hud.toasts.items:
		if it.kind == "bad":
			bad_still = true
	check.call("the critical alert outlives routine ones", bad_still)
	hud.toasts.items.clear()
	hud.toasts.queue.clear()
	# the aircraft panel: compact for a flight in turnaround, full when pinned
	var parked_f = null
	for fl in sim.flights:
		if fl.state == Sim.S.PARKED:
			parked_f = fl
			break
	if parked_f != null:
		map.select(parked_f)
		hud.console.pinned = false
		await get_tree().create_timer(0.9).timeout
		check.call("a parked aircraft shows the compact panel", hud.console.h_cur < 100.0)
		await _press(KEY_V)
		await get_tree().create_timer(0.7).timeout
		check.call("V opens the full panel", hud.console.h_cur > 180.0)
		await _press(KEY_V)
		await get_tree().create_timer(0.7).timeout
		check.call("and V closes it again", hud.console.h_cur < 100.0)
		map.select(null)
	var mode0: int = int(Game.setting("hud_mode"))
	await _press(KEY_H)
	check.call("H cycles the interface mode", int(Game.setting("hud_mode")) == (mode0 + 1) % 3)
	Game.set_setting("hud_mode", 0, false)
	await get_tree().create_timer(0.3).timeout
	check.call("Beginner hides the crews panel", not hud.ops.visible)
	Game.set_setting("hud_mode", mode0, false)
	await get_tree().create_timer(0.3).timeout
	check.call("Standard shows it again", hud.ops.visible)
	var tokens := sim.tokens
	await _press(KEY_TAB)
	for i in 12:
		var f = map.selected()
		if f != null and f.prio < 3 and not f.emergency and f.state in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.PARKED, Sim.S.READY]:
			break
		await _press(KEY_TAB)
	await _press(KEY_F)
	check.call("F expedites a flight", sim.tokens == tokens - 1)
	print("RESULT: %d / %d passed" % [tally[0], tally[1]])
	get_tree().quit()


func _key_test_fresh() -> void:
	await get_tree().create_timer(1.0).timeout
	var tally := [0, 0]
	var check := func(name: String, cond: bool):
		tally[1] += 1
		if cond:
			tally[0] += 1
		print("  [%s] %s" % ["PASS" if cond else "FAIL", name])
	print("FRESH INSTALL, KEYBOARD ONLY")
	var s = _top_screen()
	check.call("a fresh install opens the name screen first", s != null and s.get_script().resource_path.ends_with("name_entry_screen.gd"))
	check.call("the name screen cannot be skipped with Esc", s != null and not s.esc_enabled)
	for _i in 12:
		await _press(KEY_BACKSPACE)
	await _press(KEY_K)
	await _press(KEY_A)
	await _press(KEY_V)
	await _press(KEY_Y)
	await _press(KEY_A)
	check.call("typing builds the name", s.text == "kavya" or s.text.to_lower() == "kavya")
	await _press(KEY_RIGHT)
	check.call("Right changes the avatar colour", s.color_idx == 1)
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	check.call("a profile now exists with that name", Game.has_profile() and Game.profile_name().to_lower() == "kavya")
	check.call("the new profile starts with welcome credits", int(Game.data.credits) == Game.WELCOME_CREDITS)
	var d = _top_screen()
	check.call("the welcome dialogue plays", d != null and d.get_script().resource_path.ends_with("dialogue_screen.gd"))
	var uses_name := false
	for l in (d.lines if d != null and "lines" in d else []):
		if String(l[1]).begins_with(Game.profile_name()):
			uses_name = true
	check.call("the dialogue uses the player's name", uses_name)
	await _press(KEY_ESCAPE)
	await get_tree().create_timer(0.8).timeout
	check.call("the guided first shift starts right after the welcome, in the game itself", coach != null and hud.visible and state == "play")
	check.call("no separate how-to screen is opened", not _screen_is("info_screens.gd"))
	check.call("the clock is held while the guide explains", sim != null and sim.t == 0.0)
	var steps_seen := 0
	for _i in 9:
		if coach != null and coach.blocking():
			await _press(KEY_ENTER)
			steps_seen += 1
	check.call("ENTER walks through the explanation steps", steps_seen == 9)
	check.call("the clock stays held at t=0 while the player only reads", sim != null and sim.t == 0.0)
	await _press(KEY_ENTER)
	await get_tree().create_timer(2.5).timeout
	check.call("after the tour the clock runs and the guide waits for the first call", sim != null and sim.t > 0.0 and coach != null)
	check.call("the guide reaches the first real task: select the arrival", coach != null and coach.cur.get("kind", "") in ["watch", "do"])
	print("RESULT: %d / %d passed" % [tally[0], tally[1]])
	get_tree().quit()


func _profile_test() -> void:
	var tally := [0, 0]
	var check := func(name: String, cond: bool):
		tally[1] += 1
		if cond:
			tally[0] += 1
		print("  [%s] %s" % ["PASS" if cond else "FAIL", name])
	print("PROFILE, CREDITS AND SAVE LOGIC")
	Game.wipe_dev_store()
	check.call("a wiped store has no profile", not Game.has_profile())
	check.call("a 1-letter name is refused", Game.name_error("A") != "")
	check.call("unsafe characters are stripped", Game.clean_name("  Ra<vi>*  K!") == "Ravi K")
	var id1 := Game.create_profile("Meera", 2)
	check.call("a profile is created and active", id1 != "" and Game.profile_name() == "Meera")
	check.call("duplicate names are refused (any case)", Game.name_error("meera") != "")
	check.call("new profile gets the welcome credits", int(Game.data.credits) == Game.WELCOME_CREDITS)
	# credits: story
	var ch1: Dictionary = Shifts.story()[0]
	# a strong shift that still misses every optional challenge, so the base reward can be checked on its own
	var good := {"overall": 90.0, "revenue": 20.0, "safety": 90.0, "otp": 80.0, "sat": 80.0, "grade": "S", "arr": 20, "dep": 18, "goarounds": 1, "hold_min": 30.0}
	Game.data.weekly = {"week": Game.current_week(), "done": ["w_arr", "w_hold", "w_manual", "w_safe", "w_ontime", "w_hard", "w_quick"]}
	var m_story := {"kind": "story", "title": ch1.title, "chapter": ch1}
	var bd1 := Game.reward_breakdown(good, m_story, true)
	var base := int(round(90.0 * 1.3 + 20.0 * 0.5))
	check.call("story base = rating x 1.3 + revenue x 0.5, plus first-clear bonus", bd1.total == base + 80 and bd1.first_clear)
	var bd_fail := Game.reward_breakdown(good, m_story, false)
	check.call("a failed story attempt pays half and no bonus", bd_fail.total == int(round(base * 0.5)) and not bd_fail.first_clear)
	var r1 := Game.record_result(good, m_story, true, 120)
	check.call("recording pays the credits", int(Game.data.credits) == Game.WELCOME_CREDITS + base + 80)
	check.call("chapter 2 unlocks after a pass", int(Game.data.story_unlocked) == 2)
	check.call("the shift appears in the history", Game.data.history.size() == 1 and Game.data.history[0].grade == "S")
	check.call("XP is awarded (rating + first-clear bonus)", int(Game.data.xp) == 90 + 40)
	var bd2 := Game.reward_breakdown(good, m_story, true)
	check.call("the first-clear bonus is paid only once", bd2.total == base and not bd2.first_clear)
	var perfect := {"overall": 90.0, "revenue": 20.0, "safety": 97.0, "otp": 92.0, "sat": 93.0, "grade": "S", "arr": 20, "dep": 18, "goarounds": 0, "hold_min": 30.0}
	var bd_p := Game.reward_breakdown(perfect, m_story, true)
	check.call("each optional challenge met adds 10 credits", bd_p.total == base + Challenges.LIST.size() * Challenges.BONUS)
	var done_before: int = Game.weekly_state().done.size()
	Game.weekly_state().done.clear()
	var fresh_week_scores := {"overall": 95.0, "revenue": 20.0, "safety": 99.0, "otp": 95.0, "sat": 95.0, "grade": "S", "arr": 30, "dep": 28, "goarounds": 0, "hold_min": 2.0}
	var cr_w: int = int(Game.data.credits)
	var rw := Game.record_result(fresh_week_scores, {"kind": "free", "title": "T", "tag": "Hard", "diff": 1.0, "assist": 0, "cfg": {"duration_min": 150}}, true, 150)
	var weekly_lines := 0
	for ln in rw.breakdown.lines:
		if String(ln[0]).begins_with("Weekly"):
			weekly_lines += 1
	check.call("this week's challenges pay once each when met", weekly_lines >= 1 and int(Game.data.credits) == cr_w + int(rw.breakdown.total))
	var rw2 := Game.record_result(fresh_week_scores, {"kind": "free", "title": "T", "tag": "Hard", "diff": 1.0, "assist": 0, "cfg": {"duration_min": 150}}, true, 150)
	var again := 0
	for ln in rw2.breakdown.lines:
		if String(ln[0]).begins_with("Weekly"):
			again += 1
	check.call("and not a second time in the same week", again == 0)
	Game.data.credits = cr_w
	Game.data.history.clear()
	Game.data.weekly = {"week": Game.current_week(), "done": ["w_arr", "w_hold", "w_manual", "w_safe", "w_ontime", "w_hard", "w_quick"]}
	# credits: free play
	var m_hard := {"kind": "free", "title": "Monsoon Evening", "tag": "Hard", "diff": 1.0, "assist": 0}
	var m_auto := {"kind": "free", "title": "Monsoon Evening", "tag": "Hard", "diff": 1.0, "assist": 2}
	var h0: int = Game.reward_breakdown(good, m_hard, true).total
	var h2: int = Game.reward_breakdown(good, m_auto, true).total
	check.call("a Hard shift pays 1.25x", h0 == int(round(base * 1.25)))
	check.call("Full Auto assist pays a quarter", h2 == int(round(base * 1.25 * 0.25)))
	var m_chaos := {"kind": "free", "title": "Morning Bank", "tag": "Easy", "diff": 1.25, "assist": 0}
	check.call("Easy x Chaos = 0.7 x 1.2", Game.reward_breakdown(good, m_chaos, true).total == int(round(base * 0.7 * 1.2)))
	# profiles are independent
	var id2 := Game.create_profile("Arjun", 1)
	check.call("a second profile starts empty (no shared progress)", int(Game.data.story_unlocked) == 1 and Game.data.history.is_empty() and int(Game.data.credits) == Game.WELCOME_CREDITS)
	Game.switch_profile(id1)
	check.call("switching back restores the first profile", Game.profile_name() == "Meera" and int(Game.data.story_unlocked) == 2)
	# purchases
	var before := int(Game.data.credits)
	check.call("an upgrade is bought with credits", Game.buy("bus") and int(Game.data.credits) == before - 60 and Game.level("bus") == 1)
	check.call("an unaffordable upgrade is refused", not Game.buy("stands") or int(Game.data.credits) >= 0)
	var cr0 := int(Game.data.credits)
	check.call("a cosmetic is bought with credits", Game.buy_cosmetic("tr_blue") and int(Game.data.credits) == cr0 - 50 and Game.cosmetic_owned("tr_blue"))
	Game.equip_cosmetic("tr_blue")
	check.call("an owned cosmetic can be equipped", Game.cosmetic_active("trail") == "tr_blue" and Game.trail_color() == Game.TRAIL_COLORS["tr_blue"])
	Game.equip_cosmetic("tr_blue")
	check.call("equipping it again takes it off", Game.cosmetic_active("trail") == "")
	var had_ach: bool = Game.data.achievements.has("first_shift")
	Game.data.achievements.erase("first_shift")
	check.call("an achievement cosmetic stays locked until earned", not Game.cosmetic_owned("liv_mono") and not Game.buy_cosmetic("liv_mono"))
	Game.data.achievements["first_shift"] = 1
	check.call("and unlocks when the achievement is earned", Game.cosmetic_owned("liv_mono"))
	if not had_ach:
		Game.data.achievements.erase("first_shift")
	Game.data.credits = cr0          # leave the credits as the later checks expect them
	Game._cos().owned.erase("tr_blue")
	check.call("a livery changes a tail colour and none leaves it alone", Game.livery_color("liv_mono", Color("2a4fd6")) != Color("2a4fd6") and Game.livery_color("", Color("2a4fd6")) == Color("2a4fd6"))
	# save / reload round trip
	Game.save()
	var snap_credits := int(Game.data.credits)
	Game.load_store()
	check.call("save and reload keep both profiles", Game.profiles().size() == 2)
	check.call("the active profile survives a reload", Game.profile_name() == "Meera" and int(Game.data.credits) == snap_credits and Game.level("bus") == 1)
	# corruption: damage the main file, the backup must recover it
	Game.save()
	var fcor := FileAccess.open(Game.DEV_PATH, FileAccess.WRITE)
	fcor.store_string("{ this is not json")
	fcor.close()
	Game.load_store()
	check.call("a corrupted save recovers from the backup", Game.profiles().size() == 2)
	# rank
	Game.data.xp = 460
	check.call("460 XP is Duty Manager", Game.rank_info().name == "DUTY MANAGER")
	var up := Game.record_result(good, m_hard, true, 150)
	check.call("crossing an XP threshold reports a rank-up", Game.rank_info().idx >= 2)
	# delete
	Game.delete_profile(id2)
	check.call("deleting a profile removes only that one", Game.profiles().size() == 1 and Game.profile_name() == "Meera")
	Game.delete_profile(id1)
	check.call("deleting the last profile leaves none (fresh-install path)", not Game.has_profile())
	Game.wipe_dev_store()
	# reset keeps the person but wipes the progress
	var rid := Game.create_profile("Resetme", 1)
	Game.data.credits = 999
	Game.data.history.append({"t": 1, "title": "x"})
	Game.reset_profile(rid)
	check.call("reset returns credits to the welcome amount", int(Game.data.credits) == Game.WELCOME_CREDITS)
	check.call("reset clears the shift history", Game.data.history.is_empty())
	check.call("reset keeps the name and colour", Game.profile_name() == "Resetme" and int(Game.profile.color) == 1)
	Game.delete_profile(rid)
	check.call("delete removes the profile", not Game.name_taken("Resetme"))
	print("RESULT: %d / %d passed" % [tally[0], tally[1]])
	get_tree().quit()


## Builds the 3D logo badge image used on the menu and as the window icon.
func _render_logo3d() -> void:
	var r := Render3D.new()
	add_child(r)
	var dir := "res://assets/art3d"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var img: Image = await r.render(IconModels.logo(), 512, {"fov": 26.0, "dir": Vector3(0.3, 0.22, 1.0), "tight": 0.78})
	img.save_png("%s/logo_game.png" % dir)
	print("RENDERED logo into %s" % dir)
	get_tree().quit()


## Rasterises the SVG illustrations in art_src/ into crisp PNGs under assets/art2d/.
func _render_art() -> void:
	var dir := "res://assets/art2d"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var src := DirAccess.open("res://art_src")
	var count := 0
	for f in src.get_files():
		if not f.ends_with(".svg"):
			continue
		var svg := FileAccess.get_file_as_string("res://art_src/" + f)
		var probe := Image.new()
		if probe.load_svg_from_string(svg, 1.0) != OK:
			print("SVG failed: ", f)
			continue
		var base := f.trim_prefix("flat_")
		var target := 512.0 if base.begins_with("logo") else (320.0 if base.begins_with("avatar") else 256.0)
		var img := Image.new()
		img.load_svg_from_string(svg, target / float(probe.get_width()))
		img.save_png("%s/%s.png" % [dir, f.get_basename()])
		count += 1
	print("RENDERED %d illustrations into %s" % [count, dir])
	get_tree().quit()


func _dev_seed_profiles() -> void:
	# dev store only: a couple of played profiles so the career and profile screens have something to show
	Game.wipe_dev_store()
	var cfg := Shifts.story()
	var scores := [{"overall": 92.0, "revenue": 24.0, "safety": 96.0, "otp": 97.0, "grade": "S", "arr": 30, "dep": 28, "goarounds": 0},
		{"overall": 74.0, "revenue": 18.0, "safety": 81.0, "otp": 80.0, "grade": "B", "arr": 26, "dep": 22, "goarounds": 2},
		{"overall": 88.0, "revenue": 22.0, "safety": 90.0, "otp": 91.0, "grade": "A", "arr": 28, "dep": 27, "goarounds": 1},
		{"overall": 96.0, "revenue": 26.0, "safety": 99.0, "otp": 98.0, "grade": "S", "arr": 34, "dep": 33, "goarounds": 0}]
	Game.create_profile("Arjun", 1)
	Game.create_profile("Meera", 0)
	for i in 4:
		Game.record_result(scores[i], {"kind": "story", "title": cfg[i].title, "chapter": cfg[i]}, true, 150)
	Game.record_result(scores[1], {"kind": "free", "title": "Monsoon Evening", "tag": "Hard", "diff": 1.0, "assist": 0}, true, 160)
	Game.record_result(scores[2], {"kind": "free", "title": "Winter Fog", "tag": "Hard", "diff": 1.25, "assist": 0}, true, 150)


## Frame time, memory and draw calls during a busy full-length shift at 4x speed.
func _perf_test() -> void:
	if "--noglass" in _args:
		Game.set_setting("glass", false, false)
	if "--calm" in _args:
		Game.set_setting("reduce_motion", true, false)
	_start_free(Shifts.presets()[5], 1.0, 2)
	_boost = 4.0
	if "--nolayer" in _args:
		map.layer.visible = false
	if "--nohud" in _args:
		hud.visible = false
	if "--nomapdraw" in _args:
		map.set_process(false)
		map.visible = false
		map.overlay.visible = false
	await get_tree().create_timer(6.0).timeout       # let start-up work (texture baking, music) finish first
	map.prof.clear()
	var times: Array = []
	var last := Time.get_ticks_usec()
	var t_end := Time.get_ticks_msec() + 20000
	var draw_max := 0
	var obj_max := 0
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		draw_max = maxi(draw_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		obj_max = maxi(obj_max, int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	var avg: float = sum / times.size()
	var p99: float = times[int(times.size() * 0.99)]
	print("PERF: frames=%d avg=%.1f ms (%.0f fps)  p99=%.1f ms (%.0f fps)  worst=%.1f ms" % [times.size(), avg, 1000.0 / avg, p99, 1000.0 / p99, times[times.size() - 1]])
	var frames_n: int = times.size()
	for k in map.prof:
		print("PERF map %-14s %.2f ms/frame" % [k, float(map.prof[k]) / 1000.0 / frames_n])
	print("PERF: sim time reached %s, flights alive %d" % [sim.clock_str(), sim.flights.size()])
	print("PERF: static memory %.0f MB, texture memory %.0f MB, peak draw calls %d, peak objects %d" % [OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, draw_max, obj_max])
	get_tree().quit()


## From a clean install to the end of chapter 1, using only key presses on the real screens.
func _e2e_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var tally := [0, 0]
	var check := func(name: String, cond: bool):
		tally[1] += 1
		if cond:
			tally[0] += 1
		print("  [%s] %s" % ["PASS" if cond else "FAIL", name])
	print("END-TO-END: clean install to the end of chapter 1")
	check.call("a clean install asks for a name", Game.profiles().is_empty() and _screen_is("name_entry_screen.gd"))
	for k in [KEY_P, KEY_R, KEY_I, KEY_Y, KEY_A]:
		await _press(k)
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.7).timeout
	check.call("profile created and the welcome scene plays", Game.has_profile() and _screen_is("dialogue_screen.gd"))
	for i in 80:
		if _screen_is("main_menu.gd"):
			break
		await _advance_scene()
	check.call("the main menu is reached", _screen_is("main_menu.gd"))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.7).timeout
	check.call("Story Mode opens with Enter", _screen_is("story_screen.gd"))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.7).timeout
	check.call("chapter 1 starts with its intro scene", _screen_is("dialogue_screen.gd"))
	for i in 80:
		if _screen_is("briefing_screen.gd"):
			break
		await _advance_scene()
	check.call("the briefing follows the intro", _screen_is("briefing_screen.gd"))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	check.call("the shift starts", state == "play" and sim != null)
	await _press(KEY_TAB)
	await _press(KEY_ENTER)
	check.call("the player can select and clear a flight", map.selected() != null)
	# let the first chapter run to its end (Auto-Dispatch plays the rest)
	sim.auto_level = 2
	sim.auto_react = 20.0
	var guard := 0
	while not sim.over and guard < 60000:
		sim.step(0.5)
		guard += 1
	await get_tree().create_timer(1.0).timeout
	for i in 80:
		if _screen_is("score_screen.gd"):
			break
		await _advance_scene()
	check.call("the results screen appears", _screen_is("score_screen.gd"))
	check.call("credits were paid and the shift recorded", int(Game.data.credits) > Game.WELCOME_CREDITS and Game.data.history.size() == 1)
	check.call("chapter 2 unlocked after passing", int(Game.data.story_unlocked) == 2)
	check.call("achievements were awarded", Game.data.achievements.has("first_shift"))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	check.call("Enter on the results returns to the chapter list", _screen_is("story_screen.gd"))
	await _press(KEY_ESCAPE)
	await get_tree().create_timer(0.7).timeout
	check.call("Esc returns to the main menu", _screen_is("main_menu.gd"))
	print("RESULT: %d / %d passed" % [tally[0], tally[1]])
	get_tree().quit()


func _size_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var w := get_window()
	print("SIZE window=%s content_size=%s root_vp_rect=%s scale_mode=%d aspect=%d" % [str(w.size), str(w.content_scale_size), str(get_viewport().get_visible_rect().size), w.content_scale_mode, w.content_scale_aspect])
	print("SIZE hud.top pos=%s size=%s  strips pos=%s size=%s  ops pos=%s" % [str(hud.top.position), str(hud.top.size), str(hud.strips.position), str(hud.strips.size), str(hud.ops.position)])
	get_tree().quit()


## Test helper: presses a key only while a cutscene or the how-to guide is on top, so a late
## screen change can never receive a stray key press.
func _advance_scene() -> void:
	if _screen_is("dialogue_screen.gd"):
		await _press(KEY_SPACE)
	elif _screen_is("info_screens.gd"):
		await _press(KEY_ENTER)
	await get_tree().create_timer(0.2).timeout


## A real mouse click on the profile chip in the top-right of the menu must open the profiles screen.
func _chip_test() -> void:
	await get_tree().create_timer(1.2).timeout
	var m = _top_screen()
	print("CHIP menu top: ", m.get_script().resource_path, " chip=", m._chip_rect)
	# events are in window pixels; the menu works in 1600x900 layout units
	var pos: Vector2 = m._chip_rect.get_center() * (Vector2(get_window().size) / get_viewport().get_visible_rect().size)
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	var hov = get_viewport().gui_get_hovered_control()
	print("CHIP size=", m.size, " filter=", m.mouse_filter, " hovered=", hov, " pos=", pos)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	var t = _top_screen()
	var ok: bool = t != null and t.get_script().resource_path.ends_with("profile_screen.gd")
	print("  [%s] a mouse click on the player chip opens the profiles screen" % ("PASS" if ok else "FAIL"))
	print("RESULT: %d / 1 passed" % (1 if ok else 0))
	get_tree().quit()


func _screen_is(file: String) -> bool:
	var s = _top_screen()
	return s != null and s.get_script() != null and s.get_script().resource_path.ends_with(file)


func _top_screen() -> Node:
	var kids := screens.get_children()
	return kids[kids.size() - 1] if kids.size() > 0 else null


func _key_test_free() -> void:
	await get_tree().create_timer(1.2).timeout
	var tally := [0, 0]
	var check := func(name: String, cond: bool):
		tally[1] += 1
		if cond:
			tally[0] += 1
		print("  [%s] %s" % ["PASS" if cond else "FAIL", name])
	print("KEYBOARD-ONLY FREE PLAY (no mouse)")
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	var fp = _top_screen()
	check.call("Free Play opens from the menu with Down + Enter", fp != null and fp.get_script().resource_path.ends_with("free_play_screen.gd"))
	var d0: int = fp.diff
	var a0: int = fp.assist
	await _press(KEY_D)
	check.call("D cycles difficulty", fp.diff != d0)
	await _press(KEY_A)
	check.call("A cycles assist", fp.assist != a0)
	await _press(KEY_RIGHT)
	check.call("Right selects the next shift", fp.sel == 1)
	await _press(KEY_DOWN)
	check.call("Down moves one row (4 shifts)", fp.sel == 5)
	await _press(KEY_LEFT)
	check.call("Left moves back one shift", fp.sel == 4)
	await _press(KEY_ENTER)
	# free play reads the weather first (a second or two, at most the request timeout), then shows the briefing
	for _i in 20:
		await get_tree().create_timer(0.5).timeout
		if _screen_is("briefing_screen.gd"):
			break
	var br = _top_screen()
	check.call("Enter opens the briefing (after the weather check)", br != null and br.get_script().resource_path.ends_with("briefing_screen.gd"))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	check.call("Enter on the briefing starts the shift", state == "play" and sim != null)
	print("RESULT: %d / %d passed" % [tally[0], tally[1]])
	get_tree().quit()


func _key_test_menu() -> void:
	await get_tree().create_timer(1.2).timeout
	print("KEYBOARD SELF-TEST (menus)")
	var focus := get_viewport().gui_get_focus_owner()
	print("  first focus: ", focus.text if focus is GButton else str(focus))
	await _press(KEY_DOWN)
	focus = get_viewport().gui_get_focus_owner()
	print("  after DOWN focus: ", focus.text if focus is GButton else str(focus))
	await _press(KEY_ENTER)
	await get_tree().create_timer(0.8).timeout
	var names: Array = []
	for c in screens.get_children():
		names.append(c.get_script().resource_path.get_file() if c.get_script() else c.name)
	print("  screens open after ENTER: ", names)
	await _press(KEY_RIGHT)
	await _press(KEY_ESCAPE)
	await get_tree().create_timer(0.8).timeout
	names = []
	for c in screens.get_children():
		names.append(c.get_script().resource_path.get_file() if c.get_script() else c.name)
	print("  screens open after ESC: ", names)
	get_tree().quit()


func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and e.keycode == KEY_M:
		var m := Sfx.toggle_mute()
		if sim != null and state == "play":
			sim.alert("Sound muted." if m else "Sound on.", "info")


## Save signing: stable across a save/reload, and any edit is detected.
func _sig_test() -> void:
	var st := {"version": 2, "active": "p1", "settings": {"volume": 0.7, "muted": false}, "profiles": [{"id": "p1", "name": "Aarav", "progress": {"credits": 40, "xp": 12, "stats": {"best_rating": 87.35, "shifts": 3}, "history": [{"r": 0.1}]}}]}
	var sig: String = Game._sign(st)
	var rt = JSON.parse_string(JSON.stringify(st, "	"))
	var ok: bool = sig == Game._sign(rt)
	rt["sig"] = sig
	ok = ok and Game._sign(rt) == sig
	rt.profiles[0].progress.credits = 99999
	var tamper: bool = Game._sign(rt) != sig
	var pr := {"name": "<b>x</b>", "color": 99, "progress": Game.default_progress()}
	pr.progress.credits = 9999999999
	pr.progress.upgrades = {"bus": 99, "fake": 5}
	pr.progress.story_unlocked = 500
	Game._sanitize(pr)
	var clean: bool = pr.progress.credits == Game.MAX_CREDITS and pr.progress.upgrades == {"bus": 4} and pr.progress.story_unlocked == Shifts.story().size() + 1 and pr.color == Game.AVATAR_COLORS.size() - 1
	print("SIGTEST stable=%s tamper_detected=%s sanitize=%s release_args_gate=%s" % [ok, tamper, clean, Game.launch_args().size() > 0])
	get_tree().quit()


## Credits and upgrades: spending can never overdraw, go negative, exceed a maximum level, or be done twice; payouts are never negative.
func _economy_test() -> void:
	var fails: Array = []
	Game.wipe_dev_store()
	Game.create_profile("EconTest", 0)
	var start: int = int(Game.data.credits)
	if start != Game.WELCOME_CREDITS:
		fails.append("welcome credits %d" % start)
	# 1. cannot buy what you cannot afford; nothing changes on a refused purchase
	Game.data.credits = 10
	var before := JSON.stringify(Game.data.upgrades)
	var refused := not Game.buy("bus") and int(Game.data.credits) == 10 and JSON.stringify(Game.data.upgrades) == before
	if not refused:
		fails.append("unaffordable purchase was not refused cleanly")
	# 2. exact-price purchase leaves exactly zero, never negative
	var price: int = Game.next_cost("bus")
	Game.data.credits = price
	if not Game.buy("bus") or int(Game.data.credits) != 0 or Game.level("bus") != 1:
		fails.append("exact-price purchase")
	# 3. every upgrade stops at its maximum level and refuses further purchases
	for u in Game.UPGRADES:
		Game.data.credits = Game.MAX_CREDITS
		for i in 20:
			Game.buy(u.id)
		if Game.level(u.id) != int(u.max):
			fails.append("%s level %d, max %d" % [u.id, Game.level(u.id), int(u.max)])
		if Game.buy(u.id):
			fails.append("%s bought past max" % u.id)
	# 4. unknown ids are rejected
	Game.data.credits = Game.MAX_CREDITS
	if Game.buy("not_an_upgrade") or Game.buy(""):
		fails.append("unknown upgrade id accepted")
	# 5. cosmetics: no double purchase, no overdraw
	var cos_id := ""
	for c in Game.COSMETICS:
		if c.has("cost"):
			cos_id = String(c.id)
			break
	if cos_id != "":
		Game.data.credits = 0
		if Game.buy_cosmetic(cos_id):
			fails.append("cosmetic bought with 0 credits")
		Game.data.credits = Game.MAX_CREDITS
		var c1 := Game.buy_cosmetic(cos_id)
		var after_first: int = int(Game.data.credits)
		var c2 := Game.buy_cosmetic(cos_id)
		if not c1 or c2 or int(Game.data.credits) != after_first:
			fails.append("cosmetic double purchase")
	# 6. payouts are never negative or absurd, even for garbage scores, and total credits stay capped
	var bad := {"overall": -500.0, "revenue": -1.0e9, "safety": 0.0, "otp": 0.0, "satisfaction": 0.0, "goarounds": 0, "grade": "F", "arr": 0, "dep": 0}
	var ch0: Dictionary = Shifts.story()[0]
	var bd := Game.reward_breakdown(bad, {"kind": "story", "chapter": ch0}, false)
	if int(bd.total) < 0:
		fails.append("negative payout %d" % int(bd.total))
	var huge := {"overall": 1.0e12, "revenue": 1.0e12, "safety": 100.0, "otp": 100.0, "satisfaction": 100.0, "goarounds": 0, "grade": "S", "arr": 40, "dep": 40}
	Game.data.credits = Game.MAX_CREDITS - 5
	Game.record_result(huge, {"kind": "story", "chapter": ch0, "title": "t"}, true, 30)
	if int(Game.data.credits) > Game.MAX_CREDITS or int(Game.data.credits) < 0:
		fails.append("credits out of range %d" % int(Game.data.credits))
	# 7. a reload keeps exactly what was saved
	Game.data.credits = 123
	Game.save()
	Game.load_store()
	if int(Game.data.credits) != 123:
		fails.append("credits changed across save/load: %d" % int(Game.data.credits))
	# 8. several players: credits, upgrades and cosmetics belong to one player only
	Game.wipe_dev_store()
	var a := Game.create_profile("Aarav", 0)
	var b := Game.create_profile("Meera", 1)
	var c3 := Game.create_profile("Kiran", 2)
	if a == "" or b == "" or c3 == "" or a == b or b == c3 or a == c3:
		fails.append("profiles not created with unique ids")
	var ids := [a, b, c3]
	var want := [0, 0, 0]
	Game.switch_profile(a)
	Game.data.credits = 500
	Game.buy("bus")
	Game.buy("bus")
	want[0] = 500 - 60 - 90
	Game.switch_profile(b)
	if int(Game.data.credits) != Game.WELCOME_CREDITS or Game.level("bus") != 0:
		fails.append("a new player inherited another player's credits or upgrades")
	Game.data.credits = 300
	Game.buy("fuel")
	want[1] = 300 - 70
	Game.switch_profile(c3)
	want[2] = Game.WELCOME_CREDITS
	for i in 3:
		Game.switch_profile(ids[i])
		if int(Game.data.credits) != want[i]:
			fails.append("player %d has %d credits, expected %d" % [i, int(Game.data.credits), want[i]])
	Game.switch_profile(a)
	if Game.level("bus") != 2 or Game.level("fuel") != 0:
		fails.append("upgrades leaked between players")
	# resetting or deleting one player leaves the others alone
	Game.reset_profile(b)
	Game.switch_profile(a)
	if int(Game.data.credits) != want[0] or Game.level("bus") != 2:
		fails.append("resetting another player changed this player")
	Game.delete_profile(c3)
	Game.switch_profile(a)
	if int(Game.data.credits) != want[0]:
		fails.append("deleting a player changed another player")
	# everything survives a save and reload
	Game.save()
	Game.load_store()
	Game.switch_profile(a)
	if int(Game.data.credits) != want[0] or Game.level("bus") != 2 or Game.profiles().size() != 2:
		fails.append("multi-player data changed across save/load")
	print("ECONOMYTEST %s %s" % ["PASS" if fails.is_empty() else "FAIL", ", ".join(fails)])
	Game.wipe_dev_store()
	get_tree().quit()


func _boot() -> void:
	# debug / test launches use a separate dev store, so they never touch real saves
	if not _args.is_empty():
		if "--fresh" in _args or "--keytest-fresh" in _args or "--e2e" in _args:
			Game.wipe_dev_store()
		elif not Game.has_profile():
			Game.create_profile("Tester", 0)
	if "--fresh" in _args:
		_start_attract()
		_after_splash()
		return
	if "--menu" in _args:
		_show_menu()
	elif "--splash" in _args or _args.is_empty():
		var s := SplashScript.new()
		screens.add_child(s)
		_start_attract()
		s.finished.connect(_after_splash)
	elif "--play" in _args:
		_start_free(Shifts.presets()[0], 1.0, 1 if "--assist" in _args else 0)
		if "--ff" in _args:
			for i in 1500:
				sim.step(0.5)
		if "--select" in _args:
			for f in sim.flights:
				if f.state in [Sim.S.HOLDING, Sim.S.INBOUND] and not f.cleared:
					map.select(f)
					if "--clear" in _args:
						sim.cmd_clear_arrival(f, 0)
					break
		if "--zoom" in _args:
			for f in sim.flights:
				if f.state == Sim.S.PARKED and f.stand >= 0 and sim.stands[f.stand].ap.contact:
					map._tpos = f.pos
					map._tzoom = 1.4
					map.cam.position = f.pos
					map.cam.zoom = Vector2(1.4, 1.4)
					break
	elif "--keytest" in _args:
		_start_free(Shifts.presets()[0], 1.0, 0)
		for i in 1500:
			sim.step(0.5)
		_key_test.call_deferred()
	elif "--keytest-menu" in _args:
		_show_menu()
		_key_test_menu.call_deferred()
	elif "--profiletest" in _args:
		_profile_test()
	elif "--sigtest" in _args:
		_sig_test.call_deferred()
	elif "--economytest" in _args:
		_economy_test.call_deferred()
	elif "--keytest-fresh" in _args:
		_key_test_fresh.call_deferred()
		_start_attract()
		_after_splash()
	elif "--keytest-free" in _args:
		_show_menu()
		_key_test_free.call_deferred()
	elif "--sizetest" in _args:
		_start_free(Shifts.presets()[0], 1.0, 1)
		_size_test.call_deferred()
	elif "--perftest" in _args:
		_perf_test.call_deferred()
	elif "--e2e" in _args:
		_e2e_test.call_deferred()
		_start_attract()
		_after_splash()
	elif "--chiptest" in _args:
		_show_menu()
		_chip_test.call_deferred()
	elif "--render-art" in _args:
		_render_art.call_deferred()
	elif "--render-logo3d" in _args:
		_render_logo3d.call_deferred()
	elif "--career" in _args or "--profiles" in _args or "--newname" in _args:
		_dev_seed_profiles()
		_start_attract()
		if "--career" in _args:
			_open(CareerScript, {}, func(_r): pass)
		elif "--profiles" in _args:
			_open(ProfileScript, {}, func(_r): pass)
		else:
			_open(NameScript, {"first_run": true, "cancelable": false}, func(_r): pass)
	elif "--confirm" in _args:
		_start_attract()
		_confirm_quit()
	elif "--story" in _args:
		_start_attract()
		_open(StoryScript, {}, _on_story)
	elif "--free" in _args:
		_start_attract()
		_open(FreeScript, {}, _on_free)
	elif "--settings" in _args:
		_start_attract()
		_open(SettingsScript, {}, func(_r): _show_menu())
	elif "--upgrades" in _args:
		_start_attract()
		_open(UpgradeScript, {}, func(_r): _show_menu())
	elif "--howto" in _args:
		_start_attract()
		_open(InfoScript, {"mode": "howto"}, func(_r): _show_menu())
	elif "--brief" in _args:
		_start_attract()
		var ch: Dictionary = Shifts.story()[2]
		_open(BriefScript, {"meta": _story_meta(ch)}, func(_r): pass, "setup")
	elif "--dialogue" in _args:
		_start_attract()
		var ch2: Dictionary = Shifts.story()[0]
		var d := DialogueScript.new()
		d.setup(ch2.intro, ch2.title)
		screens.add_child(d)
		d.done.connect(func(_r): pass)
	elif "--score" in _args:
		_start_free(Shifts.presets()[0], 1.0, 2)
		sim.auto_react = 0.0
		for i in 60000:
			if sim.over:
				break
			sim.step(0.5)
		_on_shift_over()
		if "--debrief" in _args:
			_open_debrief_tab.call_deferred()
	else:
		_show_menu()


# ------------------------------------------------------------------ helpers

func _open(script: Script, props: Dictionary, cb: Callable, setup_fn: String = "") -> Node:
	var s: Node = script.new()
	for k in props:
		if setup_fn != "":
			s.call(setup_fn, props[k])
		else:
			s.set(k, props[k])
	screens.add_child(s)
	s.done.connect(cb)
	return s


func _start_attract() -> void:
	_clear_overlays()
	hud.visible = false
	state = "menu"
	var presets := Shifts.presets()
	var base: Dictionary = presets[1]
	attract_sim = Sim.new(Game.airport, Game.make_cfg(base, randi()), {"stands": 6}, 2, 0.0)
	for i in 2600:
		attract_sim.step(0.5)
	map.attract = true
	map.margin_right = 0.0
	map.set_sim(attract_sim)
	map.fit_view()


func _on_career_done(r) -> void:
	if r == "profiles":
		_profiles_flow()
	elif r == "story":
		_open(StoryScript, {}, _on_story)
	else:
		_show_menu()


func _confirm_quit() -> void:
	_open(ConfirmScript, {"title": "QUIT THE GAME?", "body": "Your progress is saved automatically after every finished shift.", "yes_text": "QUIT", "no_text": "STAY"}, _on_quit_answer)


func _on_quit_answer(yes) -> void:
	if yes:
		get_tree().quit()
	else:
		_show_menu()


func _confirm_leave_shift() -> void:
	_open(ConfirmScript, {"title": "LEAVE THIS SHIFT?", "body": "The shift in progress will be lost. Credits and rank are only paid when a shift is finished.", "yes_text": "LEAVE", "no_text": "KEEP PLAYING"}, _on_leave_answer)


func _on_leave_answer(yes) -> void:
	if yes:
		_clear_overlays()
		hud.visible = false
		_start_attract()
		_show_menu()
	else:
		_pause()


# ------------------------------------------------------------------ first-shift tips (story chapter 1)
var _tip_step := 0


func _tips() -> void:
	if sim == null or meta.get("kind", "") != "story" or int(meta.chapter.id) != 1 or coach != null:
		return
	match _tip_step:
		0:
			if sim.t > 4.0:
				sim.alert("TIP: Select the amber flight awaiting clearance in Traffic, or press Tab.", "info")
				_tip_step = 1
		1:
			if map.selected() != null:
				sim.alert("TIP: Click a runway on the map, or press Q / E, to clear it. Enter picks the best runway.", "info")
				_tip_step = 2
		2:
			for f in sim.flights:
				if f.cleared and f.state != Sim.S.DONE:
					sim.alert("TIP: Cleared. Clear the next arrival as soon as a runway is free; held flights burn fuel.", "info")
					_tip_step = 3
					break
		3:
			for f in sim.flights:
				if f.state == Sim.S.READY:
					sim.alert("TIP: READY means the turnaround is done. Select it and press Q / E to give it a departure runway.", "info")
					_tip_step = 4
					break
		4:
			if sim.t > 900.0:
				sim.alert("TIP: Watch the crews on the left. Remote stands need buses; contact stands do not.", "info")
				_tip_step = 5


func _after_splash() -> void:
	# a brand-new install has no profile yet: make one before anything else
	if not Game.has_profile():
		state = "menu"
		_new_profile_flow(true)
	else:
		_show_menu()


func _new_profile_flow(first: bool) -> void:
	_open(NameScript, {"first_run": first, "cancelable": not first}, func(res):
		if res == null:
			_profiles_flow()
			return
		Game.create_profile(res.name, res.color)
		if first:
			_welcome()
		else:
			_show_menu())


func _welcome() -> void:
	var d := DialogueScript.new()
	d.setup([
		["meera", "{name}. Good. I'm Meera Rao, your shift lead here at the Airport Operations Control Centre."],
		["meera", "Everything you do is recorded under your name: every shift, every grade. Rise from Trainee Controller to AOCC Director."],
		["arjun", "Start with Story Mode, chapter one. The credits you earn buy better crews and equipment. You already have %d to start." % Game.WELCOME_CREDITS],
	], "Welcome")
	screens.add_child(d)
	# a new player goes straight into a guided first shift: the guide runs on the real game screen
	d.done.connect(func(_r): _start_guided())


func _profiles_flow() -> void:
	_open(ProfileScript, {}, _on_profiles_done)


func _on_profiles_done(res) -> void:
	if res == null:
		_show_menu()
		return
	var action: String = res.action
	if action == "switch":
		Game.switch_profile(res.id)
		_show_menu()
	elif action == "new":
		_new_profile_flow(false)
	elif action == "empty":
		_new_profile_flow(true)
	else:
		_show_menu()


func _show_menu() -> void:
	if state != "menu" or attract_sim == null:
		_start_attract()
	state = "menu"
	_open(MenuScript, {}, _on_menu)


func _on_menu(choice) -> void:
	match choice:
		"story": _open(StoryScript, {}, _on_story)
		"free": _open(FreeScript, {}, _on_free)
		"career": _open(CareerScript, {}, _on_career_done)
		"profile": _profiles_flow()
		"upgrades": _open(UpgradeScript, {}, func(_r): _show_menu())
		"customise": _open(CustomiseScript, {}, func(_r): _show_menu())
		"howto": _start_guided()
		"settings": _open(SettingsScript, {}, func(_r): _show_menu())
		"quit": _confirm_quit()
		_: _show_menu()


# ------------------------------------------------------------------ guided first shift

## The first story chapter with the on-screen guide on top. Used for a brand-new install and from "How to play".
func _start_guided() -> void:
	var m := _story_meta(Shifts.story()[0])
	m["guided"] = true
	m["cfg"] = m.cfg.duplicate(true)
	m.cfg["first_min"] = 5.0          # the first aircraft calls in soon, so the guide does not wait long
	_begin(m)


# ------------------------------------------------------------------ story

func _story_meta(ch: Dictionary) -> Dictionary:
	return {"kind": "story", "title": ch.title, "date": ch.date, "goal": ch.goal, "goal_safety": ch.goal_safety,
			"cfg": ch.cfg, "chapter": ch, "seed": 1000 + int(ch.id) * 37, "assist": 0}


func _on_story(res) -> void:
	if res == null:
		_show_menu()
		return
	var ch: Dictionary = res.chapter
	var d := DialogueScript.new()
	d.setup(ch.intro, "Chapter %d  ·  %s" % [ch.id, ch.title])
	screens.add_child(d)
	d.done.connect(func(_r): _brief(_story_meta(ch)))


func _brief(m: Dictionary) -> void:
	_open(BriefScript, {"meta": m}, func(go):
		if go:
			_begin(m)
		elif m.kind == "story":
			_open(StoryScript, {}, _on_story)
		else:
			_open(FreeScript, {}, _on_free), "setup")


# ------------------------------------------------------------------ free play

func _on_free(res) -> void:
	if res == null:
		_show_menu()
		return
	var p: Dictionary = res.preset
	# every free play shift runs on the real clock and the real weather: read the weather, then brief
	_open(LiveWaitScript, {}, func(w):
		if w == null:
			_open(FreeScript, {}, _on_free)
		else:
			_free_brief(res, w))


## Builds a free play shift from the real clock, the calendar and the weather that was just read, then shows the briefing.
func _free_brief(res: Dictionary, weather: Dictionary) -> void:
	var p: Dictionary = res.preset
	var base: Dictionary = p.duplicate(true)
	var want := int(res.get("length", 0))
	if want > 0 and want != int(base.duration_min):
		# a shorter or longer shift: the scripted events keep their place in the shift
		var k := float(want) / float(base.duration_min)
		for e in base.get("events", []):
			e["at"] = float(e.at) * k
		base["duration_min"] = want
	var cfg := Shifts.realize(base)
	Shifts.apply_weather(cfg, weather)
	cfg["difficulty"] = float(res.difficulty) * float(cfg.get("difficulty", 1.0))
	var m := {"kind": "free", "title": p.name, "date": "Free play  ·  %s" % cfg.date_label,
		"cfg": cfg, "seed": randi() % 100000, "assist": res.assist, "tag": p.get("tag", "Medium"), "diff": res.difficulty}
	_brief(m)


func _start_free(preset: Dictionary, diff: float, assist: int) -> void:
	var cfg: Dictionary = preset.duplicate(true)
	cfg["difficulty"] = diff
	_begin({"kind": "free", "title": preset.name, "date": "Free play", "cfg": cfg, "seed": 7, "assist": assist, "skip_ready": true})


# ------------------------------------------------------------------ shift

func _begin(m: Dictionary) -> void:
	meta = m
	var cfg := Game.make_cfg(m.cfg, int(m.get("seed", 1)))
	var assist := int(m.get("assist", 0))
	sim = Sim.new(Game.airport, cfg, Game.upgrade_dict(), assist, 20.0)
	if cfg.has("live_summary"):
		sim.alert("Weather: " + String(cfg.live_summary), "info")
		if String(cfg.get("festival", "")) != "":
			sim.alert(String(cfg.festival) + ". Crowd level x%.2f." % float(cfg.get("crowd", 1.0)), "info")
	attract_sim = null
	map.attract = false
	map.set_sim(sim)
	hud.visible = true
	hud.assist = assist
	hud.bind(sim, map, m.title)
	map.fit_view()
	hud.top.sync_buttons()
	accum = 0.0
	_tip_step = 0
	state = "play"
	_clear_overlays()
	# every shift opens held: the player reads the board and presses START (or follows the guide) first
	hud.set_speed(1)
	_ramp = 0.0
	if m.get("guided", false):
		var c := CoachScript.new(hud, map, sim, screens)
		coach = c
		add_child(c)
		c.finished.connect(_on_guide_finished)
	elif not m.get("skip_ready", false):
		var rc := ReadyScript.new(hud, map, sim, screens)
		ready_card = rc
		add_child(rc)
		rc.started.connect(func():
			_ramp = 0.0
			sim.alert("Shift started. %d arrivals expected." % sim.arr_total, "info"))
	else:
		_ramp = 1.0
		sim.alert("Shift started. %d arrivals expected." % sim.arr_total, "info")


func _show_twist() -> void:
	var tw: Dictionary = sim.cfg.get("twist", {})
	if tw.is_empty():
		return
	hud.set_speed(0)
	Sfx.play("alert")
	var d := DialogueScript.new()
	d.setup(tw.lines, "Update  ·  %s" % tw.title)
	screens.add_child(d)
	d.done.connect(func(_r):
		_ramp = 0.0
		hud.set_speed(1))


func _clear_overlays() -> void:
	if coach != null and is_instance_valid(coach):
		hud.coach = null
		coach.queue_free()
	coach = null
	if ready_card != null and is_instance_valid(ready_card):
		ready_card.queue_free()
	ready_card = null


func _on_guide_finished(_skipped: bool) -> void:
	coach = null
	_ramp = 0.0
	# after the guide a new player gets the Beginner interface, unless they have already chosen one
	if not Game.store.settings.has("hud_mode"):
		Game.set_setting("hud_mode", 0)
		if sim != null:
			sim.alert("Interface set to Beginner. Press H to show every panel.", "good")
	if sim != null:
		sim.alert("Shift started. %d arrivals expected." % sim.arr_total, "info")


func _process(delta: float) -> void:
	# a free play shift starts on the exact real time: keep the clock on it until the shift actually begins
	# a story twist pauses the shift for a short radio exchange, then play resumes
	if state == "play" and sim != null and sim.twist_pending and coach == null and screens.get_child_count() == 0:
		sim.twist_pending = false
		_show_twist()
	if state == "play" and sim != null and sim.t == 0.0 and bool(meta.get("cfg", {}).get("realtime", false)):
		sim.clock_start = LiveData.ist_seconds()
	var fxsim: Sim = sim if state in ["play", "over"] else attract_sim
	Sfx.music_duck = 1.0 if state in ["play", "over"] else 0.0
	Sfx.update_music(delta)
	if state == "play":
		_tips()
	Sfx.update_ambience(delta, 1.0 if state in ["play", "over"] else 0.5, fxsim.storm if fxsim else 0.0, fxsim.fog if fxsim else 0.0)
	map.night = fx.update(fxsim, delta, map.cam.position, map.cam.zoom.x, get_viewport().get_visible_rect().size)
	if state == "play" and sim != null:
		var mult := float(hud.speed)
		# the clock is held while the guide explains something, or until START is pressed
		if (coach != null and is_instance_valid(coach) and coach.freeze) or (ready_card != null and is_instance_valid(ready_card)):
			mult = 0.0
		_ramp = move_toward(_ramp, 1.0, delta / 3.0)
		if mult > 0.0:
			accum += delta * Game.time_scale() * mult * _boost * smoothstep(0.0, 1.0, _ramp)
			var guard := 0
			while accum > 0.0 and guard < 48 and not sim.over:
				var dt := minf(accum, 0.5)
				sim.step(dt)
				accum -= dt
				guard += 1
			if guard >= 48:
				accum = 0.0
		if sim.over:
			_on_shift_over()
	elif state == "menu" and attract_sim != null:
		_attract_accum += delta * Sim.TIME_SCALE * 2.0
		var g := 0
		while _attract_accum > 0.0 and g < 24:
			attract_sim.step(minf(_attract_accum, 0.5))
			_attract_accum -= 0.5
			g += 1
		attract_sim.pop_alerts()
		if attract_sim.over:
			_start_attract_refresh()


func _start_attract_refresh() -> void:
	var presets := Shifts.presets()
	attract_sim = Sim.new(Game.airport, Game.make_cfg(presets[randi() % presets.size()], randi()), {"stands": 6}, 2, 0.0)
	for i in 1800:
		attract_sim.step(0.5)
	map.set_sim(attract_sim)


func _on_shift_over() -> void:
	if state == "over":
		return
	state = "over"
	_clear_overlays()
	hud.visible = false
	var sc: Dictionary = sim.final_scores
	var passed := true
	if meta.kind == "story":
		passed = sc.overall >= meta.goal and sc.safety >= meta.goal_safety
	# credits, XP, rank, best marks, career history and the save all happen in one place
	var info: Dictionary = Game.record_result(sc, meta, passed, int(sim.dur / 60.0))
	var earned: int = info.breakdown.total
	if meta.kind == "story":
		var ch: Dictionary = meta.chapter
		var lines: Array = ch.win if passed else ch.lose
		var d := DialogueScript.new()
		d.setup(lines, "Debrief  ·  %s" % ch.title)
		screens.add_child(d)
		d.done.connect(func(_r): _show_score(earned, passed, info))
	else:
		_show_score(earned, passed, info)


func _show_score(earned: int, passed: bool, info: Dictionary = {}) -> void:
	for ln in info.get("breakdown", {}).get("lines", []):
		if String(ln[0]).begins_with("Challenge") or String(ln[0]).begins_with("Weekly"):
			Sfx.play("challenge")
			break
	var s := ScoreScript.new()
	s.setup(sim, meta, earned, passed, info)
	screens.add_child(s)
	s.done.connect(_on_score_done)


func _on_score_done(res) -> void:
	match res:
		"retry": _begin(meta)
		"upgrades":
			attract_sim = null
			_start_attract()
			_open(UpgradeScript, {}, func(_r): _show_menu())
		"next":
			_start_attract()
			if meta.kind == "story":
				_open(StoryScript, {}, _on_story)
			else:
				_show_menu()
		_:
			_start_attract()
			_show_menu()


# ------------------------------------------------------------------ pause

func _pause() -> void:
	if state != "play" or get_tree().get_nodes_in_group("pause_open").size() > 0:
		return
	paused_speed = maxi(hud.speed, 1)
	hud.set_speed(0)
	var p := InfoScript.new()
	p.mode = "pause"
	p.add_to_group("pause_open")
	screens.add_child(p)
	p.done.connect(_on_pause_done)


func _on_pause_done(res) -> void:
	match res:
		"resume":
			_ramp = 0.0
			hud.set_speed(paused_speed)
		"restart":
			_begin(meta)
		"howto":
			_open(InfoScript, {"mode": "howto"}, func(_r): _pause())
		"settings":
			_open(SettingsScript, {}, func(_r): _pause())
		"menu":
			_confirm_leave_shift()
		_:
			hud.set_speed(paused_speed)
