class_name HitData
extends RefCounted
## Structured combat hit payload (godot-game-architecture & Nine Sols EffectHitData).

var attacker: Node2D
var damage: float = 15.0
var internal_damage: float = 10.0
var posture_damage: float = 1.0
var knockback: float = 14.0
var direction: Vector2 = Vector2.RIGHT
var contact_point: Vector2 = Vector2.ZERO
var is_crimson: bool = false  # Unblockable red attack -> requires Unbounded Counter or Tai-Chi Kick!
var is_projectile: bool = false
var is_talisman: bool = false
