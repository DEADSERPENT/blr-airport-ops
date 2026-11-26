class_name Sim
extends RefCounted
## Headless airport-operations simulation. No rendering in here, so the same code drives the
## live game, the attract-mode background and the Auto-Dispatch reference run.
## Time is in game seconds. Positions are world metres (see Airport).

enum S { PENDING, INBOUND, HOLDING, FINAL, ROLLOUT, TAXI_IN, PARKED, READY, PUSHBACK, TAXI_OUT, HOLD_SHORT, LINEUP, TAKEOFF, CLIMB, DONE }

const TIME_SCALE := 7.0        # default game seconds per real second (the player's pace setting scales it, see Game.time_scale)
const HOLD_R := 1200.0
const HOLD_OUT := 2600.0       # hold fix distance beyond the runway threshold
const FAF_DIST := 3200.0
const V_FINAL := 78.0
const V_HOLD := 100.0
const V_TAXI := 14.0
const V_ROT := 78.0
const OTP_LIMIT := 15.0 * 60.0

const TYPES := {
	"A320": {"len": 37.6, "span": 35.8, "cls": "n", "pax": 180, "fee": 0.9},
	"A20N": {"len": 37.6, "span": 35.8, "cls": "n", "pax": 186, "fee": 0.9},
	"A321": {"len": 44.5, "span": 35.8, "cls": "n", "pax": 222, "fee": 1.1},
	"B738": {"len": 39.5, "span": 35.8, "cls": "n", "pax": 189, "fee": 0.95},
	"AT76": {"len": 27.2, "span": 27.1, "cls": "t", "pax": 72, "fee": 0.35},
	"B77W": {"len": 73.9, "span": 64.8, "cls": "w", "pax": 340, "fee": 3.6},
	"A333": {"len": 63.7, "span": 60.3, "cls": "w", "pax": 290, "fee": 3.0},
	"B789": {"len": 62.8, "span": 60.1, "cls": "w", "pax": 290, "fee": 3.0},
	"B38M": {"len": 39.5, "span": 35.9, "cls": "n", "pax": 178, "fee": 1.0},
	"A359": {"len": 66.8, "span": 64.8, "cls": "w", "pax": 300, "fee": 3.2},
	"E190": {"len": 36.2, "span": 28.7, "cls": "n", "pax": 100, "fee": 0.5},
}
const AIRLINES := [
	# domestic carriers
	{"n": "IndiGo", "c": "6E", "w": 34, "types": ["A320", "A20N", "A321", "AT76"], "intl": false, "col": Color("2a4fd6"), "col2": Color("f2f4ff")},
	{"n": "Air India", "c": "AI", "w": 14, "types": ["A320", "A321", "B738", "A20N"], "intl": false, "col": Color("d9323f"), "col2": Color("f1e6d0")},
	{"n": "Akasa Air", "c": "QP", "w": 9, "types": ["B738", "B38M"], "intl": false, "col": Color("ff7a1a"), "col2": Color("fff1e0")},
	{"n": "Air India Express", "c": "IX", "w": 10, "types": ["B738", "A20N"], "intl": false, "col": Color("e2433a"), "col2": Color("ffd25a")},
	{"n": "SpiceJet", "c": "SG", "w": 6, "types": ["B738", "B38M"], "intl": false, "col": Color("e0242b"), "col2": Color("ffd23a")},
	{"n": "Alliance Air", "c": "9I", "w": 3, "types": ["AT76", "E190"], "intl": false, "col": Color("2a8f9c"), "col2": Color("e9f5f6")},
	{"n": "Star Air", "c": "S5", "w": 2, "types": ["AT76", "E190"], "intl": false, "col": Color("c94fa0"), "col2": Color("fbe9f4")},
	{"n": "Fly91", "c": "IC", "w": 2, "types": ["AT76"], "intl": false, "col": Color("22a06b"), "col2": Color("e7fbf1")},
	# international carriers
	{"n": "Emirates", "c": "EK", "w": 4, "types": ["B77W"], "intl": true, "col": Color("c8102e"), "col2": Color("f4efe4")},
	{"n": "Singapore Airlines", "c": "SQ", "w": 3, "types": ["A333", "B789", "A359"], "intl": true, "col": Color("1a2a5e"), "col2": Color("f0b43a")},
	{"n": "Lufthansa", "c": "LH", "w": 2, "types": ["B789", "A333", "A359"], "intl": true, "col": Color("0c2d6b"), "col2": Color("f5c400")},
	{"n": "Qatar Airways", "c": "QR", "w": 3, "types": ["B789", "A333"], "intl": true, "col": Color("5c0f3a"), "col2": Color("e8e0e6")},
	{"n": "Etihad", "c": "EY", "w": 2, "types": ["B789"], "intl": true, "col": Color("a8873e"), "col2": Color("f3ecd9")},
	{"n": "British Airways", "c": "BA", "w": 2, "types": ["B789", "B77W"], "intl": true, "col": Color("1b3a72"), "col2": Color("d33a3a")},
	{"n": "Thai Airways", "c": "TG", "w": 2, "types": ["B789", "A333"], "intl": true, "col": Color("5b2a86"), "col2": Color("e8b53d")},
	{"n": "Malaysia Airlines", "c": "MH", "w": 2, "types": ["A333", "B738"], "intl": true, "col": Color("1f3a8a"), "col2": Color("d6322f")},
	{"n": "Cathay Pacific", "c": "CX", "w": 2, "types": ["A333", "B77W"], "intl": true, "col": Color("0e5a50"), "col2": Color("e9f1ef")},
	{"n": "Saudia", "c": "SV", "w": 2, "types": ["B77W", "A333"], "intl": true, "col": Color("1b6a45"), "col2": Color("e9f4ec")},
	{"n": "Oman Air", "c": "WY", "w": 1, "types": ["B738"], "intl": true, "col": Color("8a1c3a"), "col2": Color("e9d9b8")},
	{"n": "Air France", "c": "AF", "w": 2, "types": ["B77W", "B789"], "intl": true, "col": Color("1c2f6d"), "col2": Color("d4262e")},
	{"n": "Turkish Airlines", "c": "TK", "w": 2, "types": ["A333", "B789"], "intl": true, "col": Color("c3202a"), "col2": Color("f1f1f1")},
	{"n": "Gulf Air", "c": "GF", "w": 1, "types": ["B789"], "intl": true, "col": Color("a8742a"), "col2": Color("f4ead6")},
]
const DOMESTIC := ["DEL", "BOM", "HYD", "MAA", "CCU", "COK", "GOI", "PNQ", "AMD", "JAI", "LKO", "PAT", "BBI", "VTZ", "IXE", "TRV", "NAG", "IDR"]
const INTL := ["DXB", "SIN", "LHR", "FRA", "DOH", "AUH", "BKK", "KUL", "SHJ", "CMB", "HKG", "JED", "MCT", "CDG", "IST", "BAH", "RUH"]


