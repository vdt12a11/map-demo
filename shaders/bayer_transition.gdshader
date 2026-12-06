shader_type canvas_item;
// 4x4 Bayer ordered dither pixel-art screen transition ([[godot-screen-transitions-setup]])

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fade_color : source_color = vec4(0.055, 0.063, 0.118, 1.0);

const float BAYER[16] = float[16](
	 0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
	12.0/16.0,  4.0/16.0, 14.0/16.0,  6.0/16.0,
	 3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
	15.0/16.0,  7.0/16.0, 13.0/16.0,  5.0/16.0
);

void fragment() {
	ivec2 p = ivec2(mod(floor(FRAGCOORD.xy), 4.0));
	float threshold = BAYER[p.y * 4 + p.x];
	float a = step(threshold, progress);
	COLOR = vec4(fade_color.rgb, a);
}
