extends Node2D
## Live map: camera, aircraft, runway/stand state and mouse interaction.

signal selection_changed(flight)

var ap: Airport
var sim: Sim
var cam: Camera2D
var layer: AirfieldLayer
var overlay: MapOverlay
var selected_id := -1
var hover_stand := -1
var attract := false
var margin_right := 0.0
var margin_left := 0.0

var _tpos := Vector2.ZERO
var _tzoom := 0.2
var _drag := false
var _moved := 0.0
var _time := 0.0
var _poly_cache := {}
var night := 0.0
var prof := {}
var _baked := false
var _base_spr: Sprite2D
var _light_spr: Sprite2D
const BAKE_RES := 0.36          # texture pixels per metre (base); lights use 0.22
const BAKE_ZOOM := 0.35         # zoom the baked line widths are tuned for
const LIVE_ABOVE := 0.52        # zoomed in past this, the sharp live vector layer takes over
var puffs: Array = []          # tyre smoke and rubber marks at touchdown
var popups: Array = []         # short floating notes: DEPARTED, LANDED
var trails := {}               # flight id -> recent positions while airborne, drawn as a fading ribbon
var _prev_state := {}
var _fuse := PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.47, 0.03), Vector2(0.40, 0.045), Vector2(-0.30, 0.04), Vector2(-0.5, 0.012), Vector2(-0.5, -0.012), Vector2(-0.30, -0.04), Vector2(0.40, -0.045), Vector2(0.47, -0.03)])


func _ready() -> void:
	cam = Camera2D.new()
	add_child(cam)
	layer = AirfieldLayer.new()
	layer.z_index = -5
	add_child(layer)
	var cl := CanvasLayer.new()
	cl.layer = 2
	add_child(cl)
	overlay = MapOverlay.new()
	overlay.map = self
	cl.add_child(overlay)
	get_viewport().size_changed.connect(fit_view)


func setup(p_ap: Airport) -> void:
	ap = p_ap
	layer.setup(ap)
	_bake.call_deferred()
	fit_view()
	cam.position = _tpos
	cam.zoom = Vector2(_tzoom, _tzoom)


## Renders the static airfield (and its night lights) once into textures. Zoomed out, these are shown
## instead of re-submitting thousands of drawing commands every frame.
func _bake() -> void:
	var bb := layer._bounds().grow(1900.0)
	for m in [1, 2]:
		var res: float = BAKE_RES if m == 1 else 0.22
		var px_size := Vector2i(int(bb.size.x * res), int(bb.size.y * res))
		var vp := SubViewport.new()
		vp.size = px_size
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.canvas_transform = Transform2D(Vector2(res, 0), Vector2(0, res), -bb.position * res)
		add_child(vp)
		var proxy := AirfieldLayer.new()
		proxy.mode = m
		proxy.px = 1.0 / BAKE_ZOOM
		proxy._last_zoom = BAKE_ZOOM
		vp.add_child(proxy)
		proxy.setup(ap)
		proxy._last_zoom = BAKE_ZOOM
		proxy.px = 1.0 / BAKE_ZOOM
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		vp.queue_free()
		img.generate_mipmaps()
		var spr := Sprite2D.new()
		spr.texture = ImageTexture.create_from_image(img)
		spr.centered = false
		spr.position = bb.position
		spr.scale = Vector2.ONE / res
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		spr.z_index = -5 if m == 1 else -4
		add_child(spr)
		if m == 1:
			_base_spr = spr
		else:
			_light_spr = spr
	_baked = true


func set_sim(s: Sim) -> void:
	sim = s
	selected_id = -1
	selection_changed.emit(null)


func selected() -> Sim.Flight:
	if sim == null or selected_id < 0:
		return null
	var f: Sim.Flight = sim.fmap.get(selected_id)
	if f == null or f.state == Sim.S.DONE:
		return null
	return f


func select(f: Sim.Flight) -> void:
	selected_id = f.id if f else -1
	selection_changed.emit(f)


func fit_view() -> void:
	var vs := get_viewport_rect().size
	var usable := Vector2(vs.x - margin_right - margin_left, vs.y - 110.0)
	_tzoom = minf(usable.x / 5300.0, usable.y / 2500.0)
	_tzoom = maxf(_tzoom, 0.06)
	var shift := (margin_left - margin_right) * 0.5
	_tpos = Vector2(100.0 - shift / _tzoom, 25.0 / _tzoom)


func world_to_screen(p: Vector2) -> Vector2:
	return get_canvas_transform() * p


func screen_to_world(p: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * p


func _process(delta: float) -> void:
	_time += delta
	var k := 1.0 - exp(-9.0 * delta)
	if attract and Game.setting("reduce_motion"):
		var vs0 := get_viewport_rect().size
		_tzoom = maxf(vs0.x / 3300.0, 0.3)
		_tpos = Vector2(-150.0, -300.0)
		k = 1.0
	elif attract:
		var vs := get_viewport_rect().size
		_tzoom = maxf(vs.x / 3300.0, 0.3) * (1.0 + 0.05 * sin(_time * 0.07))
		_tpos = Vector2(-150.0 + sin(_time * 0.045) * 1100.0, -300.0 + cos(_time * 0.05) * 350.0)
		k = 1.0 - exp(-1.2 * delta)
	_update_puffs(delta)
	if not attract and sim != null:
		var sv := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if sv.length() > 0.22:
			_tpos += sv * 700.0 * delta / maxf(_tzoom, 0.05)
		var zv := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(zv) > 0.22:
			_tzoom = clampf(_tzoom * (1.0 - zv * 1.2 * delta), 0.06, 2.2)
	cam.position = cam.position.lerp(_tpos, k)
	var z := lerpf(cam.zoom.x, _tzoom, k)
	cam.zoom = Vector2(z, z)
	var live := z > LIVE_ABOVE or not _baked
	if layer.visible != live:
		layer.visible = live
		if live:
			layer.queue_redraw()
	if _baked:
		_base_spr.visible = not live
		_light_spr.visible = not live
		_light_spr.modulate.a = clampf((night - 0.3) / 0.5, 0.0, 1.0)
	if live:
		var vs2 := get_viewport_rect().size
		layer.update_state(z, night, Rect2(cam.position - vs2 / (2.0 * z), vs2 / z))
	queue_redraw()
	overlay.queue_redraw()


# ------------------------------------------------------------------ input

func _unhandled_input(e: InputEvent) -> void:
	if attract:
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.18, b.position)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.18, b.position)
		elif b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_MIDDLE or b.button_index == MOUSE_BUTTON_RIGHT:
			if b.pressed:
				_drag = true
				_moved = 0.0
			else:
				_drag = false
				if b.button_index == MOUSE_BUTTON_LEFT and _moved < 6.0:
					_click(b.position)
				elif b.button_index == MOUSE_BUTTON_RIGHT and _moved < 6.0:
					select(null)
	elif e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		if _drag:
			_moved += m.relative.length()
			if _moved > 6.0:
				_tpos -= m.relative / cam.zoom.x
				cam.position = _tpos
		else:
			_hover(m.position)
	elif e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_HOME: fit_view()
			KEY_ESCAPE: select(null)