class Flight extends RefCounted:
	var id := 0
	var type := "A320"
	var airline := ""
	var code := ""
	var col := Color("2a4fd6")
	var col2 := Color.WHITE
	var intl := false
	var call_in := ""
	var call_out := ""
	var origin := ""
	var dest := ""
	var pax := 150
	var sta := 0.0
	var std := 0.0
	var spawn_t := 0.0
	var state := Sim.S.PENDING
	var pos := Vector2.ZERO
	var heading := 0.0
	var speed := 0.0
	var alt := 0.0
	var rwy := -1
	var stand := -1
	var cleared := false
	var clear_t := 0.0
	var req_t := 0.0
	var prio := 0
	var emergency := false
	var medical := false
	var vip := false
	var fuel := 3600.0
	var fuel_flag := 0
	var path := PackedVector2Array()
	var pi := 0
	var tracks: Array = []
	var orbit_a := 0.0
	var hold_sign := 1
	var fsign := 1
	var faf_done := false
	var exit_acc: Dictionary = {}
	var hold_t := 0.0
	var blocked_t := 0.0
	var ignore_until := 0.0
	var timer := 0.0
	var has_tug := false
	var goarounds := 0
	var land_t := -1.0
	var onblock_t := -1.0
	var ready_t := -1.0
	var air_t := -1.0
	var spawned_t := 0.0
	var remote := false
	var initial := false
	var deadline := -1.0
	var push_from := Vector2.INF   # where the aircraft stood when the tug started pushing


class Stand extends RefCounted:
	var idx := 0
	var ap: Dictionary
	var occ := -1
	var res := -1


class Rwy extends RefCounted:
	var idx := 0
	var d: Dictionary
	var reserved := -1
	var occupant := -1
	var sep_until := 0.0
	var closed_until := 0.0
	var closed_reason := ""
	var q: Array = []
	var ops := 0


class Ev extends RefCounted:
	var type := ""
	var at := 0.0
	var dur := 0.0
	var warned := false
	var started := false
	var ended := false
	var data: Dictionary = {}


var ap: Airport
var cfg: Dictionary
var upg: Dictionary
var rng := RandomNumberGenerator.new()
var t := 0.0
var dur := 10800.0
var clock_start := 21600.0
var over := false
var dir_sign := 1
var dir_pending := 1

var flights: Array = []
var fmap := {}
var stands: Array = []
var rwys: Array = []
var events: Array = []
var alerts: Array = []
var log: Array = []
var next_id := 1

var cap := {"bus": 3, "bag": 4, "fuel": 3, "tug": 3}
var used := {"bus": 0, "bag": 0, "fuel": 0, "tug": 0}
var broken := {"bus": 0, "bag": 0, "fuel": 0, "tug": 0}

var storm := 0.0
var storm_target := 0.0
var lightning := false
var fog := 0.0
var fog_target := 0.0
var nh44_until := -1.0
var airshow := false
var vip_busy := false
var warn_lead := 600.0
var tokens := 3
var auto_level := 0
var auto_react := 0.0
var _next_auto := 0.0
var _ground: Array = []
var _last_conflict := -999.0

# scoring
var arr_total := 0
var dep_total := 0
var arr_ontime := 0
var dep_ontime := 0
var arr_done := 0
var dep_done := 0
var sat_sum := 0.0
var sat_n := 0
var safety := 100.0
var revenue := 0.0
var goaround_count := 0
var hold_total := 0.0
var final_scores: Dictionary = {}

# the chapter's scripted twist (story mode): fires once, and the game shows its dialogue
var twist_fired := false
var twist_pending := false


func _init(p_ap: Airport, p_cfg: Dictionary, p_upg: Dictionary = {}, p_auto: int = 0, p_react: float = 0.0) -> void:
	ap = p_ap
	cfg = p_cfg
	upg = p_upg
	auto_level = p_auto
	auto_react = p_react
	rng.seed = int(cfg.get("seed", 1))
	dur = float(cfg.get("duration_min", 180)) * 60.0
	clock_start = float(cfg.get("start_hour", 6.0)) * 3600.0
	dir_sign = 1 if cfg.get("wind", "E") == "E" else -1
	dir_pending = dir_sign
	for k in ["bus", "bag", "fuel", "tug"]:
		cap[k] += int(upg.get(k, 0))
	warn_lead = 600.0 + 360.0 * int(upg.get("radar", 0))
	tokens = 3 + int(upg.get("tokens", 0))
	for i in ap.runways.size():
		var r := Rwy.new()
		r.idx = i
		r.d = ap.runways[i]
		rwys.append(r)
	var n_stands: int = int(cfg.get("stands", 24)) + int(upg.get("stands", 0))
	n_stands = mini(n_stands, ap.stand_order.size())
	for i in n_stands:
		var s := Stand.new()
		s.idx = i
		s.ap = ap.stands[ap.stand_order[i]]
		stands.append(s)
	_gen_events()
	_init_live_weather()
	_gen_schedule()


# ---------------------------------------------------------------- geometry helpers

func thr(r: Rwy, sg: int = 0) -> Vector2:
	return r.d.a if (sg if sg != 0 else dir_sign) > 0 else r.d.b


func udir(r: Rwy, sg: int = 0) -> Vector2:
	return r.d.u * float(sg if sg != 0 else dir_sign)


func rwy_label(r: Rwy, sg: int = 0) -> String:
	return r.d.ref_e if (sg if sg != 0 else dir_sign) > 0 else r.d.ref_w


func hold_center(sg: int = 0) -> Vector2:
	var s := sg if sg != 0 else dir_sign
	var mid_y := 0.0
	var minx := INF
	var maxx := -INF
	for r in rwys:
		mid_y += (r.d.a.y + r.d.b.y) * 0.25
		minx = minf(minx, r.d.a.x)
		maxx = maxf(maxx, r.d.b.x)
	return Vector2((minx - HOLD_OUT) if s > 0 else (maxx + HOLD_OUT), mid_y)


func clock_str(tt: float = -1.0) -> String:
	var s := clock_start + (t if tt < 0.0 else tt)
	return "%02d:%02d" % [int(s / 3600.0) % 24, int(s / 60.0) % 60]


func hour_of_day() -> float:
	return fposmod(clock_start + t, 86400.0) / 3600.0


func alert(text: String, kind: String = "info") -> void:
	alerts.append({"t": t, "text": text, "kind": kind})
	log.append({"t": t, "text": text, "kind": kind})


func pop_alerts() -> Array:
	var a := alerts
	alerts = []
	return a


# ---------------------------------------------------------------- schedule generation

func _pick_airline(want_intl_bias: float) -> Dictionary:
	var total := 0.0
	for a in AIRLINES:
		total += a.w * (1.0 + (want_intl_bias if a.intl else 0.0))
	var roll := rng.randf() * total
	for a in AIRLINES:
		roll -= a.w * (1.0 + (want_intl_bias if a.intl else 0.0))
		if roll <= 0.0:
			return a
	return AIRLINES[0]


