extends Control
## Opening splash: the Deadserpent Studios band logo (full-bleed) with a fade-in, a hold and a fade-out. Nothing else.

signal finished

const TEX := "res://assets/Deadserpent Studios BAND Logo.png"
const DURATION := 3.6
const BG := Color(0.27, 0.04, 0.05)   # matches the artwork edge while it fades

const SHADER := """
shader_type canvas_item;
uniform float fade = 0.0;
void fragment() {
	COLOR.a *= fade;
}
"""

var rect: TextureRect
var mat: ShaderMaterial
var t := 0.0
var done := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	rect = TextureRect.new()
	rect.texture = load(TEX)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	rect.material = mat
	add_child(rect)
	Sfx.play_sting()
	_fit()
	get_viewport().size_changed.connect(_fit)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), BG)


func _fit() -> void:
	var vs := get_viewport_rect().size
	size = vs
	var tex: Texture2D = rect.texture
	var aspect := float(tex.get_width()) / float(tex.get_height())
	var h := maxf(vs.y, vs.x / aspect)   # cover: the artwork is full-bleed
	rect.size = Vector2(h * aspect, h)
	rect.position = (vs - rect.size) * 0.5
	rect.pivot_offset = rect.size * 0.5


func _process(delta: float) -> void:
	t += delta
	var fade := smoothstep(0.0, 0.8, t)
	if t > DURATION - 0.5:
		fade *= clampf((DURATION - t) / 0.5, 0.0, 1.0)
	mat.set_shader_parameter("fade", fade)
	if t >= DURATION and not done:
		_finish()


func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed):
		if t > 0.8 and not done:
			_finish()


func _finish() -> void:
	done = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func():
		finished.emit()
		queue_free())
