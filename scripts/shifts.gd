class_name Shifts
extends RefCounted
## Shift definitions: free-play presets and the story campaign.

const CHARS := {
	"meera": {"name": "Meera Rao", "role": "Duty Manager, AOCC", "color": Color("3fd9ff")},
	"arjun": {"name": "Capt. Arjun Menon", "role": "Tower Supervisor", "color": Color("ffb938")},
	"ravi": {"name": "Ravi Kumar", "role": "Ramp Chief", "color": Color("3ef2a0")},
	"kavya": {"name": "Dr. Kavya Shetty", "role": "Airport Director", "color": Color("b48cff")},
	"you": {"name": "You", "role": "Duty Manager", "color": Color("e8eefc")},
}


## Free play shifts. They are shift *types* (traffic level, special events, difficulty); the time of day, the weather,
## the wind and the crowd always come from the real world, see `realize`. Only story chapters are scripted.
static func base_presets() -> Array:
	var fest := BLRCalendar.upcoming(LiveData.ist_now())
	var fest_desc := "Festival crowds, wherever the calendar says the rush is."
	if fest.name != "":
		var when: String = "today" if int(fest.days) <= 0 else "in %d days" % int(fest.days)
		fest_desc = "%s crowds, %s. Heavy traffic and everything at once." % [fest.name, when]
	return [
		{"id": "steady", "name": "Steady Flow", "tag": "Easy", "desc": "A calm shift with a steady flow of flights. A gentle start.",
			"duration_min": 150, "intensity": 0.9, "parked": 6, "stands": 22,
			"events": [{"type": "birds", "at": 55, "dur": 4}, {"type": "nh44", "at": 85, "dur": 35}]},
		{"id": "peak", "name": "Peak Hours", "tag": "Medium", "desc": "Heavy traffic and a medical emergency. Departures stack up.",
			"duration_min": 150, "intensity": 1.2, "parked": 8, "stands": 24,
			"events": [{"type": "nh44", "at": 30, "dur": 40}, {"type": "emergency", "at": 80}, {"type": "birds", "at": 115, "dur": 4}]},
		{"id": "intl", "name": "International Wave", "tag": "Medium", "desc": "Wide-bodies and long-haul arrivals. Turnarounds take longer.",
			"duration_min": 150, "intensity": 1.0, "parked": 6, "stands": 24, "intl_bias": 1.5,
			"events": [{"type": "fuel", "at": 60, "dur": 25}, {"type": "emergency", "at": 110}]},
		{"id": "vip", "name": "VIP Visit", "tag": "Hard", "desc": "Restricted airspace and VIP movements pile up.",
			"duration_min": 160, "intensity": 1.0, "parked": 8, "stands": 26, "intl_bias": 1.0,
			"events": [{"type": "airshow", "at": 25, "dur": 28}, {"type": "vip", "at": 75, "dur": 12}, {"type": "vip", "at": 120, "dur": 12}]},
		{"id": "faults", "name": "Equipment Faults", "tag": "Hard", "desc": "A fuel truck breaks down, boarding crawls and a flight declares an emergency.",
			"duration_min": 150, "intensity": 1.05, "parked": 8, "stands": 24,
			"events": [{"type": "fuel", "at": 20, "dur": 40}, {"type": "nh44", "at": 45, "dur": 45}, {"type": "emergency", "at": 95}, {"type": "birds", "at": 125, "dur": 4}]},
		{"id": "festival", "name": "Festival Rush", "tag": "Extreme", "desc": fest_desc,
			"duration_min": 170, "intensity": 1.3, "parked": 10, "stands": 26, "difficulty": 1.1, "rand_events": true,
			"events": [{"type": "nh44", "at": 20, "dur": 45}]},
		{"id": "birds", "name": "Bird Activity", "tag": "Medium", "desc": "Birds keep closing runways. Use both and keep the patrol busy.",
			"duration_min": 150, "intensity": 1.0, "parked": 7, "stands": 24,
			"events": [{"type": "birds", "at": 25, "dur": 5}, {"type": "birds", "at": 70, "dur": 5}, {"type": "birds", "at": 115, "dur": 5}, {"type": "nh44", "at": 50, "dur": 30}]},
		{"id": "open", "name": "Open Shift", "tag": "Random", "desc": "Anything can happen. Random disruptions all shift.",
			"duration_min": 150, "intensity": 1.0, "parked": 7, "stands": 24, "rand_events": true, "events": []},
	]