func _make_flight(sta: float) -> Flight:
	var f := Flight.new()
	f.id = next_id
	next_id += 1
	var al := _pick_airline(float(cfg.get("intl_bias", 0.0)))
	f.airline = al.n
	f.code = al.c
	f.col = al.col
	f.col2 = al.col2
	f.intl = al.intl
	f.type = al.types[rng.randi() % al.types.size()]
	var num := rng.randi_range(101, 2899)
	f.call_in = "%s %d" % [al.c, num]
	f.call_out = "%s %d" % [al.c, num + 1 + rng.randi() % 3]
	var list: Array = INTL if al.intl else DOMESTIC
	f.origin = list[rng.randi() % list.size()]
	f.dest = list[rng.randi() % list.size()]
	f.pax = int(TYPES[f.type].pax * rng.randf_range(0.72, 0.98))
	f.sta = sta
	var turn: float = {"n": 2700.0, "w": 4200.0, "t": 2100.0}[TYPES[f.type].cls]
	f.std = sta + turn + rng.randf_range(0.0, 900.0)
	f.spawn_t = sta - 330.0
	f.fuel = rng.randf_range(2700.0, 4500.0)
	return f


func _gen_schedule() -> void:
	var diff: float = float(cfg.get("difficulty", 1.0))
	var dur_h := dur / 3600.0
	var n_arr := int(round(float(cfg.get("arrivals_per_hr", 14)) * dur_h * diff))
	var banks: Array = cfg.get("banks", [])
	# nothing arrives for the first minutes of a shift: the player gets time to read the board
	var first_at: float = float(cfg.get("first_min", 14.0)) * 60.0
	var times: Array = []
	for i in n_arr:
		var ts: float
		if banks.is_empty() or rng.randf() < 0.3:
			ts = rng.randf_range(first_at, dur * 0.93)
		else:
			var b: Array = banks[rng.randi() % banks.size()]
			ts = clampf(rng.randfn(b[0] * 60.0, b[1] * 60.0), first_at, dur * 0.95)
		times.append(ts)
	times.sort()
	var last := -999.0
	for ts in times:
		ts = maxf(ts, last + 100.0)
		last = ts
		var f := _make_flight(ts)
		flights.append(f)
		arr_total += 1
	# aircraft already on stands when the shift starts
	var n_init := int(cfg.get("parked", 6))
	var free: Array = []
	for s in stands:
		free.append(s)
	for i in mini(n_init, free.size()):
		var s: Stand = free[rng.randi() % min(free.size(), 14)]
		free.erase(s)
		var f := _make_flight(-1800.0)
		f.initial = true
		f.state = S.PARKED
		f.std = rng.randf_range(first_at + 120.0, 3200.0)
		f.stand = s.idx
		f.pos = s.ap.pos
		f.heading = (s.ap.pos - ap.node_pos[s.ap.node]).angle()
		f.remote = not s.ap.contact
		f.onblock_t = -rng.randf_range(300.0, 1500.0)
		s.occ = f.id
		s.res = f.id
		_build_turn(f, rng.randf_range(0.2, 0.85))
		flights.append(f)
		fmap[f.id] = f
		dep_total += 1
	for f in flights:
		fmap[f.id] = f
		if not f.initial:
			dep_total += 1 if f.std < dur else 0
	for e in events:
		pass


## Story chapters have one scripted twist: a surprise at a fixed minute that changes the shift.
func _check_twist() -> void:
	var tw: Dictionary = cfg.get("twist", {})
	if tw.is_empty() or twist_fired or t < float(tw.get("at", 1e9)) * 60.0:
		return
	twist_fired = true
	twist_pending = true
	for eff in tw.get("effects", []):
		_apply_effect(eff)


func _apply_effect(eff: Dictionary) -> void:
	match eff.kind:
		"tokens":
			tokens += int(eff.n)
			alert("The Priority Desk adds %d expedite token." % int(eff.n), "good")
		"close_runway":
			var r: Rwy = rwys[clampi(int(eff.rwy), 0, rwys.size() - 1)]
			r.closed_until = maxf(r.closed_until, t + float(eff.min) * 60.0)
			r.closed_reason = String(eff.reason)
			alert("RWY %s closed for %d min: %s." % [rwy_label(r), int(eff.min), String(eff.reason).to_lower()], "bad")
		"vip":
			_add_event({"type": "vip", "at": t / 60.0 + 4.0, "dur": 12})
			alert("The VIP flight is early.", "warn")
		"diversions", "charters":
			var n := int(eff.n)
			for i in n:
				var f := _make_flight(t + 330.0 + i * 110.0)
				f.spawn_t = t + i * 50.0
				if eff.kind == "diversions":
					f.fuel = rng.randf_range(1500.0, 1900.0)
					f.type = "A320"
					f.prio = 2
				else:
					f.type = ["B789", "A333", "B77W"][rng.randi() % 3]
					f.intl = true
				flights.append(f)
				fmap[f.id] = f
				arr_total += 1
				dep_total += 1
			alert("%d %s inbound." % [n, "diversions with low fuel" if eff.kind == "diversions" else "festival charters"], "warn")


## Free play: the weather already over the field when the shift begins, lasting `init_dur_min`.
func _init_live_weather() -> void:
	var dm := int(cfg.get("init_dur_min", 0))
	for k in ["storm", "fog"]:
		var lv := float(cfg.get("init_" + k, 0.0))
		if lv <= 0.0 or dm <= 0:
			continue
		if k == "storm":
			storm = lv
			storm_target = lv
		else:
			fog = lv
			fog_target = lv
		_add_event({"type": k, "at": 0, "dur": dm, "level": lv})
		events.back().started = true
		events.back().warned = true


func _gen_events() -> void:
	for e in cfg.get("events", []):
		_add_event(e)
	if cfg.get("rand_events", false):
		var diff: float = float(cfg.get("difficulty", 1.0))
		var n := int(round(dur / 3600.0 * 1.6 * diff))
		var pool: Array = cfg.get("rand_pool", ["birds", "birds", "nh44", "fuel", "emergency", "storm", "wind", "fog", "vip", "airshow"])
		var used_t: Array = []
		for i in n:
			var tt: float = rng.randf_range(20.0, dur / 60.0 - 40.0)
			var ok := true
			for u in used_t:
				if absf(u - tt) < 22.0:
					ok = false
			if not ok:
				continue
			used_t.append(tt)
			var kind: String = pool[rng.randi() % pool.size()]
			if kind == "fog" and clock_start / 3600.0 > 9.0 and clock_start / 3600.0 < 21.0:
				kind = "storm"
			_add_event({"type": kind, "at": tt, "dur": {"storm": 30, "fog": 45, "nh44": 40, "fuel": 25, "birds": 4, "wind": 1, "vip": 12, "airshow": 25, "emergency": 1}[kind]})


