extends Node
## Autoload: airport data, player profiles, progression, credits, upgrades and settings.

const UPGRADES := [
	{"id": "bus", "name": "Passenger Buses", "desc": "+1 apron bus. Remote stands board and deplane faster.", "max": 4, "cost": [60, 90, 130, 180], "icon": "bus"},
	{"id": "bag", "name": "Baggage Tractors", "desc": "+1 baggage train for loading and unloading.", "max": 4, "cost": [60, 90, 130, 180], "icon": "bag"},
	{"id": "fuel", "name": "Fuel Bowsers", "desc": "+1 fuel truck. Fuelling is the longest ground task.", "max": 3, "cost": [70, 110, 160], "icon": "fuel"},
	{"id": "tug", "name": "Pushback Tugs", "desc": "+1 tug. Fewer aircraft waiting to push back.", "max": 3, "cost": [60, 100, 150], "icon": "tug"},
	{"id": "stands", "name": "Terminal 2 Phase 2", "desc": "Opens 6 more stands per level.", "max": 4, "cost": [100, 160, 230, 320], "icon": "stand"},
	{"id": "ret", "name": "Rapid Exit Taxiways", "desc": "Landing aircraft vacate the runway sooner.", "max": 1, "cost": [150], "icon": "taxi"},
	{"id": "patrol", "name": "Bird Patrol Unit", "desc": "Bird closures last 90 seconds instead of minutes.", "max": 1, "cost": [120], "icon": "bird"},
	{"id": "radar", "name": "Weather Radar", "desc": "Storm and fog warnings arrive 6 minutes earlier.", "max": 1, "cost": [140], "icon": "radar"},
	{"id": "tokens", "name": "Priority Desk", "desc": "+2 expedite tokens every shift.", "max": 2, "cost": [90, 140], "icon": "star"},
]
const STUDIO := "DEADSERPENT STUDIOS"


const PROFILES_PATH := "user://profiles.json"
const DEV_PATH := "user://dev_profiles.json"      # used by every test / debug launch, so tests never touch real saves
const LEGACY_PATH := "user://save.json"           # single-save format from before profiles existed
const MAX_PROFILES := 8
const MAX_SAVE_BYTES := 4 * 1024 * 1024           # a save larger than this is not ours
const MAX_CREDITS := 1000000
const MAX_XP := 10000000
const MAX_HISTORY := 60
const SIG_SALT := "blr-ops-v2-7f3a9c1e"
const NAME_MAX := 16
const WELCOME_CREDITS := 40                       # a new profile can afford its first upgrade after one shift

## Career ranks, earned with XP (every finished shift adds its rating; a first clear adds a bonus).
const RANKS := [
	{"xp": 0, "name": "TRAINEE CONTROLLER"},
	{"xp": 150, "name": "RAMP COORDINATOR"},
	{"xp": 450, "name": "DUTY MANAGER"},
	{"xp": 900, "name": "SENIOR DUTY MANAGER"},
	{"xp": 1600, "name": "OPERATIONS CHIEF"},
	{"xp": 2600, "name": "AOCC DIRECTOR"},
]
const AVATAR_COLORS := [Color("ffb400"), Color("38bdf8"), Color("35c47c"), Color("f43f5e"), Color("b48cff"), Color("ff8a1f")]
const NAME_IDEAS := ["Aarav", "Meera", "Kiran", "Anika", "Rohan", "Diya", "Vikram", "Ishaan", "Nisha", "Arjun", "Kavya", "Ravi", "Sana", "Dev", "Tara", "Zoya", "Neel", "Aditi", "Karan", "Leela"]

## Credit multipliers for Free Play: harder shifts pay more, automation pays less.
const TAG_MULT := {"Easy": 0.7, "Medium": 1.0, "Hard": 1.25, "Extreme": 1.5, "Random": 1.0}
const ASSIST_MULT := [1.0, 0.6, 0.25]
const FAIL_MULT := 0.5                            # a failed story attempt still pays half

const DEFAULT_SETTINGS := {"volume": 0.7, "music_vol": 0.5, "sfx_vol": 0.8, "muted": false, "ambience": true, "music": true, "reduce_motion": false, "glass": true, "fullscreen": false, "ui_large": false, "pace": 1, "guide_done": false, "hints": true, "hud_mode": 1}

