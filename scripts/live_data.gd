class_name LiveData
extends RefCounted
## Real time and real weather for free play shifts.
## Weather comes from the free Open-Meteo service for the airport's coordinates (no account needed, only the
## airport's latitude and longitude are sent). If the network is unavailable, a seasonal estimate for Bengaluru is used
## and the briefing says so.

const URL := "https://api.open-meteo.com/v1/forecast?latitude=13.1986&longitude=77.7066&current=temperature_2m,weather_code,wind_speed_10m,wind_direction_10m,precipitation,visibility&hourly=weather_code,wind_direction_10m,visibility&forecast_hours=4&timezone=Asia%2FKolkata"
const DAYS := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


## India Standard Time from the computer's clock, whatever time zone it is set to.
static func ist_now() -> Dictionary:
	var ist := int(Time.get_unix_time_from_system()) + 19800
	var dt := Time.get_datetime_dict_from_unix_time(ist)
	dt["hour_f"] = float(dt.hour) + float(dt.minute) / 60.0
	return dt


## Seconds since midnight, IST, right now.
static func ist_seconds() -> float:
	var now := ist_now()
	return float(now.hour) * 3600.0 + float(now.minute) * 60.0 + float(now.second)


static func date_label(now: Dictionary) -> String:
	return "%s %d %s %d" % [DAYS[int(now.weekday)], int(now.day), MONTHS[int(now.month) - 1], int(now.year)]


## Weather code (WMO) + visibility (metres, -1 if unknown) -> how it plays: storm and fog levels from 0 to 1.
static func classify(code: int, vis: float) -> Dictionary:
	var storm := 0.0
	var fog := 0.0
	var text := "Clear"
	if code in [1, 2]:
		text = "Partly cloudy"
	elif code == 3:
		text = "Overcast"
	elif code in [51, 53, 55, 56, 57]:
		storm = 0.2
		text = "Drizzle"
	elif code in [61, 63, 66, 80, 81]:
		storm = 0.4
		text = "Rain"
	elif code in [65, 67, 82]:
		storm = 0.65
		text = "Heavy rain"
	elif code >= 95:
		storm = 1.0
		text = "Thunderstorm"
	if code in [45, 48] or (vis >= 0.0 and vis < 1000.0):
		fog = 1.0
		text = "Fog"
	elif vis >= 0.0 and vis < 4000.0:
		fog = 0.35
		text = text + ", mist" if storm > 0.0 else "Mist"
	return {"storm": storm, "fog": fog, "text": text}


static func _wind_runway(deg: float) -> String:
	# wind from the east half lands on runway 09, from the west half on 27
	return "E" if sin(deg_to_rad(deg)) >= 0.0 else "W"