func _add_event(e: Dictionary) -> void:
	var ev := Ev.new()
	ev.type = e.type
	ev.at = float(e.at) * 60.0
	ev.dur = float(e.get("dur", 10)) * 60.0
	ev.data = e
	events.append(ev)


# ---------------------------------------------------------------- main step

func step(dt: float) -> void:
	if over:
		return
	t += dt
	_update_events()
	_check_twist()
	_spawn()
	_update_weather(dt)
	_ground = []
	for f in flights:
		if f.state in [S.TAXI_IN, S.TAXI_OUT, S.HOLD_SHORT, S.LINEUP, S.PUSHBACK]:
			_ground.append(f)
	_arbitrate()
	for f in flights:
		if f.state != S.PENDING and f.state != S.DONE:
			_update_flight(f, dt)
	_ground_ops(dt)
	_check_fuel(dt)
	if auto_level > 0 and t >= _next_auto:
		_next_auto = t + 3.0
		Dispatcher.act(self)
	if int(t) % 20 == 0:
		_cull()
	if t >= dur:
		_finish()


func _cull() -> void:
	var keep: Array = []
	for f in flights:
		if f.state != S.DONE:
			keep.append(f)
	flights = keep


func _spawn() -> void:
	for f in flights:
		if f.state == S.PENDING and t >= f.spawn_t:
			f.state = S.INBOUND
			var c := hold_center()
			f.hold_sign = dir_sign
			f.pos = c + Vector2(-dir_sign * 7500.0, rng.randf_range(-1800.0, 1800.0))
			f.heading = (c - f.pos).angle()
			f.speed = 110.0
			f.alt = 1500.0
			f.spawned_t = t
			f.req_t = t


func _update_weather(dt: float) -> void:
	storm = move_toward(storm, storm_target, dt / 150.0)
	fog = move_toward(fog, fog_target, dt / 240.0)
	for k in used:
		pass
	var mult := _sep_mult()
	# lightning ground stop: only at the storm's peak
	lightning = storm > 0.75


func _sep_mult() -> float:
	return 1.0 + 0.7 * storm + 0.5 * fog


# ---------------------------------------------------------------- events

func _update_events() -> void:
	for ev in events:
		if ev.ended:
			continue
		var lead := warn_lead if ev.type in ["storm", "fog"] else 300.0
		if not ev.warned and t >= ev.at - lead and ev.type in ["storm", "fog", "wind", "airshow", "vip"]:
			ev.warned = true
			match ev.type:
				"storm": alert("Thunderstorm cell approaching BLR — arrival in %d min. Ground stop expected." % int(lead / 60.0), "warn")
				"fog": alert("Visibility dropping over Devanahalli — fog in %d min. Expect wider spacing." % int(lead / 60.0), "warn")
				"wind": alert("Wind shift forecast — runway direction changes at %s." % clock_str(ev.at), "warn")
				"airshow": alert("Aero India: restricted airspace from %s for %d min. Arrivals will be held." % [clock_str(ev.at), int(ev.dur / 60.0)], "warn")
				"vip": alert("VIP movement at %s — keep runways clear when it is on final." % clock_str(ev.at), "warn")
		if not ev.started and t >= ev.at:
			ev.started = true
			_start_event(ev)
		if ev.started and not ev.ended and t >= ev.at + ev.dur:
			ev.ended = true
			_end_event(ev)


func _start_event(ev: Ev) -> void:
	match ev.type:
		"storm":
			storm_target = float(ev.data.get("level", 1.0))
			alert("Thunderstorm over the field. Ramp closed during lightning; wider spacing.", "bad")
		"fog":
			fog_target = float(ev.data.get("level", 1.0))
			alert("Low visibility procedures in force: slower taxi, wider spacing.", "bad")
		"birds":
			var r: Rwy = rwys[int(ev.data.get("rwy", rng.randi() % rwys.size()))]
			ev.data.rwy = r.idx
			var closed := 90.0 if int(upg.get("patrol", 0)) > 0 else ev.dur
			r.closed_until = maxf(r.closed_until, t + closed)
			r.closed_reason = "BIRDS"
			alert("Bird activity on RWY %s — closed %d min. Dispatch the bird patrol to reopen sooner." % [rwy_label(r), int(closed / 60.0)], "bad")
		"nh44":
			nh44_until = t + ev.dur
			alert("NH44 gridlock near Hebbal: passengers arriving late. Boarding is slower.", "warn")
		"fuel":
			broken["fuel"] = 1
			alert("Fuel bowser breakdown — one fuel truck out of service.", "warn")
		"wind":
			dir_pending = -dir_sign
			alert("Wind shifted. Runways will change to %s once they are clear." % ("27/09" if dir_sign > 0 else "09/27"), "warn")
		"airshow":
			airshow = true
			alert("Restricted airspace is active. No arrivals can be cleared; they will hold.", "bad")
		"emergency":
			var f := _make_flight(t + 330.0)
			f.emergency = true
			f.medical = true
			f.prio = 5
			f.deadline = t + 900.0
			f.spawn_t = t
			f.fuel = 3000.0
			f.type = "A320"
			flights.append(f)
			fmap[f.id] = f
			arr_total += 1
			dep_total += 1
			alert("MAYDAY — %s reports a medical emergency. Clear to land immediately." % f.call_in, "bad")
		"vip":
			var f := _make_flight(t + 400.0)
			f.vip = true
			f.prio = 4
			f.spawn_t = t
			f.type = "B738"
			f.pax = 40
			f.deadline = t + 1100.0
			flights.append(f)
			fmap[f.id] = f
			arr_total += 1
			dep_total += 1
			alert("VIP flight %s inbound. All other runway use stops while it lands." % f.call_in, "warn")


func _end_event(ev: Ev) -> void:
	match ev.type:
		"storm":
			storm_target = 0.0
			alert("Storm has passed. Operations returning to normal.", "good")
		"fog":
			fog_target = 0.0
			alert("Visibility improving. Normal operations resume.", "good")
		"fuel":
			broken["fuel"] = 0
			alert("Fuel bowser back in service.", "good")
		"airshow":
			airshow = false
			alert("Airspace reopened. Clear the arrival queue.", "good")
		"nh44":
			alert("NH44 traffic easing.", "good")


# ---------------------------------------------------------------- runway arbitration

func _eta_thr(f: Flight) -> float:
	var r: Rwy = rwys[f.rwy]
	var th := thr(r, f.fsign)
	var u := udir(r, f.fsign)
	var s := (f.pos - th).dot(u)
	if f.state != S.FINAL:
		return (f.pos.distance_to(th - u * FAF_DIST) + FAF_DIST) / V_FINAL + 8.0
	if not f.faf_done:
		return (f.pos.distance_to(th - u * FAF_DIST) + FAF_DIST) / V_FINAL
	return maxf(0.0, 300.0 - s) / V_FINAL


