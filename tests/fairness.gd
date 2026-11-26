extends SceneTree
## Plays each chapter as different kinds of player to check the game is fair: a careful player should pass,
## a careless one should do clearly worse, and nothing should be impossible or free.

func _run(ap: Airport, ch: Dictionary, auto_level: int, react: float, one_runway: bool) -> Dictionary:
	var cfg: Dictionary = ch.cfg.duplicate(true)
	cfg["seed"] = 1000 + int(ch.id) * 37
	var sim := Sim.new(ap, cfg, {}, auto_level, react)
	if one_runway:
		# a player who only ever uses runway 1: close the second one for the whole shift
		sim.rwys[1].closed_until = 1e9
		sim.rwys[1].closed_reason = "TEST"
	var n := 0
	while not sim.over and n < 40000:
		sim.step(0.5)
		n += 1
	var s: Dictionary = sim.final_scores
	var stuck := 0
	for f in sim.flights:
		if f.state in [Sim.S.TAXI_IN, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT]:
			stuck += 1
	s["stuck"] = stuck
	return s

func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	print("%-3s %-15s | %-14s | %-14s | %-14s | %-14s" % ["Ch", "goal", "idle (no input)", "slow 90s", "careful 20s", "one runway"])
	for ch in Shifts.story():
		var idle := _run(ap, ch, 0, 0.0, false)
		var slow := _run(ap, ch, 2, 90.0, false)
		var good := _run(ap, ch, 2, 20.0, false)
		var one := _run(ap, ch, 2, 20.0, true)
		var fmt := func(s: Dictionary) -> String:
			return "%3.0f/%3.0f %s %s" % [s.overall, s.safety, s.grade, "ok" if (s.overall >= ch.goal and s.safety >= ch.goal_safety) else "--"]
		print("%-3d %-15s | %-14s | %-14s | %-14s | %-14s  stuck:%d" % [ch.id, "%d/%d" % [ch.goal, ch.goal_safety], fmt.call(idle), fmt.call(slow), fmt.call(good), fmt.call(one), good.stuck])
	quit()
