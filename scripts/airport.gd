class_name Airport
extends RefCounted
## Real BLR airfield loaded from OpenStreetMap: geometry for drawing plus a routable taxi graph.
## World units are metres, +x east, +y south (screen convention), origin at the airport reference point.

const DATA_PATH := "res://data/blr_osm.json"
const REF_LAT := 13.1979
const REF_LON := 77.7063
const M_LAT := 110574.0
const M_LON := 111320.0

var runways: Array = []      # {name, ref_e, ref_w, a, b, len, u, acc:[{node,pos,s}]}  a = west end, b = east end
var taxiways: Array = []
var aprons: Array = []
var terminals: Array = []
var stopways: Array = []
var jet_bridges: Array = []
var stands: Array = []       # {idx, name, pos, node, contact}
var stand_order: Array = []  # stand idx, best-first (contact, nearest to terminals)
var gates := PackedVector2Array()
var gate_refs: Array = []
var terminal_names: Array = []
var buildings: Array = []   # {ring, kind, name} support buildings from OpenStreetMap
var terminal_labels: Dictionary = {}   # terminal name -> label anchor, where the data gives one
var holds := PackedVector2Array()
var windsocks := PackedVector2Array()
var tower := Vector2.INF

var astar := AStar2D.new()
var node_pos := PackedVector2Array()
var _id_map := {}


func project(lat: float, lon: float) -> Vector2:
	return Vector2((lon - REF_LON) * M_LON * cos(deg_to_rad(REF_LAT)), -(lat - REF_LAT) * M_LAT)


func load_data() -> bool:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("Missing %s" % DATA_PATH)
		return false
	var data = JSON.parse_string(f.get_as_text())
	var pending_ways: Array = []
	var stand_nodes: Array = []
	for el in data.elements:
		var tags: Dictionary = el.get("tags", {})
		var kind: String = tags.get("aeroway", "")
		if el.type == "node":
			var p := project(el.lat, el.lon)
			match kind:
				"parking_position": stand_nodes.append({"name": tags.get("ref", "Stand"), "pos": p})
				"gate":
					gates.append(p)
					gate_refs.append(String(tags.get("ref", "")))
				"holding_position": holds.append(p)
				"windsock": windsocks.append(p)
			continue
		var pts := PackedVector2Array()
		for g in el.get("geometry", []):
			pts.append(project(g.lat, g.lon))
		if pts.size() < 2:
			continue
		var ring := pts
		if ring.size() > 3 and ring[0].distance_to(ring[ring.size() - 1]) < 0.5:
			ring = ring.slice(0, ring.size() - 1)
		if tags.get("building", "") == "terminal" or kind == "terminal":
			terminals.append(ring)
			terminal_names.append(String(tags.get("name", "")))
		if tags.get("building", "") == "tower":
			tower = pts[0]
		match kind:
			"runway": pending_ways.append({"kind": kind, "tags": tags, "pts": pts, "nodes": el.get("nodes", [])})
			"taxiway": pending_ways.append({"kind": kind, "tags": tags, "pts": pts, "nodes": el.get("nodes", [])})
			"apron": aprons.append(ring)
			"stopway": stopways.append(pts)
			"jet_bridge": jet_bridges.append(pts)
	_load_derived_terminal()
	_load_buildings()
	for w in pending_ways:
		if w.kind == "runway":
			_add_runway(w)
		else:
			taxiways.append(w.pts)
			_add_taxiway(w)
	runways.sort_custom(func(x, y): return x.a.y < y.a.y)
	var names := ["N", "S"]
	for i in runways.size():
		runways[i].name = names[min(i, 1)]
	_merge_near_nodes(7.0)
	_keep_main_component()
	for r in runways:
		_find_accesses(r)
	_build_stands(stand_nodes)
	_add_derived_bridges()
	return true


func _load_buildings() -> void:
	var f := FileAccess.open("res://data/blr_buildings.json", FileAccess.READ)
	if f == null:
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY:
		return
	for b in j.buildings:
		var ring := PackedVector2Array()
		for ll in b.r:
			ring.append(project(ll[0], ll[1]))
		buildings.append({"ring": ring, "kind": String(b.k), "name": String(b.n), "area": float(b.a)})


## Terminal 2 is not in OpenStreetMap as a building, so its footprint comes from data/terminal2_derived.json.
func _load_derived_terminal() -> void:
	var f := FileAccess.open("res://data/terminal2_derived.json", FileAccess.READ)
	if f == null:
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY:
		return
	var ring := PackedVector2Array()
	for ll in j.ring:
		ring.append(project(ll[0], ll[1]))
	terminals.append(ring)
	terminal_names.append(String(j.name))
	if j.has("label"):
		terminal_labels[String(j.name)] = project(j.label[0], j.label[1])


## Jet bridges for the Terminal 2 gates (the map has none): one from each C and D gate to its nearest stand.
func _add_derived_bridges() -> void:
	for i in gates.size():
		var ref: String = gate_refs[i]
		var r2 := ref.replace("Gate ", "")
		if r2.is_empty() or not (r2[0] in ["C", "D"]):
			continue
		var best := 60.0
		var tip := Vector2.INF
		for s in stands:
			var d: float = gates[i].distance_to(s.pos)
			if d < best:
				best = d
				tip = s.pos
		if tip != Vector2.INF:
			var dir := (tip - gates[i]).normalized()
			jet_bridges.append(PackedVector2Array([gates[i], tip - dir * 14.0]))


