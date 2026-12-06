class_name YiPlayer
extends CharacterBody2D
## Playable Yi (Nine Sols) Character Controller
## Implements Nine Sols movement constants, input buffers, anti-spam Parry + Unbounded Counter,
## Internal Damage, 3-hit Combo + Cross-State Charge, Talisman Qi Blast, Azure Bow, Wall Stick/Jump,
## Double Jump, Dash Roll, Tai-Chi Jump Kick, and Medicine Pipe healing.

const PIXEL_LIT_SHADER := preload("res://shaders/pixel_lit_hitflash.gdshader")
const ARROW_SCRIPT := preload("res://scripts/player/yi_arrow.gd")
const DARK_SAMURAI_FRAMES := preload("res://assets/sprites/dark_samurai/dark_samurai.tres")

@export_group("Dark Samurai Visuals")
## true = Wide Lunge with baked VFX in sprite (Attack1..4); false = clean body without VFX (AttackClean1..4)
@export var use_baked_attack_vfx: bool = true
@export var dark_samurai_scale: float = 0.46

enum State {
	NORMAL,
	DASH,
	ATTACK,
	CHARGE_ATTACK,
	PARRY,
	PARRY_COUNTER_PREP,
	PARRY_COUNTER_ATK,
	TALISMAN_DASH,
	TALISMAN_DETONATE,
	BOW,
	HEAL,
	WALL_STICK,
	JUMP_KICK,
	HURT,
	DEAD,
}

# --- Movement Constants (scaled to 48x48 pixel art, preserving Nine Sols ratios) ---
@export_group("Movement")
@export var run_speed: float = 138.0
@export var ground_accel: float = 1650.0
@export var ground_friction: float = 1350.0
@export var turn_friction: float = 2400.0
@export var air_accel: float = 520.0
@export var air_friction: float = 180.0

@export_group("Jump & Gravity")
@export var jump_speed: float = -242.0
@export var air_jump_speed: float = -222.0
@export var jump_cut_mult: float = 0.35
@export var gravity_up: float = 640.0
@export var gravity_down: float = 1020.0
@export var attack_flow_gravity: float = 340.0
@export var apex_threshold: float = 38.0
@export var max_fall_speed: float = 320.0
@export var fast_fall_gravity: float = 1650.0
@export var fast_fall_max: float = 420.0

@export_group("Dash & Wall")
@export var dash_speed: float = 265.0
@export var dash_duration: float = 0.19
@export var wall_slide_max: float = 95.0
@export var wall_jump_vx: float = 185.0
@export var wall_jump_vy: float = -232.0

# --- Combat & Nine Sols Resources ---
var max_hp: float = 100.0
var hp: float = 100.0
var internal_damage: float = 0.0
var max_qi: int = 3
var qi: int = 1
var max_pipes: int = 3
var pipes: int = 3
var max_arrows: int = 3
var arrows: int = 3
var attack_power_bonus: float = 0.0

var state: State = State.NORMAL
var facing: int = 1
var respawn_point: Vector2 = Vector2.ZERO

# --- Input Buffers (SecondBrain [[nine-sols-input-buffer-values]]) ---
var _jump_buf: float = 0.0
var _attack_buf: float = 0.0
var _parry_buf: float = 0.0
var _dash_buf: float = 0.0
var _talisman_buf: float = 0.0
var _coyote: float = 0.0
var _wall_coyote: float = 0.0
var _last_wall_normal: float = 0.0

# --- State Timers & Flags ---
var _state_timer: float = 0.0
var _can_double_jump: bool = true
var _dash_charges: int = 2
var _dash_regen_timer: float = 0.0
var _dash_cd: float = 0.0
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_hit_done: bool = false
var _can_parry_cancel: bool = false
var _can_move_cancel: bool = false
var _charge_hold_time: float = 0.0
var _is_charged: bool = false
var _fast_falling: bool = false

# --- Parry Anti-Spam Queue (Nine Sols PlayerInputCommandQueue) ---
var _parry_timestamps: Array[float] = []
var _parry_accurate_timer: float = 0.0
var _parry_active_timer: float = 0.0
var _parry_cd: float = 0.0
var _parry_hold_time: float = 0.0
var _parry_succeeded: bool = false

