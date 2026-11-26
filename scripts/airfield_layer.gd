class_name AirfieldLayer
extends Node2D
## Static, cached daylight rendering of the real BLR airfield (asphalt, concrete aprons, markings,
## buildings with shadows). Redrawn only when zoom or night level change noticeably.

var ap: Airport
var px := 5.0
var night := 0.0
var _last_zoom := 0.0
var _last_night := -1.0
var mode := 0                  # 0 live (everything), 1 baked without lights, 2 baked lights only
var _drawn := Rect2()          # world area the live layer was last drawn for (culling)

const C_ASPHALT := Color(0.205, 0.215, 0.235)
const C_SHOULDER := Color(0.31, 0.32, 0.335)
const C_RUNWAY := Color(0.135, 0.145, 0.165)
const C_APRON := Color(0.655, 0.635, 0.60)
const C_APRON_JOINT := Color(0.40, 0.39, 0.37, 0.16)
const C_APRON_EDGE := Color(0.46, 0.45, 0.43, 0.8)
const C_ROOF := Color(0.80, 0.82, 0.85)
const C_ROOF_EDGE := Color(0.46, 0.50, 0.57)
const C_YELLOW := Color(0.98, 0.80, 0.16)
const C_SHADOW := Color(0.05, 0.06, 0.10, 0.26)

var terminal_labels: Array = []
var stand_lead: Array = []      # [from, to] pairs for stand lead-in lines
var apron_slabs: Array = []
var trees: Array = []          # {p, r}
var lots: Array = []           # {rect, cars:[{p, c, vertical}]}
var access_roads: Array = []
var good_aprons: Array = []
var good_terms: Array = []
var term_names: Array = []      # which named terminal each good_terms polygon is ("Terminal 1", "Terminal 2" or "")
var hold_marks: Array = []      # {p, dir}: where a taxiway meets a runway, with the taxiway direction


func setup(p_ap: Airport) -> void:
	ap = p_ap
	_compute_labels()
	_compute_leads()
	_compute_holds()
	_build_aprons()
	_build_scenery()
	queue_redraw()


func update_state(z: float, n: float, view: Rect2 = Rect2()) -> void:
	var nq := snappedf(n, 0.1)
	var moved := view.size != Vector2.ZERO and not _drawn.encloses(view)
	if _last_zoom == 0.0 or absf(z / _last_zoom - 1.0) > 0.07 or nq != _last_night or moved:
		_last_zoom = z
		_last_night = nq
		night = nq
		px = 1.0 / maxf(z, 0.001)
		if view.size != Vector2.ZERO:
			_drawn = view.grow(maxf(view.size.x, view.size.y) * 0.6)
		queue_redraw()


func _bounds() -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in ap.node_pos:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return Rect2(lo, hi - lo)


func _build_scenery() -> void:
	trees = []
	lots = []
	access_roads = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bb := _bounds()
	var inner := bb.grow(430.0)
	# tree clusters in the countryside beyond the security fence
	for c in 110:
		var centre := Vector2(rng.randf_range(bb.position.x - 1700.0, bb.end.x + 1700.0), rng.randf_range(bb.position.y - 1500.0, bb.end.y + 1500.0))
		if inner.has_point(centre):
			continue
		var radius := rng.randf_range(70.0, 190.0)
		for t in rng.randi_range(9, 20):
			var off := Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf())
			var pt := centre + off
			if inner.has_point(pt):
				continue
			trees.append({"p": pt, "r": rng.randf_range(9.0, 17.0)})
	# car parks in front of each terminal, with an access road to the perimeter road
	for t in good_terms:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in t:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		if hi.x - lo.x < 160.0:
			continue
		var cx := (lo.x + hi.x) * 0.5
		var rect := Rect2(cx - 230.0, hi.y + 110.0, 460.0, 130.0)
		var blocked := false
		for np in ap.node_pos:
			if rect.grow(60.0).has_point(np):
				blocked = true
				break
		if blocked:
			continue
		var cars: Array = []
		var pal := [Color("d9dde5"), Color("2b3342"), Color("b6bcc8"), Color("c0392b"), Color("2f6fb0"), Color("e8e0cf"), Color("3b3f48")]
		for row in 4:
			for col in 22:
				if rng.randf() < 0.27:
					continue
				cars.append({"p": Vector2(rect.position.x + 14.0 + col * 20.0, rect.position.y + 12.0 + row * 28.0 + (10.0 if row >= 2 else 0.0)), "c": pal[rng.randi() % pal.size()]})
		lots.append({"rect": rect, "cars": cars})
		access_roads.append([Vector2(cx, rect.end.y), Vector2(cx, bb.end.y + 320.0)])


