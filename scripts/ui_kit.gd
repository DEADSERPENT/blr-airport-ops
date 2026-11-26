class_name UIKit
extends RefCounted
## Deadserpent Studios design system, "Signage & Strips".
## Language: Indian airport wayfinding signs (signage yellow on warm black, hard shadows, bilingual
## Kannada/English labels), paper ATC flight strips, and a split-flap departures board.

# ---- graphite terminal glass, like the information displays in a departures hall
const BG := Color("0b0d11")
const PANEL := Color(0.070, 0.080, 0.095, 0.78)       # #121418
const PANEL_HI := Color(0.105, 0.120, 0.140, 0.92)
const LINE := Color(0.30, 0.34, 0.40, 0.95)           # thin divider
# ---- text on dark displays
const INK := Color("f1f3f7")
const INK2 := Color("b6bfcc")
const INK3 := Color("8c97a8")
# ---- palette
const ACCENT := Color("ffb400")      # FIDS amber: selection, primary actions, key values
const BLUE := Color("3d8bff")        # wayfinding blue: arrivals, information
const AMBER := Color("ff8a1f")       # orange: caution, departures
const GOOD := Color("35c47c")        # green: clear, healthy
const BAD := Color("e5483a")         # vermilion: conflict, low safety
const VIOLET := Color("b48cff")      # VIP
# ---- paper (flight strips, keycaps)
const PAPER := Color("ece3cc")
const PAPER_DK := Color("d6cbae")
const PAPER_INK := Color("17140d")
const PAPER_INK2 := Color("5d5641")

const COND_SCALE := 1.14             # Barlow Condensed runs narrow, so it is drawn a touch larger
const F_BODY := "res://assets/fonts/Barlow-Medium.ttf"
const F_BOLD := "res://assets/fonts/BarlowCondensed-Bold.ttf"
const F_XB := "res://assets/fonts/BarlowCondensed-ExtraBold.ttf"
const F_MONO := "res://assets/fonts/IBMPlexMono-SemiBold.ttf"

static var _font: Font
static var _font_bold: Font
static var _font_xb: Font
static var _mono: Font
static var _tex := {}

const ICON_FILES := {
	"plane": "airplane-tilt", "land": "airplane-landing", "takeoff": "airplane-takeoff", "taxi": "airplane-taxiing",
	"bus": "bus", "bag": "suitcase-rolling", "fuel": "gas-pump", "tug": "tractor", "star": "star", "rain": "cloud-rain",
	"fog": "cloud-fog", "sun": "sun", "moon": "moon", "wind": "wind", "warn": "warning", "check": "check-circle",
	"lock": "lock", "clock": "clock", "bird": "bird", "radar": "broadcast", "stand": "map-pin", "arrow": "arrow-right",
	"gear": "gear", "storm": "lightning", "shield": "shield-check", "briefcase": "briefcase", "help": "question",
}


## 2D vector illustration (SVG in art_src/, rasterised to assets/art2d/). The thin line set is only a fallback.
## Line icons (Phosphor duotone, MIT), rasterised once from SVG and tinted per call.
static func icon_tex(name: String) -> Texture2D:
	var key := "i:" + name
	if _tex.has(key):
		return _tex[key]
	var tex: Texture2D = null
	if ICON_FILES.has(name):
		var vpath := "res://assets/icons/%s.svgdata" % ICON_FILES[name]   # .svgdata: packed as plain text in exports, unlike .svg
		if FileAccess.file_exists(vpath):
			var svg := FileAccess.get_file_as_string(vpath).replace("currentColor", "#ffffff")
			var img := Image.new()
			if img.load_svg_from_string(svg, 0.34) == OK:
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


static func art(name: String) -> Texture2D:
	var key := "a:" + name
	if _tex.has(key):
		return _tex[key]
	var tex: Texture2D = null
	var path := "res://assets/art3d/%s.png" % name
	if ResourceLoader.exists(path):
		tex = load(path)
	_tex[key] = tex
	return tex