## Milestones. Each is checked when a shift is recorded or an upgrade is bought.
const ACHIEVEMENTS := [
	{"id": "first_shift", "name": "On The Board", "desc": "Finish your first shift.", "icon": "clock"},
	{"id": "gold", "name": "Gold Standard", "desc": "Earn an S grade.", "icon": "star"},
	{"id": "spotless", "name": "Spotless", "desc": "Finish a shift with no go-arounds and safety 95 or more.", "icon": "shield"},
	{"id": "chapter3", "name": "Storm Chaser", "desc": "Clear chapter 3, Monsoon Night.", "icon": "rain"},
	{"id": "chapter4", "name": "VIP Treatment", "desc": "Clear chapter 4, Aero India.", "icon": "plane"},
	{"id": "chapter7", "name": "The Chair", "desc": "Clear chapter 7, The Long Night.", "icon": "lock"},
	{"id": "century", "name": "Century", "desc": "Handle 100 flights.", "icon": "land"},
	{"id": "thousand", "name": "Frequent Flyer", "desc": "Handle 1,000 flights.", "icon": "takeoff"},
	{"id": "chaos", "name": "Chaos Theory", "desc": "Pass a Hard or Extreme shift on Chaos difficulty with no assist.", "icon": "storm"},
	{"id": "investor", "name": "Investor", "desc": "Own five upgrade levels.", "icon": "gear"},
	{"id": "senior", "name": "Senior Duty Manager", "desc": "Reach the rank of Senior Duty Manager.", "icon": "radar"},
]

var airport: Airport
var store := {"version": 2, "active": "", "settings": {}, "profiles": []}
var profile: Dictionary = {}     # the active profile entry: {id, name, color, created, progress}
var data: Dictionary = {}        # the active profile's progress (same object as profile.progress)
var _path := PROFILES_PATH


func _ready() -> void:
	airport = Airport.new()
	airport.load_data()
	if not launch_args().is_empty():
		_path = DEV_PATH
	load_store()
	apply_settings.call_deferred()


# ================================================================ profiles & saving

## Developer launch flags (`-- --menu`, `--e2e` ...). A shipped (release) build ignores them, so players cannot reach the test and debug modes.
static func launch_args() -> PackedStringArray:
	if OS.has_feature("release"):
		return PackedStringArray()
	return OS.get_cmdline_user_args()


static func default_progress() -> Dictionary:
	return {"credits": 0, "upgrades": {}, "story_unlocked": 1, "story_best": {}, "story_stats": {}, "free_best": {}, "assist": 0,
			"xp": 0, "history": [], "last_played": 0, "achievements": {}, "cosmetics": {"owned": [], "active": {}}, "weekly": {"week": 0, "done": []},
			"stats": {"shifts": 0, "arrivals": 0, "departures": 0, "goarounds": 0, "minutes": 0, "s_grades": 0, "credits_earned": 0, "best_rating": 0.0}}


static func _fill_defaults(p: Dictionary) -> void:
	var d := default_progress()
	for k in d:
		if not p.has(k):
			p[k] = d[k]
	for k in d.stats:
		if not p.stats.has(k):
			p.stats[k] = d.stats[k]


func load_store() -> void:
	store = {"version": 2, "active": "", "settings": {}, "profiles": []}
	profile = {}
	data = default_progress()
	var parsed = _read_verified(_path)
	if parsed == null:
		parsed = _read_verified(_path + ".bak")
	if parsed is Dictionary and parsed.get("profiles") is Array:
		store = parsed
		store.erase("sig")
		while store.profiles.size() > MAX_PROFILES:
			store.profiles.pop_back()
		if not (store.get("settings") is Dictionary):
			store["settings"] = {}
		for pr in store.profiles:
			if not (pr.get("progress") is Dictionary):
				pr["progress"] = default_progress()
			_fill_defaults(pr.progress)
			_sanitize(pr)
		# players who already finished shifts before the guided first shift existed do not need it
		if not store.settings.has("guide_done"):
			for pr in store.profiles:
				if int(pr.progress.stats.get("shifts", 0)) > 0:
					store.settings["guide_done"] = true
		activate(String(store.get("active", "")))
		return
	# first launch after the profile update: bring a legacy single save across as the first profile
	if _path == PROFILES_PATH:
		var old = _read_json(LEGACY_PATH)
		if old is Dictionary:
			var prog := default_progress()
			for k in ["credits", "upgrades", "story_unlocked", "story_best", "free_best", "assist"]:
				if old.has(k):
					prog[k] = old[k]
			if old.get("settings") is Dictionary:
				store.settings = old.settings
			store.profiles.append({"id": _new_id(), "name": "Player", "color": 0, "created": int(Time.get_unix_time_from_system()), "progress": prog})
			store.active = store.profiles[0].id
			_fill_defaults(prog)
			activate(store.active)
			save()


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	if f.get_length() > MAX_SAVE_BYTES:
		return null
	return JSON.parse_string(f.get_as_text())


