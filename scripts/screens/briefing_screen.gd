extends ScreenBase
## Pre-shift briefing: key facts as tiles, objectives, forecast and conditions.

var meta: Dictionary      # {title, date, goal, goal_safety, cfg, story}
var b_go: GButton
var b_back: GButton


func setup(p_meta: Dictionary) -> void:
	meta = p_meta


func _build() -> void:
	b_go = btn("BEGIN SHIFT  ·  ENTER", "primary", Vector2(290, 54), close.bind(true))
	b_go.font_size = 15
	b_back = btn("BACK  ·  ESC", "ghost", Vector2(150, 54), close.bind(false))
	esc_enabled = true
	esc_result = false
	primary = b_go


func _relayout() -> void:
	b_back.position = Vector2(64, vs.y - 96)
	b_go.position = Vector2(vs.x - 64 - 290, vs.y - 96)


func _forecast() -> Array:
	var out: Array = []
	var cfg: Dictionary = meta.cfg
	var start: float = cfg.get("start_hour", 6.0) * 60.0
	var labels := {"storm": ["rain", "Thunderstorm over the field"], "fog": ["fog", "Dense fog, low visibility"],
		"wind": ["wind", "Wind shift, runway direction change"], "airshow": ["warn", "Aero India restricted airspace"],
		"vip": ["star", "VIP movement"]}
	for e in cfg.get("events", []):
		if labels.has(e.type):
			var m: float = start + float(e.at)
			out.append({"icon": labels[e.type][0], "time": "%02d:%02d" % [int(m / 60.0) % 24, int(m) % 60], "text": labels[e.type][1], "at": e.at})
	out.sort_custom(func(a, b): return a.at < b.at)
	return out


func _visibility(cfg: Dictionary, fog: bool, live_wx: bool) -> String:
	if live_wx:
		var f := float(cfg.get("init_fog", 0.0))
		if f >= 1.0:
			return "FOG NOW  ·  LOW VISIBILITY"
		if f > 0.0:
			return "MIST"
		return "FOG EXPECTED" if fog else "GOOD"
	return "FOG EXPECTED" if fog else "10 KM"


func _tile(r: Rect2, label: String, value: String, col: Color = UIKit.INK) -> void:
	UIKit.panel(self, r, UIKit.ACCENT, UIKit.PANEL, 10.0, false)
	UIKit.tracked(self, label, r.position + Vector2(16, 24), 10, UIKit.INK2, 2.0)
	UIKit.mtext(self, value, r.position + Vector2(16, 54), 22, col)


