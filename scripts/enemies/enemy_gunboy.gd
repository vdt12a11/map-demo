class_name EnemyGunBoy
extends EnemyBase
## Nine Sols Early-Game Enemy #3: GunBoy Marksman
## Keeps ranged distance and fires parryable crimson energy bolts (which Yi can reflect back!),
## or performs a close-range melee bash if Yi closes in.

const BULLET_SCRIPT := preload("res://scripts/enemies/enemy_bullet.gd")
var _do_melee := false


func _ready() -> void:
	enemy_id = "gunboy"
	max_hp = 65.0
	move_speed = 58.0
	patrol_range = 60.0
	detect_range = 195.0
	attack_range = 155.0
	attack_damage = 16.0
	sprite_offset_y = -25.0
	super._ready()


func _tick_chase(_delta: float) -> void:
	var p := _get_player()
	if p == null or global_position.distance_to(p.global_position) > detect_range * 1.4:
		ai_state = AIState.PATROL
		return
	var dx := p.global_position.x - global_position.x
	var dist := absf(dx)
	facing = 1 if dx >= 0.0 else -1

	if dist < 34.0 and absf(p.global_position.y - global_position.y) < 34.0 and _attack_cd <= 0.0:
		_do_melee = true
		_begin_attack_windup(p)
		return
	elif dist < 64.0:
		# Kite backwards slightly
		velocity.x = -facing * move_speed
		_play_anim("Run")
		return
	elif dist <= attack_range and absf(p.global_position.y - global_position.y) < 52.0 and _attack_cd <= 0.0:
		_do_melee = false
		_begin_attack_windup(p)
		return
	else:
		velocity.x = facing * (move_speed * 0.8)
		_play_anim("Walk")


func _begin_attack_windup(_player: Node2D) -> void:
	ai_state = AIState.WINDUP
	_state_timer = 0.34 if _do_melee else 0.44
	_hit_done = false
	_is_crimson_attack = false
	velocity.x = 0.0
	_play_anim("Idle")
	HitFeel.spawn_spark(global_position + Vector2(facing * 12, -18), Color(1.0, 0.45, 0.35), 4, 8.0)


func _on_enter_attack() -> void:
	if _do_melee:
		velocity.x = facing * 85.0
		_play_anim("Melee", true)
	else:
		velocity.x = 0.0
		_play_anim("Shoot", true)


func _tick_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	if not _hit_done and _state_timer <= 0.22:
		_hit_done = true
		if _do_melee:
			_do_melee_strike(36.0)
		else:
			_fire_bullet()
	if _state_timer <= 0.0:
		ai_state = AIState.RECOVER
		_state_timer = 0.48
		_attack_cd = 1.15
		_play_anim("Idle")


func _fire_bullet() -> void:
	var b := Area2D.new()
	b.set_script(BULLET_SCRIPT)
	b.direction = float(facing)
	b.shooter = self
	b.global_position = global_position + Vector2(facing * 14.0, -17.0)
	get_tree().current_scene.add_child(b)
	HitFeel.spawn_spark(b.global_position, Color(1.0, 0.5, 0.35), 3, 6.0)