## Full-colour SVG (gradients etc.) rasterised at the given pixel width.
static func svg_texture(path: String, width_px: int) -> Texture2D:
	var key := "%s@%d" % [path, width_px]
	if _tex.has(key):
		return _tex[key]
	var tex: Texture2D = null
	if FileAccess.file_exists(path):
		var svg := FileAccess.get_file_as_string(path)
		var probe := Image.new()
		if probe.load_svg_from_string(svg, 1.0) == OK:
			var sc := float(width_px) / float(probe.get_width())
			var img := Image.new()
			if img.load_svg_from_string(svg, sc) == OK:
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


static func _load_fonts() -> void:
	if _font != null:
		return
	var kn := SystemFont.new()
	kn.font_names = PackedStringArray(["Nirmala UI", "Noto Sans Kannada", "Tunga", "Arial Unicode MS"])
	_font = _font_from(F_BODY, "Segoe UI", kn)
	_font_bold = _font_from(F_BOLD, "Segoe UI", kn)
	_font_xb = _font_from(F_XB, "Segoe UI", kn)
	_mono = _font_from(F_MONO, "Consolas", kn)


static func _font_from(path: String, fallback_name: String, kn: Font) -> Font:
	var f: Font = null
	if ResourceLoader.exists(path):
		f = load(path)
	if f == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([fallback_name])
		f = sf
	f.fallbacks = [kn]
	return f


static func font(bold: bool = false) -> Font:
	_load_fonts()
	return _font_bold if bold else _font


static func mono() -> Font:
	_load_fonts()
	return _mono


static func _fs(size: int, bold: bool) -> int:
	return int(round(size * (COND_SCALE if bold else 1.0)))


# ------------------------------------------------------------------ shapes

## Slightly rounded signage plate (name kept for older callers).
static func chamfer(r: Rect2, c: float, _both: bool = true) -> PackedVector2Array:
	var rad := minf(minf(c, 6.0), minf(r.size.x, r.size.y) * 0.5)
	var p := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for cn in corners:
		for i in 4:
			p.append(cn[0] + Vector2.from_angle(cn[1] + float(i) / 3.0 * PI * 0.5) * rad)
	return p


static func closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := PackedVector2Array(p)
	q.append(p[0])
	return q


static func panel(ci: CanvasItem, r: Rect2, accent: Color = ACCENT, fill: Color = PANEL, _c: float = 12.0, ticks: bool = true) -> void:
	# a quiet display panel: soft shadow, translucent graphite face, thin edge, one accent line
	ci.draw_colored_polygon(chamfer(Rect2(r.position + Vector2(0, 4), r.size), 5.0), Color(0, 0, 0, 0.35))
	ci.draw_colored_polygon(chamfer(r, 5.0), fill)
	ci.draw_polyline(closed(chamfer(r, 5.0)), LINE, 1.2, true)
	ci.draw_line(r.position + Vector2(6, 1), Vector2(r.end.x - 6, r.position.y + 1), Color(1, 1, 1, 0.07), 1.0)
	if ticks:
		ci.draw_rect(Rect2(r.position.x + 14.0, r.position.y, 38.0, 3.0), accent)