func _add_runway(w: Dictionary) -> void:
	var p: PackedVector2Array = w.pts
	var a := p[0]
	var b := p[p.size() - 1]
	if a.x > b.x:
		var t := a
		a = b
		b = t
	var refs: PackedStringArray = String(w.tags.get("ref", "09/27")).split("/")
	runways.append({"name": "", "ref_e": refs[0], "ref_w": refs[refs.size() - 1], "a": a, "b": b,
			"len": a.distance_to(b), "u": (b - a).normalized(), "acc": []})


func _add_taxiway(w: Dictionary) -> void:
	var ids: Array = w.nodes
	var pts: PackedVector2Array = w.pts
	var prev := -1
	for i in ids.size():
		var idx := _node(ids[i], pts[i])
		if prev >= 0 and prev != idx and not astar.are_points_connected(prev, idx):
			astar.connect_points(prev, idx, true)
		prev = idx


func _node(osm_id: int, p: Vector2) -> int:
	if _id_map.has(osm_id):
		return _id_map[osm_id]
	var i := node_pos.size()
	node_pos.append(p)
	astar.add_point(i, p)
	_id_map[osm_id] = i
	return i


func _merge_near_nodes(tol: float) -> void:
	var grid := {}
	for i in node_pos.size():
		var c := Vector2i(floori(node_pos[i].x / tol), floori(node_pos[i].y / tol))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for j in grid.get(Vector2i(c.x + dx, c.y + dy), []):
					if node_pos[i].distance_to(node_pos[j]) <= tol and not astar.are_points_connected(i, j):
						astar.connect_points(i, j, true)
		if not grid.has(c):
			grid[c] = []
		grid[c].append(i)


func _keep_main_component() -> void:
	var comp := PackedInt32Array()
	comp.resize(node_pos.size())
	comp.fill(-1)
	var sizes: Array = []
	for s in node_pos.size():
		if comp[s] != -1:
			continue
		var cid := sizes.size()
		var count := 0
		var stack := [s]
		comp[s] = cid
		while not stack.is_empty():
			var n: int = stack.pop_back()
			count += 1
			for m in astar.get_point_connections(n):
				if comp[m] == -1:
					comp[m] = cid
					stack.append(m)
		sizes.append(count)
	var best := 0
	for i in sizes.size():
		if sizes[i] > sizes[best]:
			best = i
	for i in node_pos.size():
		if comp[i] != best:
			astar.set_point_disabled(i, true)


func _find_accesses(r: Dictionary) -> void:
	# Taxiway nodes lying on the runway centreline are the real entry/exit points.
	var found: Array = []
	for i in node_pos.size():
		if astar.is_point_disabled(i):
			continue
		var rel: Vector2 = node_pos[i] - r.a
		var s := rel.dot(r.u)
		var d: float = absf(rel.cross(r.u))
		if d < 22.0 and s > 30.0 and s < r.len - 30.0:
			found.append({"node": i, "pos": r.a + r.u * s, "s": s})
	found.sort_custom(func(x, y): return x.s < y.s)
	var acc: Array = []
	for e in found:
		if acc.is_empty() or e.s - acc[acc.size() - 1].s > 45.0:
			acc.append(e)
	r.acc = acc


func _build_stands(stand_nodes: Array) -> void:
	var anchors := PackedVector2Array(gates)
	for jb in jet_bridges:
		anchors.append_array(jb)
	var term_c: Array = []
	for t in terminals:
		var c := Vector2.ZERO
		for p in t:
			c += p
		term_c.append(c / t.size())
	for s in stand_nodes:
		var contact := false
		for a in anchors:
			if a.distance_to(s.pos) < 85.0:
				contact = true
				break
		var tc := 1e9
		for c in term_c:
			tc = minf(tc, c.distance_to(s.pos))
		stands.append({"idx": stands.size(), "name": s.name, "pos": s.pos, "contact": contact,
				"node": astar.get_closest_point(s.pos), "tdist": tc})
	var order := stands.duplicate()
	order.sort_custom(func(x, y):
		if x.contact != y.contact:
			return x.contact
		return x.tdist < y.tdist)
	for s in order:
		stand_order.append(s.idx)


func path_nodes(from: int, to: int) -> PackedInt64Array:
	return astar.get_id_path(from, to)


func path_length(from: int, to: int) -> float:
	var ids := astar.get_id_path(from, to)
	if ids.is_empty():
		return INF
	var d := 0.0
	for i in range(1, ids.size()):
		d += node_pos[ids[i - 1]].distance_to(node_pos[ids[i]])
	return d


func path_points(from_pos: Vector2, from_node: int, to_node: int, end_pos: Vector2 = Vector2.INF) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.append(from_pos)
	for id in astar.get_id_path(from_node, to_node):
		out.append(node_pos[id])
	if end_pos != Vector2.INF:
		out.append(end_pos)
	return out