func _draw_scenery() -> void:
	# service tracks and the access road
	for rd in access_roads:
		draw_line(rd[0], rd[1], Color(0, 0, 0, 0.22), 24.0, true)
		draw_line(rd[0], rd[1], Color(0.30, 0.31, 0.33), 20.0, true)
		draw_line(rd[0], rd[1], Color(1, 1, 1, 0.30), maxf(1.2, 0.8 * px), true)
	for lot in lots:
		var r: Rect2 = lot.rect
		draw_rect(Rect2(r.position + Vector2(5, 6), r.size), Color(0, 0, 0, 0.3))
		draw_rect(r, Color(0.20, 0.21, 0.23))
		draw_rect(r, Color(0.5, 0.5, 0.52), false, maxf(1.5, 1.0 * px))
		for row in 4:
			var ly: float = r.position.y + 6.0 + row * 28.0 + (10.0 if row >= 2 else 0.0)
			draw_line(Vector2(r.position.x + 4, ly), Vector2(r.end.x - 4, ly), Color(1, 1, 1, 0.14), 1.0)
		for car in lot.cars:
			var cp: Vector2 = car.p
			draw_rect(Rect2(cp + Vector2(2, 3), Vector2(8, 15)), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(cp, Vector2(8, 15)), car.c)
			draw_rect(Rect2(cp + Vector2(1.3, 3.5), Vector2(5.4, 4)), Color(0.08, 0.1, 0.14, 0.8))
	for tr in trees:
		if mode == 0 and _drawn.size != Vector2.ZERO and not _drawn.has_point(tr.p):
			continue
		var p: Vector2 = tr.p
		var rr: float = tr.r
		draw_circle(p + Vector2(rr * 0.5, rr * 0.6), rr, Color(0, 0, 0, 0.26))
		draw_circle(p, rr, Color(0.10, 0.22, 0.13))
		draw_circle(p + Vector2(-rr * 0.18, -rr * 0.2), rr * 0.7, Color(0.17, 0.33, 0.18))
		draw_circle(p + Vector2(-rr * 0.32, -rr * 0.35), rr * 0.32, Color(0.30, 0.48, 0.26, 0.9))


func _valid(poly: PackedVector2Array) -> bool:
	return poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty()


