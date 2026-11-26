class_name StudioLogo
extends Control
## Deadserpent Studios mark: serpent emblem in a hex frame plus tracked wordmark.

@export var reveal := 1.0: set = _set_reveal
@export var compact := false       # horizontal lockup (mark left, wordmark right)
@export var tint := Color("ff3b3b")
var _lockup: Texture2D = load("res://assets/Deadserpent studio brand main menu V2.png")


func _set_reveal(v: float) -> void:
	reveal = v
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) if not compact else size.y
	if compact:
		# the supplied horizontal lockup (transparent PNG), drawn as-is and fitted into the control
		var aspect := float(_lockup.get_width()) / float(_lockup.get_height())
		var h := minf(size.y, size.x / aspect)
		var w := h * aspect
		draw_texture_rect(_lockup, Rect2(Vector2(0, (size.y - h) * 0.5), Vector2(w, h)), false, Color(1, 1, 1, reveal))
		return
	var c := Vector2(size.x * 0.5, size.y * 0.36)
	_mark(c, s * 0.30)
	var fs := int(s * 0.115)
	var word := "DEADSERPENT"
	var w := 0.0
	for ch in word:
		w += UIKit.text_w(ch, fs, true) + fs * 0.18
	var y := size.y * 0.74
	var a := clampf((reveal - 0.45) / 0.55, 0.0, 1.0)
	UIKit.tracked(self, word, Vector2(size.x * 0.5 - w * 0.5, y), fs, Color(UIKit.INK, a), fs * 0.18)
	var sub := "S T U D I O S"
	var sw := UIKit.text_w(sub, int(fs * 0.5), true) + 22.0
	UIKit.tracked(self, "STUDIOS", Vector2(size.x * 0.5 - (UIKit.text_w("STUDIOS", int(fs * 0.5), true) + fs * 0.5 * 6.0) * 0.5, y + fs * 0.95), int(fs * 0.5), Color(tint, a), fs * 0.5)
	draw_line(Vector2(size.x * 0.5 - w * 0.5, y + fs * 0.35), Vector2(size.x * 0.5 - w * 0.5 + w * a, y + fs * 0.35), Color(tint, 0.5 * a), 1.0)


func _mark(c: Vector2, r: float) -> void:
	var a := clampf(reveal * 1.6, 0.0, 1.0)
	# hex frame
	var hex := PackedVector2Array()
	for i in 6:
		hex.append(c + Vector2.from_angle(-PI * 0.5 + i * TAU / 6.0) * r)
	hex.append(hex[0])
	var shown := int(ceil(6.0 * clampf(reveal * 1.4, 0.0, 1.0)))
	if shown >= 1:
		draw_polyline(hex.slice(0, shown + 1), Color(tint, 0.85 * a), maxf(1.6, r * 0.04), true)
	var inner := PackedVector2Array()
	for i in 6:
		inner.append(c + Vector2.from_angle(-PI * 0.5 + i * TAU / 6.0) * r * 0.88)
	draw_colored_polygon(inner, Color(0.02, 0.05, 0.04, 0.8 * a))
	# serpent body: tapered S-curve
	var n := 48
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var cols := PackedColorArray()
	var path: Array = []
	for i in n + 1:
		var u := float(i) / n
		var p := c + Vector2(sin(u * TAU * 1.05 + 0.3) * r * 0.36 * (1.0 - u * 0.25), lerpf(-0.62, 0.66, u) * r)
		path.append(p)
	var upto := int(n * clampf(reveal * 1.25, 0.0, 1.0))
	for i in range(0, upto + 1):
		var u := float(i) / n
		var p: Vector2 = path[i]
		var d: Vector2 = (path[mini(i + 1, n)] - path[maxi(i - 1, 0)]).normalized()
		var nrm := d.orthogonal()
		var w := lerpf(0.17, 0.02, pow(u, 0.8)) * r
		left.append(p + nrm * w)
		right.append(p - nrm * w)
	if left.size() > 2:
		for i in range(0, left.size() - 1):
			var q := PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]])
			var u := float(i) / n
			draw_colored_polygon(q, Color(tint.lerp(Color("1f7a2a"), u * 0.8), a))
		# belly highlight
		var hl := PackedVector2Array()
		for i in range(0, left.size(), 1):
			hl.append((left[i] + right[i]) * 0.5)
		if hl.size() > 1:
			draw_polyline(hl, Color(1, 1, 1, 0.22 * a), maxf(1.0, r * 0.02), true)
	# head: faces away from the body, attached at the neck
	if reveal > 0.6:
		var ha := clampf((reveal - 0.6) / 0.3, 0.0, 1.0)
		var hp: Vector2 = path[0]
		var fd: Vector2 = (path[0] - path[3]).normalized()
		var hn := fd.orthogonal()
		var hc := hp + fd * r * 0.06
		var head := PackedVector2Array([hc + fd * r * 0.22, hc + fd * r * 0.04 + hn * r * 0.15, hc - fd * r * 0.12 + hn * r * 0.11,
			hc - fd * r * 0.12 - hn * r * 0.11, hc + fd * r * 0.04 - hn * r * 0.15])
		draw_colored_polygon(head, Color(tint.lightened(0.1), ha))
		draw_circle(hc + fd * r * 0.02 + hn * r * 0.075, r * 0.026, Color(0.02, 0.05, 0.04, ha))
		draw_circle(hc + fd * r * 0.02 - hn * r * 0.075, r * 0.026, Color(0.02, 0.05, 0.04, ha))
		var tip := hc + fd * r * 0.22
		var fork := tip + fd * r * 0.16
		draw_line(tip, fork, Color(UIKit.BAD, ha), maxf(1.2, r * 0.02), true)
		draw_line(fork, fork + fd * r * 0.07 + hn * r * 0.06, Color(UIKit.BAD, ha), maxf(1.0, r * 0.016), true)
		draw_line(fork, fork + fd * r * 0.07 - hn * r * 0.06, Color(UIKit.BAD, ha), maxf(1.0, r * 0.016), true)
