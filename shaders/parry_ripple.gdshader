shader_type canvas_item;
// Nine Sols Screen-Space Parry Ripple Refraction ([[nine-sols-parry-and-hit-vfx-architecture]])
// Supports 3 simultaneous Droplets for multi-parry combos (clearTime = 0.2s, waveSpeed = 1.25).

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec4 drop0 = vec4(0.5, 0.5, -1.0, 0.0); // xy = viewport UV, z = age (<0 inactive), w = strength
uniform vec4 drop1 = vec4(0.5, 0.5, -1.0, 0.0);
uniform vec4 drop2 = vec4(0.5, 0.5, -1.0, 0.0);
uniform float wave_speed = 1.25;
uniform float clear_time = 0.22;
uniform float refraction_strength = 0.022;
uniform float aspect = 1.7777;

vec2 eval_drop(vec2 uv, vec4 d, out float ring_glow) {
	ring_glow = 0.0;
	if (d.z < 0.0 || d.z > clear_time) {
		return vec2(0.0);
	}
	vec2 delta = uv - d.xy;
	delta.x *= aspect;
	float dist = length(delta);
	float radius = d.z * wave_speed;
	float band = abs(dist - radius);
	float width = 0.045;
	if (band > width || dist < 0.001) {
		return vec2(0.0);
	}
	float fade = 1.0 - (d.z / clear_time);
	float wave = cos((band / width) * 1.5707963);
	float amp = wave * wave * fade * d.w;
	ring_glow = amp * 0.35;
	vec2 dir = normalize(delta);
	dir.x /= aspect;
	return dir * amp * refraction_strength;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float g0 = 0.0;
	float g1 = 0.0;
	float g2 = 0.0;
	vec2 off = eval_drop(uv, drop0, g0) + eval_drop(uv, drop1, g1) + eval_drop(uv, drop2, g2);
	vec2 sample_uv = clamp(uv - off, vec2(0.0), vec2(1.0));
	vec4 col = texture(screen_tex, sample_uv);
	float glow = clamp(g0 + g1 + g2, 0.0, 0.65);
	// Golden-jade chromatic ring flash on parry shockwave
	col.rgb += vec3(0.95, 0.90, 0.65) * glow;
	COLOR = col;
}