static func plate_shadow(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_colored_polygon(chamfer(Rect2(r.position + Vector2(2, 3), r.size), 3.0), Color(0, 0, 0, 0.45))


## A solid sign plate (header tabs, labels): face colour, dark inner border.
static func plate(ci: CanvasItem, r: Rect2, face: Color, border: Color = Color(0.07, 0.06, 0.04)) -> void:
	ci.draw_colored_polygon(chamfer(Rect2(r.position + Vector2(0, 4), r.size), 5.0), Color(0, 0, 0, 0.55))
	ci.draw_colored_polygon(chamfer(r, 5.0), face)
	ci.draw_polyline(closed(chamfer(r.grow(-3.0), 3.0)), border, 1.5, true)


static func focus_ring(ci: CanvasItem, r: Rect2) -> void:
	# keyboard focus: a crisp white ring with an amber halo
	ci.draw_polyline(closed(chamfer(r.grow(3.5), 6.0)), Color(1, 1, 1, 0.95), 2.0, true)
	ci.draw_polyline(closed(chamfer(r.grow(6.0), 7.0)), Color(ACCENT, 0.55), 1.5, true)


# ------------------------------------------------------------------ text

static func text(ci: CanvasItem, s: String, pos: Vector2, size: int, color: Color, bold: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	ci.draw_string(font(bold), pos, s, align, width, _fs(size, bold), color)


static func display(ci: CanvasItem, s: String, pos: Vector2, size: int, color: Color, spacing: float = 0.0) -> float:
	# signage display face (Barlow Condensed ExtraBold), optionally letter-spaced
	_load_fonts()
	var x := pos.x
	for ch in s:
		ci.draw_string(_font_xb, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		x += _font_xb.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return x - pos.x


static func display_w(s: String, size: int, spacing: float = 0.0) -> float:
	_load_fonts()
	var w := 0.0
	for ch in s:
		w += _font_xb.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return w


static func tracked(ci: CanvasItem, s: String, pos: Vector2, size: int, color: Color, spacing: float, bold: bool = true) -> float:
	var f := font(bold)
	var fs := _fs(size, bold)
	var x := pos.x
	for ch in s:
		ci.draw_string(f, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + spacing
	return x - pos.x


static func text_w(s: String, size: int, bold: bool = false) -> float:
	return font(bold).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(size, bold)).x


static func mtext(ci: CanvasItem, s: String, pos: Vector2, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	ci.draw_string(mono(), pos, s, align, width, size, color)


static func mtext_w(s: String, size: int) -> float:
	return mono().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func keycap(ci: CanvasItem, s: String, pos: Vector2, size: int = 13) -> float:
	var w := maxf(mtext_w(s, size) + 18.0, 30.0)
	var r := Rect2(pos, Vector2(w, size + 14))
	ci.draw_colored_polygon(chamfer(Rect2(r.position + Vector2(0, 3), r.size), 4.0), Color(0, 0, 0, 0.6))
	ci.draw_colored_polygon(chamfer(r, 4.0), PAPER)
	ci.draw_polyline(closed(chamfer(r, 4.0)), Color(0.07, 0.06, 0.04), 1.5, true)
	mtext(ci, s, Vector2(r.position.x, r.position.y + size + 3), size, PAPER_INK, HORIZONTAL_ALIGNMENT_CENTER, w)
	return w


static func avatar(ci: CanvasItem, c: Vector2, r: float, col: Color, _skin: int = 0) -> void:
	# hexagonal badge with an operator in a headset; colour is the player's chosen avatar colour
	var hexp := PackedVector2Array()
	var inner := PackedVector2Array()
	for k in 6:
		hexp.append(c + Vector2.from_angle(-PI * 0.5 + k * TAU / 6.0) * r)
		inner.append(c + Vector2.from_angle(-PI * 0.5 + k * TAU / 6.0) * r * 0.88)
	ci.draw_colored_polygon(hexp, Color(0.03, 0.05, 0.09))
	ci.draw_colored_polygon(inner, Color(col, 0.18))
	ci.draw_polyline(closed(hexp), col, maxf(2.0, r * 0.04), true)
	var u := r / 64.0
	# the shoulders are clipped to the badge so nothing spills out of the hexagon
	var body := PackedVector2Array([c + Vector2(-48, 64) * u, c + Vector2(-40, 26) * u, c + Vector2(-12, 16) * u, c + Vector2(12, 16) * u, c + Vector2(40, 26) * u, c + Vector2(48, 64) * u])
	for piece in Geometry2D.intersect_polygons(body, inner):
		ci.draw_colored_polygon(piece, Color(col, 0.55))
	ci.draw_circle(c + Vector2(0, -8) * u, 20.0 * u, Color(col, 0.88))
	var white := Color(0.95, 0.97, 1.0)
	ci.draw_arc(c + Vector2(0, -8) * u, 25.0 * u, PI * 1.05, PI * 1.95, 18, white, maxf(2.0, 3.0 * u), true)
	ci.draw_circle(c + Vector2(-25, -4) * u, 6.0 * u, white)
	ci.draw_circle(c + Vector2(25, -4) * u, 6.0 * u, white)
	ci.draw_line(c + Vector2(-25, 0) * u, c + Vector2(-14, 14) * u, white, maxf(1.5, 2.0 * u), true)
	ci.draw_circle(c + Vector2(-13, 15) * u, 3.0 * u, col)


static func meter(ci: CanvasItem, r: Rect2, v: float, color: Color, bg: Color = Color(1, 1, 1, 0.09)) -> void:
	ci.draw_rect(r, bg)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(v, 0.0, 1.0), r.size.y)), color)


static func chip(ci: CanvasItem, s: String, pos: Vector2, color: Color, size: int = 11) -> float:
	# solid sign tag with dark lettering
	var w := text_w(s, size, true) + 14.0
	var r := Rect2(pos, Vector2(w, size + 8))
	ci.draw_colored_polygon(chamfer(r, 3.0), color)
	var lum := color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	text(ci, s, pos + Vector2(7, size + 3), size, Color(0.07, 0.06, 0.04) if lum > 0.42 else Color.WHITE, true)
	return w


static func grade_color(g: String) -> Color:
	match g:
		"S": return Color("ffc400")
		"A": return GOOD
		"B": return BLUE
		"C": return AMBER
	return BAD


static func score_color(v: float) -> Color:
	if v >= 85.0:
		return GOOD
	if v >= 65.0:
		return ACCENT
	if v >= 45.0:
		return AMBER
	return BAD


static func airline_color(c: Color) -> Color:
	return c.lightened(0.25)


# ------------------------------------------------------------------ split-flap row (departures-board digits)

class FlapRow extends RefCounted:
	var cells: Array = []     # {cur, prev, t}
	const FLIP := 0.32

	func set_text(s: String) -> void:
		if cells.size() != s.length():
			cells = []
			for ch in s:
				cells.append({"cur": ch, "prev": ch, "t": 1.0})
			return
		var calm: bool = Game.setting("reduce_motion")
		for i in s.length():
			if cells[i].cur != s[i]:
				cells[i].prev = cells[i].cur
				cells[i].cur = s[i]
				cells[i].t = 1.0 if calm else 0.0

	func tick(dt: float) -> void:
		for c in cells:
			c.t = minf(c.t + dt / FLIP, 1.0)

	func draw(ci: CanvasItem, pos: Vector2, cell: Vector2, fs: int, fg: Color) -> float:
		var f := UIKit.mono()
		var x := pos.x
		for c in cells:
			var narrow: bool = c.cur in [":", ".", " ", "%", "₹", "/"]
			var w := cell.x * (0.62 if narrow else 1.0)
			var r := Rect2(x, pos.y, w, cell.y)
			ci.draw_colored_polygon(UIKit.chamfer(r, 3.0), Color(0.045, 0.04, 0.03))
			var k: float = c.t
			var shown: String = c.prev if k < 0.5 else c.cur
			var sy := absf(cos(k * PI)) if k < 1.0 else 1.0
			var gw := f.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ci.draw_set_transform(Vector2(x + w * 0.5, pos.y + cell.y * 0.5), 0.0, Vector2(1.0, maxf(sy, 0.03)))
			ci.draw_string(f, Vector2(-gw * 0.5, fs * 0.36), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var my := pos.y + cell.y * 0.5
			ci.draw_line(Vector2(x, my), Vector2(x + w, my), Color(0, 0, 0, 0.95), 2.0)
			ci.draw_line(Vector2(x, my + 1.5), Vector2(x + w, my + 1.5), Color(1, 1, 1, 0.07), 1.0)
			x += w + 3.0
		return x - pos.x - 3.0


# ------------------------------------------------------------------ icons (stroke style, 24px box)

static func icon(ci: CanvasItem, name: String, c: Vector2, s: float, col: Color, w: float = 1.8) -> void:
	var t := icon_tex(name)
	if t != null:
		var d := s * 1.12
		ci.draw_texture_rect(t, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false, col)
		return
	var k := s / 24.0
	match name:
		"plane":
			var pts := PackedVector2Array([Vector2(0, -11), Vector2(2, -4), Vector2(11, 3), Vector2(11, 5), Vector2(2, 2), Vector2(1.5, 8), Vector2(5, 10.5), Vector2(5, 12), Vector2(0, 11), Vector2(-5, 12), Vector2(-5, 10.5), Vector2(-1.5, 8), Vector2(-2, 2), Vector2(-11, 5), Vector2(-11, 3), Vector2(-2, -4)])
			_poly(ci, pts, c, k, col, w)
		"bus":
			ci.draw_rect(Rect2(c + Vector2(-10, -7) * k, Vector2(20, 12) * k), col, false, w)
			ci.draw_circle(c + Vector2(-5, 8) * k, 2.2 * k, col)
			ci.draw_circle(c + Vector2(5, 8) * k, 2.2 * k, col)
			ci.draw_line(c + Vector2(-10, -1) * k, c + Vector2(10, -1) * k, col, w)
		"bag":
			ci.draw_rect(Rect2(c + Vector2(-8, -4) * k, Vector2(16, 13) * k), col, false, w)
			ci.draw_arc(c + Vector2(0, -4) * k, 4 * k, PI, TAU, 10, col, w)
		"fuel":
			var pts2 := PackedVector2Array([Vector2(0, -11), Vector2(7, -1), Vector2(7, 4), Vector2(3, 9), Vector2(-3, 9), Vector2(-7, 4), Vector2(-7, -1)])
			_poly(ci, pts2, c, k, col, w)
		"tug":
			ci.draw_rect(Rect2(c + Vector2(-9, -3) * k, Vector2(14, 9) * k), col, false, w)
			ci.draw_line(c + Vector2(5, 1) * k, c + Vector2(11, 1) * k, col, w)
			ci.draw_circle(c + Vector2(-5, 8) * k, 2.2 * k, col)
		"stand":
			ci.draw_arc(c, 9 * k, 0, TAU, 20, col, w)
			ci.draw_line(c + Vector2(-3, 5) * k, c + Vector2(-3, -5) * k, col, w)
			ci.draw_arc(c + Vector2(-3, -2) * k, 3.5 * k, -PI * 0.5, PI * 0.5, 8, col, w)
		"taxi":
			ci.draw_line(c + Vector2(-10, 6) * k, c + Vector2(-2, -2) * k, col, w)
			ci.draw_line(c + Vector2(-2, -2) * k, c + Vector2(10, -8) * k, col, w)
			ci.draw_line(c + Vector2(4, -9) * k, c + Vector2(10, -8) * k, col, w)
			ci.draw_line(c + Vector2(9, -2) * k, c + Vector2(10, -8) * k, col, w)
		"bird":
			ci.draw_arc(c + Vector2(-5, 0) * k, 6 * k, PI * 1.05, PI * 1.95, 10, col, w)
			ci.draw_arc(c + Vector2(5, 0) * k, 6 * k, PI * 1.05, PI * 1.95, 10, col, w)
		"radar":
			ci.draw_arc(c + Vector2(-6, 6) * k, 6 * k, -PI * 0.5, 0, 8, col, w)
			ci.draw_arc(c + Vector2(-6, 6) * k, 11 * k, -PI * 0.5, 0, 10, col, w)
			ci.draw_arc(c + Vector2(-6, 6) * k, 16 * k, -PI * 0.5, 0, 12, col, w)
		"star":
			var pts3 := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + i * PI / 5.0
				pts3.append(Vector2.from_angle(a) * (11.0 if i % 2 == 0 else 4.5))
			_poly(ci, pts3, c, k, col, w)
		"rain":
			ci.draw_arc(c + Vector2(0, -3) * k, 7 * k, PI * 0.9, PI * 2.1, 12, col, w)
			ci.draw_line(c + Vector2(-5, 5) * k, c + Vector2(-7, 10) * k, col, w)
			ci.draw_line(c + Vector2(0, 5) * k, c + Vector2(-2, 10) * k, col, w)
			ci.draw_line(c + Vector2(5, 5) * k, c + Vector2(3, 10) * k, col, w)
		"fog":
			for i in 3:
				ci.draw_line(c + Vector2(-10, -6 + i * 6) * k, c + Vector2(10, -6 + i * 6) * k, col, w)
		"sun":
			ci.draw_circle(c, 4.5 * k, col)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0)
				ci.draw_line(c + d * 7.5 * k, c + d * 10.5 * k, col, w)
		"moon":
			ci.draw_arc(c, 8 * k, PI * 0.35, PI * 1.65, 14, col, w)
			ci.draw_arc(c + Vector2(4, -1) * k, 7 * k, PI * 0.6, PI * 1.45, 10, col, w)
		"wind":
			ci.draw_line(c + Vector2(-10, -3) * k, c + Vector2(4, -3) * k, col, w)
			ci.draw_line(c + Vector2(-10, 3) * k, c + Vector2(9, 3) * k, col, w)
			ci.draw_arc(c + Vector2(4, -7) * k, 4 * k, PI * 0.5, PI * 2.0, 8, col, w)
		"warn":
			_poly(ci, PackedVector2Array([Vector2(0, -10), Vector2(10, 8), Vector2(-10, 8)]), c, k, col, w)
			ci.draw_line(c + Vector2(0, -3) * k, c + Vector2(0, 2) * k, col, w)
		"check":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-8, 0) * k, c + Vector2(-2, 6) * k, c + Vector2(9, -6) * k]), col, w + 0.4, true)
		"lock":
			ci.draw_rect(Rect2(c + Vector2(-7, -1) * k, Vector2(14, 10) * k), col, false, w)
			ci.draw_arc(c + Vector2(0, -2) * k, 5 * k, PI, TAU, 10, col, w)
		"clock":
			ci.draw_arc(c, 9 * k, 0, TAU, 20, col, w)
			ci.draw_line(c, c + Vector2(0, -6) * k, col, w)
			ci.draw_line(c, c + Vector2(4, 2) * k, col, w)
		"arrow":
			ci.draw_line(c + Vector2(-9, 0) * k, c + Vector2(9, 0) * k, col, w + 0.6)
			ci.draw_polyline(PackedVector2Array([c + Vector2(3, -6) * k, c + Vector2(9, 0) * k, c + Vector2(3, 6) * k]), col, w + 0.6, true)