func _draw() -> void:
	scrim(0.92)
	header("BRIEFING", "%s  ·  %s" % [String(meta.title).to_upper(), meta.date])
	var cfg: Dictionary = meta.cfg
	var upg := Game.upgrade_dict()
	var hr: float = cfg.get("start_hour", 6.0)
	if cfg.get("realtime", false):
		hr = LiveData.ist_seconds() / 3600.0          # the real time right now
	var dur_min: int = cfg.get("duration_min", 150)
	var diff := float(cfg.get("difficulty", 1.0))
	var arrivals := int(round(float(cfg.get("arrivals_per_hr", 14)) * dur_min / 60.0 * diff))
	var east: bool = cfg.get("wind", "E") == "E"
	var live_wx: bool = cfg.has("live_summary")
	var stands := int(cfg.get("stands", 24)) + int(upg.get("stands", 0))
	# metric tiles
	var tw := (vs.x - 128.0 - 4 * 14.0) / 5.0
	var tiles := [["START", "%02d:%02d" % [int(hr), int((hr - int(hr)) * 60.0)]], ["DURATION", "%d MIN" % dur_min], ["STANDS", str(stands)],
		["ARRIVALS", "~%d" % arrivals], ["RUNWAYS", "09L / 09R" if east else "27R / 27L"]]
	for i in tiles.size():
		_tile(Rect2(64.0 + i * (tw + 14.0), 150.0, tw, 72.0), tiles[i][0], tiles[i][1], UIKit.ACCENT if i == 4 else UIKit.INK)
	# Free play: the real weather and the day's crowd, read from the real clock and calendar
	var top := 246.0
	if cfg.has("live_summary"):
		var br := Rect2(64.0, 236.0, vs.x - 128.0, 52.0)
		UIKit.panel(self, br, UIKit.GOOD, UIKit.PANEL, 10.0, false)
		var src: String = "WEATHER NOW" if cfg.get("live_source", "") == "live" else "ESTIMATED (OFFLINE)"
		UIKit.chip(self, src, br.position + Vector2(16, 16), UIKit.GOOD if cfg.get("live_source", "") == "live" else UIKit.AMBER, 10)
		UIKit.text(self, String(cfg.live_summary), br.position + Vector2(190, 32), 14, UIKit.INK, true)
		var crowd: float = float(cfg.get("crowd", 1.0))
		var crowd_txt := "Crowd x%.2f" % crowd
		if String(cfg.get("festival", "")) != "":
			crowd_txt = String(cfg.festival) + "  ·  " + crowd_txt
		UIKit.text(self, crowd_txt, br.position + Vector2(190, 48), 12, UIKit.ACCENT, true)
		top = 304.0
	# two balanced columns
	var col_w := (vs.x - 128.0 - 28.0) * 0.5
	var h := minf(vs.y - top - 124.0, 360.0)
	var left := Rect2(64, top, col_w, h)
	var right := Rect2(64 + col_w + 28.0, top, col_w, h)
	UIKit.panel(self, left, UIKit.ACCENT)
	UIKit.panel(self, right, UIKit.AMBER)
	# ---- objectives
	UIKit.tracked(self, "OBJECTIVES", left.position + Vector2(24, 38), 13, UIKit.INK, 3.0)
	var y := left.position.y + 74.0
	var goals := []
	if meta.has("goal"):
		goals.append(["Finish with an overall rating of %d or higher" % meta.goal, "clock"])
		goals.append(["Keep the safety score above %d" % meta.goal_safety, "check"])
	else:
		goals.append(["Handle every flight on time", "clock"])
		goals.append(["Avoid go-arounds and fuel emergencies", "check"])
	goals.append(["Land arrivals and send departures out before the shift ends", "plane"])
	for g in goals:
		UIKit.icon(self, g[1], Vector2(left.position.x + 38, y - 5), 22, UIKit.ACCENT, 1.7)
		_wrap(g[0], Vector2(left.position.x + 66, y), left.size.x - 92.0, 14, UIKit.INK)
		y += 44.0
	y += 8.0
	UIKit.tracked(self, "OPTIONAL CHALLENGES", Vector2(left.position.x + 24, y), 11, UIKit.INK2, 3.0)
	UIKit.text(self, "+%d credits each" % Challenges.BONUS, Vector2(0, y), 11, UIKit.ACCENT, true, HORIZONTAL_ALIGNMENT_RIGHT, left.size.x - 24.0)
	y += 14.0
	for b in Challenges.LIST:
		UIKit.icon(self, "star", Vector2(left.position.x + 36, y + 12), 14, UIKit.ACCENT, 1.3)
		UIKit.text(self, b.name, Vector2(left.position.x + 56, y + 16), 13, UIKit.INK, true)
		UIKit.text(self, b.desc, Vector2(left.position.x + 220, y + 16), 12, UIKit.INK2)
		y += 24.0
	# ---- forecast
	UIKit.tracked(self, "FORECAST", right.position + Vector2(24, 38), 13, UIKit.INK, 3.0)
	y = right.position.y + 74.0
	var fc := _forecast()
	if fc.is_empty():
		UIKit.text(self, "No major weather expected.", Vector2(right.position.x + 24, y), 14, UIKit.INK2, true)
		y += 34.0
	for f in fc:
		UIKit.icon(self, f.icon, Vector2(right.position.x + 38, y - 5), 22, UIKit.AMBER, 1.7)
		UIKit.mtext(self, f.time, Vector2(right.position.x + 66, y), 14, UIKit.AMBER)
		UIKit.text(self, f.text, Vector2(right.position.x + 128, y), 14, UIKit.INK, true)
		y += 38.0
	y += 4.0
	draw_line(Vector2(right.position.x + 24, y - 12), Vector2(right.end.x - 24, y - 12), UIKit.LINE, 1.0)
	# ---- conditions
	UIKit.tracked(self, "CONDITIONS", Vector2(right.position.x + 24, y + 12), 11, UIKit.INK2, 3.0)
	y += 36.0
	var fog := false
	for e in cfg.get("events", []):
		if e.type == "fog":
			fog = true
	var rows := [["WIND", "EAST  ·  RWY 09" if east else "WEST  ·  RWY 27"], ["VISIBILITY", _visibility(cfg, fog, live_wx)],
		["CREWS", "%d BUS  ·  %d BAG  ·  %d FUEL  ·  %d TUG" % [3 + int(upg.get("bus", 0)), 4 + int(upg.get("bag", 0)), 3 + int(upg.get("fuel", 0)), 3 + int(upg.get("tug", 0))]]]
	for row in rows:
		UIKit.tracked(self, row[0], Vector2(right.position.x + 24, y), 10, UIKit.INK3, 2.0)
		UIKit.mtext(self, row[1], Vector2(right.position.x + 150, y), 13, UIKit.INK)
		y += 26.0
	y += 8.0
	UIKit.icon(self, "warn", Vector2(right.position.x + 38, y + 2), 20, UIKit.INK2, 1.6)
	UIKit.text(self, "Unscheduled disruptions are possible:", Vector2(right.position.x + 66, y + 6), 13, UIKit.INK, true)
	UIKit.text(self, "bird activity, medical emergencies, NH44 traffic, equipment faults.", Vector2(right.position.x + 66, y + 28), 13, UIKit.INK2)
	footer()


func _wrap(text: String, p: Vector2, w: float, fs: int, col: Color) -> void:
	var line := ""
	var y := 0.0
	for word in text.split(" "):
		var t := (line + " " + word).strip_edges()
		if UIKit.text_w(t, fs) > w and line != "":
			UIKit.text(self, line, p + Vector2(0, y), fs, col)
			y += fs + 6.0
			line = word
		else:
			line = t
	if line != "":
		UIKit.text(self, line, p + Vector2(0, y), fs, col)
