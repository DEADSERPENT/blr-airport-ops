extends SceneTree
## Plays every story chapter with Auto-Dispatch at several reaction delays and compares to the goals.

func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	for ch in Shifts.story():
		var line := "Ch%d %-14s goal %d/safety %d |" % [ch.id, ch.title, ch.goal, ch.goal_safety]
		for react in [0.0, 25.0, 60.0]:
			var cfg: Dictionary = ch.cfg.duplicate(true)
			cfg["seed"] = 1000 + int(ch.id) * 37
			var sim := Sim.new(ap, cfg, {}, 2, react)
			var n := 0
			while not sim.over and n < 40000:
				sim.step(0.5)
				n += 1
			var s: Dictionary = sim.final_scores
			var ok: bool = s.overall >= ch.goal and s.safety >= ch.goal_safety
			line += "  react %2ds: %3.0f/%3.0f %s %s |" % [int(react), s.overall, s.safety, s.grade, "PASS" if ok else "fail"]
		print(line)
	quit()
