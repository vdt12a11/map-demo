class_name EnemyBase
extends CharacterBody2D
## Base class for pixel-cooked Nine Sols enemies (Minion, Spearman, GunBoy).
## Features normal-mapped 6-band pixel lighting, internal damage buildup for Talisman detonation,
## crimson unblockable telegraphs, stagger/stun on Parry/Unbounded Counter, and crisp pixel HP bars.

const PIXEL_LIT_SHADER := preload("res://shaders/pixel_lit_hitflash.gdshader")

enum AIState { PATROL, CHASE, WINDUP, ATTACK, RECOVER, STUN, HURT, DEAD }

@export var enemy_id: String = "minion"
@export var max_hp: float = 80.0
@export var move_speed: float = 48.0
@export var patrol_range: float = 72.0
@export var detect_range: float = 145.0
@export var attack_range: float = 34.0
@export var attack_damage: float = 18.0
@export var sprite_offset_y: float = -26.0
@export var sprite_faces_left: bool = true # Nine Sols enemy atlases face LEFT by default!
@export var use_hd_original_art: bool = true # True = original HD Nine Sols art, False = pixel-cooked
@export var respawnable: bool = true

var hp: float = 80.0
var internal_dmg: float = 0.0
var ai_state: AIState = AIState.PATROL
var facing: int = -1
var spawn_pos: Vector2 = Vector2.ZERO
var _state_timer: float = 0.0
var _attack_cd: float = 0.0
var _hit_done: bool = false
var _is_crimson_attack: bool = false
var _talisman_stuck: float = 0.0
var _current_anim: String = ""
var _gravity: float = 780.0

var sprite: AnimatedSprite2D
var _talisman_icon: Sprite2D


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4 # Enemy
	collision_mask = 1 | 32 # World | OneWay
	spawn_pos = global_position
	hp = max_hp
	_build_nodes()
	_setup_sprites()
	Events.player_respawned.connect(_on_player_respawned)


func _build_nodes() -> void:
	if not has_node("AnimatedSprite2D"):
		sprite = AnimatedSprite2D.new()
		sprite.name = "AnimatedSprite2D"
		sprite.position = Vector2(0, sprite_offset_y)
		add_child(sprite)
	else:
		sprite = $AnimatedSprite2D

	if not has_node("CollisionShape2D"):
		var col := CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var sh := RectangleShape2D.new()
		sh.size = Vector2(14, 28)
		col.shape = sh
		col.position = Vector2(0, -14)
		add_child(col)

	_talisman_icon = Sprite2D.new()
	_talisman_icon.texture = load("res://assets/props/talisman_tag.png")
	_talisman_icon.position = Vector2(0, -24)
	_talisman_icon.visible = false
	_talisman_icon.z_index = 15
	_talisman_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_talisman_icon)


func _setup_sprites() -> void:
	var folder := ("res://assets/sprites/enemies_hd/%s" if use_hd_original_art else "res://assets/sprites/enemies/%s") % enemy_id
	var loops: Array[String] = ["Idle", "Walk", "Run", "Stun"]
	sprite.sprite_frames = SpriteSheetBuilder.build_from_manifest(folder, loops)
	var sm := ShaderMaterial.new()
	sm.shader = PIXEL_LIT_SHADER
	sm.set_shader_parameter("light_radius", 210.0)
	sm.set_shader_parameter("light_bands", 6)
	sprite.material = sm
	if use_hd_original_art:
		sprite.scale = Vector2(0.25, 0.25)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		sprite.scale = Vector2.ONE
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_current_anim = ""
	_play_anim("Idle", true)


func set_hd_art_mode(enabled: bool) -> void:
	use_hd_original_art = enabled
	_setup_sprites()


func _play_anim(anim_name: String, force: bool = false) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(anim_name):
		if sprite.sprite_frames.has_animation("Idle"):
			anim_name = "Idle"
		else:
			return
	if force or _current_anim != anim_name:
		_current_anim = anim_name
		sprite.play(anim_name)