func _free_by(r: Rwy, secs: float) -> bool:
	if r.sep_until - t > secs:
		return false
	if r.occupant == -1:
		return true
	var o: Flight = fmap.get(r.occupant)
	if o == null:
		return true
	match o.state:
		S.TAKEOFF:
			return (V_ROT - o.speed) / 2.4 + 6.0 <= secs
		S.ROLLOUT:
			var s_left: float = absf(o.exit_acc.get("s_thr", 0.0) - (o.pos - thr(r, o.fsign)).dot(udir(r, o.fsign)))
			return s_left / maxf((o.speed + 11.0) * 0.5, 12.0) + 6.0 <= secs
	return false


func _rwy_blocked(r: Rwy, f: Flight = null) -> bool:
	if r.closed_until > t:
		return true
	if dir_pending != dir_sign:
		return true
	if vip_busy and not (f != null and f.vip):
		return true
	return false


func _arbitrate() -> void:
	vip_busy = false
	for f in flights:
		if f.vip and f.state in [S.FINAL, S.ROLLOUT]:
			vip_busy = true
	if dir_pending != dir_sign:
		var idle := true
		for r in rwys:
			if r.reserved != -1 or r.occupant != -1:
				idle = false
		if idle:
			dir_sign = dir_pending
			alert("Runways now %s / %s." % [rwy_label(rwys[0]), rwy_label(rwys[1]) if rwys.size() > 1 else ""], "info")
			for f in flights:
				if f.state in [S.TAXI_OUT, S.HOLD_SHORT]:
					_plan_taxi_out(f)
				elif f.state == S.HOLDING:
					f.state = S.INBOUND
	for r in rwys:
		if r.reserved != -1 or airshow:
			continue
		var best: Flight = null
		for f in flights:
			if f.state == S.HOLDING and f.cleared and f.rwy == r.idx and not _rwy_blocked(r, f):
				if best == null or _rank(f) > _rank(best):
					best = f
		if best == null:
			continue
		var est := (best.pos.distance_to(thr(r) - udir(r) * FAF_DIST) + FAF_DIST) / V_FINAL + 6.0
		if not _free_by(r, est):
			continue
		r.reserved = best.id
		best.state = S.FINAL
		best.fsign = dir_sign
		best.faf_done = false


func _rank(f: Flight) -> float:
	return (1000.0 if f.emergency else 0.0) + f.prio * 100.0 + (f.hold_t * 0.01) - f.clear_t * 0.001


# ---------------------------------------------------------------- flight updates

func _steer(f: Flight, target: Vector2, dt: float, rate: float) -> void:
	var want := (target - f.pos).angle()
	f.heading += clampf(angle_difference(f.heading, want), -rate * dt, rate * dt)


func _fly(f: Flight, dt: float) -> void:
	f.pos += Vector2.from_angle(f.heading) * f.speed * dt


func _update_flight(f: Flight, dt: float) -> void:
	match f.state:
		S.INBOUND:
			var c := hold_center(f.hold_sign if f.cleared else dir_sign)
			if f.hold_sign != dir_sign:
				f.hold_sign = dir_sign
			c = hold_center()
			f.speed = V_HOLD + 10.0
			f.alt = 1400.0
			_steer(f, c, dt, 0.12)
			_fly(f, dt)
			if f.pos.distance_to(c) <= HOLD_R + 150.0:
				f.state = S.HOLDING
				f.orbit_a = (f.pos - c).angle()
				f.speed = V_HOLD
		S.HOLDING:
			var c := hold_center(f.hold_sign)
			f.orbit_a += (V_HOLD / HOLD_R) * dt
			f.pos = c + Vector2.from_angle(f.orbit_a) * HOLD_R
			f.heading = f.orbit_a + PI * 0.5
			f.alt = 1100.0
			f.hold_t += dt
			hold_total += dt
		S.FINAL: _do_final(f, dt)
		S.ROLLOUT: _do_rollout(f, dt)
		S.TAXI_IN:
			if _taxi_step(f, dt, V_TAXI * (1.0 - 0.3 * fog)):
				_park(f)
		S.PUSHBACK: _do_pushback(f, dt)
		S.TAXI_OUT, S.HOLD_SHORT: _do_taxi_out(f, dt)
		S.LINEUP: _do_lineup(f, dt)
		S.TAKEOFF: _do_takeoff(f, dt)
		S.CLIMB: _do_climb(f, dt)


func _do_final(f: Flight, dt: float) -> void:
	var r: Rwy = rwys[f.rwy]
	var th := thr(r, f.fsign)
	var u := udir(r, f.fsign)
	var s := (f.pos - th).dot(u)
	var target: Vector2
	f.speed = V_FINAL
	if f.faf_done:
		f.speed = V_FINAL - 9.0 * smoothstep(-1400.0, 100.0, s)     # settle onto the approach speed
	if not f.faf_done:
		var faf := th - u * FAF_DIST
		target = faf
		f.alt = 1000.0
		if f.pos.distance_to(faf) < 500.0 or s > -FAF_DIST + 250.0:
			f.faf_done = true
	if f.faf_done:
		target = th + u * clampf(s + 700.0, -FAF_DIST, 300.0)
		f.alt = maxf(0.0, (300.0 - s) * 0.0524)
	_steer(f, target, dt, 0.16)
	_fly(f, dt)
	s = (f.pos - th).dot(u)
	if r.closed_until > t and s > -2400.0 and not f.emergency:
		_go_around(f, "RWY %s closed" % rwy_label(r, f.fsign))
		return
	if s >= 300.0:
		if r.occupant != -1 and r.occupant != f.id:
			var oc: Flight = fmap.get(r.occupant)
			_go_around(f, "RWY %s occupied by %s %s" % [rwy_label(r, f.fsign), oc.call_in if oc else "?", S.keys()[oc.state] if oc else "?"])
			return
		_touchdown(f, r, th, u)


func _go_around(f: Flight, why: String) -> void:
	var r: Rwy = rwys[f.rwy]
	if r.reserved == f.id:
		r.reserved = -1
	f.state = S.INBOUND
	f.goarounds += 1
	goaround_count += 1
	f.alt = 400.0
	safety -= 3.0
	alert("GO-AROUND %s — %s." % [f.call_in, why], "bad")


func _touchdown(f: Flight, r: Rwy, th: Vector2, u: Vector2) -> void:
	r.reserved = -1
	r.occupant = f.id
	r.ops += 1
	f.state = S.ROLLOUT
	f.pos = th + u * 300.0
	f.heading = u.angle()
	f.speed = V_FINAL - 6.0
	f.alt = 0.0
	f.land_t = t
	var exit_min: float = 1500.0 if int(upg.get("ret", 0)) > 0 else 1900.0
	f.exit_acc = _choose_exit(f, r, f.fsign, exit_min)
	var delay := t - f.sta
	arr_done += 1
	if delay <= OTP_LIMIT:
		arr_ontime += 1
	var sat := 100.0 - clampf(delay / 60.0, 0.0, 60.0) * 0.8 - f.hold_t / 60.0 * 0.9 - 12.0 * f.goarounds
	sat_sum += clampf(sat, 0.0, 100.0)
	sat_n += 1
	revenue += TYPES[f.type].fee
	if f.emergency or f.vip:
		var ok := t <= f.deadline
		if f.emergency:
			alert("%s landed %s." % [f.call_in, "in time — well handled" if ok else "too late"], "good" if ok else "bad")
		if not ok:
			safety -= 8.0
		else:
			revenue += 0.5
	if delay > 3600.0:
		revenue -= 0.4
	if f.stand < 0:
		f.stand = _best_stand(f, f.rwy)
		if f.stand >= 0:
			stands[f.stand].res = f.id


