class_name EnemyBullet
extends Area2D
## GunBoy's crimson energy bolt — can be accurately parried and reflected back at enemies!

@export var speed: float = 175.0
@export var damage: float = 16.0
var direction: float = -1.0
var shooter: Node2D
var reflected: bool = false
var _life: float = 2.6
var _spr: Sprite2D


func _ready() -> void:
	collision_layer = 16 # EnemyHitbox
	collision_mask = 1 | 2 # World | Player
	_spr = Sprite2D.new()
	_spr.texture = load("res://assets/props/gunboy_bullet.png")
	_spr.flip_h = direction < 0.0
	_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/emissive_glow.gdshader")
	_spr.material = sm
	add_child(_spr)

	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(10, 6)
	col.shape = sh
	add_child(col)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position.x += direction * speed * delta
	_life -= delta
	if _life <= 0.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if body == shooter and not reflected:
		return
	if body is TileMapLayer or body is StaticBody2D:
		HitFeel.spawn_spark(global_position, Color(1.0, 0.35, 0.30), 3, 6.0)
		queue_free()
		return
	if body.has_method("receive_hit"):
		var hd := HitData.new()
		hd.attacker = self
		hd.damage = damage * (1.8 if reflected else 1.0)
		hd.internal_damage = 6.0
		hd.knockback = 10.0
		hd.direction = Vector2(direction, 0.0)
		hd.contact_point = global_position
		hd.is_projectile = true
		var did_hit: bool = body.receive_hit(hd)
		if did_hit:
			queue_free()


func on_parried_by_player(player: Node2D, accurate: bool, _is_unbounded: bool) -> void:
	if accurate and not reflected:
		# Reflect bolt back at enemies!
		reflected = true
		shooter = player
		direction = -direction
		speed = 290.0
		_life = 2.0
		collision_layer = 8 # PlayerHitbox
		collision_mask = 1 | 4 # World | Enemy
		_spr.flip_h = direction < 0.0
		_spr.modulate = Color(0.55, 1.0, 0.85)
	else:
		queue_free()