func _build_aprons() -> void:
	apron_slabs = []
	good_aprons = []
	good_terms = []
	for a in ap.aprons:
		if _valid(a):
			good_aprons.append(a)
	term_names = []
	for ti in ap.terminals.size():
		var t: PackedVector2Array = ap.terminals[ti]
		if not _valid(t):
			continue
		good_terms.append(t)
		# the name from the map data; Terminal 2 has none there, so it is matched to the nearest named label
		var nm: String = String(ap.terminal_names[ti]) if ti < ap.terminal_names.size() else ""
		if nm == "":
			var tc := Vector2.ZERO
			for p in t:
				tc += p
			tc /= float(t.size())
			var bd := 420.0
			for k in ap.terminal_labels:
				var d: float = tc.distance_to(ap.terminal_labels[k])
				if d < bd:
					bd = d
					nm = String(k)
		term_names.append(nm)
	# concrete strips: a capsule between every pair of neighbouring stands
	var n := ap.stands.size()
	for i in n:
		var pi: Vector2 = ap.stands[i].pos
		var near: Array = []
		for j in n:
			if j != i:
				var d: float = pi.distance_to(ap.stands[j].pos)
				if d < 110.0:
					near.append([d, j])
		near.sort_custom(func(x, y): return x[0] < y[0])
		for k in mini(2, near.size()):
			var j2: int = near[k][1]
			if j2 < i and k == 0:
				pass
			for poly in Geometry2D.offset_polyline(PackedVector2Array([pi, ap.stands[j2].pos]), 74.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				if _valid(poly):
					apron_slabs.append(poly)
		if near.is_empty():
			var pts := PackedVector2Array()
			for q in 16:
				pts.append(pi + Vector2.from_angle(q * TAU / 16.0) * 74.0)
			apron_slabs.append(pts)


## Hold-short markings need to lie across their taxiway, so find the direction of the nearest taxiway segment.
func _compute_holds() -> void:
	hold_marks.clear()
	for h in ap.holds:
		var best := INF
		var dir := Vector2.RIGHT
		for t in ap.taxiways:
			for i in range(1, t.size()):
				var cp := Geometry2D.get_closest_point_to_segment(h, t[i - 1], t[i])
				var d := cp.distance_to(h)
				if d < best and t[i].distance_to(t[i - 1]) > 1.0:
					best = d
					dir = (t[i] - t[i - 1]).normalized()
		hold_marks.append({"p": h, "dir": dir})


func _compute_leads() -> void:
	stand_lead = []
	for s in ap.stands:
		stand_lead.append([s.pos, ap.node_pos[s.node]])


func _compute_labels() -> void:
	# names come from the map data (Terminal 2 from data/terminal2_derived.json)
	terminal_labels = []
	if ap == null:
		return
	var short := {"Terminal 1": "TERMINAL 1", "KIAL VIP Terminal": "VIP TERMINAL", "Domestic Cargo Terminal": "DOMESTIC CARGO",
			"Menzies Aviation Bobba Cargo Terminal": "BOBBA CARGO", "Worldwide Freight Services": "FREIGHT"}
	for i in ap.terminals.size():
		var nm: String = ap.terminal_names[i] if i < ap.terminal_names.size() else ""
		if nm == "" or nm == "Worldwide Freight Services":
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in ap.terminals[i]:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var at: Vector2 = ap.terminal_labels.get(nm, (lo + hi) * 0.5)
		terminal_labels.append({"pos": at, "text": short.get(nm, nm.to_upper()), "big": nm in ["Terminal 1", "Terminal 2"]})


func _draw() -> void:
	if ap == null:
		return
	if mode == 2:
		_lights(true)
		return
	_draw_scenery()
	_perimeter_road()
	# aprons
	for slab in apron_slabs:
		draw_colored_polygon(slab, C_APRON)
	for a in good_aprons:
		draw_colored_polygon(a, C_APRON)
		_slab_joints(a)
		draw_polyline(UIKit.closed(a), C_APRON_EDGE, maxf(1.5, 1.2 * px), true)
	# concrete under the stand fields (the OSM aprons do not cover every stand)
	# taxiway shoulders then asphalt
	# a pale shoulder, a dark edge band, then the asphalt: the dark ring gives every taxiway a crisp outline against concrete and grass
	for t in ap.taxiways:
		draw_polyline(t, Color(0.52, 0.53, 0.54), 44.0, true)
	for t in ap.taxiways:
		draw_polyline(t, Color(0.085, 0.09, 0.105), 31.0, true)
	for t in ap.taxiways:
		draw_polyline(t, Color(0.235, 0.245, 0.265), 27.0, true)
	for t in ap.taxiways:
		draw_polyline(t, C_YELLOW, maxf(2.4, 1.6 * px), true)
	for s in ap.stopways:
		draw_polyline(s, C_RUNWAY.lightened(0.05), 46.0, true)
	for r in ap.runways:
		_runway(r)
	# buildings with shadows
	for b in ap.buildings:
		_support_building(b)
	for ti in good_terms.size():
		_building(good_terms[ti], term_names[ti] if ti < term_names.size() else "")
	for jb in ap.jet_bridges:
		var sh := PackedVector2Array()
		for p in jb:
			sh.append(p + Vector2(7, 7))
		draw_polyline(sh, C_SHADOW, maxf(5.0, 2.0 * px), true)
		draw_polyline(jb, Color(0.78, 0.80, 0.83), maxf(4.5, 1.8 * px), true)
		draw_polyline(jb, Color(0.52, 0.56, 0.62), maxf(1.2, 0.6 * px), true)
	for hm in hold_marks:
		_hold_bar(hm.p, hm.dir)
	for w in ap.windsocks:
		_windsock(w)
	if ap.tower != Vector2.INF:
		draw_circle(ap.tower + Vector2(16, 16), 18.0, C_SHADOW)
		draw_circle(ap.tower, 16.0, Color(0.93, 0.94, 0.96))
		draw_circle(ap.tower, 10.0, Color(0.25, 0.32, 0.45))
		draw_arc(ap.tower, 16.0, 0, TAU, 20, C_ROOF_EDGE, 1.2, true)
	if night > 0.3:
		_lights()


func _perimeter_road() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in ap.node_pos:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var m := 320.0
	var ring := PackedVector2Array([Vector2(lo.x - m, lo.y - m), Vector2(hi.x + m, lo.y - m), Vector2(hi.x + m, hi.y + m), Vector2(lo.x - m, hi.y + m), Vector2(lo.x - m, lo.y - m)])
	draw_polyline(ring, Color(0.34, 0.35, 0.37), 20.0, true)
	draw_polyline(ring, Color(1, 1, 1, 0.28), maxf(1.2, 0.8 * px), true)
	# security fence just outside the road
	var fence := PackedVector2Array()
	for p in ring:
		fence.append(p + Vector2(sign(p.x - (lo.x + hi.x) * 0.5), sign(p.y - (lo.y + hi.y) * 0.5)) * 34.0)
	draw_polyline(fence, Color(0.12, 0.13, 0.15, 0.85), maxf(2.0, 1.2 * px), true)


func _slab_joints(poly: PackedVector2Array) -> void:
	var minp := poly[0]
	var maxp := poly[0]
	for p in poly:
		minp = Vector2(minf(minp.x, p.x), minf(minp.y, p.y))
		maxp = Vector2(maxf(maxp.x, p.x), maxf(maxp.y, p.y))
	var step := 70.0
	var x := floorf(minp.x / step) * step
	while x < maxp.x:
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(x, minp.y - 5), Vector2(x, maxp.y + 5)]), poly):
			draw_polyline(seg, C_APRON_JOINT, maxf(1.0, 0.7 * px))
		x += step
	var y := floorf(minp.y / step) * step
	while y < maxp.y:
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(minp.x - 5, y), Vector2(maxp.x + 5, y)]), poly):
			draw_polyline(seg, C_APRON_JOINT, maxf(1.0, 0.7 * px))
		y += step