func _update_puffs(delta: float) -> void:
	for pp in popups:
		pp.age += delta
	popups = popups.filter(func(pp): return pp.age < 2.4)
	for p in puffs:
		p.age += delta
	puffs = puffs.filter(func(p): return p.age < float(p.get("life", 3.2)))
	if sim == null:
		return
	for f in sim.flights:
		var prev = _prev_state.get(f.id, -1)
		if not attract and prev != f.state:
			var gain := clampf(1.0 - (f.pos.distance_to(cam.position) * cam.zoom.x) / 1500.0, 0.15, 1.0)
			if prev == Sim.S.FINAL and f.state == Sim.S.ROLLOUT:
				Sfx.play("touchdown", 1.0, gain)
			elif f.state == Sim.S.TAKEOFF:
				Sfx.play("roar", 1.0, gain * 0.8)
			elif f.state == Sim.S.PUSHBACK:
				Sfx.play("beep", 0.9, gain)
				Sfx.play("tug", 1.0, gain * 0.7)
		if not attract and prev == Sim.S.TAKEOFF and f.state == Sim.S.CLIMB:
			var on_time: bool = sim.t - f.std <= Sim.OTP_LIMIT
			popups.append({"p": f.pos, "text": "DEPARTED  ON TIME" if on_time else "DEPARTED  LATE", "col": UIKit.GOOD if on_time else UIKit.AMBER, "age": 0.0})
			var dgain := clampf(1.0 - (f.pos.distance_to(cam.position) * cam.zoom.x) / 1500.0, 0.15, 1.0)
			Sfx.play("depart", 1.0, dgain * 0.6)
		elif not attract and prev == Sim.S.FINAL and f.state == Sim.S.ROLLOUT:
			popups.append({"p": f.pos, "text": "LANDED", "col": UIKit.BLUE, "age": 0.0})
		if prev == Sim.S.FINAL and f.state == Sim.S.ROLLOUT and not Game.setting("reduce_motion"):
			var dirv := Vector2.from_angle(f.heading)
			var side := dirv.orthogonal()
			# two dark rubber streaks and a thin puff of tyre smoke from each main gear
			for sg in [-1.0, 1.0]:
				puffs.append({"p": f.pos + side * sg * 6.0, "age": 0.0, "v": Vector2.ZERO, "r": 0.0, "line": dirv * 70.0, "life": 9.0})
				for i in 5:
					puffs.append({"p": f.pos + side * sg * 6.0 + dirv * randf_range(0.0, 50.0), "age": -randf_range(0.0, 0.4), "v": side * sg * randf_range(1.0, 5.0) + dirv * randf_range(2.0, 8.0), "r": randf_range(2.5, 5.5), "life": 2.4})
		_prev_state[f.id] = f.state
		_track_trail(f)


func _draw_puffs() -> void:
	for p in puffs:
		if p.age < 0.0:
			continue
		var life: float = p.get("life", 3.2)
		var k: float = p.age / life
		if p.has("line"):
			draw_line(p.p, p.p + p.line, Color(0.03, 0.03, 0.04, 0.38 * (1.0 - k)), 2.2, true)
			continue
		var pos: Vector2 = p.p + p.v * p.age
		draw_circle(pos, p.r * (1.0 + 2.0 * k), Color(0.88, 0.88, 0.9, 0.22 * (1.0 - k) * (1.0 - k)))


