extends SceneTree
## Soak + fuzz: every free-play preset x assist level x seed, with a "player" that issues random (often
## wrong) commands, and consistency checks while the simulation runs. Any script error also shows up in the log.

var failures: Array = []
var runs := 0
var steps_total := 0


func _check(sim: Sim, tag: String, taxi_since: Dictionary) -> void:
	var stand_owner := {}
	for f in sim.flights:
		if is_nan(f.pos.x) or is_nan(f.pos.y) or is_inf(f.pos.x) or is_inf(f.pos.y):
			failures.append("%s: NaN/inf position for %s" % [tag, f.call_in])
			return
		if f.state in [Sim.S.PARKED, Sim.S.READY, Sim.S.PUSHBACK] and f.stand >= 0:
			if stand_owner.has(f.stand):
				failures.append("%s: stand %d used by %s and %s" % [tag, f.stand, stand_owner[f.stand], f.call_in])
				return
			stand_owner[f.stand] = f.call_in
		if f.state in [Sim.S.TAXI_IN, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.PUSHBACK]:
			if not taxi_since.has(f.id):
				taxi_since[f.id] = [sim.t, f.state]
			elif taxi_since[f.id][1] != f.state:
				taxi_since[f.id] = [sim.t, f.state]
			elif sim.t - taxi_since[f.id][0] > 2400.0 and f.state != Sim.S.HOLD_SHORT:
				failures.append("%s: %s stuck in %s for 40+ min" % [tag, f.call_in, Sim.S.keys()[f.state]])
				return
		else:
			taxi_since.erase(f.id)
	for r in sim.rwys:
		if r.occupant != -1:
			var o: Sim.Flight = sim.fmap.get(r.occupant)
			if o == null or o.state not in [Sim.S.ROLLOUT, Sim.S.TAKEOFF, Sim.S.LINEUP]:
				failures.append("%s: runway %d occupied by a flight in state %s" % [tag, r.idx, "none" if o == null else Sim.S.keys()[o.state]])
				return
	for k in sim.used:
		if sim.used[k] < 0 or sim.used[k] > sim.cap[k] + 1:
			failures.append("%s: crew pool %s used=%d cap=%d" % [tag, k, sim.used[k], sim.cap[k]])
			return


func _player(sim: Sim, rng: RandomNumberGenerator) -> void:
	var list: Array = sim.flights.duplicate()
	if list.is_empty():
		return
	var f: Sim.Flight = list[rng.randi() % list.size()]
	var act := rng.randi() % 8
	match act:
		0, 1:
			if f.state in [Sim.S.INBOUND, Sim.S.HOLDING]:
				sim.cmd_clear_arrival(f, rng.randi() % sim.rwys.size(), -1 if rng.randf() < 0.6 else rng.randi() % sim.stands.size())
		2, 3:
			if f.state == Sim.S.READY:
				sim.cmd_clear_departure(f, rng.randi() % sim.rwys.size())
		4:
			sim.cmd_expedite(f)
		5:
			sim.cmd_patrol(sim.rwys[rng.randi() % sim.rwys.size()])
		6:
			if f.state in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAXI_IN]:
				sim.cmd_set_stand(f, rng.randi() % sim.stands.size())
		7:
			# a clearance on a flight that cannot take one must be refused, never crash
			sim.cmd_clear_arrival(f, rng.randi() % sim.rwys.size())
			sim.cmd_clear_departure(f, rng.randi() % sim.rwys.size())


func _init() -> void:
	var ap := Airport.new()
	ap.load_data()
	var presets := Shifts.presets()
	var upgrade_sets := [{}, {"bus": 4, "bag": 4, "fuel": 3, "tug": 3, "stands": 12, "ret": 1, "patrol": 1, "radar": 1, "tokens": 4}]
	for pi in presets.size():
		for assist in [0, 1, 2]:
			for seed_v in [3, 99]:
				var cfg: Dictionary = presets[pi].duplicate(true)
				cfg["seed"] = seed_v
				var upg: Dictionary = upgrade_sets[seed_v % 2]
				var sim := Sim.new(ap, cfg, upg, assist, 20.0)
				var rng := RandomNumberGenerator.new()
				rng.seed = seed_v * 31 + pi * 7 + assist
				var tag := "%s/assist%d/seed%d" % [presets[pi].name, assist, seed_v]
				var taxi_since := {}
				var n := 0
				while not sim.over and n < 40000:
					sim.step(0.5)
					n += 1
					if n % 10 == 0 and assist < 2:
						_player(sim, rng)
					if n % 20 == 0:
						_check(sim, tag, taxi_since)
					if failures.size() > 0 and failures[failures.size() - 1].begins_with(tag):
						break
				if not sim.over and failures.is_empty():
					failures.append("%s: shift did not finish in 40000 steps" % tag)
				var s: Dictionary = sim.final_scores if sim.over else sim.score_now()
				if is_nan(float(s.overall)) or float(s.overall) < 0.0 or float(s.overall) > 100.01:
					failures.append("%s: bad overall score %s" % [tag, str(s.overall)])
				runs += 1
				steps_total += n
	print("FUZZ: %d runs, %d simulation steps, %d failures" % [runs, steps_total, failures.size()])
	for fl in failures.slice(0, 12):
		print("  FAIL ", fl)
	quit()