# --- Talisman State ---
var _talisman_target: Node2D = null
var _iframes_timer: float = 0.0
var _internal_regen_delay: float = 0.0
var _current_anim: String = ""

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_area: Area2D = $AttackArea
@onready var attack_shape: CollisionShape2D = $AttackArea/CollisionShape2D
@onready var player_light: PointLight2D = $PlayerLight


func _ready() -> void:
	add_to_group("player")
	respawn_point = global_position
	_setup_animations_and_shader()
	_emit_stats()


func _setup_animations_and_shader() -> void:
	sprite.sprite_frames = DARK_SAMURAI_FRAMES
	sprite.scale = Vector2(dark_samurai_scale, dark_samurai_scale)
	# FOOT_Y = 98 in 104px cell -> center offset = -46px at 1x scale
	sprite.position = Vector2(0.0, -46.0 * dark_samurai_scale)
	var sm := ShaderMaterial.new()
	sm.shader = PIXEL_LIT_SHADER
	sm.set_shader_parameter("light_radius", 210.0)
	sm.set_shader_parameter("light_bands", 6)
	sprite.material = sm
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_play_anim("Idle")


func _emit_stats() -> void:
	Events.player_stats_changed.emit(hp, internal_damage, max_hp, qi, max_qi, pipes, max_pipes, arrows, max_arrows)


func _play_anim(anim_name: String, force: bool = false) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(anim_name):
		return
	if force or _current_anim != anim_name:
		_current_anim = anim_name
		sprite.play(anim_name)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
		velocity.y = minf(velocity.y + gravity_down * delta, max_fall_speed)
		move_and_slide()
		return

	_update_buffers_and_timers(delta)
	_update_cross_state_charge(delta)

	match state:
		State.NORMAL:
			_tick_normal(delta)
		State.WALL_STICK:
			_tick_wall_stick(delta)
		State.DASH:
			_tick_dash(delta)
		State.ATTACK:
			_tick_attack(delta)
		State.CHARGE_ATTACK:
			_tick_charge_attack(delta)
		State.PARRY:
			_tick_parry(delta)
		State.PARRY_COUNTER_PREP:
			_tick_parry_counter_prep(delta)
		State.PARRY_COUNTER_ATK:
			_tick_parry_counter_atk(delta)
		State.TALISMAN_DASH:
			_tick_talisman_dash(delta)
		State.TALISMAN_DETONATE:
			_tick_talisman_detonate(delta)
		State.BOW:
			_tick_bow(delta)
		State.HEAL:
			_tick_heal(delta)
		State.JUMP_KICK:
			_tick_jump_kick(delta)
		State.HURT:
			_tick_hurt(delta)

	move_and_slide()
	_update_visuals()


