class_name GlassBlur
extends ColorRect
## Frosted-glass backdrop: blurs whatever is drawn behind it and tints it. Place it directly
## behind a panel and match its rectangle. Switched off by the "Glass blur" setting.

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float lod = 2.6;
uniform vec4 tint : source_color = vec4(0.045, 0.055, 0.07, 0.42);
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb;
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
"""

var follow: Control      # optional panel whose rectangle this blur mirrors


func _init(p_lod: float = 2.6, p_tint_alpha: float = 0.42) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("lod", p_lod)
	m.set_shader_parameter("tint", Color(0.045, 0.055, 0.07, p_tint_alpha))
	material = m


func _process(_d: float) -> void:
	var on: bool = Game.setting("glass")
	if follow != null:
		visible = on and follow.visible and follow.modulate.a > 0.05
		position = follow.position + Vector2(1, 1)
		size = follow.size - Vector2(2, 2)
	else:
		visible = on