func _choose_exit(f: Flight, r: Rwy, sg: int, exit_min: float) -> Dictionary:
	var th := thr(r, sg)
	var u := udir(r, sg)
	var best := {}
	var best_cost := INF
	var node: int = stands[f.stand].ap.node if f.stand >= 0 else -1
	for a in r.d.acc:
		var s: float = (a.pos - th).dot(u)
		if s < exit_min or s > r.d.len - 350.0:
			continue
		var c: float = absf(s - 2100.0) * 0.4
		if node >= 0:
			c += ap.path_length(a.node, node)
		if c < best_cost:
			best_cost = c
			best = {"node": a.node, "pos": a.pos, "s_thr": s}
	if best.is_empty():
		var a: Dictionary = r.d.acc[r.d.acc.size() - 1 if sg > 0 else 0]
		best = {"node": a.node, "pos": a.pos, "s_thr": (a.pos - th).dot(u)}
	return best


func _do_rollout(f: Flight, dt: float) -> void:
	var r: Rwy = rwys[f.rwy]
	var th := thr(r, f.fsign)
	var u := udir(r, f.fsign)
	var s := (f.pos - th).dot(u)
	var remaining: float = f.exit_acc.s_thr - s
	var v_exit := 11.0
	var vcap := sqrt(v_exit * v_exit + 2.0 * 1.9 * maxf(remaining, 0.0))
	f.speed = maxf(v_exit, move_toward(f.speed, minf(vcap, V_FINAL - 6.0), 4.0 * dt))
	f.pos += u * f.speed * dt
	if remaining <= 3.0:
		f.pos = f.exit_acc.pos
		r.occupant = -1
		r.sep_until = t + 22.0 * _sep_mult()
		f.state = S.TAXI_IN
		f.speed = v_exit
		_plan_taxi_in(f)


func _plan_taxi_in(f: Flight) -> void:
	if f.stand < 0:
		f.stand = _best_stand(f, f.rwy)
		if f.stand >= 0:
			stands[f.stand].res = f.id
	if f.stand < 0:
		f.path = PackedVector2Array([f.pos])
		f.pi = 1
		return
	var st: Stand = stands[f.stand]
	var from_node: int = ap.astar.get_closest_point(f.pos)
	f.path = ap.path_points(f.pos, from_node, st.ap.node, st.ap.pos)
	f.pi = 1


func _park(f: Flight) -> void:
	if f.stand < 0:
		f.speed = 0.0
		return
	var st: Stand = stands[f.stand]
	st.occ = f.id
	f.state = S.PARKED
	f.speed = 0.0
	f.onblock_t = t
	f.remote = not st.ap.contact
	_build_turn(f, 0.0)
	if f.remote:
		sat_sum -= 4.0


func _taxi_step(f: Flight, dt: float, vmax: float) -> bool:
	if f.pi >= f.path.size():
		return true
	var blk := _blocker(f)
	if blk != null:
		f.blocked_t += dt
		f.speed = move_toward(f.speed, 0.0, 6.0 * dt)
		# Waiting behind a stopped aircraft (holding short, lined up, pushing back) is normal queueing:
		# no penalty, and nobody drives through it. Only a head-on standoff is broken after 40 s, and
		# only a gridlock lasting 5 minutes is cleared by force.
		var queued: bool = blk.state in [S.HOLD_SHORT, S.LINEUP, S.PUSHBACK] or blk.speed < 1.0
		if f.blocked_t > (300.0 if queued else 40.0):
			f.ignore_until = t + 20.0
			f.blocked_t = 0.0
			if f.pos.distance_to(blk.pos) < 22.0 and t - _last_conflict > 120.0:
				_last_conflict = t
				safety -= 1.5
				alert("Taxi conflict near %s: aircraft too close on the taxiway." % f.call_in, "warn")
		return false
	f.blocked_t = 0.0
	var tgt := f.path[f.pi]
	var d := f.pos.distance_to(tgt)
	var v := vmax
	if d < 40.0 and f.pi + 1 < f.path.size():
		var a1 := (tgt - f.pos).angle()
		var a2 := (f.path[f.pi + 1] - tgt).angle()
		var turn := absf(angle_difference(a1, a2))
		v = vmax * lerpf(1.0, 0.3, clampf(turn / 1.3, 0.0, 1.0))
	f.speed = move_toward(f.speed, v, 3.5 * dt)
	var step := f.speed * dt
	while step > 0.0 and f.pi < f.path.size():
		tgt = f.path[f.pi]
		var to := tgt - f.pos
		var dist := to.length()
		if dist < 0.01:
			f.pi += 1
			continue
		f.heading += clampf(angle_difference(f.heading, to.angle()), -1.6 * dt, 1.6 * dt)
		if dist <= step:
			f.pos = tgt
			step -= dist
			f.pi += 1
		else:
			f.pos += to / dist * step
			step = 0.0
	return f.pi >= f.path.size()


## The aircraft this one must give way to right now, or null. Right of way: the one ahead on the
## same heading, otherwise the lower flight id (a fixed order, so two aircraft never yield to each other).
func _blocker(f: Flight) -> Flight:
	if t < f.ignore_until:
		return null
	var fv := Vector2.from_angle(f.heading)
	var best: Flight = null
	var best_d := INF
	for o in _ground:
		if o == f:
			continue
		var d: Vector2 = o.pos - f.pos
		var dist := d.length()
		if dist > 80.0 or dist < 0.1:
			continue
		if fv.dot(d / dist) < 0.55:
			continue
		var ov := Vector2.from_angle(o.heading)
		if fv.dot(ov) > 0.2 or o.id < f.id:
			if dist < best_d:
				best_d = dist
				best = o
	return best


func _path_remaining(f: Flight) -> float:
	var d := 0.0
	var p := f.pos
	for i in range(f.pi, f.path.size()):
		d += p.distance_to(f.path[i])
		p = f.path[i]
	return d


func _plan_taxi_out(f: Flight) -> void:
	var r: Rwy = rwys[f.rwy]
	var th := thr(r)
	var u := udir(r)
	var from_node: int = ap.astar.get_closest_point(f.pos)
	var best := {}
	var best_cost := INF
	for a in r.d.acc:
		var s: float = (a.pos - th).dot(u)
		if s < 0.0 or s > r.d.len - 2300.0:
			continue
		var c: float = ap.path_length(from_node, a.node) + s * 1.3
		if c < best_cost:
			best_cost = c
			best = a
	if best.is_empty():
		best = r.d.acc[0]
	f.exit_acc = {"node": best.node, "pos": best.pos, "s_thr": (best.pos - th).dot(u)}
	f.path = ap.path_points(f.pos, from_node, best.node, best.pos)
	f.pi = 1
	if f.state == S.HOLD_SHORT:
		f.state = S.TAXI_OUT