func _update_buffers_and_timers(delta: float) -> void:
	# Input buffers (Nine Sols windows)
	if Input.is_action_just_pressed("jump"):
		_jump_buf = 0.20 if not is_on_floor() else 0.15
	else:
		_jump_buf = maxf(0.0, _jump_buf - delta)

	if Input.is_action_just_pressed("attack"):
		_attack_buf = 0.15
	else:
		_attack_buf = maxf(0.0, _attack_buf - delta)

	if Input.is_action_just_pressed("parry"):
		_parry_buf = 0.20
	else:
		_parry_buf = maxf(0.0, _parry_buf - delta)

	if Input.is_action_just_pressed("dash"):
		_dash_buf = 0.25
	else:
		_dash_buf = maxf(0.0, _dash_buf - delta)

	if Input.is_action_just_pressed("talisman"):
		_talisman_buf = 0.25
	else:
		_talisman_buf = maxf(0.0, _talisman_buf - delta)

	# Coyote timers
	if is_on_floor():
		_coyote = 0.06
		_can_double_jump = true
		_fast_falling = false
	else:
		_coyote = maxf(0.0, _coyote - delta)

	if is_on_wall_only():
		_wall_coyote = 0.16
		_last_wall_normal = get_wall_normal().x
	else:
		_wall_coyote = maxf(0.0, _wall_coyote - delta)

	# Cooldowns & regen
	_parry_cd = maxf(0.0, _parry_cd - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_combo_reset_timer = maxf(0.0, _combo_reset_timer - delta)
	if _combo_reset_timer <= 0.0:
		_combo_step = 0

	if _dash_charges < 2:
		_dash_regen_timer += delta
		if _dash_regen_timer >= 0.75:
			_dash_regen_timer = 0.0
			_dash_charges += 1

	# Prune parry anti-spam timestamps older than 0.5s
	var now := Time.get_ticks_msec() / 1000.0
	while not _parry_timestamps.is_empty() and (now - _parry_timestamps[0]) > 0.5:
		_parry_timestamps.pop_front()

	# I-frames & Internal Damage slow recovery (signature Nine Sols!)
	if _iframes_timer > 0.0:
		_iframes_timer = maxf(0.0, _iframes_timer - delta)
	if _internal_regen_delay > 0.0:
		_internal_regen_delay -= delta
	elif internal_damage > 0.0:
		internal_damage = maxf(0.0, internal_damage - 7.5 * delta)
		_emit_stats()


func _update_cross_state_charge(delta: float) -> void:
	# Nine Sols: Charge timer runs across Normal, Attack, Dash, Parry states!
	if state in [State.NORMAL, State.ATTACK, State.DASH, State.PARRY, State.WALL_STICK]:
		if Input.is_action_pressed("attack"):
			_charge_hold_time += delta
			if _charge_hold_time >= 0.52 and not _is_charged:
				_is_charged = true
				HitFeel.spawn_spark(global_position + Vector2(0, -16), Color(0.62, 0.98, 0.85), 3, 9.0)
		else:
			if _is_charged and state == State.NORMAL:
				_start_charge_attack()
			_charge_hold_time = 0.0
			_is_charged = false


# ==============================================================================
# NORMAL LOCOMOTION
# ==============================================================================
func _tick_normal(delta: float) -> void:
	var move_x := Input.get_axis("move_left", "move_right")
	var holding_down := Input.is_action_pressed("move_down")

	# Priority combat/action triggers
	if _parry_buf > 0.0 and _parry_cd <= 0.0:
		_start_parry()
		return
	if _talisman_buf > 0.0 and qi > 0:
		_start_talisman_dash()
		return
	if _dash_buf > 0.0 and _dash_cd <= 0.0 and _dash_charges > 0:
		_start_dash(move_x)
		return
	if _attack_buf > 0.0:
		_start_attack()
		return
	if Input.is_action_just_pressed("bow") and arrows > 0:
		_start_bow()
		return
	if Input.is_action_just_pressed("heal") and is_on_floor() and pipes > 0 and (hp < max_hp or internal_damage > 0.0):
		_start_heal()
		return

	# Drop through one-way platform (Down + Jump)
	if holding_down and _jump_buf > 0.0 and is_on_floor():
		position.y += 2.0
		_jump_buf = 0.0
		_coyote = 0.0
		velocity.y = 45.0
		return

	# Jump / Wall Jump / Double Jump
	if _jump_buf > 0.0:
		if _coyote > 0.0:
			velocity.y = jump_speed
			_jump_buf = 0.0
			_coyote = 0.0
			HitFeel.spawn_particles(global_position, Vector2.UP, Color(0.85, 0.82, 0.75), 5, 50.0)
		elif _wall_coyote > 0.0:
			velocity.x = _last_wall_normal * wall_jump_vx
			velocity.y = wall_jump_vy
			facing = int(signf(_last_wall_normal))
			_jump_buf = 0.0
			_wall_coyote = 0.0
			_play_anim("WallJump", true)
		elif _can_double_jump:
			velocity.y = air_jump_speed
			_can_double_jump = false
			_fast_falling = false
			_jump_buf = 0.0
			_play_anim("AirJump", true)
			HitFeel.spawn_particles(global_position, Vector2.UP, Color(0.62, 0.94, 0.85), 8, 90.0)

	# Variable jump cut
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= jump_cut_mult

	# Fast fall in air
	if not is_on_floor() and holding_down and velocity.y > 0.0:
		_fast_falling = true

	# Horizontal kinematics
	if move_x != 0.0:
		facing = 1 if move_x > 0.0 else -1
	var target_vx := move_x * run_speed
	if is_on_floor():
		if move_x != 0.0:
			var is_turning := velocity.x != 0.0 and signf(move_x) != signf(velocity.x)
			velocity.x = move_toward(velocity.x, target_vx, (turn_friction if is_turning else ground_accel) * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)
	else:
		var rate := air_accel if move_x != 0.0 else air_friction
		velocity.x = move_toward(velocity.x, target_vx, rate * delta)

	# Gravity (Asymmetric + Apex Hang + Fast Fall)
	if not is_on_floor():
		var g := gravity_up
		if _fast_falling:
			g = fast_fall_gravity
		elif absf(velocity.y) < apex_threshold:
			g = gravity_up * 0.62
		elif velocity.y > 0.0:
			g = gravity_down
		velocity.y = minf(velocity.y + g * delta, fast_fall_max if _fast_falling else max_fall_speed)

		# Wall stick check
		if is_on_wall_only() and velocity.y > 0.0 and move_x != 0.0 and signf(move_x) == -signf(get_wall_normal().x):
			state = State.WALL_STICK
			_can_double_jump = true
			_play_anim("WallStick", true)
			return

	# Locomotion animation selection
	if is_on_floor():
		if absf(velocity.x) > 12.0:
			if move_x != 0.0 and signf(move_x) != signf(velocity.x):
				_play_anim("TurnAround")
			else:
				_play_anim("Run")
		else:
			_play_anim("Idle")
	else:
		if _fast_falling:
			_play_anim("FastFall")
		elif _current_anim != "AirJump" and _current_anim != "WallJump":
			_play_anim("Jump")


func _tick_wall_stick(delta: float) -> void:
	var wn := get_wall_normal().x
	if is_on_floor() or not is_on_wall():
		state = State.NORMAL
		return
	if _parry_buf > 0.0 and _parry_cd <= 0.0:
		_start_parry(true)
		return
	if _attack_buf > 0.0:
		facing = int(signf(wn)) if wn != 0.0 else facing
		_start_attack(true)
		return
	if _jump_buf > 0.0:
		velocity.x = wn * wall_jump_vx
		velocity.y = wall_jump_vy
		facing = int(signf(wn)) if wn != 0.0 else -facing
		_jump_buf = 0.0
		state = State.NORMAL
		_play_anim("WallJump", true)
		return

	var move_x := Input.get_axis("move_left", "move_right")
	if move_x != 0.0 and signf(move_x) == signf(wn):
		state = State.NORMAL
		return

	velocity.y = minf(velocity.y + 380.0 * delta, wall_slide_max)
	facing = -int(signf(wn)) if wn != 0.0 else facing
	_play_anim("WallStick")


# ==============================================================================
# DASH / ROLL
# ==============================================================================
func _start_dash(move_x: float) -> void:
	_dash_buf = 0.0
	_dash_charges -= 1
	_dash_cd = 0.14
	if move_x != 0.0:
		facing = 1 if move_x > 0.0 else -1
	state = State.DASH
	_state_timer = dash_duration
	_iframes_timer = maxf(_iframes_timer, dash_duration + 0.04)
	velocity = Vector2(facing * dash_speed, 0.0)
	_play_anim("DashRoll" if is_on_floor() else "Dash", true)
	HitFeel.spawn_particles(global_position, Vector2(-facing, 0), Color(0.85, 0.85, 0.9), 7, 45.0)


func _tick_dash(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, facing * 90.0, 480.0 * delta)
	velocity.y = 0.0
	if _parry_buf > 0.0 and _parry_cd <= 0.0:
		_start_parry()
		return
	if _state_timer <= 0.0:
		velocity.x *= 0.65
		state = State.NORMAL


# ==============================================================================
# SWORD COMBO & CHARGED ATTACK
# ==============================================================================
func _start_attack(from_wall: bool = false) -> void:
	_attack_buf = 0.0
	state = State.ATTACK
	_attack_hit_done = false
	_can_parry_cancel = false
	_can_move_cancel = false
	_combo_step = (_combo_step % 4) + 1
	_combo_reset_timer = 0.58
	_state_timer = 0.25 if _combo_step < 4 else 0.34

	var move_x := Input.get_axis("move_left", "move_right")
	if move_x != 0.0 and not from_wall:
		facing = 1 if move_x > 0.0 else -1

	if is_on_floor():
		velocity.x = facing * (60.0 if _combo_step < 4 else 96.0)
	else:
		# Nine Sols Air-Stall (AttackFlowGravity)
		velocity.y = minf(velocity.y, 18.0)

	var atk_prefix := "Attack" if use_baked_attack_vfx else "AttackClean"
	if from_wall:
		_play_anim(atk_prefix + "1", true)
	elif not is_on_floor():
		_play_anim(atk_prefix + str(mini(_combo_step, 3)), true)
	else:
		_play_anim(atk_prefix + str(_combo_step), true)


func _tick_attack(delta: float) -> void:
	_state_timer -= delta
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	else:
		velocity.y = minf(velocity.y + attack_flow_gravity * delta, 160.0)

	# Active hit frame window (pixel-measured reach scaled by dark_samurai_scale)
	if not _attack_hit_done and _state_timer <= 0.16:
		_attack_hit_done = true
		var is_finisher := (_combo_step == 4)
		var dmg := (16.0 if not is_finisher else 26.0) + attack_power_bonus
		var box_w := roundf((82.0 if not is_finisher else 84.0) * dark_samurai_scale)
		var box_h := roundf((68.0 if not is_finisher else 80.0) * dark_samurai_scale)
		_perform_melee_hit(dmg, 4.0, 11.0 if not is_finisher else 17.0, false, Vector2(box_w, box_h))

	# Nine Sols Cancel Matrix: CanParry opens BEFORE CanMove!
	if _state_timer <= 0.14:
		_can_parry_cancel = true
	if _state_timer <= 0.07:
		_can_move_cancel = true

	if _can_parry_cancel and _parry_buf > 0.0 and _parry_cd <= 0.0:
		_start_parry()
		return
	if _can_move_cancel:
		if _talisman_buf > 0.0 and qi > 0:
			_start_talisman_dash()
			return
		if _dash_buf > 0.0 and _dash_cd <= 0.0 and _dash_charges > 0:
			_start_dash(Input.get_axis("move_left", "move_right"))
			return
		if _attack_buf > 0.0:
			_start_attack()
			return

	if _state_timer <= 0.0:
		state = State.NORMAL


func _start_charge_attack() -> void:
	state = State.CHARGE_ATTACK
	_state_timer = 0.34
	_attack_hit_done = false
	velocity.x = facing * 135.0
	_play_anim("ChargingAttack_Ground" if is_on_floor() else "ChargingAttack_Air", true)
	HitFeel.emit_ripple(global_position + Vector2(facing * 14, -14), 0.75)


func _tick_charge_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 720.0 * delta)
	if not is_on_floor():
		velocity.y = minf(velocity.y + attack_flow_gravity * delta, 140.0)
	if not _attack_hit_done and _state_timer <= 0.22:
		_attack_hit_done = true
		_perform_melee_hit(36.0 + attack_power_bonus, 12.0, 22.0, false, Vector2(36, 26))
	if _state_timer <= 0.0:
		state = State.NORMAL


