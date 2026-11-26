class_name Dispatcher
extends RefCounted
## Auto-Dispatch. Level 1 handles departures only (co-pilot), level 2 runs everything.
## The same logic produces the end-of-shift reference run you are scored against.


static func _load(sim: Sim, r: Sim.Rwy) -> float:
	var n := 0.0
	for f in sim.flights:
		if f.rwy != r.idx:
			continue
		if f.state in [Sim.S.HOLDING, Sim.S.INBOUND] and f.cleared:
			n += 1.0
		elif f.state in [Sim.S.FINAL, Sim.S.ROLLOUT]:
			n += 0.7
		elif f.state in [Sim.S.PUSHBACK, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.LINEUP, Sim.S.TAKEOFF]:
			n += 0.8
	if r.closed_until > sim.t:
		n += 6.0 + (r.closed_until - sim.t) / 60.0
	return n


static func act(sim: Sim) -> void:
	var lvl := sim.auto_level
	var stands_free := sim.free_stands().size()
	for f in sim.flights:
		if sim.auto_react > 0.0:
			# human-like delay: only act on flights that have waited a moment
			if f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and sim.t - f.spawned_t < sim.auto_react:
				continue
			if f.state == Sim.S.READY and sim.t - f.ready_t < sim.auto_react:
				continue
		match f.state:
			Sim.S.INBOUND, Sim.S.HOLDING:
				if lvl >= 2 and not f.cleared and stands_free > 0:
					_clear_arrival(sim, f)
			Sim.S.READY:
				if lvl >= 1:
					_clear_departure(sim, f)


static func _clear_arrival(sim: Sim, f: Sim.Flight) -> void:
	var best := -1
	var best_c := INF
	for r in sim.rwys:
		var c := _load(sim, r)
		if c < best_c:
			best_c = c
			best = r.idx
	sim.cmd_clear_arrival(f, best)


static func _clear_departure(sim: Sim, f: Sim.Flight) -> void:
	if sim.used["tug"] >= sim.cap["tug"] - sim.broken["tug"]:
		return
	var best := -1
	var best_c := INF
	var node: int = sim.stands[f.stand].ap.node
	for r in sim.rwys:
		var c := _load(sim, r) * 1.2
		var pl := INF
		for a in r.d.acc:
			pl = minf(pl, sim.ap.path_length(node, a.node))
		c += pl / 1000.0
		if c < best_c:
			best_c = c
			best = r.idx
	if best >= 0:
		sim.cmd_clear_departure(f, best)
