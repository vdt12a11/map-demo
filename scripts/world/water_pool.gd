class_name WaterPool
extends ColorRect
## Reflective Taoist Pixel-Art Water Surface (SecondBrain [[pixel-art-water-reflections-and-ripples]]).

const WATER_SHADER := preload("res://shaders/taopunk_water.gdshader")


func setup(rect_pos: Vector2, rect_size: Vector2) -> void:
	position = rect_pos.round()
	size = rect_size.round()
	z_index = 25
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sm := ShaderMaterial.new()
	sm.shader = WATER_SHADER
	sm.set_shader_parameter("surface_size", size)
	material = sm