func _perform_melee_hit(damage: float, internal_dmg: float, knock: float, is_talisman: bool, box_size: Vector2 = Vector2(28, 22)) -> void:
	(attack_shape.shape as RectangleShape2D).size = box_size
	attack_area.position = Vector2(facing * (box_size.x * 0.5 + 4.0), -14.0)
	attack_area.force_update_transform()

	var hit_any := false
	for body in attack_area.get_overlapping_bodies():
		if body == self:
			continue
		if body.has_method("receive_hit"):
			var hd := HitData.new()
			hd.attacker = self
			hd.damage = damage
			hd.internal_damage = internal_dmg
			hd.posture_damage = 1.5 if _combo_step == 3 else 1.0
			hd.knockback = knock
			hd.direction = Vector2(facing, 0.0)
			hd.contact_point = (global_position + body.global_position) * 0.5 + Vector2(0, -14)
			hd.is_talisman = is_talisman
			body.receive_hit(hd)
			hit_any = true
	if not hit_any:
		# Subtle sword swing arc even on whiff (Nine Sols separates swing vs hit VFX)
		HitFeel.spawn_trail(global_position + Vector2(facing * 16, -15), Vector2(facing, 0), Color(0.85, 0.92, 0.95, 0.6), 4, 13.0)


# ==============================================================================
# PARRY / DEFLECT & UNBOUNDED COUNTER (Signature Nine Sols!)
# ==============================================================================
func _start_parry(from_wall: bool = false) -> void:
	_parry_buf = 0.0
	_parry_succeeded = false
	_parry_hold_time = 0.0

	# Anti-spam command queue (SecondBrain [[nine-sols-input-buffer-values]])
	var spam_level := _parry_timestamps.size()
	var now := Time.get_ticks_msec() / 1000.0
	_parry_timestamps.append(now)

	var acc_win := 0.135 if spam_level == 0 else (0.100 if spam_level == 1 else 0.0)
	_parry_accurate_timer = acc_win
	_parry_active_timer = 0.24
	_state_timer = 0.26

	state = State.PARRY
	if is_on_floor():
		velocity.x *= 0.35
	else:
		velocity.y = minf(velocity.y, 40.0)

	if from_wall:
		_play_anim("WallParry", true)
	elif not is_on_floor():
		_play_anim("Parry_Sky", true)
	else:
		_play_anim("Parry_Ground", true)


