class_name EnemyMinion
extends EnemyBase
## Nine Sols Early-Game Enemy #1: Minion Blade Guard
## Classic melee patrol soldier — telegraphed parryable forward slash, vulnerable to Parry + Talisman.


func _ready() -> void:
	enemy_id = "minion"
	max_hp = 75.0
	move_speed = 50.0
	patrol_range = 68.0
	detect_range = 140.0
	attack_range = 32.0
	attack_damage = 16.0
	sprite_offset_y = -25.0
	super._ready()


func _begin_attack_windup(_player: Node2D) -> void:
	ai_state = AIState.WINDUP
	_state_timer = 0.36
	_hit_done = false
	_is_crimson_attack = false
	velocity.x = -facing * 18.0
	_play_anim("Parry", true)
	HitFeel.spawn_spark(global_position + Vector2(facing * 10, -20), Color(1.0, 0.92, 0.55), 4, 8.0)


func _on_enter_attack() -> void:
	velocity.x = facing * 110.0
	_play_anim("Attack", true)