## Hangars, cargo sheds, offices and the like: muted flat roofs with a short shadow, tinted by use.
func _support_building(b: Dictionary) -> void:
	var ring: PackedVector2Array = b.ring
	if ring.size() < 3 or Geometry2D.triangulate_polygon(ring).is_empty():
		return
	var tint: Color = {"warehouse": Color(0.60, 0.62, 0.66), "roof": Color(0.66, 0.60, 0.58), "construction": Color(0.72, 0.56, 0.38),
			"fire_station": Color(0.74, 0.42, 0.38), "hotel": Color(0.66, 0.66, 0.72), "office": Color(0.64, 0.66, 0.72),
			"apartments": Color(0.66, 0.66, 0.70), "greenhouse": Color(0.55, 0.68, 0.62)}.get(b.kind, Color(0.62, 0.64, 0.69))
	var sh := PackedVector2Array()
	for p in ring:
		sh.append(p + Vector2(9, 9))
	draw_colored_polygon(sh, Color(C_SHADOW, 0.7))
	draw_colored_polygon(ring, tint)
	draw_polyline(UIKit.closed(ring), tint.darkened(0.35), maxf(1.2, 0.9 * px), true)


func _building(t: PackedVector2Array, tname: String = "") -> void:
	var sh := PackedVector2Array()
	for p in t:
		sh.append(p + Vector2(26, 26))
	draw_colored_polygon(sh, C_SHADOW)
	draw_colored_polygon(t, C_ROOF)
	# skylight band
	var c := Vector2.ZERO
	for p in t:
		c += p
	c /= t.size()
	var inner := PackedVector2Array()
	for p in t:
		inner.append(c + (p - c) * 0.72)
	if _valid(inner):
		draw_colored_polygon(inner, Color(0.58, 0.72, 0.84, 0.55))
		# standing-seam ribs across the roof, like the real terminal's panelled roof
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in t:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var wide: bool = (hi.x - lo.x) > (hi.y - lo.y)
		var pos := (lo.x if wide else lo.y) + 18.0
		var end := (hi.x if wide else hi.y)
		while pos < end:
			var seg := PackedVector2Array([Vector2(pos, lo.y - 4.0), Vector2(pos, hi.y + 4.0)]) if wide else PackedVector2Array([Vector2(lo.x - 4.0, pos), Vector2(hi.x + 4.0, pos)])
			for sp in Geometry2D.intersect_polyline_with_polygon(seg, inner):
				draw_polyline(sp, Color(0.38, 0.50, 0.62, 0.5), maxf(1.0, 0.7 * px))
			pos += 26.0
	_terminal_character(t, tname)
	draw_polyline(UIKit.closed(t), C_ROOF_EDGE, maxf(2.0, 1.4 * px), true)