## Floating notes that rise from an aircraft and fade: a small visual reward for a landing or an on-time departure.
func _draw_popups(px: float) -> void:
	var font := UIKit.font(true)
	for pp in popups:
		var k: float = pp.age / 2.4
		var a := 1.0 - k * k
		draw_set_transform(pp.p + Vector2(0.0, -(34.0 + 80.0 * k) * px), 0.0, Vector2(px, px))
		draw_string(font, Vector2(1, 1), pp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.6 * a))
		draw_string(font, Vector2.ZERO, pp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(pp.col, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Keeps a short history of where an airborne aircraft has been, so its path reads as a ribbon.
func _track_trail(f: Sim.Flight) -> void:
	var up: bool = f.state in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.CLIMB] or (f.state == Sim.S.FINAL and f.alt > 5.0)
	if not up or attract:
		trails.erase(f.id)
		return
	var tr: Array = trails.get(f.id, [])
	if tr.is_empty() or tr[tr.size() - 1].distance_to(f.pos) > 60.0:
		tr.append(f.pos)
		if tr.size() > 30:
			tr.remove_at(0)
	trails[f.id] = tr


func _draw_trails(px: float) -> void:
	if Game.setting("reduce_motion"):
		return
	for id in trails:
		var tr: Array = trails[id]
		if tr.size() < 2:
			continue
		var pts := PackedVector2Array(tr)
		var tc: Color = Game.trail_color()
		var cols := PackedColorArray()
		for i in pts.size():
			cols.append(Color(tc, 0.42 * float(i) / float(pts.size() - 1)))
		draw_polyline_colors(pts, cols, 2.4 * px, true)


## Corner brackets: marks an aircraft that is selected or needs attention without painting circles over the airfield.
func _brackets(c: Vector2, r: float, col: Color, w: float) -> void:
	var l := r * 0.55
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(sx * r, sy * r)
			draw_polyline(PackedVector2Array([corner + Vector2(-sx * l, 0.0), corner, corner + Vector2(0.0, -sy * l)]), col, w, true)


func _zoom_at(factor: float, mouse: Vector2) -> void:
	var vs := get_viewport_rect().size
	var before := _tpos + (mouse - vs * 0.5) / _tzoom
	_tzoom = clampf(_tzoom * factor, 0.06, 2.2)
	_tpos = before - (mouse - vs * 0.5) / _tzoom


func _hover(mouse: Vector2) -> void:
	hover_stand = -1
	if sim == null:
		return
	var best := 16.0
	for s in sim.stands:
		var d := world_to_screen(s.ap.pos).distance_to(mouse)
		if d < best:
			best = d
			hover_stand = s.idx


func _click(mouse: Vector2) -> void:
	if sim == null:
		return
	var hit: Sim.Flight = overlay.indicator_at(mouse)
	if hit != null:
		select(hit)
		_tpos = hit.pos
		return
	var best: Sim.Flight = null
	var best_d := 1e9
	for f in sim.flights:
		if f.state == Sim.S.PENDING or f.state == Sim.S.DONE:
			continue
		var d := world_to_screen(f.pos).distance_to(mouse)
		var info: Dictionary = Sim.TYPES[f.type]
		var rr := maxf(16.0, info.len * cam.zoom.x * 0.5)
		if d < rr and d < best_d:
			best_d = d
			best = f
	if best != null:
		select(best)
		return
	var f := selected()
	if f != null and hover_stand >= 0:
		if f.state in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAXI_IN]:
			if sim.cmd_set_stand(f, hover_stand):
				sim.alert("%s assigned to stand %s." % [f.call_in, sim.stands[hover_stand].ap.name], "info")
			else:
				sim.alert("Stand %s is not available." % sim.stands[hover_stand].ap.name, "warn")
			return
	if f != null:
		var wp := screen_to_world(mouse)
		for r in sim.rwys:
			var cp := Geometry2D.get_closest_point_to_segment(wp, r.d.a, r.d.b)
			if world_to_screen(cp).distance_to(mouse) < 26.0:
				if f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared:
					if sim.cmd_clear_arrival(f, r.idx):
						sim.alert("%s cleared to land RWY %s." % [f.call_in, sim.rwy_label(r)], "good")
				elif f.state == Sim.S.READY:
					if sim.cmd_clear_departure(f, r.idx):
						sim.alert("%s pushing back for RWY %s." % [f.call_out, sim.rwy_label(r)], "good")
				return
	select(null)


# ------------------------------------------------------------------ drawing

func _plane_poly(ratio: float) -> PackedVector2Array:
	var key := int(ratio * 100.0)
	if not _poly_cache.has(key):
		_poly_cache[key] = UIKit.plane_poly(ratio)
	return _poly_cache[key]


func _p(name: String, t0: int) -> void:
	prof[name] = int(prof.get(name, 0)) + (Time.get_ticks_usec() - t0)


func _draw() -> void:
	if sim == null:
		return
	var tt := Time.get_ticks_usec()
	var px := 1.0 / maxf(cam.zoom.x, 0.001)
	_draw_runway_state(px)
	_draw_wet_shine()
	_draw_trails(px)
	_p("runway_state", tt)
	tt = Time.get_ticks_usec()
	_draw_stands(px)
	_draw_hold(px)
	_p("stands", tt)
	tt = Time.get_ticks_usec()
	var sel := selected()
	if sel != null and sel.path.size() > 1 and sel.pi < sel.path.size():
		var pts := PackedVector2Array()
		pts.append(sel.pos)
		for i in range(sel.pi, sel.path.size()):
			pts.append(sel.path[i])
		if pts.size() > 1:
			draw_polyline(pts, Color(1, 1, 1, 0.55), 1.6 * px, true)
	var list: Array = []
	for f in sim.flights:
		if f.state != Sim.S.PENDING and f.state != Sim.S.DONE:
			list.append(f)
	list.sort_custom(func(a, b): return a.alt < b.alt)
	var vs3 := get_viewport_rect().size
	var vis_rect := Rect2(cam.position - vs3 / (2.0 * cam.zoom.x), vs3 / cam.zoom.x).grow(260.0)
	_p("sort", tt)
	tt = Time.get_ticks_usec()
	for f in list:
		if vis_rect.has_point(f.pos) or f.id == selected_id or f.emergency:
			_draw_plane(f, px)
	_p("planes", tt)
	tt = Time.get_ticks_usec()
	_draw_puffs()
	_draw_popups(px)
	_p("puffs", tt)


func _draw_wet_shine() -> void:
	# rain leaves the runways glossy: a soft sheen with a moving reflection streak
	if sim.storm < 0.2:
		return
	for r in sim.rwys:
		draw_line(r.d.a, r.d.b, Color(0.72, 0.82, 1.0, 0.10 * sim.storm), 44.0, true)
		if not Game.setting("reduce_motion"):
			var u: Vector2 = r.d.u
			var off := fmod(_time * 260.0, r.d.len)
			draw_line(r.d.a + u * off, r.d.a + u * minf(off + 420.0, r.d.len), Color(0.9, 0.95, 1.0, 0.10 * sim.storm), 10.0, true)


func _draw_hold(px: float) -> void:
	var sel := selected()
	if sel == null or sel.state != Sim.S.HOLDING:
		return
	var c := sim.hold_center()
	for i in 48:
		var a0 := i * TAU / 48.0
		draw_arc(c, Sim.HOLD_R, a0, a0 + TAU / 48.0 * 0.5, 4, Color(UIKit.BLUE, 0.35), 1.6 * px, true)