static func _poly(ci: CanvasItem, pts: PackedVector2Array, c: Vector2, k: float, col: Color, w: float) -> void:
	var q := PackedVector2Array()
	for p in pts:
		q.append(c + p * k)
	q.append(q[0])
	ci.draw_polyline(q, col, w, true)


# ------------------------------------------------------------------ plane silhouette (nose +x, unit length)

## Per-type planform. fw = fuselage half-width, rle/tle/tte/rte = wing root/tip leading and trailing edge x,
## tail = tailplane half-span, er/ex/ey = engine radius, x and spanwise fraction, prop = turboprop disc.
const SHAPES := {
	"A320": {"fw": 0.050, "rle": 0.10, "tle": 0.00, "tte": -0.07, "rte": -0.10, "tail": 0.165, "er": 0.027, "ex": 0.05, "ey": 0.38, "prop": false},
	"A20N": {"fw": 0.050, "rle": 0.10, "tle": 0.00, "tte": -0.07, "rte": -0.10, "tail": 0.165, "er": 0.029, "ex": 0.065, "ey": 0.38, "prop": false},
	"A321": {"fw": 0.046, "rle": 0.12, "tle": 0.04, "tte": -0.05, "rte": -0.09, "tail": 0.140, "er": 0.025, "ex": 0.08, "ey": 0.38, "prop": false},
	"B738": {"fw": 0.048, "rle": 0.08, "tle": -0.04, "tte": -0.10, "rte": -0.08, "tail": 0.180, "er": 0.027, "ex": 0.03, "ey": 0.36, "prop": false},
	"AT76": {"fw": 0.052, "rle": 0.14, "tle": 0.11, "tte": 0.01, "rte": 0.00, "tail": 0.140, "er": 0.030, "ex": 0.12, "ey": 0.42, "prop": true},
	"B77W": {"fw": 0.043, "rle": 0.15, "tle": -0.04, "tte": -0.14, "rte": -0.10, "tail": 0.150, "er": 0.029, "ex": 0.09, "ey": 0.34, "prop": false},
	"A333": {"fw": 0.044, "rle": 0.13, "tle": -0.06, "tte": -0.15, "rte": -0.10, "tail": 0.150, "er": 0.024, "ex": 0.05, "ey": 0.34, "prop": false},
	"B789": {"fw": 0.045, "rle": 0.11, "tle": -0.10, "tte": -0.17, "rte": -0.09, "tail": 0.150, "er": 0.022, "ex": 0.03, "ey": 0.35, "prop": false},
	# 737 MAX: longer chord and larger engines than the 737-800
	"B38M": {"fw": 0.048, "rle": 0.09, "tle": -0.03, "tte": -0.10, "rte": -0.085, "tail": 0.175, "er": 0.031, "ex": 0.05, "ey": 0.36, "prop": false},
	# A350: strongly swept wing with raked tips
	"A359": {"fw": 0.044, "rle": 0.14, "tle": -0.15, "tte": -0.21, "rte": -0.11, "tail": 0.145, "er": 0.024, "ex": 0.01, "ey": 0.32, "prop": false},
	# E-jet: short body, rear-mounted engines on the fuselage
	"E190": {"fw": 0.050, "rle": 0.07, "tle": -0.02, "tte": -0.09, "rte": -0.08, "tail": 0.155, "er": 0.026, "ex": -0.20, "ey": 0.14, "prop": false},
}
static var _shape_cache := {}