## Turns a shift type into a shift for this moment: the real IST time, the day's crowd (festivals, weekends, holidays),
## the real demand curve for that hour. The weather is added afterwards with `apply_weather`.
static func realize(p: Dictionary) -> Dictionary:
	var now := LiveData.ist_now()
	var cfg: Dictionary = p.duplicate(true)
	var start := float(now.hour_f) + float(now.second) / 3600.0
	var dur := int(cfg.duration_min)
	var info := BLRCalendar.day_info(now)
	var crowd: float = info.crowd
	var night: bool = start >= 21.0 or start < 5.0
	cfg["realtime"] = true
	cfg["start_hour"] = start
	cfg["wind"] = "E"
	cfg["arrivals_per_hr"] = snappedf(clampf(BLRCalendar.arrivals_per_hr(start, dur, crowd) * float(cfg.get("intensity", 1.0)), 5.0, 26.0), 0.1)
	cfg["banks"] = BLRCalendar.banks(start, dur)
	cfg["parked"] = int(cfg.get("parked", 7)) + int(round((crowd - 1.0) * 14.0))
	cfg["intl_bias"] = float(cfg.get("intl_bias", 0.0)) + (1.0 if night else 0.0) + (0.5 if float(info.extra) >= 0.2 else 0.0)
	cfg["crowd"] = crowd
	cfg["festival"] = info.label
	cfg["date_label"] = LiveData.date_label(now)
	var events: Array = cfg.get("events", []).duplicate(true)
	var kinds: Array = []
	for e in events:
		kinds.append(e.type)
	if float(info.extra) >= 0.15 and not kinds.has("nh44"):
		events.append({"type": "nh44", "at": 20, "dur": 45})
	if info.aero and not kinds.has("airshow"):
		events.append({"type": "airshow", "at": 25, "dur": 28})
		events.append({"type": "vip", "at": 90, "dur": 12})
	cfg["events"] = events
	# the weather is real, so random disruptions are operational only
	cfg["rand_pool"] = ["birds", "birds", "nh44", "fuel", "emergency", "vip"]
	return cfg


static func presets() -> Array:
	var out: Array = []
	for p in base_presets():
		out.append(realize(p))
	return out


## Puts the real weather (from LiveData) into a shift config.
static func apply_weather(cfg: Dictionary, w: Dictionary) -> void:
	cfg["wind"] = w.wind
	cfg["init_storm"] = w.init_storm
	cfg["init_fog"] = w.init_fog
	cfg["init_dur_min"] = w.init_dur_min
	var ev: Array = cfg.get("events", []).duplicate()
	ev.append_array(w.events)
	cfg["events"] = ev
	cfg["live_temp"] = w.temp
	cfg["live_desc"] = w.desc
	cfg["live_source"] = w.source
	cfg["live_summary"] = LiveData.summary(w)


