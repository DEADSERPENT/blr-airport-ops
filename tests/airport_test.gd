extends SceneTree

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var a := Airport.new()
	a.load_data()
	print("load ms: ", Time.get_ticks_msec() - t0)
	print("graph nodes: ", a.node_pos.size(), " stands: ", a.stands.size())
	var contact := 0
	for s in a.stands:
		if s.contact: contact += 1
	print("contact stands: ", contact)
	for r in a.runways:
		print(r.name, " ", r.ref_e, "/", r.ref_w, " len ", int(r.len), " a=", r.a, " b=", r.b, " accesses=", r.acc.size())
		var ss := []
		for e in r.acc: ss.append(int(e.s))
		print("  stations: ", ss)
	# routing: stand 0 to north runway accesses & south
	var s0 = a.stands[a.stand_order[0]]
	for r in a.runways:
		var best := INF
		for e in r.acc:
			best = minf(best, a.path_length(s0.node, e.node))
		print("best path from top stand to ", r.name, ": ", best)
	var far = a.stands[a.stand_order[a.stand_order.size() - 1]]
	for r in a.runways:
		var best := INF
		for e in r.acc:
			best = minf(best, a.path_length(far.node, e.node))
		print("best path from farthest stand to ", r.name, ": ", best)
	quit()
