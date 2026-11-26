extends SceneTree
func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	var tot := 0
	for ch in Shifts.story():
		var cfg: Dictionary = ch.cfg.duplicate(true)
		cfg["seed"] = 1000 + int(ch.id) * 37
		var sim := Sim.new(ap, cfg, {}, 2, 25.0)
		var n := 0
		while not sim.over and n < 40000:
			sim.step(0.5)
			n += 1
		var c := 0
		for l in sim.log:
			if String(l.text).begins_with("Taxi conflict"):
				c += 1
		tot += c
		print("Ch%d conflicts=%d safety=%.0f rating=%.0f %s" % [ch.id, c, sim.final_scores.safety, sim.final_scores.overall, sim.final_scores.grade])
	print("TOTAL conflicts ", tot)
	quit()
