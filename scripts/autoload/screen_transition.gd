extends CanvasLayer
## 4-Phase Pixel-Art Bayer Dither Screen Transition (SecondBrain [[godot-screen-transitions-setup]])

const SHADER := preload("res://shaders/bayer_transition.gdshader")
var _rect: ColorRect
var _mat: ShaderMaterial
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("progress", 0.0)
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)


func fade_and_call(mid_callback: Callable, duration: float = 0.35) -> void:
	if _busy:
		return
	_busy = true
	_rect.visible = true
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(_set_progress, 0.0, 1.0, duration)
	tw.tween_callback(mid_callback)
	tw.tween_interval(0.12)
	tw.tween_method(_set_progress, 1.0, 0.0, duration)
	tw.tween_callback(func():
		_rect.visible = false
		_busy = false
	)


func _set_progress(v: float) -> void:
	_mat.set_shader_parameter("progress", v)