func _draw_runway_state(px: float) -> void:
	for r in sim.rwys:
		var a: Vector2 = r.d.a
		var b: Vector2 = r.d.b
		var u: Vector2 = r.d.u
		var th := sim.thr(r)
		var du := sim.udir(r)
		draw_line(th - du * 5600.0, th, Color(UIKit.BLUE, 0.05), 60.0, true)
		var ch := 0.0
		while ch < 5200.0:
			var p := th - du * (ch + 300.0)
			var n := du.orthogonal() * 26.0
			draw_polyline(PackedVector2Array([p - du * 40.0 + n, p, p - du * 40.0 - n]), Color(UIKit.BLUE, 0.13), 1.4 * px, true)
			ch += 450.0
		var col := Color(0, 0, 0, 0)
		if r.closed_until > sim.t:
			col = Color(UIKit.BAD, 0.35 + 0.15 * sin(_time * 6.0))
		elif r.occupant != -1:
			col = Color(UIKit.AMBER, 0.20)
		elif r.reserved != -1:
			col = Color(UIKit.GOOD, 0.16)
		if col.a > 0.0:
			draw_line(a, b, col, 58.0, true)
		if r.closed_until > sim.t:
			var d := 0.0
			while d < r.d.len:
				var p := a + u * d
				draw_line(p - u.orthogonal() * 18.0, p + u.orthogonal() * 18.0 + u * 24.0, Color(UIKit.BAD, 0.75), 3.0, true)
				d += 90.0


func _draw_stands(px: float) -> void:
	var sel := selected()
	var show_free := sel != null and sel.state in [Sim.S.INBOUND, Sim.S.HOLDING, Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAXI_IN]
	var rad := maxf(7.0, 4.6 * px)
	for s in sim.stands:
		var p: Vector2 = s.ap.pos
		var free: bool = s.occ == -1 and s.res == -1
		var col: Color = Color(0.95, 0.5, 0.08) if s.ap.contact else Color(0.12, 0.4, 0.8)
		var box := Rect2(p - Vector2(rad, rad) * 0.6, Vector2(rad, rad) * 1.2)
		if free:
			if show_free or s.idx == hover_stand:
				draw_rect(box, Color(col, 0.85))
				draw_rect(box, Color(col.darkened(0.45), 0.95), false, 1.3 * px)
			else:
				draw_rect(box, Color(col, 0.42))
			if show_free:
				_brackets(p, rad * (1.5 + 0.12 * sin(_time * 4.0)), Color(0.1, 0.75, 0.35, 0.95), 2.0 * px)
		elif s.res != -1 and s.occ == -1:
			draw_rect(box, Color(UIKit.GOOD, 0.85))
		if s.idx == hover_stand:
			_brackets(p, rad * 1.9, Color(0.05, 0.1, 0.2, 0.95), 2.0 * px)


func _draw_plane(f: Sim.Flight, px: float) -> void:
	var t_body := Time.get_ticks_usec()
	_draw_plane_body(f, px)
	_p("plane_total", t_body)


func _draw_plane_body(f: Sim.Flight, px: float) -> void:
	var info: Dictionary = Sim.TYPES[f.type]
	var lcol: Color = Game.livery(f.col)
	var L: float = info.len
	var vis: float = maxf(L, 27.0 * px * (0.72 + 0.3 * L / 40.0)) * (1.0 + f.alt * 0.00022)   # higher = nearer the camera = larger
	var shp := UIKit.plane_shape(f.type, info.span / L)
	var poly: PackedVector2Array = shp.poly
	var fuse: PackedVector2Array = shp.fuse
	var tail: PackedVector2Array = shp.tail
	var tk: String = f.type
	var wy: float = info.span / L * 0.5
	var sel := f.id == selected_id
	if vis * cam.zoom.x < 34.0 and not sel:
		# small on screen: shaded wings, fuselage and tail in a handful of draw commands
		var lift2 := f.alt * 0.16
		var off2 := Vector2(1.0, 0.8).normalized() * (vis * 0.075 + lift2)
		draw_set_transform(f.pos + off2, f.heading, Vector2(vis, vis))
		draw_mesh(_mesh("lod" + tk, poly, _flat(poly)), null, Transform2D.IDENTITY, Color(0.03, 0.04, 0.07, 0.30 if f.alt < 5.0 else 0.2))
		draw_set_transform(f.pos, f.heading, Vector2(vis, vis))
		draw_mesh(_mesh("w" + tk, poly, _shade(poly, wy, 0.55, tk)), null)
		draw_mesh(_mesh("fuse" + tk, fuse, _shade(fuse, 0.05, 1.0, "f" + tk)), null)
		draw_mesh(_mesh("tail" + tk, tail, _flat(tail)), null, Transform2D.IDENTITY, lcol)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if needs_action(f) or f.emergency:
			_brackets(f.pos, maxf(vis * 0.6, 15.0 * px), Color(UIKit.AMBER if not f.emergency else UIKit.BAD, 0.95), 2.2 * px)
		if f.state == Sim.S.PARKED or f.state == Sim.S.PUSHBACK:
			_draw_service(f, px)
		return
	# long soft shadow, sun from the north-west
	var lift := f.alt * 0.16
	var off := Vector2(1.0, 0.8).normalized() * (vis * 0.075 + lift)
	draw_set_transform(f.pos + off, f.heading, Vector2(vis, vis))
	draw_mesh(_mesh("lod" + tk, poly, _flat(poly)), null, Transform2D.IDENTITY, Color(0.03, 0.04, 0.07, 0.30 if f.alt < 5.0 else 0.2))
	draw_set_transform(f.pos, f.heading, Vector2(vis, vis))
	draw_mesh(_mesh("w" + tk, poly, _shade(poly, wy, 0.55, tk)), null)
	draw_polyline(shp.closed, Color(0.22, 0.25, 0.32, 0.6), 1.0 * px / vis, true)
	draw_mesh(_mesh("fuse" + tk, fuse, _shade(fuse, 0.05, 1.0, "f" + tk)), null)
	draw_line(Vector2(0.36, -0.020), Vector2(-0.26, -0.026), Color(1, 1, 1, 0.55), 0.009, true)
	if vis * cam.zoom.x > 26.0:
		for wi in 14:
			draw_circle(Vector2(0.30 - wi * 0.038, -0.004), 0.0042, Color(0.12, 0.16, 0.24, 0.85))
	draw_mesh(_mesh("tail" + tk, tail, _flat(tail)), null, Transform2D.IDENTITY, lcol)
	draw_line(Vector2(-0.46, 0), Vector2(-0.22, 0), lcol.lightened(0.15), 0.05, true)
	for sg in [-1, 1]:
		draw_line(Vector2(-0.22, sg * 0.028), Vector2(0.40, sg * 0.028), lcol, 0.010, true)
		var es: Dictionary = shp.s
		var ec := Vector2(es.ex, sg * wy * es.ey)
		draw_circle(ec, es.er, Color(0.50, 0.53, 0.58))
		draw_circle(ec + Vector2(0.014, 0.0), es.er * 0.6, Color(0.16, 0.18, 0.22))
		if es.prop:
			draw_circle(ec + Vector2(0.05, 0.0), es.er * 1.9, Color(0.75, 0.8, 0.86, 0.22))
		draw_circle(Vector2(-0.03, sg * wy * 0.98), 0.024, lcol)
	draw_mesh(_mesh("cockpit", _COCKPIT, _flat(_COCKPIT)), null, Transform2D.IDENTITY, Color(0.12, 0.17, 0.26))
	if night > 0.4:
		var blink := 0.5 + 0.5 * sin(_time * 5.0 + f.id)
		draw_circle(Vector2(-0.03, -wy * 0.98), 0.03, Color(1.0, 0.15, 0.15, 0.95))
		draw_circle(Vector2(-0.03, wy * 0.98), 0.03, Color(0.15, 1.0, 0.3, 0.95))
		draw_circle(Vector2(0.0, 0.0), 0.04 * blink, Color(1.0, 0.1, 0.1, 0.9 * blink))
	if night > 0.35 and f.state in [Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAKEOFF, Sim.S.TAXI_IN, Sim.S.TAXI_OUT, Sim.S.LINEUP, Sim.S.CLIMB]:
		var reach := 1.9 if f.state in [Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAKEOFF, Sim.S.CLIMB] else 0.9
		var warm := Color(1.0, 0.96, 0.82)
		draw_polygon(PackedVector2Array([Vector2(0.48, -0.03), Vector2(0.48, 0.03), Vector2(0.48 + reach, 0.34 * reach), Vector2(0.48 + reach, -0.34 * reach)]),
			PackedColorArray([Color(warm, 0.42), Color(warm, 0.42), Color(warm, 0.0), Color(warm, 0.0)]))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ring := UIKit.BLUE
	if f.state in [Sim.S.PARKED, Sim.S.READY, Sim.S.PUSHBACK, Sim.S.TAXI_OUT, Sim.S.HOLD_SHORT, Sim.S.LINEUP, Sim.S.TAKEOFF, Sim.S.CLIMB]:
		ring = UIKit.AMBER
	if f.vip:
		ring = UIKit.VIOLET
	if f.emergency:
		ring = UIKit.BAD
	var needs := needs_action(f)
	if sel or f.emergency or needs:
		var pulse := 0.5 + 0.5 * sin(_time * (8.0 if f.emergency else 4.0))
		var rr := maxf(vis * 0.6, 15.0 * px) + (3.0 * px * pulse if (needs or f.emergency) else 0.0)
		_brackets(f.pos, rr, Color(0, 0, 0, 0.35), (4.2 if sel else 3.2) * px)
		_brackets(f.pos, rr, Color(Color.WHITE if sel else ring, 0.98 if sel else 0.55 + 0.45 * pulse), (2.4 if sel else 1.9) * px)
	if f.state == Sim.S.PARKED or f.state == Sim.S.PUSHBACK:
		var ts := Time.get_ticks_usec()
		_draw_service(f, px)
		_p("service", ts)


