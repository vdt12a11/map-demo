class_name MetroidvaniaCamera
extends Camera2D
## Physics-synced Metroidvania Camera2D combining SecondBrain [[godot-2d-camera-follow-setup]]:
## - Process Callback = PHYSICS (zero pixel jitter)
## - Horizontal Look-Ahead along player facing/velocity
## - Soft vertical dead-zone (platforms don't violently yank camera)
## - Point-of-Interest (POI) smoothstep pull toward shrines/gates in group "camera_poi"
## - Additive screen shake offset from HitFeel

@export var target: Node2D
@export var follow_rate: float = 7.5
@export var look_ahead_x: float = 34.0
@export var look_ahead_rate: float = 4.2
@export var vertical_offset: float = -16.0
@export var dead_zone_y: float = 18.0
@export var poi_near: float = 48.0
@export var poi_far: float = 140.0
@export var poi_pull: float = 0.42

var _lead_x: float = 0.0
var _focus_pos: Vector2 = Vector2.ZERO
var _shake_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	process_physics_priority = 50 # Always runs AFTER player movement
	position_smoothing_enabled = false
	if is_instance_valid(target):
		_focus_pos = target.global_position + Vector2(0, vertical_offset)
		global_position = _focus_pos.round()


func set_shake_offset(off: Vector2) -> void:
	_shake_offset = off.round()
	offset = _shake_offset


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return

	# 1. Facing / movement look-ahead
	var facing := 1.0
	if "facing" in target:
		facing = float(target.facing)
	var goal_lead := facing * look_ahead_x
	_lead_x += (goal_lead - _lead_x) * (1.0 - exp(-look_ahead_rate * delta))

	# 2. Target goal with vertical deadzone
	var tpos := target.global_position + Vector2(_lead_x, vertical_offset)
	var goal := Vector2(tpos.x, _focus_pos.y)
	var dy := tpos.y - _focus_pos.y
	if absf(dy) > dead_zone_y:
		goal.y = tpos.y - signf(dy) * dead_zone_y
	elif target is CharacterBody2D and (target as CharacterBody2D).is_on_floor():
		# Gently settle vertically when grounded
		goal.y = lerpf(_focus_pos.y, tpos.y, 0.25)

	# 3. POI pull (SecondBrain smoothstep(far, near, d))
	var poi_shift := Vector2.ZERO
	for poi in get_tree().get_nodes_in_group("camera_poi"):
		if poi is Node2D:
			var diff: Vector2 = (poi as Node2D).global_position - target.global_position
			var d := diff.length()
			if d < poi_far:
				var w := smoothstep(poi_far, poi_near, d) * poi_pull
				poi_shift += diff * w
	goal += poi_shift

	# 4. Frame-rate independent exponential smoothing
	_focus_pos += (goal - _focus_pos) * (1.0 - exp(-follow_rate * delta))
	global_position = _focus_pos.round()
