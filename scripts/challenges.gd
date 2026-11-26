class_name Challenges
extends RefCounted
## Optional challenges on every shift. Each one met pays a flat bonus on top of the shift reward.

const BONUS := 10
const LIST := [
	{"id": "smooth", "name": "Smooth Operator", "desc": "No go-arounds"},
	{"id": "safe", "name": "Safety First", "desc": "Safety 95 or higher"},
	{"id": "ontime", "name": "Right on Time", "desc": "On-time 85% or higher"},
	{"id": "happy", "name": "Happy Passengers", "desc": "Satisfaction 90 or higher"},
]


static func met(id: String, scores: Dictionary) -> bool:
	match id:
		"smooth": return int(scores.get("goarounds", 0)) == 0
		"safe": return float(scores.get("safety", 0.0)) >= 95.0
		"ontime": return float(scores.get("otp", 0.0)) >= 85.0
		"happy": return float(scores.get("sat", 0.0)) >= 90.0
	return false


## Weekly challenges: three from this pool, the same three for everyone in a given week. Each pays once per week.
const WEEKLY_REWARD := 40
const WEEKLY_POOL := [
	{"id": "w_arr", "name": "Busy Week", "desc": "Handle 25 or more arrivals in one shift"},
	{"id": "w_hold", "name": "No Waiting", "desc": "Keep total hold time under 10 minutes"},
	{"id": "w_manual", "name": "Hands On", "desc": "Score 80 or more with no Auto-Dispatch"},
	{"id": "w_safe", "name": "Spotless Record", "desc": "Finish with safety 98 or higher"},
	{"id": "w_ontime", "name": "Clockwork", "desc": "On-time 90% or higher"},
	{"id": "w_hard", "name": "Under Pressure", "desc": "Score 70 or more on a Hard or Extreme shift"},
	{"id": "w_quick", "name": "Short and Sharp", "desc": "Score 80 or more on a Quick (45 minute) shift"},
]


## Monday-based week number from a Unix time (already shifted to local time if you want local weeks).
static func week_id(unix_time: int) -> int:
	return int(floor((float(unix_time) / 86400.0 + 3.0) / 7.0))


static func weekly(week: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = week * 7919 + 13
	var pool: Array = WEEKLY_POOL.duplicate()
	var out: Array = []
	for i in 3:
		var k := rng.randi() % pool.size()
		out.append(pool[k])
		pool.remove_at(k)
	return out


static func weekly_met(id: String, scores: Dictionary, meta: Dictionary) -> bool:
	var overall := float(scores.get("overall", 0.0))
	match id:
		"w_arr": return int(scores.get("arr", 0)) >= 25
		"w_hold": return float(scores.get("hold_min", 999.0)) < 10.0
		"w_manual": return int(meta.get("assist", 0)) == 0 and overall >= 80.0
		"w_safe": return float(scores.get("safety", 0.0)) >= 98.0
		"w_ontime": return float(scores.get("otp", 0.0)) >= 90.0
		"w_hard": return String(meta.get("tag", "")) in ["Hard", "Extreme"] and overall >= 70.0
		"w_quick": return int(meta.get("cfg", {}).get("duration_min", 999)) <= 45 and overall >= 80.0
	return false