func _get_player() -> Node2D:
	var list := get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _physics_process(delta: float) -> void:
	if ai_state == AIState.DEAD:
		return

	_attack_cd = maxf(0.0, _attack_cd - delta)
	if _talisman_stuck > 0.0:
		_talisman_stuck -= delta
		_talisman_icon.visible = _talisman_stuck > 0.0

	if not is_on_floor():
		velocity.y = minf(velocity.y + _gravity * delta, 340.0)

	match ai_state:
		AIState.PATROL:
			_tick_patrol(delta)
		AIState.CHASE:
			_tick_chase(delta)
		AIState.WINDUP:
			_tick_windup(delta)
		AIState.ATTACK:
			_tick_attack(delta)
		AIState.RECOVER:
			_tick_recover(delta)
		AIState.STUN:
			_tick_stun(delta)
		AIState.HURT:
			_tick_hurt(delta)

	move_and_slide()
	sprite.flip_h = (facing > 0) if sprite_faces_left else (facing < 0)
	_update_shader_telegraph()
	queue_redraw()


func _tick_patrol(_delta: float) -> void:
	var p := _get_player()
	if p and global_position.distance_to(p.global_position) < detect_range and absf(p.global_position.y - global_position.y) < 72.0:
		ai_state = AIState.CHASE
		return
	velocity.x = facing * (move_speed * 0.65)
	if absf(global_position.x - spawn_pos.x) > patrol_range:
		facing = -1 if global_position.x > spawn_pos.x else 1
	elif is_on_wall():
		facing = -facing
	_play_anim("Walk")


func _tick_chase(_delta: float) -> void:
	var p := _get_player()
	if p == null or global_position.distance_to(p.global_position) > detect_range * 1.6:
		ai_state = AIState.PATROL
		return
	var dx := p.global_position.x - global_position.x
	facing = 1 if dx >= 0.0 else -1
	if absf(dx) <= attack_range and absf(p.global_position.y - global_position.y) < 40.0 and _attack_cd <= 0.0:
		_begin_attack_windup(p)
		return
	velocity.x = facing * move_speed
	_play_anim("Walk")


func _begin_attack_windup(_player: Node2D) -> void:
	ai_state = AIState.WINDUP
	_state_timer = 0.38
	_hit_done = false
	_is_crimson_attack = false
	velocity.x = 0.0
	_play_anim("Idle")
	HitFeel.spawn_spark(global_position + Vector2(facing * 10, -20), Color(1.0, 0.92, 0.52), 3, 7.0)


func _tick_windup(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	if _state_timer <= 0.0:
		ai_state = AIState.ATTACK
		_state_timer = 0.36
		_hit_done = false
		_on_enter_attack()


func _on_enter_attack() -> void:
	velocity.x = facing * 85.0
	_play_anim("Attack", true)


func _tick_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 350.0 * delta)
	if not _hit_done and _state_timer <= 0.22:
		_hit_done = true
		_do_melee_strike(attack_range + 8.0)
	if _state_timer <= 0.0:
		ai_state = AIState.RECOVER
		_state_timer = 0.42
		_attack_cd = 0.65
		_is_crimson_attack = false
		_play_anim("Idle")