## Reads a save and checks its signature. A file that was edited by hand (or damaged) fails the check and is set aside as
## `.tampered`, so the backup or a clean start is used instead. Dev launches use an unsigned store.
func _read_verified(path: String):
	var parsed = _read_json(path)
	if parsed == null or _path == DEV_PATH:
		return parsed
	if not (parsed is Dictionary) or String(parsed.get("sig", "")) != _sign(parsed):
		var abs_path := ProjectSettings.globalize_path(path)
		DirAccess.copy_absolute(abs_path, abs_path + ".tampered")
		DirAccess.remove_absolute(abs_path)
		return null
	return parsed


## HMAC-SHA256 over a canonical form of the save (numbers normalised through one JSON round trip, keys sorted).
## The key ships inside the game, so this stops casual edits of the save file; it cannot stop a determined reverse engineer.
static func _sign(d) -> String:
	if not (d is Dictionary):
		return ""
	var copy: Dictionary = d.duplicate(true)
	copy.erase("sig")
	var canon := JSON.stringify(JSON.parse_string(JSON.stringify(copy, "", true)), "", true)
	var key := (SIG_SALT + "|" + STUDIO + "|" + str(MAX_SAVE_BYTES)).sha256_buffer()
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, canon.to_utf8_buffer()).hex_encode()


## Pulls every value of a loaded profile back inside what the game can actually produce.
func _sanitize(pr: Dictionary) -> void:
	var n := clean_name(String(pr.get("name", "")))
	pr["name"] = n if n.length() >= 2 else "Player"
	pr["color"] = clampi(int(pr.get("color", 0)), 0, AVATAR_COLORS.size() - 1)
	var p: Dictionary = pr.progress
	p["credits"] = clampi(int(p.get("credits", 0)), 0, MAX_CREDITS)
	p["xp"] = clampi(int(p.get("xp", 0)), 0, MAX_XP)
	p["assist"] = clampi(int(p.get("assist", 0)), 0, 2)
	p["story_unlocked"] = clampi(int(p.get("story_unlocked", 1)), 1, Shifts.story().size() + 1)
	var ups := {}
	var src = p.get("upgrades", {})
	for u in UPGRADES:
		if src is Dictionary and src.has(u.id):
			ups[u.id] = clampi(int(src[u.id]), 0, int(u.max))
	p["upgrades"] = ups
	for key in ["history"]:
		if not (p.get(key) is Array):
			p[key] = []
		while p[key].size() > MAX_HISTORY:
			p[key].pop_front()


func save() -> void:
	# write to a temp file, keep the previous file as a backup, then swap: a crash mid-save cannot lose progress
	var tmp := _path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(store, "\t"))
	f.close()
	var abs_path := ProjectSettings.globalize_path(_path)
	if FileAccess.file_exists(_path):
		DirAccess.copy_absolute(abs_path, abs_path + ".bak")
		DirAccess.remove_absolute(abs_path)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), abs_path)


func _new_id() -> String:
	# never reuse an id: two players must never share one record
	var id := ""
	var taken := true
	while taken:
		id = "p%d%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
		taken = false
		for pr in store.profiles:
			if pr.id == id:
				taken = true
	return id


func has_profile() -> bool:
	return not profile.is_empty()


func profile_name() -> String:
	return String(profile.get("name", "Player"))


func profiles() -> Array:
	return store.profiles


func activate(id: String) -> bool:
	for pr in store.profiles:
		if pr.id == id:
			profile = pr
			data = pr.progress
			store.active = id
			return true
	if not store.profiles.is_empty():
		profile = store.profiles[0]
		data = profile.progress
		store.active = profile.id
		return true
	profile = {}
	data = default_progress()
	store.active = ""
	return false


static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges():
		var c: int = ch.unicode_at(0)
		var ok: bool = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch in [" ", "-", "'", "."]
		if ok:
			out += ch
	var parts := out.split(" ", false)
	return " ".join(parts).left(NAME_MAX).strip_edges()