## What makes each terminal recognisable. Terminal 2 is the "terminal in a garden": a green garden court under a teal-edged roof.
## Terminal 1 has a long glass spine down the middle and a warm red edge.
func _terminal_character(t: PackedVector2Array, tname: String) -> void:
	var c := Vector2.ZERO
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in t:
		c += p
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	c /= float(t.size())
	if tname == "Terminal 2":
		var garden := PackedVector2Array()
		for p in t:
			garden.append(c + (p - c) * 0.42)
		if _valid(garden):
			draw_colored_polygon(garden, Color(0.22, 0.50, 0.28, 0.92))
			var core := PackedVector2Array()
			for p in t:
				core.append(c + (p - c) * 0.22)
			if _valid(core):
				draw_colored_polygon(core, Color(0.42, 0.70, 0.36, 0.95))
		draw_polyline(UIKit.closed(t), Color(0.16, 0.60, 0.58, 0.95), maxf(3.4, 2.4 * px), true)
	elif tname == "Terminal 1":
		var wide: bool = (hi.x - lo.x) > (hi.y - lo.y)
		var half := (Vector2(hi.x - lo.x, 0.0) if wide else Vector2(0.0, hi.y - lo.y)) * 0.42
		var thick := (hi.y - lo.y if wide else hi.x - lo.x) * 0.14
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([c - half, c + half]), t):
			draw_polyline(seg, Color(0.62, 0.82, 0.95, 0.85), thick, true)
		draw_polyline(UIKit.closed(t), Color(0.80, 0.34, 0.26, 0.95), maxf(3.0, 2.2 * px), true)


## Runway hold-short marking: two solid lines on the taxiway side, two dashed on the runway side, across the taxiway.
func _hold_bar(h: Vector2, dir: Vector2) -> void:
	var n := dir.orthogonal()
	var half := 15.0
	var w := maxf(1.6, 1.0 * px)
	for k in [0.0, 5.0]:
		var c: Vector2 = h - dir * k
		draw_line(c - n * half, c + n * half, Color(C_YELLOW, 0.95), w, true)
	for k in [10.0, 15.0]:
		var c2: Vector2 = h - dir * k
		for seg in 4:
			var a: Vector2 = c2 - n * half + n * (seg * 8.0)
			draw_line(a, a + n * 4.5, Color(C_YELLOW, 0.95), w, true)


## A pole with a striped cone, instead of a bare orange disc.
func _windsock(w: Vector2) -> void:
	var s := maxf(1.0, 0.9 * px * 0.35)
	var tip := w + Vector2(26.0, -5.0) * s
	draw_line(w, w + Vector2(0, -12.0) * s, Color(0.85, 0.86, 0.88), maxf(1.4, 0.8 * px), true)
	var base := w + Vector2(0, -12.0) * s
	var cone := PackedVector2Array([base + Vector2(0, -5.0) * s, tip + Vector2(0, -2.0) * s, tip + Vector2(0, 2.0) * s, base + Vector2(0, 5.0) * s])
	draw_colored_polygon(cone, Color(1.0, 0.45, 0.1, 0.95))
	var mid := base.lerp(tip, 0.45)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -3.6) * s, mid + Vector2(5, -3.0) * s, mid + Vector2(5, 3.0) * s, mid + Vector2(0, 3.6) * s]), Color(1, 1, 1, 0.95))