func _tick_recover(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
	if _state_timer <= 0.0:
		ai_state = AIState.CHASE


func _tick_stun(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 480.0 * delta)
	if _state_timer <= 0.0:
		ai_state = AIState.CHASE


func _tick_hurt(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 480.0 * delta)
	if _state_timer <= 0.0:
		ai_state = AIState.CHASE


func _do_melee_strike(reach: float) -> void:
	var p := _get_player()
	if p == null or not p.has_method("receive_hit"):
		return
	var diff := p.global_position - global_position
	if absf(diff.x) <= reach and signf(diff.x) == facing and absf(diff.y) < 34.0:
		var hd := HitData.new()
		hd.attacker = self
		hd.damage = attack_damage
		hd.knockback = 15.0 if _is_crimson_attack else 10.0
		hd.direction = Vector2(facing, 0.0)
		hd.contact_point = (global_position + p.global_position) * 0.5 + Vector2(0, -14)
		hd.is_crimson = _is_crimson_attack
		p.receive_hit(hd)


func receive_hit(hit: HitData) -> bool:
	if ai_state == AIState.DEAD:
		return false
	hp = maxf(0.0, hp - hit.damage)
	internal_dmg = minf(hp, internal_dmg + hit.internal_damage + hit.damage * 0.35)
	var is_kill := hp <= 0.0
	HitFeel.register_hit(hit.attacker, self, sprite, hit.contact_point, hit.direction, hit.damage, is_kill, hit.knockback)

	if is_kill:
		_die()
	elif ai_state != AIState.WINDUP and ai_state != AIState.ATTACK:
		ai_state = AIState.HURT
		_state_timer = 0.20
		_play_anim("Hurt", true)
	return true


func receive_talisman_detonate(base_dmg: float, attacker: Node2D) -> float:
	if ai_state == AIState.DEAD:
		return 0.0
	_talisman_stuck = 0.35
	_talisman_icon.visible = true
	var total := base_dmg + internal_dmg * 1.4
	internal_dmg = 0.0
	hp = maxf(0.0, hp - total)
	var is_kill := hp <= 0.0
	HitFeel.flash_sprite(sprite, 4, Color(0.62, 0.98, 0.85))
	if is_kill:
		HitFeel.register_hit(attacker, self, sprite, global_position + Vector2(0, -16), Vector2(facing * -1, 0), 0.0, true, 16.0, Color(0.62, 0.98, 0.85))
		_die()
	else:
		ai_state = AIState.STUN
		_state_timer = 0.95
		_play_anim("Stun" if sprite.sprite_frames.has_animation("Stun") else "Hurt", true)
	return total


func receive_tai_chi_kick(_attacker: Node2D) -> void:
	if ai_state == AIState.DEAD:
		return
	internal_dmg = minf(hp, internal_dmg + 22.0)
	_is_crimson_attack = false
	ai_state = AIState.STUN
	_state_timer = 1.1
	HitFeel.flash_sprite(sprite, 3, Color(1.0, 0.92, 0.52))
	_play_anim("Stun" if sprite.sprite_frames.has_animation("Stun") else "Hurt", true)


func on_parried_by_player(_player: Node2D, accurate: bool, is_unbounded: bool) -> void:
	if ai_state == AIState.DEAD:
		return
	if is_unbounded:
		internal_dmg = minf(hp, internal_dmg + 32.0)
		_is_crimson_attack = false
		ai_state = AIState.STUN
		_state_timer = 1.35
		velocity.x = -facing * 120.0
		_play_anim("BigHurt" if sprite.sprite_frames.has_animation("BigHurt") else "Hurt", true)
	elif accurate:
		internal_dmg = minf(hp, internal_dmg + 16.0)
		ai_state = AIState.STUN
		_state_timer = 0.72
		velocity.x = -facing * 75.0
		_play_anim("Stun" if sprite.sprite_frames.has_animation("Stun") else "Hurt", true)


func _die() -> void:
	ai_state = AIState.DEAD
	visible = false
	set_collision_layer_value(3, false)
	_talisman_icon.visible = false
	Events.enemy_killed.emit(enemy_id, global_position)


func _on_player_respawned(_pos: Vector2) -> void:
	if not respawnable:
		return
	global_position = spawn_pos
	velocity = Vector2.ZERO
	hp = max_hp
	internal_dmg = 0.0
	ai_state = AIState.PATROL
	_is_crimson_attack = false
	visible = true
	set_collision_layer_value(3, true)
	_play_anim("Idle", true)


func _update_shader_telegraph() -> void:
	if sprite and sprite.material is ShaderMaterial:
		var sm := sprite.material as ShaderMaterial
		var val := 0.0
		if _is_crimson_attack and (ai_state == AIState.WINDUP or ai_state == AIState.ATTACK):
			val = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.025)
		sm.set_shader_parameter("crimson_telegraph", val)


func _draw() -> void:
	if ai_state == AIState.DEAD or hp >= max_hp:
		return
	# Crisp pixel-art mini HP + Internal Damage bar above enemy
	var bw := 24.0
	var bh := 3.0
	var top_left := Vector2(-bw * 0.5, -40.0)
	draw_rect(Rect2(top_left - Vector2(1, 1), Vector2(bw + 2, bh + 2)), Color(0.06, 0.05, 0.09))
	var hp_ratio := clampf(hp / max_hp, 0.0, 1.0)
	var int_ratio := clampf(internal_dmg / max_hp, 0.0, hp_ratio)
	draw_rect(Rect2(top_left, Vector2(bw * hp_ratio, bh)), Color(0.84, 0.22, 0.25))
	if int_ratio > 0.01:
		# Orange-gold internal damage segment ready to be detonated by Talisman!
		var x0 := top_left.x + bw * (hp_ratio - int_ratio)
		draw_rect(Rect2(Vector2(x0, top_left.y), Vector2(bw * int_ratio, bh)), Color(0.95, 0.65, 0.22))