func name_taken(n: String) -> bool:
	for pr in store.profiles:
		if String(pr.name).to_lower() == n.to_lower():
			return true
	return false


## Returns "" on success, otherwise the reason the name cannot be used.
func name_error(raw: String) -> String:
	var n := clean_name(raw)
	if n.length() < 2:
		return "Use at least 2 letters."
	if name_taken(n):
		return "That name is already a profile."
	if store.profiles.size() >= MAX_PROFILES:
		return "Profile limit reached (%d). Delete one first." % MAX_PROFILES
	return ""


func create_profile(raw_name: String, color_idx: int = 0) -> String:
	var n := clean_name(raw_name)
	if n.length() < 2 or store.profiles.size() >= MAX_PROFILES:
		return ""
	var prog := default_progress()
	prog.credits = WELCOME_CREDITS
	var entry := {"id": _new_id(), "name": n, "color": clampi(color_idx, 0, AVATAR_COLORS.size() - 1), "created": int(Time.get_unix_time_from_system()), "progress": prog}
	store.profiles.append(entry)
	activate(entry.id)
	save()
	return entry.id


func switch_profile(id: String) -> void:
	if activate(id):
		save()


## Wipes one profile back to a new player (name and colour kept): credits, upgrades, story, history, achievements.
func reset_profile(id: String) -> void:
	for pr in store.profiles:
		if pr.id == id:
			var prog := default_progress()
			prog.credits = WELCOME_CREDITS
			pr.progress = prog
			if profile.get("id", "") == id:
				activate(id)
			save()
			return


func delete_profile(id: String) -> void:
	for i in store.profiles.size():
		if store.profiles[i].id == id:
			store.profiles.remove_at(i)
			break
	if store.active == id or not has_profile() or profile.get("id", "") == id:
		activate("")
	save()


static func skin_of(n: String) -> int:
	var h := 0
	for ch in n.to_lower():
		h = (h * 31 + ch.unicode_at(0)) % 9973
	return h % 5


func profile_color() -> Color:
	return AVATAR_COLORS[clampi(int(profile.get("color", 0)), 0, AVATAR_COLORS.size() - 1)]


func color_of(pr: Dictionary) -> Color:
	return AVATAR_COLORS[clampi(int(pr.get("color", 0)), 0, AVATAR_COLORS.size() - 1)]


func chapters_cleared(prog: Dictionary = {}) -> int:
	var p: Dictionary = data if prog.is_empty() else prog
	var n := 0
	for k in p.story_stats:
		if p.story_stats[k].get("cleared", false):
			n += 1
	return n


# ================================================================ rank

func rank_info(xp: int = -1) -> Dictionary:
	var v: int = int(data.get("xp", 0)) if xp < 0 else xp
	var idx := 0
	for i in RANKS.size():
		if v >= RANKS[i].xp:
			idx = i
	var nxt: int = idx + 1
	var out := {"idx": idx, "name": RANKS[idx].name, "xp": v, "max": nxt >= RANKS.size()}
	if nxt < RANKS.size():
		out["next_name"] = RANKS[nxt].name
		out["next_xp"] = RANKS[nxt].xp
		out["frac"] = float(v - RANKS[idx].xp) / float(RANKS[nxt].xp - RANKS[idx].xp)
	else:
		out["next_name"] = ""
		out["next_xp"] = v
		out["frac"] = 1.0
	return out


# ================================================================ credits

