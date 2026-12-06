extends Node
## Global Event Bus (Call Down, Signal Up) — decouples Player, Enemies, HUD, Camera, World.

signal player_stats_changed(hp: float, internal_dmg: float, max_hp: float, qi: int, max_qi: int, pipes: int, max_pipes: int, arrows: int, max_arrows: int)
signal player_died
signal player_respawned(pos: Vector2)
signal parry_triggered(world_pos: Vector2, accurate: bool, is_unbounded: bool)
signal talisman_detonated(world_pos: Vector2, damage: float)
signal camera_shake_requested(intensity: float, ticks: int)
signal zone_entered(zone_name: String)
signal banner_message(text: String, duration: float)
signal shortcut_opened
signal arena_locked(locked: bool)
signal sanctum_cleared
signal enemy_killed(enemy_type: String, world_pos: Vector2)