func _tick_parry(delta: float) -> void:
	_state_timer -= delta
	_parry_accurate_timer = maxf(0.0, _parry_accurate_timer - delta)
	_parry_active_timer = maxf(0.0, _parry_active_timer - delta)

	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 950.0 * delta)
	else:
		velocity.y = minf(velocity.y + gravity_up * 0.7 * delta, max_fall_speed)

	# Hold Parry -> Unbounded Counter Prepare (0.24s+ grounded)
	if is_on_floor() and Input.is_action_pressed("parry"):
		_parry_hold_time += delta
		if _parry_hold_time >= 0.22:
			state = State.PARRY_COUNTER_PREP
			_state_timer = 1.20
			_play_anim("ParryCounterPrepare", true)
			HitFeel.spawn_spark(global_position + Vector2(0, -14), Color(1.0, 0.42, 0.32), 4, 12.0)
			return

	# Parry-to-Parry & early cancels after successful deflect!
	if _parry_succeeded:
		if _parry_buf > 0.0:
			_start_parry()
			return
		if _state_timer <= 0.16:
			if _talisman_buf > 0.0 and qi > 0:
				_start_talisman_dash()
				return
			if _attack_buf > 0.0:
				_start_attack()
				return
			if _jump_buf > 0.0:
				state = State.NORMAL
				return

	# Tai-Chi Jump Kick in midair if pressing Jump during air parry!
	if not is_on_floor() and _jump_buf > 0.0:
		_start_jump_kick()
		return

	if _state_timer <= 0.0:
		if not _parry_succeeded:
			_parry_cd = 0.20 if is_on_floor() else 0.45
		state = State.NORMAL