## What a finished shift pays. Returns {total, lines:[[label, text]], first_clear}.
## Story: rating x 1.3 + revenue x 0.5, halved on a failed attempt, plus a one-time first-clear bonus.
## Free play: the same base, times the shift's difficulty tag, your difficulty choice and the assist level.
func reward_breakdown(scores: Dictionary, m: Dictionary, passed: bool) -> Dictionary:
	var base := float(scores.overall) * 1.3 + float(scores.revenue) * 0.5
	var lines: Array = [["Shift performance", "%d" % int(round(base))]]
	var total := base
	var first_clear := false
	if m.get("kind", "free") == "story":
		var ch: Dictionary = m.chapter
		if not passed:
			total *= FAIL_MULT
			lines.append(["Goal missed", "x%.1f" % FAIL_MULT])
		else:
			var st: Dictionary = data.story_stats.get(str(ch.id), {})
			if not st.get("cleared", false):
				first_clear = true
				var bonus := 60 + 20 * int(ch.id)
				total += bonus
				lines.append(["First clear of chapter %d" % int(ch.id), "+%d" % bonus])
	else:
		var tm: float = TAG_MULT.get(m.get("tag", "Medium"), 1.0)
		var dm: float = {0.85: 0.8, 1.0: 1.0, 1.25: 1.2}.get(snappedf(float(m.get("diff", 1.0)), 0.01), 1.0)
		var am: float = ASSIST_MULT[clampi(int(m.get("assist", 0)), 0, 2)]
		total *= tm * dm * am
		if tm != 1.0:
			lines.append(["%s shift" % m.get("tag", ""), "x%.2f" % tm])
		if dm != 1.0:
			lines.append(["Difficulty", "x%.1f" % dm])
		if am != 1.0:
			lines.append(["Auto-Dispatch assist", "x%.2f" % am])
	for b in Challenges.LIST:
		if Challenges.met(b.id, scores):
			total += Challenges.BONUS
			lines.append(["Challenge: %s" % b.name, "+%d" % Challenges.BONUS])
	return {"total": maxi(0, int(round(total))), "lines": lines, "first_clear": first_clear}


## Pays the credits, records the shift in the career history, updates stats / XP / best marks, saves.
func record_result(scores: Dictionary, m: Dictionary, passed: bool, duration_min: int) -> Dictionary:
	var bd := reward_breakdown(scores, m, passed)
	# this week's challenges: each pays once
	var ws := weekly_state()
	for w in Challenges.weekly(current_week()):
		if not ws.done.has(w.id) and Challenges.weekly_met(w.id, scores, m):
			ws.done.append(w.id)
			bd.total = int(bd.total) + Challenges.WEEKLY_REWARD
			bd.lines.append(["Weekly: %s" % w.name, "+%d" % Challenges.WEEKLY_REWARD])
	var rank_before: int = rank_info().idx
	data.credits = clampi(int(data.credits) + int(bd.total), 0, MAX_CREDITS)
	var xp_gain := int(round(float(scores.overall)))
	if m.get("kind", "free") == "story":
		var ch: Dictionary = m.chapter
		var cid := str(ch.id)
		var st: Dictionary = data.story_stats.get(cid, {"plays": 0, "best_rating": 0.0, "best_safety": 0.0, "cleared": false})
		st.plays = int(st.plays) + 1
		st.best_rating = maxf(float(st.best_rating), float(scores.overall))
		st.best_safety = maxf(float(st.best_safety), float(scores.safety))
		if passed:
			st.cleared = true
			data.story_unlocked = maxi(int(data.story_unlocked), int(ch.id) + 1)
		data.story_stats[cid] = st
		var prev: String = data.story_best.get(cid, "")
		if prev == "" or "DCBAS".find(scores.grade) > "DCBAS".find(prev):
			data.story_best[cid] = scores.grade
		if bd.first_clear:
			xp_gain += 40
	else:
		var key: String = String(m.title)
		if float(scores.overall) > float(data.free_best.get(key, 0.0)):
			data.free_best[key] = scores.overall
	data.xp = int(data.xp) + xp_gain
	var s: Dictionary = data.stats
	s.shifts = int(s.shifts) + 1
	s.arrivals = int(s.arrivals) + int(scores.arr)
	s.departures = int(s.departures) + int(scores.dep)
	s.goarounds = int(s.goarounds) + int(scores.goarounds)
	s.minutes = int(s.minutes) + duration_min
	s.credits_earned = int(s.credits_earned) + int(bd.total)
	s.best_rating = maxf(float(s.best_rating), float(scores.overall))
	if scores.grade == "S":
		s.s_grades = int(s.s_grades) + 1
	var entry := {"t": int(Time.get_unix_time_from_system()), "mode": "STORY" if m.get("kind", "free") == "story" else "FREE",
			"title": String(m.title), "grade": scores.grade, "rating": snappedf(float(scores.overall), 0.1), "safety": int(scores.safety),
			"otp": int(scores.otp), "credits": int(bd.total), "passed": passed}
	var unlocked := check_achievements(scores, m, passed)
	data.history.append(entry)
	while data.history.size() > 60:
		data.history.pop_front()
	data.last_played = entry.t
	save()
	var rk := rank_info()
	return {"breakdown": bd, "xp_gain": xp_gain, "rank_up": rk.idx > rank_before, "rank": rk, "achievements": unlocked}


# ================================================================ cosmetics and weekly challenges

