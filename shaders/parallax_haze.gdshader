shader_type canvas_item;
render_mode unshaded;
// Per-row sky-color atmospheric perspective haze for Parallax2D
// Reference: SecondBrain [[godot-parallax-atmospheric-perspective-setup]]

uniform sampler2D sky_colors : filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 0.45;
uniform float mist : hint_range(0.0, 1.0) = 0.20;
uniform float art_top : hint_range(0.0, 1.0) = 0.0;
uniform float art_bottom : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.01) {
		discard;
	}
	vec3 sky = texture(sky_colors, vec2(0.5, UV.y)).rgb;
	float y = clamp((UV.y - art_top) / max(art_bottom - art_top, 0.001), 0.0, 1.0);
	float k = clamp(amount + mist * y, 0.0, 1.0);
	COLOR = vec4(mix(c.rgb, sky, k), c.a);
}