static func plane_shape(type: String, span_ratio: float) -> Dictionary:
	if _shape_cache.has(type):
		return _shape_cache[type]
	var s: Dictionary = SHAPES.get(type, SHAPES["A320"])
	var h := span_ratio * 0.5
	var fw: float = s.fw
	var half := PackedVector2Array([
		Vector2(0.5, 0.0), Vector2(0.44, fw * 0.7), Vector2(0.30, fw), Vector2(s.rle, fw * 1.1),
		Vector2(s.tle, h), Vector2(s.tte, h), Vector2(s.rte, fw * 1.2),
		Vector2(-0.34, fw * 0.9), Vector2(-0.45, s.tail), Vector2(-0.50, s.tail), Vector2(-0.49, 0.03), Vector2(-0.5, 0.0)])
	var poly := PackedVector2Array()
	for p in half:
		poly.append(p)
	for i in range(half.size() - 2, 0, -1):
		poly.append(Vector2(half[i].x, -half[i].y))
	var fuse := PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.47, fw * 0.66), Vector2(0.40, fw), Vector2(-0.30, fw * 0.9), Vector2(-0.5, 0.012),
		Vector2(-0.5, -0.012), Vector2(-0.30, -fw * 0.9), Vector2(0.40, -fw), Vector2(0.47, -fw * 0.66)])
	var ts: float = float(s.tail) / 0.19
	var tail := PackedVector2Array([Vector2(-0.30, 0.04), Vector2(-0.45, 0.19 * ts), Vector2(-0.50, 0.19 * ts), Vector2(-0.49, 0.03), Vector2(-0.49, -0.03),
		Vector2(-0.50, -0.19 * ts), Vector2(-0.45, -0.19 * ts), Vector2(-0.30, -0.04)])
	var out := {"poly": poly, "fuse": fuse, "tail": tail, "closed": closed(poly), "s": s}
	_shape_cache[type] = out
	return out


static func plane_poly(span_ratio: float, _turboprop: bool = false) -> PackedVector2Array:
	var h := span_ratio * 0.5
	var half := PackedVector2Array([
		Vector2(0.5, 0.0), Vector2(0.44, 0.035), Vector2(0.30, 0.05), Vector2(0.10, 0.055),
		Vector2(0.02, h), Vector2(-0.07, h), Vector2(-0.10, 0.06),
		Vector2(-0.34, 0.045), Vector2(-0.45, 0.19), Vector2(-0.50, 0.19), Vector2(-0.49, 0.03), Vector2(-0.5, 0.0)])
	var pts := PackedVector2Array()
	for p in half:
		pts.append(p)
	for i in range(half.size() - 2, 0, -1):
		pts.append(Vector2(half[i].x, -half[i].y))
	return pts