func current_week() -> int:
	return Challenges.week_id(int(Time.get_unix_time_from_system()) + 19800)


## This profile's weekly progress, reset when a new week begins.
func weekly_state() -> Dictionary:
	if not (data.get("weekly") is Dictionary):
		data["weekly"] = {"week": 0, "done": []}
	if int(data.weekly.week) != current_week():
		data.weekly = {"week": current_week(), "done": []}
	return data.weekly


func cosmetic(id: String) -> Dictionary:
	for c in COSMETICS:
		if c.id == id:
			return c
	return {}


func _cos() -> Dictionary:
	if not (data.get("cosmetics") is Dictionary):
		data["cosmetics"] = {"owned": [], "active": {}}
	return data.cosmetics


func cosmetic_owned(id: String) -> bool:
	var c := cosmetic(id)
	if c.is_empty():
		return false
	if _cos().owned.has(id):
		return true
	return c.has("ach") and data.achievements.has(String(c.ach))


func buy_cosmetic(id: String) -> bool:
	var c := cosmetic(id)
	if c.is_empty() or cosmetic_owned(id) or not c.has("cost") or int(data.credits) < int(c.cost):
		return false
	data.credits = maxi(0, int(data.credits) - int(c.cost))
	_cos().owned.append(id)
	save()
	return true


## Equips a cosmetic (one active per kind); equipping the active one takes it off again.
func equip_cosmetic(id: String) -> void:
	var c := cosmetic(id)
	if c.is_empty() or not cosmetic_owned(id):
		return
	var act: Dictionary = _cos().active
	if act.get(c.kind, "") == id:
		act.erase(c.kind)
	else:
		act[c.kind] = id
	save()


func cosmetic_active(kind: String) -> String:
	return String(_cos().active.get(kind, ""))


static func livery_color(id: String, c: Color) -> Color:
	match id:
		"liv_heritage": return c.lerp(Color(0.80, 0.62, 0.42), 0.38).darkened(0.05)
		"liv_neon": return Color.from_hsv(c.h, 1.0, 1.0)
		"liv_mono":
			var g := c.get_luminance()
			return Color(g, g, g)
	return c


## An aircraft's tail colour with the equipped livery applied.
func livery(c: Color) -> Color:
	var id := cosmetic_active("livery")
	return c if id == "" else livery_color(id, c)


## The two grass colours of the equipped ground theme, or an empty array for the default.
func theme_palette() -> Array:
	var id := cosmetic_active("theme")
	return THEME_COLORS.get(id, [])


func trail_color() -> Color:
	return TRAIL_COLORS.get(cosmetic_active("trail"), Color(0.92, 0.96, 1.0))


# ================================================================ upgrades

func level(id: String) -> int:
	return int(data.upgrades.get(id, 0))


func upgrade_dict() -> Dictionary:
	var out := {}
	for u in UPGRADES:
		out[u.id] = level(u.id)
		if u.id == "stands":
			out[u.id] = level(u.id) * 6
		if u.id == "tokens":
			out[u.id] = level(u.id) * 2
	return out


func next_cost(id: String) -> int:
	for u in UPGRADES:
		if u.id == id:
			var l := level(id)
			return u.cost[l] if l < u.max else -1
	return -1


func upgrade_levels() -> int:
	var n := 0
	for u in UPGRADES:
		n += level(u.id)
	return n


func _unlock(id: String, out: Array) -> void:
	if not data.achievements.has(id):
		data.achievements[id] = int(Time.get_unix_time_from_system())
		out.append(id)


func check_achievements(scores: Dictionary, m: Dictionary, passed: bool) -> Array:
	var out: Array = []
	_unlock("first_shift", out)
	if scores.grade == "S":
		_unlock("gold", out)
	if int(scores.goarounds) == 0 and float(scores.safety) >= 95.0:
		_unlock("spotless", out)
	if m.get("kind", "free") == "story" and passed:
		match int(m.chapter.id):
			3: _unlock("chapter3", out)
			4: _unlock("chapter4", out)
			7: _unlock("chapter7", out)
	var flights: int = int(data.stats.arrivals) + int(data.stats.departures)
	if flights >= 100:
		_unlock("century", out)
	if flights >= 1000:
		_unlock("thousand", out)
	if m.get("kind", "free") == "free" and passed and float(m.get("diff", 1.0)) >= 1.25 and int(m.get("assist", 0)) == 0 and m.get("tag", "") in ["Hard", "Extreme"] and float(scores.overall) >= 70.0:
		_unlock("chaos", out)
	if upgrade_levels() >= 5:
		_unlock("investor", out)
	if rank_info().idx >= 3:
		_unlock("senior", out)
	return out


