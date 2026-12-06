class_name ClockworkGear
extends Sprite2D
## Live rotating bronze clockwork gear rendered by pixelcore — spins smoothly in Godot!

@export var angular_speed: float = 0.35 # radians/sec (positive = CW, negative = CCW)


func setup(tex_path: String, world_pos: Vector2, speed: float, layer_z: int = -1, tint: Color = Color.WHITE) -> void:
	texture = load(tex_path)
	position = world_pos.round()
	angular_speed = speed
	z_index = layer_z
	modulate = tint
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _physics_process(delta: float) -> void:
	rotation += angular_speed * delta