func _runway(r: Dictionary) -> void:
	var a: Vector2 = r.a
	var b: Vector2 = r.b
	var u: Vector2 = r.u
	var n := u.orthogonal()
	var e0 := a - u * 60.0
	var e1 := b + u * 60.0
	draw_line(e0 + Vector2(9, 9), e1 + Vector2(9, 9), C_SHADOW, 60.0, true)
	draw_line(e0, e1, C_SHOULDER, 66.0, true)
	draw_line(e0, e1, C_RUNWAY, 47.0, true)
	for side in [-1, 1]:
		draw_line(e0 + n * side * 22.0, e1 + n * side * 22.0, Color(1, 1, 1, 0.55), maxf(1.4, 0.9 * px), true)
	var d := 260.0
	while d < r.len - 260.0:
		draw_line(a + u * d, a + u * (d + 38.0), Color(1, 1, 1, 0.9), maxf(1.8, 1.2 * px), true)
		d += 76.0
	for sg in [1, -1]:
		var th: Vector2 = a if sg > 0 else b
		var uu: Vector2 = u * sg
		# piano keys
		for i in range(-6, 7):
			if i == 0:
				continue
			var base: Vector2 = th + uu * 14.0 + n * (i * 3.5)
			draw_line(base, base + uu * 34.0, Color(1, 1, 1, 0.95), maxf(2.0, 1.4 * px), true)
		draw_line(th + uu * 62.0 - n * 22.0, th + uu * 62.0 + n * 22.0, Color(1, 1, 1, 0.9), maxf(2.0, 1.4 * px), true)
		# touchdown zone bars and aiming points
		for dist in [300.0, 450.0, 600.0, 750.0]:
			for side in [-1, 1]:
				var p: Vector2 = th + uu * dist + n * side * 9.0
				draw_line(p, p + uu * 24.0, Color(1, 1, 1, 0.8), maxf(2.2, 1.8 * px * 0.7), true)
		var aim: Vector2 = th + uu * 400.0
		for side in [-1, 1]:
			var q: Vector2 = aim + n * side * 12.0
			draw_line(q, q + uu * 45.0, Color(1, 1, 1, 0.9), 5.0, true)
		# painted designator
		var label: String = r.ref_e if sg > 0 else r.ref_w
		draw_set_transform(th + uu * 160.0, uu.angle() + PI * 0.5, Vector2.ONE)
		var f := UIKit.font(true)
		draw_string(f, Vector2(-62, 26), label.left(2), HORIZONTAL_ALIGNMENT_CENTER, 124, 54, Color(1, 1, 1, 0.92))
		if label.length() > 2:
			draw_string(f, Vector2(-62, 78), label.substr(2), HORIZONTAL_ALIGNMENT_CENTER, 124, 54, Color(1, 1, 1, 0.92))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _lights(force: bool = false) -> void:
	var a := 1.0 if force else clampf((night - 0.3) / 0.5, 0.0, 1.0)
	for r in ap.runways:
		var n: Vector2 = r.u.orthogonal()
		var d := 0.0
		while d < r.len:
			for side in [-1, 1]:
				draw_circle(r.a + r.u * d + n * side * 23.0, maxf(2.6, 1.3 * px), Color(1.0, 0.97, 0.85, 0.95 * a))
			d += 60.0
	for t in ap.taxiways:
		var acc := 0.0
		for i in range(1, t.size()):
			var seg: Vector2 = t[i] - t[i - 1]
			var len := seg.length()
			if len < 1.0:
				continue
			var dir := seg / len
			var nn := dir.orthogonal()
			var d := fposmod(-acc, 55.0)
			while d < len:
				var p: Vector2 = t[i - 1] + dir * d
				draw_circle(p + nn * 15.0, maxf(2.0, 1.0 * px), Color(0.3, 0.55, 1.0, 0.9 * a))
				draw_circle(p - nn * 15.0, maxf(2.0, 1.0 * px), Color(0.3, 0.55, 1.0, 0.9 * a))
				d += 55.0
			acc += len