func _veh(f: Sim.Flight, local: Vector2, size: Vector2, col: Color, sc: float, rot: float = 0.0, arrive: float = 1.0, kind: String = "box") -> void:
	var L: float = Sim.TYPES[f.type].len
	# vehicles are drawn larger than life when zoomed out, so a bus is still a recognisable bus at normal zoom
	sc = clampf(11.0 / maxf(size.x * cam.zoom.x, 0.1), maxf(sc, 1.0), 4.5)
	var rest := f.pos + (local * L).rotated(f.heading)
	var wpos := rest
	var ang := f.heading + rot
	var d := (1.0 - arrive) * 1.85 * L
	if d > 0.0:
		# drive in from behind the aircraft along the service lane, then turn in towards it
		var lat := Vector2(0.0, signf(local.y)).rotated(f.heading)
		var back := Vector2(-1.0, 0.0).rotated(f.heading)
		var leg := 0.95 * L
		var move_dir := -lat
		if d <= leg:
			wpos = rest + lat * d
		else:
			wpos = rest + lat * leg + back * (d - leg)
			move_dir = -back
		ang = lerp_angle(f.heading + rot, move_dir.angle(), clampf(d / (0.12 * L), 0.0, 1.0))
	draw_set_transform(wpos + Vector2(3, 3) * sc, ang, Vector2(sc, sc))
	draw_rect(Rect2(-size * 0.5, size), Color(0, 0, 0, 0.25))
	draw_set_transform(wpos, ang, Vector2(sc, sc))
	_vehicle_shape(kind, size, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The vehicles, drawn in local metres with +x as the front. Colours follow airport ground-equipment convention:
## yellow tug, white bus with a blue stripe, orange baggage tractor with grey carts, red fuel truck with a silver tank.
func _vehicle_shape(kind: String, size: Vector2, col: Color) -> void:
	var r := Rect2(-size * 0.5, size)
	var dark := Color(0.09, 0.11, 0.15)
	match kind:
		"tug":
			draw_rect(r, col)
			draw_rect(Rect2(r.position.x, r.position.y, size.x * 0.10, size.y), Color(0.12, 0.12, 0.14))                       # bumper
			draw_rect(Rect2(r.position.x + size.x * 0.52, r.position.y + size.y * 0.14, size.x * 0.28, size.y * 0.72), dark)    # cab glass
			var beat := 0.5 + 0.5 * sin(_time * 8.0)
			draw_rect(Rect2(-size.x * 0.06, -size.y * 0.12, size.x * 0.12, size.y * 0.24), Color(1.0, 0.55 + 0.4 * beat, 0.1))  # beacon
		"bus":
			draw_rect(r, Color(0.95, 0.96, 0.98))
			draw_rect(Rect2(r.position.x, r.position.y + size.y * 0.64, size.x, size.y * 0.20), Color(0.16, 0.42, 0.84))        # stripe
			var wins := maxi(int(size.x / 1.5), 3)
			var ww := size.x * 0.80 / float(wins)
			for k in wins:
				draw_rect(Rect2(r.position.x + size.x * 0.10 + k * ww, r.position.y + size.y * 0.14, ww * 0.78, size.y * 0.34), dark)
			draw_rect(Rect2(r.end.x - size.x * 0.07, r.position.y + size.y * 0.1, size.x * 0.07, size.y * 0.8), dark)           # windscreen
		"bag":
			# a tractor and two baggage carts on drawbars
			var tw := size.x * 0.28
			var cw := size.x * 0.32
			var front := r.end.x
			draw_rect(Rect2(front - tw, r.position.y + size.y * 0.1, tw, size.y * 0.8), col)                                    # tractor
			draw_rect(Rect2(front - tw * 0.45, r.position.y + size.y * 0.22, tw * 0.3, size.y * 0.56), dark)                    # cab
			for c in 2:
				var cx := front - tw - size.x * 0.05 - (c + 1) * cw - c * size.x * 0.03
				draw_rect(Rect2(cx, r.position.y + size.y * 0.06, cw, size.y * 0.88), Color(0.60, 0.63, 0.68))
				draw_rect(Rect2(cx + cw * 0.12, r.position.y + size.y * 0.18, cw * 0.76, size.y * 0.64), Color(0.46, 0.50, 0.56))   # load
				draw_line(Vector2(cx + cw, 0), Vector2(cx + cw + size.x * 0.05, 0), dark, size.y * 0.06)                       # drawbar
		"fuel":
			var cab := size.x * 0.24
			draw_rect(Rect2(r.end.x - cab, r.position.y, cab, size.y), col)                                                    # red cab
			draw_rect(Rect2(r.end.x - cab * 0.55, r.position.y + size.y * 0.16, cab * 0.4, size.y * 0.68), dark)
			draw_rect(Rect2(r.position.x, r.position.y + size.y * 0.06, size.x - cab - size.x * 0.02, size.y * 0.88), Color(0.80, 0.83, 0.88))   # tank
			draw_rect(Rect2(r.position.x, -size.y * 0.10, size.x - cab - size.x * 0.02, size.y * 0.20), Color(0.88, 0.2, 0.18))                 # stripe
			draw_rect(Rect2(r.position.x + size.x * 0.05, r.position.y + size.y * 0.06, size.x * 0.05, size.y * 0.88), Color(0.45, 0.48, 0.54)) # rear band
		_:
			draw_rect(r, col)
			draw_rect(Rect2(r.position, Vector2(size.x * 0.28, size.y)), col.darkened(0.25))
	draw_rect(r, Color(0, 0, 0, 0.38), false, 0.22)


func _draw_service(f: Sim.Flight, px: float) -> void:
	var z := cam.zoom.x
	if z < 0.14:
		return
	var sc := clampf(0.30 / z, 1.0, 2.6)
	var L: float = Sim.TYPES[f.type].len
	var wy: float = Sim.TYPES[f.type].span / L * 0.5
	if f.state == Sim.S.PUSHBACK:
		var nose := f.pos + (Vector2(0.5, 0.0) * L).rotated(f.heading)
		var tug := f.pos + (Vector2(0.56, 0.0) * L).rotated(f.heading)
		draw_line(nose, tug, Color(0.1, 0.1, 0.12), maxf(0.5, 0.25 * 11.0 * px * 0.3), true)       # the towbar
		_veh(f, Vector2(0.56, 0.0), Vector2(5.5, 2.8), Color(0.98, 0.78, 0.08), sc, 0.0, 1.0, "tug")
		return
	var st: Sim.Stand = sim.stands[f.stand] if f.stand >= 0 else null
	var contact: bool = st != null and st.ap.contact
	for tr in f.tracks:
		if tr.i >= tr.stages.size():
			continue
		var s: Dictionary = tr.stages[tr.i]
		var active: bool = s.res == "" or s.held
		if sim.lightning and (s.res != "" or f.remote):
			active = false
		if not active:
			continue
		var arr := _arrive(s)
		match s.n:
			"DEBOARD", "BOARD":
				if contact:
					_bridge(f, sc, s.n == "BOARD")
				else:
					_veh(f, Vector2(0.28, -0.20), Vector2(12.0, 3.0), Color(0.95, 0.96, 0.98), sc, PI * 0.5, arr, "bus")
			"UNLOAD", "LOAD":
				_veh(f, Vector2(-0.18, 0.17), Vector2(10.5, 2.3), Color(0.95, 0.5, 0.1), sc, 0.0, arr, "bag")
			"FUEL":
				_veh(f, Vector2(0.02, wy * 0.62), Vector2(9.5, 2.8), Color(0.88, 0.2, 0.18), sc, PI * 0.5, arr, "fuel")


func _arrive(s: Dictionary) -> float:
	# 0 when a crew vehicle is far away, 1 when it is at the aircraft (eases in at the start, out at the end)
	if Game.setting("reduce_motion"):
		return 1.0
	var k := clampf(minf(float(s.p), float(s.d) - float(s.p)) / 30.0, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _bridge(f: Sim.Flight, sc: float, boarding: bool = true) -> void:
	var L: float = Sim.TYPES[f.type].len
	var anchor := Vector2.INF
	var cached = _anchor_cache.get(f.id)
	if cached != null and cached.pos.distance_to(f.pos) < 20.0:
		anchor = cached.anchor
	else:
		var best := 140.0
		for jb in ap.jet_bridges:
			for p in jb:
				var d: float = p.distance_to(f.pos)
				if d < best:
					best = d
					anchor = p
		_anchor_cache[f.id] = {"pos": f.pos, "anchor": anchor}
	if anchor == Vector2.INF:
		return
	var rel := (anchor - f.pos).rotated(-f.heading)
	var side := -1.0 if rel.y < 0.0 else 1.0
	var door := f.pos + (Vector2(0.30, 0.045 * side) * L).rotated(f.heading)
	draw_line(anchor + Vector2(4, 4), door + Vector2(4, 4), Color(0, 0, 0, 0.25), 5.0 * sc, true)
	draw_line(anchor, door, Color(0.84, 0.86, 0.9), 4.4 * sc, true)
	draw_line(anchor, door, Color(0.55, 0.6, 0.68), 1.2 * sc, true)
	draw_circle(door, 3.2 * sc, Color(0.35, 0.4, 0.48))
	# passengers stream along the bridge: towards the aircraft when boarding, away when deplaning
	if not Game.setting("reduce_motion"):
		for i in 7:
			var ph := fmod(_time * 0.55 + float(i) / 7.0 + float(f.id % 5) * 0.13, 1.0)
			var tpos := ph if boarding else 1.0 - ph
			var pp := anchor.lerp(door, tpos)
			draw_circle(pp + Vector2(0.6, 0.8) * sc, 1.7 * sc, Color(0, 0, 0, 0.3))
			draw_circle(pp, 1.6 * sc, [Color("e8c170"), Color("7fb2e5"), Color("e07a6a"), Color("9fd4a0")][(i + f.id) % 4])


var _mesh_cache := {}
var _shade_cache := {}
var _anchor_cache := {}


var _TAIL := PackedVector2Array([Vector2(-0.30, 0.04), Vector2(-0.45, 0.19), Vector2(-0.50, 0.19), Vector2(-0.49, 0.03), Vector2(-0.49, -0.03), Vector2(-0.50, -0.19), Vector2(-0.45, -0.19), Vector2(-0.30, -0.04)])
var _COCKPIT := PackedVector2Array([Vector2(0.395, -0.022), Vector2(0.45, -0.014), Vector2(0.45, 0.014), Vector2(0.395, 0.022)])
var _closed_cache := {}


func _closed_cached(poly: PackedVector2Array) -> PackedVector2Array:
	var key := poly.size()
	if not _closed_cache.has(key):
		_closed_cache[key] = UIKit.closed(poly)
	return _closed_cache[key]


func _mesh(key: String, pts: PackedVector2Array, cols: PackedColorArray) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(pts)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh_cache[key] = m
	return m


func _flat(pts: PackedVector2Array) -> PackedColorArray:
	var c := PackedColorArray()
	for i in pts.size():
		c.append(Color.WHITE)
	return c


func _shade(poly: PackedVector2Array, half_w: float, strength: float, tag: String = "") -> PackedColorArray:
	var key := "%s_%d_%d_%d" % [tag, poly.size(), int(half_w * 1000.0), int(strength * 100.0)]
	if _shade_cache.has(key):
		return _shade_cache[key]
	# light from the top-left: lit on the -y side, darker towards the far edge and the tips
	var out := PackedColorArray()
	for p in poly:
		var across := clampf(absf(p.y) / maxf(half_w, 0.001), 0.0, 1.0)
		var lit := clampf(0.5 - p.y / maxf(half_w, 0.001) * 0.5, 0.0, 1.0)
		var base := Color(0.97, 0.98, 1.0).lerp(Color(0.60, 0.65, 0.74), across * strength)
		out.append(base.lerp(Color.WHITE, lit * 0.18 * strength).darkened((1.0 - lit) * 0.10 * strength))
	_shade_cache[key] = out
	return out


func needs_action(f: Sim.Flight) -> bool:
	return (f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared) or f.state == Sim.S.READY


class MapOverlay extends Control:
	var map

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if map == null or map.ap == null:
			return
		var z: float = map.cam.zoom.x
		if z > 0.1:
			for km in [1, 2, 3, 4, 5]:
				var rp: Vector2 = map.world_to_screen(Vector2(0, -km * 1000.0))
				UIKit.mtext(self, "%d KM" % km, rp + Vector2(6, -4), 10, Color(0.8, 0.93, 1.0, 0.5))
		if z > 0.12:
			for l in map.layer.terminal_labels:
				if not l.big and z < 0.5:
					continue
				var p: Vector2 = map.world_to_screen(l.pos)
				var tw: float = UIKit.text_w(l.text, 12, true) + 3.0 * l.text.length() + 18.0
				var lp := p + Vector2(-tw * 0.5, 40.0)
				draw_rect(Rect2(lp + Vector2(-8.0, -15.0), Vector2(tw + 12.0, 24.0)), Color(0.06, 0.07, 0.09, 0.78))
				draw_rect(Rect2(lp + Vector2(-8.0, -15.0), Vector2(2.0, 24.0)), Color(UIKit.ACCENT, 0.8))
				UIKit.tracked(self, l.text, lp, 12, Color(0.97, 0.9, 0.7, 0.95), 3.0)
		if map.sim != null:
			for r in map.sim.rwys:
				var th: Vector2 = map.sim.thr(r)
				var du: Vector2 = map.sim.udir(r)
				var far: Vector2 = r.d.b if map.sim.dir_sign > 0 else r.d.a
				_tag(map.world_to_screen(th - du * 420.0), map.sim.rwy_label(r), UIKit.ACCENT)
				_tag(map.world_to_screen(far + du * 420.0), map.sim.rwy_label(r, -map.sim.dir_sign), UIKit.INK3)
			var t1 := Time.get_ticks_usec()
			_flight_labels(z)
			map._p("o_labels", t1)
			t1 = Time.get_ticks_usec()
			_stand_names(z)
			_indicators()
			map._p("o_stand_ind", t1)

	var _ind: Array = []

	func indicator_at(mouse: Vector2):
		for it in _ind:
			if it.rect.has_point(mouse):
				return it.f
		return null

	func _indicators() -> void:
		_ind = []
		var vs := get_viewport_rect().size
		var safe := Rect2(24.0, 104.0, vs.x - 24.0 - 410.0, vs.y - 104.0 - 24.0)
		var centre := safe.get_center()
		for f in map.sim.flights:
			if not (f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared) and not f.emergency:
				continue
			if f.state == Sim.S.DONE or f.state == Sim.S.PENDING:
				continue
			var p: Vector2 = map.world_to_screen(f.pos)
			if safe.has_point(p):
				continue
			var d := p - centre
			var k := minf(safe.size.x * 0.5 / maxf(absf(d.x), 0.001), safe.size.y * 0.5 / maxf(absf(d.y), 0.001))
			var q := centre + d * k
			var col: Color = UIKit.BAD if f.emergency else UIKit.AMBER
			var w := UIKit.text_w(f.call_in, 12, true) + 38.0
			var r := Rect2(q - Vector2(w * 0.5, 13.0), Vector2(w, 26.0))
			r.position.x = clampf(r.position.x, safe.position.x, safe.end.x - w)
			r.position.y = clampf(r.position.y, safe.position.y, safe.end.y - 26.0)
			draw_colored_polygon(UIKit.chamfer(r, 6.0), Color(0.04, 0.07, 0.12, 0.92))
			draw_polyline(UIKit.closed(UIKit.chamfer(r, 6.0)), col, 1.5, true)
			var a := d.normalized()
			var tip := r.get_center() + a * (w * 0.5 + 2.0)
			var ctr := r.get_center()
			UIKit.icon(self, "plane", Vector2(r.position.x + 15.0, ctr.y), 15, col, 1.4)
			UIKit.text(self, f.call_in, Vector2(r.position.x + 28.0, ctr.y + 4.5), 12, UIKit.INK, true)
			var edge := ctr + a * (w * 0.5 + 6.0)
			draw_colored_polygon(PackedVector2Array([edge + a * 7.0, edge + a.orthogonal() * 5.0, edge - a.orthogonal() * 5.0]), col)
			_ind.append({"f": f, "rect": r})

	func _tag(p: Vector2, s: String, col: Color) -> void:
		var w := UIKit.mtext_w(s, 14) + 22.0
		var r := Rect2(p - Vector2(w * 0.5, 12), Vector2(w, 24))
		draw_colored_polygon(UIKit.chamfer(Rect2(r.position + Vector2(2, 3), r.size), 6.0), Color(0, 0, 0, 0.45))
		draw_colored_polygon(UIKit.chamfer(r, 6.0), Color(0.04, 0.07, 0.12, 0.94))
		draw_polyline(UIKit.closed(UIKit.chamfer(r, 6.0)), Color(col, 0.85), 1.4, true)
		UIKit.mtext(self, s, Vector2(r.position.x, p.y + 5), 14, Color.WHITE if col != UIKit.INK3 else UIKit.INK2, HORIZONTAL_ALIGNMENT_CENTER, w)

	func _stand_names(z: float) -> void:
		if z < 0.55:
			return
		for s in map.sim.stands:
			var p: Vector2 = map.world_to_screen(s.ap.pos)
			UIKit.text(self, s.ap.name.replace("Bay ", ""), p + Vector2(10, -8), 11, Color(UIKit.INK2, 0.8))

	var _off_cache := {}
	var _off_age := 1.0
	var _off_order: Array = []

	func _flight_labels(z: float) -> void:
		var sim: Sim = map.sim
		var vs := get_viewport_rect().size
		var screen := Rect2(-40.0, -40.0, vs.x + 80.0, vs.y + 80.0)
		var items: Array = []
		for f in sim.flights:
			if f.state == Sim.S.PENDING or f.state == Sim.S.DONE:
				continue
			var p: Vector2 = map.world_to_screen(f.pos)
			if not screen.has_point(p):
				continue
			var sel: bool = f.id == map.selected_id
			var needs: bool = map.needs_action(f)
			var show: bool = sel or f.emergency or needs or z > 0.34 or (z > 0.2 and f.state in [Sim.S.FINAL, Sim.S.ROLLOUT, Sim.S.TAKEOFF, Sim.S.LINEUP])
			if not show:
				continue
			var s: String = f.call_out if (f.onblock_t >= 0.0 and f.state != Sim.S.INBOUND) else f.call_in
			items.append({"f": f, "p": p, "s": s, "sel": sel, "needs": needs, "rank": 2 if sel else (1 if (needs or f.emergency) else 0)})
		items.sort_custom(func(a, b): return a.rank > b.rank)
		# the expensive overlap search runs about six times a second; frames in between reuse its result
		_off_age += get_process_delta_time()
		var recompute := _off_age > 0.16
		if recompute:
			_off_age = 0.0
			_off_cache = {}
		var placed: Array = []
		for it in items:
			var big: bool = it.rank > 0
			var fs := 12 if big else 11
			var w: float = UIKit.mtext_w(it.s, fs) + 22.0
			# the selected flight and ones needing action also carry a status line, so reserve room for it
			var h := 34.0 if (big and z > 0.2) else 20.0
			var base: Vector2 = it.p + Vector2(14, -26)
			var spot := Vector2.ZERO
			if recompute:
				var cands: Array = [Vector2(0, 0), Vector2(0, -24), Vector2(0, 24), Vector2(-w - 28.0, 0), Vector2(0, -48), Vector2(0, 48),
						Vector2(-w - 28.0, -24), Vector2(-w - 28.0, 24), Vector2(0, -72), Vector2(0, 72), Vector2(-w - 28.0, -48), Vector2(-w - 28.0, 48)]
				var found := false
				for o in cands:
					var rr := Rect2(base + o, Vector2(w, h))
					var clash := false
					for q in placed:
						if rr.grow(2.0).intersects(q):
							clash = true
							break
					if not clash:
						spot = o
						found = true
						break
				if not found:
					# an ordinary aircraft whose label has nowhere to go is left unlabelled; labels that matter are never dropped
					spot = Vector2(24.0, -24.0) if big else Vector2(INF, INF)
				_off_cache[it.f.id] = spot
			else:
				spot = _off_cache.get(it.f.id, Vector2.ZERO)
			if is_inf(spot.x):
				continue
			var r := Rect2(base + spot, Vector2(w, h))
			placed.append(r)
			var f: Sim.Flight = it.f
			if spot != Vector2.ZERO:
				draw_line(it.p, Vector2(r.position.x if spot.x >= 0.0 else r.end.x, r.position.y + 10.0), Color(1, 1, 1, 0.55), 1.0, true)
			draw_rect(Rect2(r.position, Vector2(w, 20)), Color(0.03, 0.06, 0.1, 0.92 if it.sel else 0.76))
			draw_rect(Rect2(r.position, Vector2(3, 20)), f.col.lightened(0.35))
			UIKit.mtext(self, it.s, r.position + Vector2(9, 14.5), fs, Color.WHITE if it.sel else (UIKit.INK if big else UIKit.INK2))
			if h > 20.0 and (it.sel or it.needs):
				var sub := ""
				if f.state in [Sim.S.INBOUND, Sim.S.HOLDING] and not f.cleared:
					sub = "AWAITING CLEARANCE"
				elif f.state == Sim.S.READY:
					sub = "READY FOR PUSHBACK"
				if sub != "":
					UIKit.text(self, sub, r.position + Vector2(0, 33), 10, UIKit.AMBER, true)
