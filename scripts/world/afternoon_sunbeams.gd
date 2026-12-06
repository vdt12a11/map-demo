class_name AfternoonSunbeams
extends CanvasLayer
## Diagonal golden afternoon sunlight shafts & floating dust motes synced with pixelcore's
## Kunlun Afternoon Conservatory look — unifies Yi, enemies, and tiles with the background!

var _shaft_rect: ColorRect
var _motes: CPUParticles2D


func _ready() -> void:
	layer = 18 # Above tiles/characters, below HUD & Parry Ripple!

	_shaft_rect = ColorRect.new()
	_shaft_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shaft_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
render_mode blend_add;

void fragment() {
	// Crisp stepped diagonal afternoon sunbeams from top-left to bottom-right
	vec2 uv = SCREEN_UV;
	float diag = uv.x * 1.15 - uv.y * 0.55;
	float wave = sin(diag * 18.0 + TIME * 0.15) * 0.5 + 0.5;
	float wave2 = sin(diag * 7.5 - 0.6) * 0.5 + 0.5;
	float beam = smoothstep(0.58, 0.88, wave * 0.65 + wave2 * 0.35);
	// Quantize into 3 crisp pixel-art light steps
	beam = floor(beam * 3.0) / 3.0;
	// Fade out softly toward bottom-right
	float vfade = (1.0 - uv.y * 0.65) * (1.0 - uv.x * 0.35);
	float intensity = beam * vfade * 0.14;
	COLOR = vec4(1.0, 0.92, 0.68, intensity);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_shaft_rect.material = sm
	add_child(_shaft_rect)

	# Floating golden dust motes drifting lazily through the afternoon sunbeams
	_motes = CPUParticles2D.new()
	_motes.position = Vector2(256, 144)
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_motes.emission_rect_extents = Vector2(260, 145)
	_motes.amount = 28
	_motes.lifetime = 5.5
	_motes.preprocess = 3.0
	_motes.gravity = Vector2(3.5, 4.0)
	_motes.initial_velocity_min = 2.0
	_motes.initial_velocity_max = 7.0
	_motes.direction = Vector2(0.5, 0.8)
	_motes.spread = 40.0
	_motes.scale_amount_min = 1.0
	_motes.scale_amount_max = 2.0
	_motes.color = Color(1.0, 0.94, 0.72, 0.72)
	_motes.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_motes)