func _do_pushback(f: Flight, dt: float) -> void:
	if not f.has_tug:
		if _acquire("tug"):
			f.has_tug = true
		else:
			return
	if lightning:
		return
	if f.push_from == Vector2.INF:
		f.push_from = f.pos
	f.timer += dt
	# the tug takes a moment to hook up, then the aircraft really does back out of the stand
	var back := smoothstep(25.0, 140.0, f.timer)
	f.pos = f.push_from - Vector2.from_angle(f.heading) * 34.0 * back
	if f.timer >= 150.0:
		f.push_from = Vector2.INF
		_release("tug")
		f.has_tug = false
		var st: Stand = stands[f.stand]
		st.occ = -1
		st.res = -1
		f.state = S.TAXI_OUT
		f.speed = 0.0
		_plan_taxi_out(f)


func _do_taxi_out(f: Flight, dt: float) -> void:
	var r: Rwy = rwys[f.rwy]
	var rem := _path_remaining(f)
	if rem <= 110.0:
		if not r.q.has(f.id):
			r.q.append(f.id)
			f.req_t = t
		if _can_lineup(r, f):
			r.q.erase(f.id)
			r.occupant = f.id
			f.state = S.LINEUP
			f.timer = 0.0
			return
		if rem <= 70.0:
			f.state = S.HOLD_SHORT
			f.speed = move_toward(f.speed, 0.0, 4.0 * dt)
			return
	f.state = S.TAXI_OUT
	_taxi_step(f, dt, V_TAXI * (1.0 - 0.3 * fog))


func _can_lineup(r: Rwy, f: Flight) -> bool:
	if _rwy_blocked(r, f) or r.occupant != -1 or r.sep_until > t:
		return false
	if r.q.is_empty() or r.q[0] != f.id:
		return false
	if r.reserved != -1:
		var a: Flight = fmap.get(r.reserved)
		if a != null and _eta_thr(a) < 80.0:
			return false
	return true


func _do_lineup(f: Flight, dt: float) -> void:
	var r: Rwy = rwys[f.rwy]
	if f.pi < f.path.size():
		_taxi_step(f, dt, 8.0)
		return
	var u := udir(r)
	f.pos = f.pos.move_toward(f.exit_acc.pos, 6.0 * dt)
	f.heading += clampf(angle_difference(f.heading, u.angle()), -0.5 * dt, 0.5 * dt)
	f.timer += dt
	if f.timer > 9.0 and absf(angle_difference(f.heading, u.angle())) < 0.05:
		f.state = S.TAKEOFF
		f.speed = 0.0
		f.fsign = dir_sign


func _do_takeoff(f: Flight, dt: float) -> void:
	var r: Rwy = rwys[f.rwy]
	var u := udir(r, f.fsign)
	f.speed += 2.4 * dt
	f.pos += u * f.speed * dt
	f.heading = u.angle()
	if f.speed >= V_ROT:
		f.state = S.CLIMB
		f.air_t = t
		r.occupant = -1
		r.ops += 1
		r.sep_until = t + 28.0 * _sep_mult()
		_depart_score(f)


func _depart_score(f: Flight) -> void:
	var delay := t - f.std
	dep_done += 1
	if delay <= OTP_LIMIT:
		dep_ontime += 1
	var sat := 100.0 - clampf(delay / 60.0, 0.0, 60.0) * 0.7
	sat_sum += clampf(sat, 0.0, 100.0)
	sat_n += 1
	revenue += f.pax * 0.0045
	if delay > 3600.0:
		revenue -= 0.3


func _do_climb(f: Flight, dt: float) -> void:
	var u := Vector2.from_angle(f.heading)
	f.speed = minf(f.speed + 3.0 * dt, 125.0)
	f.alt += 11.0 * dt * (f.speed / 80.0)
	f.pos += u * f.speed * dt
	if f.pos.distance_to(Vector2.ZERO) > 12000.0:
		f.state = S.DONE


# ---------------------------------------------------------------- ground operations

func _build_turn(f: Flight, progress: float) -> void:
	var cls: String = TYPES[f.type].cls
	var m: float = {"n": 1.0, "w": 1.5, "t": 0.7}[cls]
	var rem := f.remote
	var pax_track: Array = [
		{"n": "DEBOARD", "res": "bus" if rem else "", "d": (540.0 if rem else 360.0) * m},
		{"n": "CLEAN", "res": "", "d": 300.0 * m},
		{"n": "BOARD", "res": "bus" if rem else "", "d": (660.0 if rem else 540.0) * m},
	]
	var gnd_track: Array = [
		{"n": "UNLOAD", "res": "bag", "d": 480.0 * m},
		{"n": "FUEL", "res": "fuel", "d": 600.0 * m},
		{"n": "LOAD", "res": "bag", "d": 420.0 * m},
	]
	f.tracks = []
	for tr in [pax_track, gnd_track]:
		var stages: Array = []
		for s in tr:
			s["p"] = 0.0
			s["held"] = false
			stages.append(s)
		f.tracks.append({"stages": stages, "i": 0})
	if progress > 0.0:
		# pre-advance aircraft that were already being turned when the shift began
		for tr in f.tracks:
			var total := 0.0
			for s in tr.stages:
				total += s.d
			var left := total * progress
			for s in tr.stages:
				var take := minf(left, s.d)
				s.p = take
				left -= take
				if s.p >= s.d:
					tr.i += 1
	if f.state == S.PARKED:
		_check_ready(f)


func _acquire(k: String) -> bool:
	if used[k] < cap[k] - broken[k]:
		used[k] += 1
		return true
	return false


func _release(k: String) -> void:
	used[k] = maxi(0, used[k] - 1)


func _ground_ops(dt: float) -> void:
	var parked: Array = []
	for f in flights:
		if f.state == S.PARKED:
			parked.append(f)
	parked.sort_custom(func(a, b): return (a.std - a.prio * 900.0) < (b.std - b.prio * 900.0))
	for f in parked:
		for tr in f.tracks:
			if tr.i >= tr.stages.size():
				continue
			var s: Dictionary = tr.stages[tr.i]
			var outdoors: bool = s.res != "" or s.n == "UNLOAD"
			if lightning and (outdoors or f.remote):
				continue
			if s.res != "" and not s.held:
				if _acquire(s.res):
					s.held = true
				else:
					continue
			var rate := 1.0
			if s.n == "BOARD" and t < nh44_until:
				rate = 0.6
			s.p += dt * rate
			if s.p >= s.d:
				if s.held:
					_release(s.res)
					s.held = false
				tr.i += 1
		_check_ready(f)


