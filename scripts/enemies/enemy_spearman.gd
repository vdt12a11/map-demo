class_name EnemySpearman
extends EnemyBase
## Nine Sols Early-Game Enemy #2: Spearman Guard
## Long-reach spearman who alternates normal parryable thrusts with CRIMSON UNBLOCKABLE thrusts
## (teaching Unbounded Counter & Tai-Chi Jump Kick!) and tactical Roll repositioning.

var _attack_counter: int = 0


func _ready() -> void:
	enemy_id = "spearman"
	max_hp = 115.0
	move_speed = 44.0
	patrol_range = 76.0
	detect_range = 165.0
	attack_range = 46.0
	attack_damage = 22.0
	sprite_offset_y = -25.0
	super._ready()


func _begin_attack_windup(_player: Node2D) -> void:
	_attack_counter += 1
	ai_state = AIState.WINDUP
	_hit_done = false
	# Every 2nd attack is a Crimson Unblockable Thrust!
	_is_crimson_attack = (_attack_counter % 2 == 0)
	_state_timer = 0.56 if _is_crimson_attack else 0.38
	velocity.x = -facing * 24.0
	_play_anim("Idle")
	var glint_col := Color(1.0, 0.20, 0.22) if _is_crimson_attack else Color(1.0, 0.92, 0.55)
	HitFeel.spawn_spark(global_position + Vector2(facing * 14, -20), glint_col, 6 if _is_crimson_attack else 4, 13.0 if _is_crimson_attack else 8.0)


func _on_enter_attack() -> void:
	velocity.x = facing * (175.0 if _is_crimson_attack else 120.0)
	_play_anim("Attack", true)


func _tick_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
	if not _hit_done and _state_timer <= 0.22:
		_hit_done = true
		_do_melee_strike(attack_range + 12.0)
	if _state_timer <= 0.0:
		ai_state = AIState.RECOVER
		_state_timer = 0.50
		_attack_cd = 0.85
		_is_crimson_attack = false
		_play_anim("Roll", true)
		velocity.x = -facing * 75.0
