class_name YiArrow
extends Area2D
## Azure Bow energy arrow projectile fired by Yi.

@export var speed: float = 340.0
@export var damage: float = 28.0
var direction: float = 1.0
var shooter: Node2D
var _life: float = 1.4
var _hit_bodies: Array = []


func _ready() -> void:
	collision_layer = 8 # PlayerHitbox
	collision_mask = 1 | 4 # World | Enemy
	var spr := Sprite2D.new()
	spr.texture = load("res://assets/props/yi_arrow.png")
	spr.flip_h = direction < 0.0
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/emissive_glow.gdshader")
	spr.material = sm
	add_child(spr)

	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(18, 6)
	col.shape = sh
	add_child(col)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position.x += direction * speed * delta
	_life -= delta
	if _life <= 0.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if body in _hit_bodies:
		return
	if body.has_method("receive_hit") and body != shooter:
		_hit_bodies.append(body)
		var hd := HitData.new()
		hd.attacker = shooter
		hd.damage = damage
		hd.internal_damage = 8.0
		hd.posture_damage = 2.0
		hd.knockback = 14.0
		hd.direction = Vector2(direction, 0.0)
		hd.contact_point = global_position
		hd.is_projectile = true
		body.receive_hit(hd)
		HitFeel.spawn_particles(global_position, Vector2(direction, 0), Color(0.62, 0.94, 0.85), 10, 80.0)
	elif body is TileMapLayer or body is StaticBody2D:
		HitFeel.spawn_spark(global_position, Color(0.62, 0.94, 0.85), 3, 7.0)
		queue_free()
