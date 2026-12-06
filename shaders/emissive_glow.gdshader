shader_type canvas_item;
render_mode unshaded;
// Warm unlit emissive glow for lanterns, Root Node, Taoist runes (SourceCode/emissive_glow)

uniform float pulse_speed : hint_range(0.0, 8.0) = 2.2;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.12;
uniform vec4 glow_tint : source_color = vec4(1.0, 0.95, 0.85, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float p = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	COLOR = vec4(c.rgb * glow_tint.rgb * p, c.a);
}