func _tick_parry_counter_prep(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
	if not Input.is_action_pressed("parry") or _state_timer <= 0.0:
		# Release Unbounded Counter!
		state = State.PARRY_COUNTER_ATK
		_state_timer = 0.28
		_parry_accurate_timer = 0.18
		_parry_active_timer = 0.22
		_play_anim("ParryCounterAttack", true)
		HitFeel.emit_ripple(global_position + Vector2(0, -14), 1.15)


func _tick_parry_counter_atk(delta: float) -> void:
	_state_timer -= delta
	_parry_accurate_timer = maxf(0.0, _parry_accurate_timer - delta)
	_parry_active_timer = maxf(0.0, _parry_active_timer - delta)
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	if _state_timer <= 0.0:
		state = State.NORMAL


func _start_jump_kick() -> void:
	_jump_buf = 0.0
	state = State.JUMP_KICK
	_state_timer = 0.24
	_attack_hit_done = false
	velocity.y = -60.0
	_play_anim("JumpKick", true)


func _tick_jump_kick(delta: float) -> void:
	_state_timer -= delta
	velocity.y = minf(velocity.y + gravity_up * 0.65 * delta, max_fall_speed)
	if not _attack_hit_done:
		for body in attack_area.get_overlapping_bodies():
			if body != self and body.has_method("receive_tai_chi_kick"):
				_attack_hit_done = true
				body.receive_tai_chi_kick(self)
				velocity.y = -255.0
				_can_double_jump = true
				qi = mini(max_qi, qi + 1)
				_emit_stats()
				Events.parry_triggered.emit(global_position, true, false)
				break
	if _state_timer <= 0.0 or is_on_floor():
		state = State.NORMAL


# ==============================================================================
# TALISMAN / QI BLAST (FooAttackInitDash -> FooAttack -> FooAttackHit)
# ==============================================================================
func _start_talisman_dash() -> void:
	_talisman_buf = 0.0
	qi = maxi(0, qi - 1)
	_emit_stats()
	state = State.TALISMAN_DASH
	_state_timer = 0.22
	_talisman_target = null
	_iframes_timer = maxf(_iframes_timer, 0.26)
	velocity = Vector2(facing * 290.0, 0.0)
	_play_anim("FooAttackInitDash", true)


func _tick_talisman_dash(delta: float) -> void:
	_state_timer -= delta
	velocity.y = 0.0
	(attack_shape.shape as RectangleShape2D).size = Vector2(26, 26)
	attack_area.position = Vector2(facing * 10.0, -14.0)
	attack_area.force_update_transform()

	for body in attack_area.get_overlapping_bodies():
		if body != self and body.has_method("receive_talisman_detonate"):
			_talisman_target = body
			state = State.TALISMAN_DETONATE
			_state_timer = 0.28
			velocity = Vector2(-facing * 75.0, -65.0)
			_play_anim("FooAttackHit", true)
			HitFeel.freeze_node(self, 5)
			HitFeel.freeze_node(body, 6)
			return

	if _state_timer <= 0.0:
		velocity.x *= 0.4
		state = State.NORMAL


func _tick_talisman_detonate(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	velocity.y = minf(velocity.y + gravity_up * 0.7 * delta, max_fall_speed)
	if is_instance_valid(_talisman_target) and _state_timer <= 0.14:
		var dmg: float = _talisman_target.receive_talisman_detonate(34.0 + attack_power_bonus, self)
		Events.talisman_detonated.emit(_talisman_target.global_position + Vector2(0, -16), dmg)
		_talisman_target = null
	if _state_timer <= 0.0:
		state = State.NORMAL


# ==============================================================================
# AZURE BOW & MEDICINE PIPE HEAL
# ==============================================================================
func _start_bow() -> void:
	arrows -= 1
	_emit_stats()
	state = State.BOW
	_state_timer = 0.26
	_attack_hit_done = false
	velocity.x *= 0.25
	_play_anim("ShootArrow", true)


func _tick_bow(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	if not is_on_floor():
		velocity.y = minf(velocity.y + attack_flow_gravity * delta, 120.0)
	if not _attack_hit_done and _state_timer <= 0.16:
		_attack_hit_done = true
		var arrow := Area2D.new()
		arrow.set_script(ARROW_SCRIPT)
		arrow.direction = float(facing)
		arrow.shooter = self
		arrow.global_position = global_position + Vector2(facing * 14.0, -15.0)
		get_tree().current_scene.add_child(arrow)
		HitFeel.add_shake(1.8, 5)
	if _state_timer <= 0.0:
		state = State.NORMAL


func _start_heal() -> void:
	pipes -= 1
	state = State.HEAL
	_state_timer = 0.45
	velocity = Vector2.ZERO
	_play_anim("Heal_Treatment", true)
	HitFeel.spawn_particles(global_position + Vector2(0, -14), Vector2.UP, Color(0.55, 0.98, 0.78), 14, 110.0)


func _tick_heal(delta: float) -> void:
	_state_timer -= delta
	velocity.x = 0.0
	if _state_timer <= 0.18 and _state_timer + delta > 0.18:
		hp = minf(max_hp, hp + 45.0)
		internal_damage = 0.0
		_emit_stats()
		HitFeel.spawn_spark(global_position + Vector2(0, -16), Color(0.55, 0.98, 0.78), 5, 13.0)
	if _state_timer <= 0.0:
		state = State.NORMAL


# ==============================================================================
# RECEIVING HITS & PARRY RESOLUTION
# ==============================================================================
func receive_hit(hit: HitData) -> bool:
	if state == State.DEAD:
		return false
	if _iframes_timer > 0.0 and state != State.PARRY and state != State.PARRY_COUNTER_ATK:
		return false

	# 1. Check Unbounded Counter (deflects Crimson Unblockable AND normal attacks!)
	if state == State.PARRY_COUNTER_ATK and _parry_active_timer > 0.0:
		_parry_succeeded = true
		_parry_cd = 0.0
		_parry_timestamps.clear()
		qi = mini(max_qi, qi + 2)
		_emit_stats()
		HitFeel.freeze_node(self, 6)
		if is_instance_valid(hit.attacker) and hit.attacker.has_method("on_parried_by_player"):
			hit.attacker.on_parried_by_player(self, true, true)
		Events.parry_triggered.emit(global_position + Vector2(facing * 8, -14), true, true)
		return false

	# 2. Check Standard Parry (cannot block Crimson attacks!)
	if state == State.PARRY and _parry_active_timer > 0.0 and not hit.is_crimson:
		var accurate := _parry_accurate_timer > 0.0
		_parry_succeeded = true
		_parry_cd = 0.0 # Reset cooldown on successful parry!
		if accurate:
			_parry_timestamps.clear()
			qi = mini(max_qi, qi + 1)
			_play_anim("Parry_ABC" if is_on_floor() else "Parry_Sky", true)
		else:
			# Imperfect guard parry -> Internal Damage!
			internal_damage = minf(hp - 1.0, internal_damage + hit.damage * 0.65)
			_internal_regen_delay = 2.2
			_play_anim("ParriedKnockBack", true)
			velocity.x = hit.direction.x * 95.0
		_emit_stats()
		HitFeel.freeze_node(self, 5 if accurate else 3)
		if is_instance_valid(hit.attacker) and hit.attacker.has_method("on_parried_by_player"):
			hit.attacker.on_parried_by_player(self, accurate, false)
		Events.parry_triggered.emit(global_position + Vector2(facing * 8, -14), accurate, false)
		return false

	# 3. Direct Hit! (Internal damage converts to real damage on direct hit, like Nine Sols!)
	var total_dmg := hit.damage + internal_damage * 0.5
	internal_damage = 0.0
	hp = maxf(0.0, hp - total_dmg)
	_iframes_timer = 0.95
	_emit_stats()

	var is_kill := hp <= 0.0
	HitFeel.register_hit(hit.attacker, self, sprite, global_position + Vector2(0, -14), hit.direction, total_dmg, is_kill, hit.knockback, Color(0.95, 0.28, 0.30))

	if is_kill:
		state = State.DEAD
		_play_anim("Die", true)
		Events.player_died.emit()
		get_tree().create_timer(1.25).timeout.connect(_respawn_at_root_node)
	else:
		state = State.HURT
		_state_timer = 0.28
		velocity = Vector2(hit.direction.x * 110.0, -95.0)
		_play_anim("BigHurt_Backflip" if hit.is_crimson else ("Hurt" if is_on_floor() else "Hurt_AirKnockBack"), true)
	return true


func _tick_hurt(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
	velocity.y = minf(velocity.y + gravity_down * delta, max_fall_speed)
	if _state_timer <= 0.0:
		state = State.NORMAL


func rest_at_root_node(node_pos: Vector2) -> void:
	respawn_point = node_pos
	hp = max_hp
	internal_damage = 0.0
	pipes = max_pipes
	arrows = max_arrows
	qi = maxi(qi, 1)
	_emit_stats()
	HitFeel.emit_ripple(global_position + Vector2(0, -14), 0.9)
	HitFeel.spawn_particles(global_position + Vector2(0, -14), Vector2.UP, Color(0.62, 0.98, 0.85), 18, 120.0)
	Events.banner_message.emit("ROOT NODE SYNCHRONIZED - HP & PIPE RESTORED", 2.2)


func apply_jade_upgrade() -> void:
	max_qi = mini(5, max_qi + 1)
	qi = max_qi
	attack_power_bonus += 6.0
	_emit_stats()
	HitFeel.emit_ripple(global_position + Vector2(0, -14), 1.2)
	Events.banner_message.emit("JADE RELIC ACQUIRED: +1 MAX QI & +6 ATK", 3.0)


func _respawn_at_root_node() -> void:
	ScreenTransition.fade_and_call(func():
		global_position = respawn_point
		velocity = Vector2.ZERO
		hp = max_hp
		internal_damage = 0.0
		pipes = max_pipes
		arrows = max_arrows
		qi = 1
		state = State.NORMAL
		_iframes_timer = 0.8
		_play_anim("Idle", true)
		_emit_stats()
		Events.player_respawned.emit(respawn_point)
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		use_baked_attack_vfx = not use_baked_attack_vfx
		Events.banner_message.emit(
			"ATTACK VFX: BAKED IN SPRITE" if use_baked_attack_vfx else "ATTACK VFX: CLEAN BODY (NO VFX)",
			1.6
		)

func _update_visuals() -> void:
	sprite.flip_h = (facing < 0)
	if sprite.material is ShaderMaterial:
		var sm := sprite.material as ShaderMaterial
		var alpha := 1.0
		if _iframes_timer > 0.0 and state != State.DASH and state != State.TALISMAN_DASH:
			alpha = 0.35 if (int(Time.get_ticks_msec() / 55) % 2 == 0) else 1.0
		sm.set_shader_parameter("iframes_alpha", alpha)
		sm.set_shader_parameter("crimson_telegraph", 0.55 if state == State.PARRY_COUNTER_PREP else 0.0)
