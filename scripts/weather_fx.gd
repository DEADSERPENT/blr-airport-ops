class_name WeatherFX
extends Node
## Backdrop (day/night palette) plus rain, fog and lightning overlays driven by the sim.

const BACKDROP := """
shader_type canvas_item;
uniform vec2 cam = vec2(0.0);
uniform float zoom = 0.25;
uniform vec2 vp = vec2(1600.0, 900.0);
uniform vec3 grass_a = vec3(0.29, 0.42, 0.19);
uniform vec3 grass_b = vec3(0.21, 0.33, 0.14);
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 w = (UV - 0.5) * vp / zoom + cam;
	// broad colour drift between lush and tired grass
	float big = fbm(w * 0.0011);
	float mid = fbm(w * 0.006 + 7.0);
	vec3 c = mix(grass_a, grass_b, smoothstep(0.30, 0.70, big));
	c *= 0.88 + 0.24 * mid;
	// sun-dried straw patches and bare red-brown BLR soil
	float dry = smoothstep(0.58, 0.78, fbm(w * 0.0032 + 13.0));
	c = mix(c, vec3(0.50, 0.47, 0.25), dry * 0.62);
	float bare = smoothstep(0.70, 0.84, fbm(w * 0.0021 + 41.0));
	c = mix(c, vec3(0.43, 0.33, 0.23), bare * 0.55);
	// mown stripes: wide alternating bands with soft edges, as on a maintained airfield
	float st = (w.y + w.x * 0.12) / 150.0;
	float band = smoothstep(0.42, 0.58, abs(fract(st) - 0.5) * 2.0);
	c *= 0.965 + 0.065 * band;
	// blade detail: streaky grain that appears as you zoom in, and a fine speckle of individual blades
	float near = smoothstep(0.22, 0.70, zoom);
	float zs = max(zoom, 0.25);
	float grain = noise(vec2(w.x * zs * 0.30, w.y * zs * 0.07) + mid * 4.0);
	float blades = noise(w * zs * 0.55) * 0.5 + noise(w * zs * 1.3) * 0.5;
	float clump = noise(w * zs * 0.045);
	c *= 1.0 + near * ((grain - 0.5) * 0.26 + (blades - 0.5) * 0.34 + (clump - 0.5) * 0.22);
	// far away the detail averages out, keep a faint speckle only
	c *= 0.985 + 0.03 * noise(w * 0.35);
	COLOR = vec4(c, 1.0);
}
"""

const WEATHER := """
shader_type canvas_item;
uniform float rain = 0.0;
uniform float fog = 0.0;
uniform float flash = 0.0;
uniform float t = 0.0;
uniform float night = 0.0;
uniform float warm = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.0; a *= 0.5; }
	return v;
}
void fragment() {
	vec4 col = vec4(0.0);
	vec2 asp = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	// storm darkening
	col = vec4(0.0, 0.01, 0.04, rain * 0.30);
	// rain streaks
	vec2 uv = UV * vec2(260.0, 10.0 / asp.x * 0.5);
	uv.x += uv.y * 0.7;
	float cid = floor(uv.x);
	float spd = 0.9 + hash(vec2(cid, 1.0)) * 1.4;
	float y = fract(uv.y - t * spd + hash(vec2(cid, 2.0)));
	float streak = smoothstep(0.0, 0.03, y) * smoothstep(0.22, 0.04, y);
	float fx = fract(uv.x);
	streak *= smoothstep(0.35, 0.5, fx) * smoothstep(0.65, 0.5, fx);
	streak *= step(0.5, hash(vec2(cid, 3.0)));
	col = mix(col, vec4(0.72, 0.85, 1.0, 1.0), clamp(streak * rain * 0.55, 0.0, 1.0) * (1.0 - col.a * 0.2));
	// fog
	float n = fbm(UV * vec2(4.0, 2.6) + vec2(t * 0.02, t * 0.01));
	float fa = fog * (0.22 + 0.40 * n);
	col.rgb = mix(col.rgb, vec3(0.74, 0.8, 0.9), fa / max(col.a + fa, 0.001));
	col.a = clamp(col.a + fa - col.a * fa, 0.0, 1.0);
	// lightning
	col.rgb = mix(col.rgb, vec3(0.9, 0.95, 1.0), flash * 0.6);
	col.a = max(col.a, flash * 0.35);
	// day/night grade, dawn-dusk warmth, sun glare and vignette
	vec4 g = vec4(0.015, 0.035, 0.12, night * 0.52);
	col.rgb = mix(col.rgb, g.rgb, g.a / max(col.a + g.a, 0.001));
	col.a = clamp(col.a + g.a - col.a * g.a, 0.0, 1.0);
	vec4 wm = vec4(1.0, 0.62, 0.30, warm * 0.13);
	col.rgb = mix(col.rgb, wm.rgb, wm.a / max(col.a + wm.a, 0.001));
	col.a = clamp(col.a + wm.a - col.a * wm.a, 0.0, 1.0);
	float vg = smoothstep(0.55, 1.15, distance(UV, vec2(0.5)) * 1.35);
	vec4 v = vec4(0.0, 0.01, 0.03, vg * 0.38);
	col.rgb = mix(col.rgb, v.rgb, v.a / max(col.a + v.a, 0.001));
	col.a = clamp(col.a + v.a - col.a * v.a, 0.0, 1.0);
	float glare = smoothstep(0.75, 0.0, distance(UV, vec2(0.92, 0.04))) * (1.0 - night);
	col.rgb += vec3(1.0, 0.92, 0.75) * glare * 0.10;
	col.a = max(col.a, glare * 0.06);
	COLOR = col;
}
"""