static func story() -> Array:
	return [
		{"id": 1, "title": "First Light", "date": "Monday, 06:00", "goal": 55, "goal_safety": 60,
			"blurb": "Your first shift in the AOCC. Learn the board.",
			"cfg": {"start_hour": 6.0, "duration_min": 120, "arrivals_per_hr": 11, "parked": 5, "stands": 20, "difficulty": 1.0, "wind": "E", "first_min": 9,
				"twist": {"at": 30, "title": "A Second Chance", "effects": [{"kind": "tokens", "n": 1}], "lines": [
						["meera", "Quiet so far. I asked the Priority Desk to give you an extra expedite token, {name}."],
						["arjun", "Use it on a flight that has waited too long. Hold time is the thing that costs you."]]},
					"banks": [[40, 20]], "events": [{"type": "birds", "at": 60, "dur": 4}]},
			"intro": [
				["meera", "Welcome to the Airport Operations Control Centre, {name}. I'm Meera, your shift lead. Kempegowda handles hundreds of movements a day, and from today the ground picture is yours."],
				["arjun", "Tower here. Two parallel runways, 09L and 09R this morning. Every arrival needs a runway and a stand. Click a flight on the board and give it both."],
				["ravi", "And when they park, my crews take over. Buses, fuel and baggage are limited. Park contact stands first, they need no buses."],
				["meera", "Don't let the queue build. Aircraft in the hold are burning fuel. Good luck."]],
			"win": [["meera", "Clean first shift, {name}. The board is calm and the crews are smiling."], ["arjun", "Not bad for a rookie. Don't get comfortable."], ["meera", "And that extra token was a thank you for the calm start."]],
			"lose": [["meera", "Rough start. Review the numbers and try again. Everyone has a bad first morning."]]},
		{"id": 2, "title": "Evening Bank", "date": "Friday, 18:00", "goal": 64, "goal_safety": 75,
			"blurb": "Peak departures and a medical emergency.",
			"cfg": {"start_hour": 18.0, "duration_min": 140, "arrivals_per_hr": 15, "parked": 7, "stands": 22, "difficulty": 1.0, "wind": "E",
				"twist": {"at": 55, "title": "FOD on the Runway", "effects": [{"kind": "close_runway", "rwy": 1, "min": 4, "reason": "FOD sweep"}], "lines": [
						["arjun", "FOD on the second runway: a tyre fragment. The sweep crew is out, four minutes."],
						["meera", "Use the other runway and keep the departures moving, {name}."]]},
					"banks": [[45, 25], [105, 25]], "events": [{"type": "nh44", "at": 30, "dur": 40}, {"type": "emergency", "at": 85}]},
			"intro": [
				["meera", "Friday evening. Half of Bengaluru seems to be flying out. Expect the departure bank to hit hard."],
				["ravi", "NH44 is jammed near Hebbal. Passengers will arrive late and boarding will crawl. Keep stands moving."],
				["arjun", "If someone calls MAYDAY, drop everything and give them a runway. Seconds matter."]],
			"win": [["arjun", "That medical flight got down in time. The crew sent their thanks."], ["meera", "Good call on the sequencing. Keep it up."], ["arjun", "The FOD sweep crew said you kept the other runway sharp."]],
			"lose": [["meera", "We missed too many slots tonight. Rethink how you share the runways."], ["arjun", "When one runway closes, the other has to carry everything. Plan for it."]]},
		{"id": 3, "title": "Monsoon Night", "date": "Thursday, 17:30", "goal": 68, "goal_safety": 72,
			"blurb": "A thunderstorm closes the ramp.",
			"cfg": {"start_hour": 17.5, "duration_min": 150, "arrivals_per_hr": 14, "parked": 7, "stands": 22, "difficulty": 1.0, "wind": "W",
				"twist": {"at": 60, "title": "Chennai Diversions", "effects": [{"kind": "diversions", "n": 2}], "lines": [
						["arjun", "Chennai has shut for the storm. Two diversions are inbound with low fuel."],
						["meera", "They cannot wait in the hold. Clear them first, {name}."]]},
					"banks": [[40, 25], [110, 25]], "events": [{"type": "storm", "at": 45, "dur": 35}, {"type": "birds", "at": 115, "dur": 4}]},
			"intro": [
				["arjun", "Cumulonimbus building to the north. Radar shows it reaching the field in under an hour."],
				["ravi", "When lightning is within range, the ramp shuts. No fuelling, no loading. Everyone waits."],
				["meera", "Get as many aircraft out as you can before it hits, and keep the hold calm afterwards."]],
			"win": [["ravi", "The crews stayed dry and the backlog cleared faster than I expected."], ["kavya", "I've been watching the board from upstairs. Impressive."], ["arjun", "Both Chennai diversions are on the ground and refuelling."]],
			"lose": [["kavya", "The storm exposed our weak points. We need a stronger response next time."], ["arjun", "The diversions should always go first."]]},
		{"id": 4, "title": "Aero India", "date": "Tuesday, 07:00", "goal": 68, "goal_safety": 68,
			"blurb": "Restricted airspace and VIP movements.",
			"cfg": {"start_hour": 7.0, "duration_min": 150, "arrivals_per_hr": 14, "parked": 8, "stands": 24, "difficulty": 1.0, "wind": "E", "intl_bias": 1.0,
				"twist": {"at": 45, "title": "The Minister Is Early", "effects": [{"kind": "vip", "n": 1}], "lines": [
						["kavya", "The minister's flight has been brought forward. It lands in minutes."],
						["arjun", "Runways clear when it is on final. Nothing else moves."]]},
					"banks": [[50, 25], [110, 25]], "events": [{"type": "airshow", "at": 25, "dur": 26}, {"type": "vip", "at": 75, "dur": 12}, {"type": "vip", "at": 115, "dur": 12}]},
			"intro": [
				["kavya", "It's Aero India week. Airspace over the field will be restricted for the flying display. Arrivals must hold."],
				["arjun", "VIP flights will land with a full runway sweep. While they are on final, nothing else moves."],
				["meera", "Time your departures around them, and clear the queue the moment the airspace reopens."]],
			"win": [["kavya", "The delegations were delighted. Well done."], ["arjun", "Smooth VIP handling. The security team noticed."], ["kavya", "Even with the minister arriving early. Remarkable."]],
			"lose": [["kavya", "That did not reflect well on us. Let's review the plan together."]]},
		{"id": 5, "title": "Winter Fog", "date": "Wednesday, 05:30", "goal": 78, "goal_safety": 80,
			"blurb": "Low visibility and a fuel truck breakdown.",
			"cfg": {"start_hour": 5.5, "duration_min": 150, "arrivals_per_hr": 16, "parked": 8, "stands": 24, "difficulty": 1.1, "wind": "E",
				"twist": {"at": 70, "title": "Localiser Fault", "effects": [{"kind": "close_runway", "rwy": 0, "min": 6, "reason": "ILS fault"}], "lines": [
						["arjun", "The localiser on the first runway just dropped out in this fog. Second runway only, six minutes."],
						["meera", "Slow down. Spacing is your friend today."]]},
					"banks": [[40, 25], [100, 25]], "events": [{"type": "fog", "at": 10, "dur": 70}, {"type": "fuel", "at": 35, "dur": 30}, {"type": "emergency", "at": 95}]},
			"intro": [
				["arjun", "Visibility is down to a few hundred metres. We're on low visibility procedures: wider spacing and slow taxi."],
				["ravi", "One of my fuel bowsers broke down. We're short. Plan stand time carefully."],
				["meera", "Safety first. Don't push the runways."]],
			"win": [["arjun", "Not a single close call in that soup. Fine work."], ["meera", "You flew the whole fault on one runway and nobody noticed."]],
			"lose": [["meera", "Fog is unforgiving. Slow down, and use the spacing."]]},
		{"id": 6, "title": "Festival Rush", "date": "Saturday, 15:30", "goal": 82, "goal_safety": 85,
			"blurb": "Dasara crowds fill every stand.",
			"cfg": {"start_hour": 15.5, "duration_min": 160, "arrivals_per_hr": 19, "parked": 10, "stands": 22, "difficulty": 1.15, "wind": "W", "rand_events": true,
				"twist": {"at": 50, "title": "Charter Surge", "effects": [{"kind": "charters", "n": 3}], "lines": [
						["ravi", "Three festival charters just filed, all wide-bodies. Every stand is about to matter."],
						["kavya", "Whatever you do, do not let the hold fill up."]]},
					"banks": [[40, 25], [100, 25], [145, 15]], "events": [{"type": "nh44", "at": 20, "dur": 45}, {"type": "birds", "at": 70, "dur": 4}]},
			"intro": [
				["kavya", "Festival weekend. Record passenger numbers are expected. The terminal board is going to be red."],
				["ravi", "Every bus and tractor is out. I need you to keep my crews busy but never starved."],
				["meera", "Expect surprises. The weather office can't promise anything today."]],
			"win": [["kavya", "A record day, and we handled it. The board will hear about this."], ["ravi", "Those three charters pushed back on time. My crews are still talking about it."]],
			"lose": [["meera", "The festival crowd was a lot. We'll prepare better."]]},
		{"id": 7, "title": "The Long Night", "date": "Sunday, 20:00", "goal": 72, "goal_safety": 70,
			"blurb": "Everything goes wrong at once.",
			"cfg": {"start_hour": 20.0, "duration_min": 180, "arrivals_per_hr": 15, "parked": 9, "stands": 26, "difficulty": 1.15, "wind": "W", "intl_bias": 0.6,
				"twist": {"at": 110, "title": "Lights Out", "effects": [{"kind": "close_runway", "rwy": 0, "min": 5, "reason": "airfield lighting fault"}, {"kind": "diversions", "n": 1}], "lines": [
						["arjun", "Airfield lighting fault on the first runway, and a low-fuel diversion is inbound."],
						["kavya", "{name}, this is the moment the chair is for."],
						["meera", "Breathe. One decision at a time."]]},
					"banks": [[50, 25], [110, 25], [160, 15]], "events": [{"type": "storm", "at": 30, "dur": 30}, {"type": "fuel", "at": 75, "dur": 25}, {"type": "emergency", "at": 95}, {"type": "vip", "at": 120, "dur": 12}, {"type": "wind", "at": 142, "dur": 1}, {"type": "birds", "at": 162, "dur": 4}]},
			"intro": [
				["kavya", "Tonight is the final test. Every system, every crew, every runway."],
				["arjun", "Storm, a medical flight, a VIP and a wind shift. In that order, if the forecast holds."],
				["meera", "You've earned this chair. Show them what you can do."]],
			"win": [["kavya", "{name}, welcome to the team. Bengaluru is lucky to have you."], ["meera", "I knew you'd do it."]],
			"lose": [["meera", "A brutal night. Come back stronger, and the chair is yours."], ["arjun", "When the lights failed, that was the test. Learn from it."]]},
	]
