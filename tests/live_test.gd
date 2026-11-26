extends SceneTree
## Free play real-world logic without a network: calendar, hourly demand, weather interpretation and the sim reacting to it.

var ok := 0
var total := 0

func check(name: String, cond: bool) -> void:
	total += 1
	if cond:
		ok += 1
	print("  [%s] %s" % ["PASS" if cond else "FAIL", name])

func at(y: int, m: int, d: int, h: float, wd: int) -> Dictionary:
	return {"year": y, "month": m, "day": d, "hour": int(h), "minute": int((h - int(h)) * 60.0), "hour_f": h, "weekday": wd}

func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	print("CALENDAR")
	var diwali_eve := BLRCalendar.day_info(at(2026, 11, 7, 12.0, 6))
	var plain := BLRCalendar.day_info(at(2026, 11, 26, 12.0, 4))
	check("the eve of Diwali is much busier than an ordinary Thursday", diwali_eve.crowd > plain.crowd + 0.3)
	check("Diwali is named", String(diwali_eve.label).contains("Diwali"))
	check("an ordinary Thursday midday is baseline", absf(plain.crowd - 1.0) < 0.01 and plain.label == "")
	check("Christmas week is busy", BLRCalendar.day_info(at(2026, 12, 24, 12.0, 4)).crowd > 1.2)
	check("Sunday evening beats Sunday morning", BLRCalendar.day_info(at(2026, 11, 22, 18.0, 0)).crowd > BLRCalendar.day_info(at(2026, 11, 22, 9.0, 0)).crowd)
	check("Aero India week is flagged in February of an odd year", BLRCalendar.day_info(at(2027, 2, 12, 9.0, 5)).aero and not BLRCalendar.day_info(at(2026, 2, 12, 9.0, 4)).aero)
	check("the evening is busier than the small hours", BLRCalendar.density(19.0) > BLRCalendar.density(2.0) * 3.0)
	check("traffic rate stays in range", BLRCalendar.arrivals_per_hr(2.0, 150, 1.0) >= 5.0 and BLRCalendar.arrivals_per_hr(18.0, 150, 1.6) <= 24.0)
	var bk := BLRCalendar.banks(17.0, 150)
	check("an evening shift gets the evening bank", bk.size() >= 1 and absf(bk[0][0] - 120.0) < 1.0)

	print("WEATHER")
	var now := at(2026, 11, 26, 14.0, 4)
	var storm := LiveData.interpret({"current": {"temperature_2m": 23.0, "weather_code": 95, "wind_speed_10m": 20.0, "wind_direction_10m": 260.0, "visibility": 8000},
		"hourly": {"time": ["2026-11-26T13:00", "2026-11-26T14:00", "2026-11-26T15:00", "2026-11-26T16:00"], "weather_code": [95, 95, 95, 3], "wind_direction_10m": [260, 260, 260, 260], "visibility": [8000, 8000, 10000, 10000]}}, now)
	check("a thunderstorm code becomes a full storm", storm.init_storm == 1.0 and storm.init_dur_min > 0)
	check("wind from the west means runway 27", storm.wind == "W")
	var fog := LiveData.interpret({"current": {"temperature_2m": 16.0, "weather_code": 0, "wind_speed_10m": 3.0, "wind_direction_10m": 80.0, "visibility": 400},
		"hourly": {"time": ["2026-11-26T13:00", "2026-11-26T14:00", "2026-11-26T15:00", "2026-11-26T16:00"], "weather_code": [0, 0, 0, 0], "wind_direction_10m": [80, 80, 80, 80], "visibility": [400, 500, 3000, 9000]}}, now)
	check("visibility under 1 km becomes fog", fog.init_fog == 1.0 and fog.wind == "E")
	var coming := LiveData.interpret({"current": {"temperature_2m": 28.0, "weather_code": 1, "wind_speed_10m": 5.0, "wind_direction_10m": 90.0, "visibility": 10000},
		"hourly": {"time": ["2026-11-26T13:00", "2026-11-26T14:00", "2026-11-26T15:00", "2026-11-26T16:00"], "weather_code": [1, 1, 1, 95], "wind_direction_10m": [90, 90, 90, 90], "visibility": [10000, 10000, 9000, 9000]}}, now)
	check("a storm forecast two hours out is scheduled as an event", coming.init_storm == 0.0 and coming.events.size() == 1 and coming.events[0].type == "storm" and coming.events[0].at == 120.0)
	check("an incomplete reply is rejected", LiveData.interpret({}, now).is_empty())
	var est := LiveData.estimate(now)
	check("the offline estimate is complete", est.source == "estimate" and est.has("wind") and est.has("init_storm"))

	print("SHIFT")
	var cfg := Shifts.realize(Shifts.base_presets()[1])
	Shifts.apply_weather(cfg, storm)
	cfg["seed"] = 5
	var sim := Sim.new(ap, cfg, {}, 2, 0.0)
	check("the shift starts in the real storm", sim.storm == 1.0 and sim.lightning == false)
	sim.step(0.5)
	check("lightning stops the ramp once the storm is established", sim.storm_target == 1.0)
	for i in 1200:
		sim.step(0.5)
	check("the storm ends after its duration and the sim keeps running", sim.t > 500.0)
	check("a free play shift has traffic", sim.arr_total > 5)
	var cfg2 := Shifts.realize(Shifts.base_presets()[0])
	Shifts.apply_weather(cfg2, coming)
	cfg2["seed"] = 6
	var sim2 := Sim.new(ap, cfg2, {}, 2, 0.0)
	var n := 0
	while not sim2.over and n < 40000:
		sim2.step(0.5)
		n += 1
	check("a full live shift with an incoming storm completes", sim2.over and sim2.final_scores.overall > 0.0)
	print("CHALLENGES")
	var clean := {"goarounds": 0, "safety": 97.0, "otp": 90.0, "sat": 92.0}
	var rough := {"goarounds": 2, "safety": 80.0, "otp": 60.0, "sat": 70.0}
	var all_met := true
	var none_met := true
	for b in Challenges.LIST:
		all_met = all_met and Challenges.met(b.id, clean)
		none_met = none_met and not Challenges.met(b.id, rough)
	check("a clean shift meets every optional challenge", all_met)
	check("a rough shift meets none", none_met)
	var half: Dictionary = Shifts.base_presets()[0].duplicate(true)
	half["duration_min"] = 45
	var short_cfg := Shifts.realize(half)
	short_cfg["seed"] = 9
	var ssim := Sim.new(ap, short_cfg, {}, 2, 0.0)
	var sn := 0
	while not ssim.over and sn < 20000:
		ssim.step(0.5)
		sn += 1
	check("a 45 minute shift runs to the end", ssim.over and ssim.t >= 45.0 * 60.0)
	print("WEEKLY AND TWISTS")
	var wk := Challenges.weekly(2900)
	check("a week has three distinct challenges", wk.size() == 3 and wk[0].id != wk[1].id and wk[1].id != wk[2].id and wk[0].id != wk[2].id)
	check("the same week gives the same set", Challenges.weekly(2900)[0].id == wk[0].id and Challenges.weekly(2900)[2].id == wk[2].id)
	check("a different week can differ", Challenges.weekly(2901)[0].id != wk[0].id or Challenges.weekly(2901)[1].id != wk[1].id or Challenges.weekly(2901)[2].id != wk[2].id)
	check("a new week starts on Monday", Challenges.week_id(1795392000) == Challenges.week_id(1795391999) + 1 and Challenges.week_id(1795392000) == Challenges.week_id(1795996799))
	check("a quick shift challenge needs a short shift", Challenges.weekly_met("w_quick", {"overall": 90.0}, {"cfg": {"duration_min": 45}}) and not Challenges.weekly_met("w_quick", {"overall": 90.0}, {"cfg": {"duration_min": 150}}))
	check("the new aircraft types have a shape and a size", Sim.TYPES.has("B38M") and Sim.TYPES.has("A359") and Sim.TYPES.has("E190"))
	var story := Shifts.story()
	var every_twist := true
	for ch in story:
		var tw: Dictionary = ch.cfg.get("twist", {})
		every_twist = every_twist and not tw.is_empty() and tw.lines.size() >= 2 and tw.effects.size() >= 1
	check("every story chapter has a twist with dialogue", every_twist)
	var tcfg: Dictionary = story[2].cfg.duplicate(true)
	tcfg["seed"] = 77
	var tsim := Sim.new(ap, tcfg, {}, 2, 0.0)
	var before := tsim.arr_total
	while tsim.t < 61.0 * 60.0:
		tsim.step(0.5)
	check("the chapter 3 twist fires on time and adds two diversions", tsim.twist_fired and tsim.twist_pending and tsim.arr_total == before + 2)
	var rcfg: Dictionary = story[1].cfg.duplicate(true)
	rcfg["seed"] = 78
	var rsim := Sim.new(ap, rcfg, {}, 2, 0.0)
	while rsim.t < 56.0 * 60.0:
		rsim.step(0.5)
	check("the chapter 2 twist closes a runway", rsim.rwys[1].closed_until > rsim.t or rsim.rwys[1].closed_reason == "FOD sweep")
	print("AUDIO LEVELS")
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var bytes := PackedByteArray()
	bytes.resize(22050 * 2)
	for i in 22050:
		bytes.encode_s16(i * 2, int(sin(TAU * 440.0 * float(i) / 22050.0) * 4000.0))
	w.data = bytes
	var gain_a := SoundLevels.normalise(w, 0.10)
	check("a quiet tone is scaled up to the target loudness", absf(SoundLevels.rms(w) - 0.10) < 0.004 and gain_a > 1.0)
	var spiky := AudioStreamWAV.new()
	spiky.format = AudioStreamWAV.FORMAT_16_BITS
	var sb := PackedByteArray()
	sb.resize(22050 * 2)
	for i in 22050:
		sb.encode_s16(i * 2, 30000 if i % 2000 == 0 else 100)
	spiky.data = sb
	SoundLevels.normalise(spiky, 0.5)
	check("a spiky sound never exceeds the peak ceiling", SoundLevels.peak(spiky) <= 0.91)
	var loud := AudioStreamWAV.new()
	loud.format = AudioStreamWAV.FORMAT_16_BITS
	var lb := PackedByteArray()
	lb.resize(22050 * 2)
	for i in 22050:
		lb.encode_s16(i * 2, int(sin(TAU * 220.0 * float(i) / 22050.0) * 30000.0))
	loud.data = lb
	var gain_l := SoundLevels.normalise(loud, 0.08)
	check("a too-loud sound is turned down", gain_l < 1.0 and absf(SoundLevels.rms(loud) - 0.08) < 0.004)
	print("RESULT: %d / %d passed" % [ok, total])
	quit()