func buy(id: String) -> bool:
	var c := next_cost(id)
	if c < 0 or c > int(data.credits):
		return false
	data.credits = maxi(0, int(data.credits) - c)
	data.upgrades[id] = level(id) + 1
	if upgrade_levels() >= 5:
		_unlock("investor", [])
	save()
	return true


func make_cfg(base: Dictionary, seed_value: int) -> Dictionary:
	var c := base.duplicate(true)
	c["seed"] = seed_value
	return c


# ================================================================ settings (shared by every profile)

func setting(key: String):
	var s: Dictionary = store.get("settings", {})
	return s.get(key, DEFAULT_SETTINGS.get(key))


## Game seconds per real second. One steady pace the player picks in Settings; there is no fast-forward.
const HUD_MODES := ["BEGINNER", "STANDARD", "ADVANCED"]

## Cosmetic unlocks. They change how the airport looks, never how it plays. Earned with credits ("cost") or by an achievement ("ach").
const COSMETICS := [
	{"id": "liv_heritage", "kind": "livery", "name": "Heritage Livery", "desc": "Warm, vintage tail colours.", "cost": 80},
	{"id": "liv_neon", "kind": "livery", "name": "Neon Livery", "desc": "Vivid, glowing tail colours.", "cost": 120},
	{"id": "liv_mono", "kind": "livery", "name": "Monochrome Livery", "desc": "Every tail in greyscale.", "ach": "first_shift"},
	{"id": "th_gold", "kind": "theme", "name": "Summer Gold", "desc": "Dry golden grass around the field.", "cost": 60},
	{"id": "th_lush", "kind": "theme", "name": "Monsoon Lush", "desc": "Deep, wet green.", "ach": "chapter3"},
	{"id": "th_dusk", "kind": "theme", "name": "Cool Dusk", "desc": "Blue-green evening tones.", "cost": 100},
	{"id": "tr_gold", "kind": "trail", "name": "Golden Trails", "desc": "Aircraft leave golden ribbons.", "ach": "gold"},
	{"id": "tr_blue", "kind": "trail", "name": "Sky Trails", "desc": "Bright blue ribbons.", "cost": 50},
]
const THEME_COLORS := {"th_gold": [Color(0.46, 0.42, 0.20), Color(0.37, 0.33, 0.16)], "th_lush": [Color(0.17, 0.41, 0.16), Color(0.11, 0.31, 0.12)], "th_dusk": [Color(0.20, 0.36, 0.31), Color(0.15, 0.28, 0.27)]}
const TRAIL_COLORS := {"tr_gold": Color(1.0, 0.82, 0.30), "tr_blue": Color(0.40, 0.75, 1.0)}
const PACES := [4.0, 7.0, 11.0]
const PACE_NAMES := ["RELAXED", "STANDARD", "BRISK"]


func time_scale() -> float:
	return PACES[clampi(int(setting("pace")), 0, PACES.size() - 1)]


## True once this install has been through the guided first shift.
func guide_done() -> bool:
	return bool(setting("guide_done"))


func set_guide_done(v: bool = true) -> void:
	set_setting("guide_done", v)


func set_setting(key: String, value, do_save: bool = true) -> void:
	if not (store.get("settings") is Dictionary):
		store["settings"] = {}
	store.settings[key] = value
	apply_settings()
	if do_save:
		save()


func apply_settings() -> void:
	Sfx.volume = float(setting("volume"))
	Sfx.muted = bool(setting("muted"))
	Sfx.ambience_enabled = bool(setting("ambience"))
	Sfx.music_enabled = bool(setting("music"))
	Sfx.music_vol = float(setting("music_vol"))
	Sfx.sfx_vol = float(setting("sfx_vol"))
	if is_inside_tree():
		get_tree().root.content_scale_factor = 1.3 if bool(setting("ui_large")) else 1.0
	var want_full: bool = bool(setting("fullscreen"))
	var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if want_full != is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_full else DisplayServer.WINDOW_MODE_WINDOWED)


## Debug only: wipe the dev store (never the real one) so the fresh-install flow can be exercised.
func wipe_dev_store() -> void:
	if _path != DEV_PATH:
		return
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	load_store()
