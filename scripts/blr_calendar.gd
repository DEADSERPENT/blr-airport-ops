class_name BLRCalendar
extends RefCounted
## Festival, holiday and time-of-day demand for Bengaluru. Everything is computed from the real date and clock,
## so the crowd in a free play shift follows the real calendar with nothing to configure.
##
## Fixed-date holidays are rules. Lunar festivals move every year, so their dates are tabled (accurate to about a day).
## Outside the table the festival crowd simply does not apply and the normal weekday pattern is used.

## year, month, day of the main festival day
const LUNAR := {
	"Ugadi": [[2025, 3, 30], [2026, 3, 19], [2027, 4, 7], [2028, 3, 28], [2029, 4, 16], [2030, 4, 5]],
	"Holi": [[2025, 3, 14], [2026, 3, 4], [2027, 3, 22], [2028, 3, 11], [2029, 3, 1], [2030, 3, 20]],
	"Eid": [[2025, 3, 31], [2026, 3, 20], [2027, 3, 10], [2028, 2, 27], [2029, 2, 14], [2030, 2, 4]],
	"Ganesh Chaturthi": [[2025, 8, 27], [2026, 9, 14], [2027, 9, 4], [2028, 8, 23], [2029, 9, 11], [2030, 9, 1]],
	"Onam": [[2025, 9, 5], [2026, 8, 26], [2027, 9, 12], [2028, 9, 1], [2029, 8, 22], [2030, 9, 9]],
	"Dasara": [[2025, 10, 2], [2026, 10, 20], [2027, 10, 9], [2028, 9, 28], [2029, 10, 17], [2030, 10, 7]],
	"Diwali": [[2025, 10, 20], [2026, 11, 8], [2027, 10, 29], [2028, 10, 17], [2029, 11, 5], [2030, 10, 26]],
}
## how many extra passengers a festival adds at its peak (0.3 = 30% more flights)
const LUNAR_PEAK := {"Ugadi": 0.22, "Holi": 0.18, "Eid": 0.20, "Ganesh Chaturthi": 0.22, "Onam": 0.18, "Dasara": 0.34, "Diwali": 0.38}
## month, day, name, peak
const FIXED := [
	[1, 1, "New Year", 0.18], [1, 14, "Sankranti and Pongal", 0.20], [1, 26, "Republic Day", 0.15],
	[8, 15, "Independence Day", 0.20], [10, 2, "Gandhi Jayanti", 0.10], [11, 1, "Kannada Rajyotsava", 0.12],
	[12, 25, "Christmas", 0.25], [12, 31, "New Year's Eve", 0.28],
]
## how strongly the crowd shows up on each day around a festival (days relative to the festival day)
const WINDOW := {-3: 0.35, -2: 0.60, -1: 1.0, 0: 0.85, 1: 0.80, 2: 0.50}
## relative arrivals by hour of day at BLR: night lull, morning bank, midday, evening peak
const HOURLY := [0.35, 0.30, 0.30, 0.32, 0.50, 0.95, 1.25, 1.30, 1.20, 1.00, 0.95, 0.95, 1.00, 0.95, 0.90, 0.95, 1.10, 1.25, 1.35, 1.30, 1.15, 0.90, 0.65, 0.45]
const PEAKS_H := [7.5, 13.0, 19.0, 22.5]
const BASE_RATE := 13.0          # arrivals per hour at a demand of 1.0


static func _day_number(y: int, m: int, d: int) -> int:
	return floori(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 12, "minute": 0, "second": 0}) / 86400.0)


## Every festival date near a given year (fixed ones for the year before and after too, so New Year wraps correctly).
static func _festivals(year: int) -> Array:
	var out: Array = []
	for y in [year - 1, year, year + 1]:
		for f in FIXED:
			out.append({"name": f[2], "peak": f[3], "dn": _day_number(y, f[0], f[1])})
	for nm in LUNAR:
		for dt in LUNAR[nm]:
			out.append({"name": nm, "peak": LUNAR_PEAK[nm], "dn": _day_number(dt[0], dt[1], dt[2])})
	return out