func _check_ready(f: Flight) -> void:
	for tr in f.tracks:
		if tr.i < tr.stages.size():
			return
	f.state = S.READY
	f.ready_t = t
	f.req_t = t
	if not f.initial or t > 0.0:
		alert("%s is ready for pushback." % f.call_out, "info")


func _check_fuel(dt: float) -> void:
	for f in flights:
		if f.state in [S.INBOUND, S.HOLDING, S.FINAL]:
			f.fuel -= dt
			if f.fuel < 900.0 and f.fuel_flag == 0:
				f.fuel_flag = 1
				alert("%s is low on fuel — 15 min remaining." % f.call_in, "warn")
			if f.fuel < 300.0 and f.fuel_flag == 1:
				f.fuel_flag = 2
				f.emergency = true
				f.prio = max(f.prio, 5)
				safety -= 4.0
				alert("MINIMUM FUEL — %s declares a fuel emergency." % f.call_in, "bad")
			if f.fuel < 0.0 and f.fuel_flag == 2:
				f.fuel_flag = 3
				safety -= 12.0
				f.fuel = 600.0
				alert("%s reports fuel exhaustion risk — severe safety event." % f.call_in, "bad")


# ---------------------------------------------------------------- commands (player and Auto-Dispatch use these)

func free_stands() -> Array:
	var out: Array = []
	for s in stands:
		if s.occ == -1 and s.res == -1:
			out.append(s)
	return out


func _best_stand(f: Flight, rwy: int) -> int:
	var best := -1
	var best_c := INF
	var r: Rwy = rwys[rwy] if rwy >= 0 else rwys[0]
	var th := thr(r)
	var u := udir(r)
	var from_node := -1
	for a in r.d.acc:
		var s: float = (a.pos - th).dot(u)
		if s >= 1900.0 and s <= r.d.len - 350.0:
			from_node = a.node
			break
	if from_node < 0:
		from_node = r.d.acc[r.d.acc.size() / 2].node
	for s in free_stands():
		var c: float = ap.path_length(from_node, s.ap.node)
		if not s.ap.contact:
			c += 900.0
		if c < best_c:
			best_c = c
			best = s.idx
	return best


func best_stand(f: Flight, rwy: int) -> int:
	return _best_stand(f, rwy)


func cmd_clear_arrival(f: Flight, rwy: int, stand: int = -1) -> bool:
	if f.state not in [S.INBOUND, S.HOLDING]:
		return false
	if rwy < 0 or rwy >= rwys.size():
		return false
	if stand >= 0 and stand < stands.size():
		# a requested stand must be free (or already this flight's); otherwise pick the best free one
		var want: Stand = stands[stand]
		if (want.occ != -1 and want.occ != f.id) or (want.res != -1 and want.res != f.id):
			stand = -1
	else:
		stand = -1
	if stand < 0:
		stand = f.stand if f.stand >= 0 else _best_stand(f, rwy)
	if stand < 0:
		alert("No free stand for %s — stay in hold." % f.call_in, "warn")
		return false
	_set_stand(f, stand)
	f.rwy = rwy
	if not f.cleared:
		f.cleared = true
		f.clear_t = t
	return true


func _set_stand(f: Flight, stand: int) -> void:
	if f.stand == stand:
		return
	if f.stand >= 0 and stands[f.stand].res == f.id:
		stands[f.stand].res = -1
	f.stand = stand
	stands[stand].res = f.id
	f.remote = not stands[stand].ap.contact
	if f.state == S.TAXI_IN:
		_plan_taxi_in(f)


func cmd_set_stand(f: Flight, stand: int) -> bool:
	if stand < 0 or stand >= stands.size():
		return false
	var st: Stand = stands[stand]
	if (st.occ != -1 and st.occ != f.id) or (st.res != -1 and st.res != f.id):
		return false
	if f.state in [S.INBOUND, S.HOLDING, S.FINAL, S.ROLLOUT, S.TAXI_IN]:
		_set_stand(f, stand)
		return true
	return false


func cmd_clear_departure(f: Flight, rwy: int) -> bool:
	if f.state != S.READY:
		return false
	f.rwy = rwy
	f.cleared = true
	f.state = S.PUSHBACK
	f.timer = 0.0
	return true


func cmd_expedite(f: Flight) -> bool:
	if tokens <= 0 or f.prio >= 3:
		return false
	if airshow and f.state in [S.INBOUND, S.HOLDING]:
		alert("Airspace is restricted. Expediting %s would change nothing, so no token was used." % f.call_in, "warn")
		return false
	if lightning and f.state == S.PARKED:
		alert("Ramp is closed for lightning. Expediting %s would change nothing, so no token was used." % f.call_out, "warn")
		return false
	tokens -= 1
	f.prio += 3
	return true


func cmd_patrol(r: Rwy) -> bool:
	if r.closed_until <= t or r.closed_reason != "BIRDS":
		return false
	r.closed_until = minf(r.closed_until, t + 45.0)
	revenue -= 0.15
	alert("Bird patrol dispatched to RWY %s." % rwy_label(r), "info")
	return true


func flight_stats(f: Flight) -> String:
	return f.call_in


# ---------------------------------------------------------------- scoring

func score_now() -> Dictionary:
	var counted := arr_done + dep_done
	var overdue := 0
	for f in flights:
		if f.state in [S.INBOUND, S.HOLDING, S.FINAL, S.PENDING] and not f.initial and f.sta + OTP_LIMIT < t:
			overdue += 1
		if f.state in [S.PARKED, S.READY, S.PUSHBACK, S.TAXI_OUT, S.HOLD_SHORT] and f.std + OTP_LIMIT < t:
			overdue += 1
	var otp := 100.0
	if counted + overdue > 0:
		otp = 100.0 * float(arr_ontime + dep_ontime) / float(counted + overdue)
	var sat := 100.0
	if sat_n > 0:
		sat = clampf(sat_sum / float(sat_n), 0.0, 100.0)
	var sf := clampf(safety, 0.0, 100.0)
	var rev_target := maxf(1.0, dur / 3600.0 * 14.0 * float(cfg.get("difficulty", 1.0)))
	var rev_score := clampf(revenue / rev_target * 100.0, 0.0, 100.0)
	var overall := otp * 0.35 + sat * 0.2 + sf * 0.3 + rev_score * 0.15
	return {"otp": otp, "sat": sat, "safety": sf, "revenue": revenue, "overall": overall,
			"arr": arr_done, "dep": dep_done, "goarounds": goaround_count, "hold_min": hold_total / 60.0,
			"overdue": overdue}


func grade_of(overall: float) -> String:
	if overall >= 90.0:
		return "S"
	if overall >= 80.0:
		return "A"
	if overall >= 68.0:
		return "B"
	if overall >= 55.0:
		return "C"
	return "D"


func _finish() -> void:
	over = true
	final_scores = score_now()
	final_scores["grade"] = grade_of(final_scores.overall)
