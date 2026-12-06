class_name InteractableProp
extends Area2D
## Reusable Metroidvania interactive prop: Root Node Shrine, Shortcut Lever, Jade Relic, Sol Seal.

enum Kind { ROOT_NODE, LEVER, JADE_RELIC, SOL_SEAL }

const EMISSIVE_SHADER := preload("res://shaders/emissive_glow.gdshader")
const PIXEL_FONT := preload("res://assets/fonts/pixel_font.fnt")

var kind: Kind = Kind.ROOT_NODE
var activated: bool = false
var _player_inside: Node2D = null
var _prompt: Label
var _spr: Sprite2D
var _light: PointLight2D


func setup(p_kind: Kind, world_pos: Vector2) -> void:
	kind = p_kind
	position = world_pos.round()
	collision_layer = 64 # Interactable
	collision_mask = 2 # Player

	_spr = Sprite2D.new()
	_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sm := ShaderMaterial.new()
	sm.shader = EMISSIVE_SHADER
	_spr.material = sm

	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()

	var lcol := Color(0.55, 0.98, 0.85)
	var lenergy := 1.4
	match kind:
		Kind.ROOT_NODE:
			add_to_group("camera_poi")
			_spr.texture = load("res://assets/props/root_node.png")
			_spr.position = Vector2(0, -32)
			sh.size = Vector2(44, 56)
			col.position = Vector2(0, -28)
			lcol = Color(0.52, 0.96, 0.82)
			lenergy = 1.6
		Kind.LEVER:
			_spr.texture = load("res://assets/props/lever.png")
			_spr.position = Vector2(0, -8)
			sh.size = Vector2(28, 28)
			col.position = Vector2(0, -14)
			lcol = Color(0.95, 0.78, 0.42)
			lenergy = 1.0
		Kind.JADE_RELIC:
			add_to_group("camera_poi")
			_spr.texture = load("res://assets/props/jade_shrine.png")
			_spr.position = Vector2(0, -18)
			sh.size = Vector2(28, 32)
			col.position = Vector2(0, -16)
			lcol = Color(0.45, 1.0, 0.86)
			lenergy = 1.5
		Kind.SOL_SEAL:
			add_to_group("camera_poi")
			_spr.texture = load("res://assets/props/sol_seal.png")
			_spr.position = Vector2(0, -32)
			sh.size = Vector2(48, 56)
			col.position = Vector2(0, -28)
			lcol = Color(1.0, 0.86, 0.46)
			lenergy = 1.8

	col.shape = sh
	add_child(_spr)
	add_child(col)

	# Dynamic PointLight2D for normal-mapped environment
	_light = PointLight2D.new()
	_light.position = _spr.position
	_light.color = lcol
	_light.energy = lenergy
	_light.height = 26.0
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	gt.gradient = gr
	gt.width = 256
	gt.height = 256
	_light.texture = gt
	_light.texture_scale = 1.15
	add_child(_light)

	_prompt = Label.new()
	_prompt.add_theme_font_override("font", PIXEL_FONT)
	_prompt.add_theme_font_size_override("font_size", 8)
	_prompt.add_theme_color_override("font_color", Color(0.96, 0.94, 0.84))
	_prompt.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.09))
	_prompt.add_theme_constant_override("outline_size", 2)
	_prompt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_prompt.position = Vector2(-28, -56 if kind in [Kind.ROOT_NODE, Kind.SOL_SEAL] else -34)
	_prompt.visible = false
	_prompt.z_index = 40
	match kind:
		Kind.ROOT_NODE:
			_prompt.text = "[E] REST"
		Kind.LEVER:
			_prompt.text = "[E] PULL"
		Kind.JADE_RELIC:
			_prompt.text = "[E] TAKE"
		Kind.SOL_SEAL:
			_prompt.text = "[E] SEAL"
	add_child(_prompt)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = body as Node2D
		if not activated or kind == Kind.ROOT_NODE:
			_prompt.visible = true


func _on_body_exited(body: Node) -> void:
	if body == _player_inside:
		_player_inside = null
		_prompt.visible = false


func _physics_process(_delta: float) -> void:
	if kind == Kind.JADE_RELIC and not activated:
		_spr.position.y = -18.0 + roundf(sin(Time.get_ticks_msec() * 0.004) * 3.0)

	if _player_inside != null and Input.is_action_just_pressed("interact"):
		_trigger(_player_inside)


func _trigger(player: Node2D) -> void:
	match kind:
		Kind.ROOT_NODE:
			if player.has_method("rest_at_root_node"):
				player.rest_at_root_node(global_position + Vector2(0, -2))
		Kind.LEVER:
			if not activated:
				activated = true
				_spr.flip_h = true
				_prompt.visible = false
				HitFeel.add_shake(3.0, 10)
				Events.shortcut_opened.emit()
				Events.banner_message.emit("SHORTCUT GATE OPENED TO COURTYARD", 3.0)
		Kind.JADE_RELIC:
			if not activated:
				activated = true
				_spr.visible = false
				_light.enabled = false
				_prompt.visible = false
				if player.has_method("apply_jade_upgrade"):
					player.apply_jade_upgrade()
		Kind.SOL_SEAL:
			if not activated:
				activated = true
				_prompt.visible = false
				HitFeel.emit_ripple(global_position + Vector2(0, -30), 1.5)
				HitFeel.spawn_particles(global_position + Vector2(0, -30), Vector2.UP, Color(1.0, 0.88, 0.45), 32, 180.0)
				Events.sanctum_cleared.emit()
				Events.banner_message.emit("SOL SEAL CLAIMED - KUNLUN COURTYARD CONQUERED!", 5.0)