## Demand for a given moment. `now` is the dictionary from LiveData.ist_now().
## Returns {crowd, name, label, extra, season, aero}.
static func day_info(now: Dictionary) -> Dictionary:
	var today := _day_number(int(now.year), int(now.month), int(now.day))
	var best := {"name": "", "extra": 0.0, "delta": 0}
	for f in _festivals(int(now.year)):
		var delta: int = today - int(f.dn)
		if WINDOW.has(delta):
			var extra: float = float(f.peak) * float(WINDOW[delta])
			if extra > float(best.extra):
				best = {"name": f.name, "extra": extra, "delta": delta}
	var label := ""
	if best.name != "":
		var dl: int = best.delta
		if dl < -1:
			label = "%s is %d days away: early travellers" % [best.name, -dl]
		elif dl == -1:
			label = "Eve of %s: the big travel day" % best.name
		elif dl == 0:
			label = "%s today" % best.name
		else:
			label = "After %s: people heading back" % best.name
	var season := 0.0
	var m := int(now.month)
	var d := int(now.day)
	if (m == 12 and d >= 20) or (m == 1 and d <= 2):
		season = 0.12
		if label == "":
			label = "Year-end holiday season"
	elif (m == 4 and d >= 10) or m == 5:
		season = 0.08
		if label == "":
			label = "Summer holidays"
	# weekly pattern: Monday morning business flights, Friday and Sunday evening leisure and return trips
	var wd := int(now.weekday)       # 0 Sunday ... 6 Saturday
	var hour := float(now.hour_f)
	var week := 0.0
	if wd == 1 and hour < 11.0:
		week = 0.08
	elif wd == 5 and hour >= 15.0:
		week = 0.08
	elif wd == 0 and hour >= 14.0:
		week = 0.10
	elif wd == 6:
		week = 0.05
	# Aero India is held at Yelahanka in February of odd years
	var aero: bool = int(now.year) % 2 == 1 and m == 2 and d >= 10 and d <= 14
	var crowd := clampf(1.0 + float(best.extra) + season + week, 0.8, 1.6)
	return {"crowd": crowd, "name": best.name, "label": label, "extra": best.extra, "season": season, "week": week, "aero": aero}


## The next big festival within `days_ahead`, for scenario text such as "Festival Rush: Diwali". Empty name if none.
static func upcoming(now: Dictionary, days_ahead: int = 75) -> Dictionary:
	var today := _day_number(int(now.year), int(now.month), int(now.day))
	var best := {"name": "", "days": 9999, "peak": 0.0}
	for f in _festivals(int(now.year)):
		var delta: int = int(f.dn) - today
		if delta >= -2 and delta <= days_ahead and float(f.peak) >= 0.18 and delta < int(best.days):
			best = {"name": f.name, "days": delta, "peak": f.peak}
	return best


static func density(h: float) -> float:
	var hh := fposmod(h, 24.0)
	var i := int(hh)
	return lerpf(HOURLY[i], HOURLY[(i + 1) % 24], hh - float(i))


## Arrivals per hour for a window starting at `start_h` lasting `dur_min`, scaled by crowd.
static func arrivals_per_hr(start_h: float, dur_min: int, crowd: float) -> float:
	var sum := 0.0
	var n := 0
	var t := 0.0
	while t < float(dur_min):
		sum += density(start_h + t / 60.0)
		n += 1
		t += 10.0
	return clampf(BASE_RATE * (sum / maxf(float(n), 1.0)) * crowd, 5.0, 24.0)


## Traffic banks: the real peaks of the day that fall inside the window, as [minute from start, spread].
static func banks(start_h: float, dur_min: int) -> Array:
	var out: Array = []
	for p in PEAKS_H:
		for shift in [0.0, 24.0]:
			var minute: float = (float(p) + shift - start_h) * 60.0
			if minute >= 20.0 and minute <= float(dur_min) - 10.0:
				out.append([minute, 22.0])
	if out.is_empty():
		out.append([float(dur_min) * 0.45, 28.0])
	return out
