extends SceneTree

func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	for variant in [["auto", 2, 0.0, 17], ["slow", 2, 45.0, 17]]:
		var cfg := {"seed": 11, "duration_min": 150, "start_hour": 6.0, "arrivals_per_hr": variant[3], "parked": 8,
			"banks": [[40, 20], [100, 25]], "rand_events": true, "difficulty": 1.0, "stands": 24}
		var sim := Sim.new(ap, cfg, {}, variant[1], variant[2])
		var steps := 0
		while not sim.over and steps < 40000:
			sim.step(0.5)
			steps += 1
		var s: Dictionary = sim.final_scores
		var n_by := {}
		for f in sim.flights:
			n_by[Sim.S.keys()[f.state]] = n_by.get(Sim.S.keys()[f.state], 0) + 1
		print(variant[0], " -> ", "otp %.0f sat %.0f safety %.0f rev %.1f overall %.0f %s | arr %d dep %d GA %d hold %.0fmin" % [s.otp, s.sat, s.safety, s.revenue, s.overall, s.grade, s.arr, s.dep, s.goarounds, s.hold_min])
		print("   ", n_by)
		var evs := []
		for e in sim.events: evs.append("%s@%d" % [e.type, int(e.at / 60)])
		print("   events: ", evs)
	quit()
