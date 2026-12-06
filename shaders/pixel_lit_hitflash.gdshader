shader_type canvas_item;
// Combined SecondBrain pixel-art shader:
// - 6-step banded dynamic 2D lighting with normal map ([[godot-2d-lighting-setup]])
// - White Hit Flash ([[godot-hit-feedback-setup]])
// - Crimson Unblockable Telegraph Outline/Tint (Nine Sols red attacks)
// - I-Frames blink/ghost tint ([[godot-invincibility-frames-setup]])

uniform float light_radius : hint_range(16.0, 400.0) = 130.0;
uniform int light_bands : hint_range(2, 12) = 6;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float crimson_telegraph : hint_range(0.0, 1.0) = 0.0;
uniform float iframes_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	if (c.a < 0.01) {
		discard;
	}
	vec3 rgb = c.rgb;
	// Crimson telegraph glow for unblockable attacks
	if (crimson_telegraph > 0.01) {
		rgb = mix(rgb, vec3(0.95, 0.18, 0.22), crimson_telegraph * 0.65);
	}
	// Hit flash overrides color cleanly (no modulate artifacts)
	rgb = mix(rgb, flash_color.rgb, flash);
	COLOR = vec4(rgb, c.a * iframes_alpha);
}

void light() {
	vec3 to_light = LIGHT_POSITION - LIGHT_VERTEX;
	float dist = length(to_light.xy);
	float falloff = pow(clamp(1.0 - dist / light_radius, 0.0, 1.0), 1.2);
	float ndotl = max(dot(NORMAL, normalize(to_light)), 0.0);
	// Slight ambient wrap so characters stay readable in dim caves
	float lit = falloff * (ndotl * 0.85 + 0.15);
	lit = ceil(lit * float(light_bands)) / float(light_bands);
	LIGHT = vec4(COLOR.rgb * LIGHT_COLOR.rgb * LIGHT_ENERGY * lit, LIGHT_COLOR.a);
}
