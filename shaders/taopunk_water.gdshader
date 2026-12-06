shader_type canvas_item;
// Pixel-Art Reflective Taoist Water Surface
// References SecondBrain [[pixel-art-water-reflections-and-ripples]] & [[godot-pixel-art-pond-water-setup]]:
// - Inverted screen-space reflection with pixel-quantized horizontal line-scroll waves
// - Depth-banded Taoist jade water palette (no muddy alpha blending)
// - Animated shoreline lapping foam & drifting pixel sparkles

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 surface_size = vec2(256.0, 48.0);
uniform float reflection_scale = 0.85;
uniform vec4 col_deep : source_color = vec4(0.114, 0.227, 0.267, 1.0);     // #1d3a44
uniform vec4 col_mid : source_color = vec4(0.180, 0.392, 0.408, 1.0);      // #2e6468
uniform vec4 col_shallow : source_color = vec4(0.247, 0.518, 0.518, 1.0);  // #3f8484
uniform vec4 col_foam : source_color = vec4(0.435, 0.702, 0.659, 1.0);     // #6fb3a8
uniform vec4 col_sparkle : source_color = vec4(0.769, 0.925, 0.886, 1.0);  // #c4ece2

void fragment() {
	// Snap to pixel grid inside water rect
	vec2 px = floor(UV * surface_size);
	float py = px.y;
	float pxf = px.x;
	float loop_t = TIME * 1.256637; // 5-second integer harmonic loop

	// Pixel-quantized horizontal wave offset (0px top 3 rows, 1px mid, 2px deep)
	float amp = py < 3.0 ? 0.0 : (py < 22.0 ? 1.0 : 2.0);
	float wave_dx = round(amp * sin(py * 0.55 - loop_t * 2.0 + pxf * 0.04));

	// Sample reflected scene directly above the water line
	vec2 screen_px = SCREEN_PIXEL_SIZE;
	float reflect_dy = (py * 2.0 + 1.0) * reflection_scale;
	vec2 ref_uv = vec2(
		SCREEN_UV.x + wave_dx * screen_px.x,
		SCREEN_UV.y - reflect_dy * screen_px.y
	);
	vec3 ref_col = vec3(0.0);
	if (ref_uv.y >= 0.0 && ref_uv.y <= 1.0) {
		ref_col = texture(screen_tex, clamp(ref_uv, vec2(0.0), vec2(1.0))).rgb;
	}

	// Quantize depth bands
	float depth_t = clamp(py / max(surface_size.y, 1.0), 0.0, 1.0);
	vec3 base = col_mid.rgb;
	if (py < 4.0) {
		base = col_shallow.rgb;
	} else if (depth_t > 0.55) {
		base = col_deep.rgb;
	}

	// Blend reflection into Taoist jade tones (darker tones dominate, bright lights shimmer!)
	float ref_luma = dot(ref_col, vec3(0.299, 0.587, 0.114));
	vec3 water = mix(base, ref_col * vec3(0.65, 0.88, 0.86), 0.52);
	if (ref_luma > 0.65) {
		water = mix(water, col_sparkle.rgb, 0.35);
	}

	// Animated shoreline lapping foam on top 2-3 pixel rows
	float lap = sin(pxf * 0.25 - loop_t * 2.0) + 0.6 * sin(pxf * 0.11 + 1.3 - loop_t);
	if (py < 1.0 || (py < 2.0 && lap > 0.15) || (py < 3.0 && lap > 0.95)) {
		water = col_foam.rgb;
	}

	// Subtle horizontal pixel sparkles
	float sp = sin(pxf * 0.73 + py * 3.1 - loop_t * 3.0) * sin(pxf * 0.19 - py * 1.7 + loop_t);
	if (py > 4.0 && py < surface_size.y - 4.0 && sp > 0.945) {
		water = col_sparkle.rgb;
	}

	// Caustic shimmer bands
	float caust = sin(pxf * 0.18 + py * 0.45 - loop_t * 2.0);
	if (depth_t > 0.2 && depth_t < 0.75 && caust > 0.92) {
		water = mix(water, col_shallow.rgb, 0.45);
	}

	COLOR = vec4(water, 0.94);
}