## Turns the Open-Meteo reply into the settings a shift needs. `now` is ist_now().
static func interpret(json: Dictionary, now: Dictionary) -> Dictionary:
	var cur: Dictionary = json.get("current", {})
	if cur.is_empty():
		return {}
	var vis := float(cur.get("visibility", -1.0))
	var c := classify(int(cur.get("weather_code", 0)), vis)
	var deg := float(cur.get("wind_direction_10m", 90.0))
	var out := {
		"source": "live", "temp": float(cur.get("temperature_2m", 25.0)), "desc": c.text,
		"wind_kmh": float(cur.get("wind_speed_10m", 0.0)), "wind_deg": deg, "wind": _wind_runway(deg),
		"vis_km": vis / 1000.0 if vis >= 0.0 else -1.0,
		"init_storm": c.storm, "init_fog": c.fog, "init_dur_min": 0, "events": [],
	}
	# the next hours: weather that is coming, and how long today's weather lasts
	var hourly: Dictionary = json.get("hourly", {})
	var codes: Array = hourly.get("weather_code", [])
	var vises: Array = hourly.get("visibility", [])
	var winds: Array = hourly.get("wind_direction_10m", [])
	var times: Array = hourly.get("time", [])
	var now_ts := Time.get_unix_time_from_datetime_dict(now)
	var storm_hours := 0
	var fog_hours := 0
	var warned_storm := false
	var warned_fog := false
	var wind_changed := false
	var n_future := 0
	for i in codes.size():
		if i >= times.size():
			break
		# match each forecast hour to the clock by its own timestamp (the list can start before the current hour)
		var stamp := String(times[i])
		if stamp.length() == 16:
			stamp += ":00"             # the service sends "2026-11-26T16:00"; Godot wants seconds too
		var at_min := (Time.get_unix_time_from_datetime_string(stamp) - now_ts) / 60.0
		if at_min <= 5.0:
			continue
		n_future += 1
		var h := classify(int(codes[i]), float(vises[i]) if i < vises.size() and vises[i] != null else -1.0)
		if c.storm > 0.0 and h.storm > 0.0 and storm_hours == n_future - 1:
			storm_hours = n_future
		if c.fog > 0.0 and h.fog > 0.0 and fog_hours == n_future - 1:
			fog_hours = n_future
		if h.storm >= 0.65 and c.storm < 0.65 and not warned_storm:
			warned_storm = true
			out.events.append({"type": "storm", "at": at_min, "dur": 40, "level": h.storm})
		if h.fog >= 1.0 and c.fog < 1.0 and not warned_fog:
			warned_fog = true
			out.events.append({"type": "fog", "at": at_min, "dur": 50})
		if i < winds.size() and winds[i] != null and not wind_changed and _wind_runway(float(winds[i])) != out.wind:
			wind_changed = true
			out.events.append({"type": "wind", "at": at_min, "dur": 1})
	if c.storm > 0.0:
		out.init_dur_min = clampi(maxi(storm_hours, 1) * 45, 25, 150)
	elif c.fog > 0.0:
		out.init_dur_min = clampi(maxi(fog_hours, 1) * 50, 30, 150)
	return out


## Used when the network is unavailable: a plausible Bengaluru day for the date and hour, fixed for that day.
static func estimate(now: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(now.year) * 10000 + int(now.month) * 100 + int(now.day)
	var m := int(now.month)
	var h := float(now.hour_f)
	var monsoon := m >= 6 and m <= 9
	var storm := 0.0
	var fog := 0.0
	var desc := "Clear"
	var roll := rng.randf()
	var window_start := rng.randf_range(14.0, 18.0)
	if monsoon and h >= window_start and h < window_start + 3.0 and roll < 0.5:
		storm = 1.0 if roll < 0.2 else 0.5
		desc = "Thunderstorm" if storm >= 1.0 else "Rain"
	elif (m == 10 or m == 11) and h >= 16.0 and h < 20.0 and roll < 0.3:
		storm = 0.4
		desc = "Rain"
	elif (m == 12 or m == 1) and h >= 4.0 and h < 9.0 and roll < 0.35:
		fog = 1.0
		desc = "Fog"
	elif roll > 0.7:
		desc = "Partly cloudy"
	var base: float = [21.0, 23.0, 26.0, 28.0, 28.0, 25.0, 24.0, 24.0, 24.0, 24.0, 22.0, 21.0][m - 1]
	var temp: float = base + 4.0 * sin((h - 9.0) / 24.0 * TAU) - (3.0 if storm > 0.0 else 0.0)
	return {
		"source": "estimate", "temp": temp, "desc": desc, "wind_kmh": 12.0, "wind_deg": 250.0 if monsoon else 90.0,
		"wind": "W" if monsoon else "E", "vis_km": 0.4 if fog > 0.0 else 10.0,
		"init_storm": storm, "init_fog": fog, "init_dur_min": 60 if (storm > 0.0 or fog > 0.0) else 0, "events": [],
	}


## One line for the briefing and the shift-start alert.
static func summary(w: Dictionary) -> String:
	var s := "%s, %d C" % [w.desc, int(round(float(w.temp)))]
	s += ", wind %d km/h from %s" % [int(round(float(w.wind_kmh))), "the east" if w.wind == "E" else "the west"]
	if float(w.vis_km) >= 0.0 and float(w.vis_km) < 10.0:
		s += ", visibility %.1f km" % float(w.vis_km)
	return s