var back_layer: CanvasLayer
var back_rect: ColorRect
var wx_layer: CanvasLayer
var wx_rect: ColorRect
var _mat: ShaderMaterial
var _bmat: ShaderMaterial
var _t := 0.0
var _flash := 0.0
var _next_flash := 3.0
var _rain := 0.0
var _fog := 0.0


func _ready() -> void:
	back_layer = CanvasLayer.new()
	back_layer.layer = -10
	add_child(back_layer)
	back_rect = _full_rect(BACKDROP)
	back_layer.add_child(back_rect)
	_bmat = back_rect.material
	wx_layer = CanvasLayer.new()
	wx_layer.layer = 3
	add_child(wx_layer)
	wx_rect = _full_rect(WEATHER)
	wx_layer.add_child(wx_rect)
	_mat = wx_rect.material


func _full_rect(code: String) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	return r


func night_level(hour: float) -> float:
	if hour < 5.0 or hour > 19.5:
		return 1.0
	if hour < 6.5:
		return 1.0 - inverse_lerp(5.0, 6.5, hour)
	if hour < 17.5:
		return 0.0
	return inverse_lerp(17.5, 19.5, hour)


func warm_level(hour: float) -> float:
	var d := minf(absf(hour - 6.3), absf(hour - 18.3))
	return clampf(1.0 - d / 1.6, 0.0, 1.0)


func update(sim: Sim, delta: float, cam_pos: Vector2 = Vector2.ZERO, cam_zoom: float = 0.25, vp: Vector2 = Vector2(1600, 900)) -> float:
	_t += delta
	var hour := 9.0
	var rain := 0.0
	var fog := 0.0
	if sim != null:
		hour = sim.hour_of_day()
		rain = sim.storm
		fog = sim.fog
		if sim.storm > 0.5 and not Game.setting("reduce_motion"):
			_next_flash -= delta
			if _next_flash <= 0.0:
				_flash = 1.0
				_next_flash = randf_range(2.0, 7.0)
				get_tree().create_timer(randf_range(0.5, 1.6)).timeout.connect(func(): Sfx.play("thunder", randf_range(0.8, 1.1)))
	_flash = maxf(0.0, _flash - delta * 3.0)
	var night := night_level(hour)
	var dull := clampf(rain * 0.6 + fog * 0.3, 0.0, 1.0)
	_bmat.set_shader_parameter("cam", cam_pos)
	_bmat.set_shader_parameter("zoom", cam_zoom)
	_bmat.set_shader_parameter("vp", vp)
	var ga := Vector3(0.29, 0.42, 0.19)
	var gb := Vector3(0.21, 0.33, 0.14)
	var pal: Array = Game.theme_palette()           # an equipped ground theme replaces the default greens
	if pal.size() == 2:
		ga = Vector3(pal[0].r, pal[0].g, pal[0].b)
		gb = Vector3(pal[1].r, pal[1].g, pal[1].b)
	_bmat.set_shader_parameter("grass_a", ga.lerp(Vector3(0.26, 0.34, 0.22), dull))
	_bmat.set_shader_parameter("grass_b", gb.lerp(Vector3(0.19, 0.28, 0.17), dull))
	_mat.set_shader_parameter("rain", rain)
	_mat.set_shader_parameter("fog", fog)
	_mat.set_shader_parameter("flash", _flash if sim != null else 0.0)
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("night", night)
	_mat.set_shader_parameter("warm", warm_level(hour))
	return night
