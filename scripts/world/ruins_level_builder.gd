class_name RuinsLevelBuilder
extends Node2D
## Level 2: Sunken Overgrown Kunlun Ruins (1920 x 360 playable breadth, 640x360 hi-bit viewport)
## Built with true 4-tier parallax depth:
##   - Far Misty Chasm (scroll 0.14x, z=-45)
##   - Mid Broken Pillars & Vines (scroll 0.36x, z=-35)
##   - Play Plane Rooms 0, 1, 2 (scroll 1.0x, z=-5) with TRANSPARENT BREACHED OPENINGS exposing the moving chasm behind!
##   - Exact pixel-aligned sloped & solid physics colliders + focal warm PointLight2Ds + Reflective Water Pools!
## Press F1 anytime to switch to Level 1 (Clockwork Sol-Tower), F2 for Level 2 (Sunken Ruins).

const YI_SCENE := preload("res://scenes/player/yi_player.tscn")
const MINION_SCENE := preload("res://scenes/enemies/enemy_minion.tscn")
const SPEARMAN_SCENE := preload("res://scenes/enemies/enemy_spearman.tscn")
const GUNBOY_SCENE := preload("res://scenes/enemies/enemy_gunboy.tscn")

const WORLD_W := 1920
const WORLD_H := 360

var _player: YiPlayer
var _camera: MetroidvaniaCamera
var _arena_gate: StaticBody2D
var _arena_started := false
var _arena_cleared := false
var _arena_enemies: Array[Node] = []
var _current_zone := ""
var _hd_enemies_enabled := true


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			_hd_enemies_enabled = not _hd_enemies_enabled
			for e in get_tree().get_nodes_in_group("enemies"):
				if e.has_method("set_hd_art_mode"):
					e.set_hd_art_mode(_hd_enemies_enabled)
			Events.banner_message.emit(
				"ENEMY ART: ORIGINAL HD (NON-PIXEL)" if _hd_enemies_enabled else "ENEMY ART: PIXEL-COOKED",
				2.0
			)
		elif event.keycode == KEY_F1:
			ScreenTransition.fade_and_call(func():
				get_tree().change_scene_to_file("res://scenes/world/main_level.tscn")
			)


func _ready() -> void:
	_setup_4tier_parallax_and_rooms()
	_build_exact_physics_geometry()
	_place_water_pools()
	_place_interactables_and_gates()
	_spawn_player_and_camera()
	_spawn_enemies()
	_setup_hud()

	Events.enemy_killed.connect(_on_enemy_killed)
	Events.zone_entered.emit("Sunken Ruins - Overgrown Terrace")


func _setup_4tier_parallax_and_rooms() -> void:
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	# Tier 1: Far Misty Chasm (scroll 0.14x, seamless 640px repeat)
	var p_far := Parallax2D.new()
	p_far.name = "FarMistyChasm"
	p_far.z_index = -45
	p_far.scroll_scale = Vector2(0.14, 0.05)
	p_far.repeat_size = Vector2(640, 0)
	p_far.repeat_times = 4
	add_child(p_far)
	var s_far := Sprite2D.new()
	s_far.texture = load("res://assets/environment/ruins/far.png")
	s_far.centered = false
	s_far.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s_far.material = unshaded
	p_far.add_child(s_far)

	# Tier 2: Mid Ruined Pillars & Hanging Vines (scroll 0.36x, transparent RGBA!)
	var p_mid := Parallax2D.new()
	p_mid.name = "MidBrokenPillars"
	p_mid.z_index = -35
	p_mid.scroll_scale = Vector2(0.36, 0.10)
	p_mid.repeat_size = Vector2(640, 0)
	p_mid.repeat_times = 4
	add_child(p_mid)
	var s_mid := Sprite2D.new()
	s_mid.texture = load("res://assets/environment/ruins/mid.png")
	s_mid.centered = false
	s_mid.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s_mid.material = unshaded
	p_mid.add_child(s_mid)

	# Tier 3: Play Plane Bespoke Overgrown Ruins (3 rooms = 1920x360, transparent breached arches!)
	for i in 3:
		var spr := Sprite2D.new()
		spr.texture = load("res://assets/environment/ruins/play%d.png" % i)
		spr.centered = false
		spr.position = Vector2(i * 640, 0)
		spr.z_index = -5
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.material = unshaded
		add_child(spr)

	# Deep shaded ambient for Yi & Enemies so they darken naturally in ruins & glow near focal lanterns!
	var mod := CanvasModulate.new()
	mod.name = "AmbientLight"
	mod.color = Color(0.76, 0.78, 0.72, 1.0)
	add_child(mod)

	# Focal warm orange PointLight2Ds matching the exact painted lanterns & mushroom clusters!
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	gt.gradient = gr
	gt.width = 256
	gt.height = 256

	var lights := [
		[Vector2(64, 224),   Color(1.0, 0.90, 0.62), 0.75, 1.0],
		[Vector2(436, 268),  Color(1.0, 0.68, 0.28), 1.35, 1.6],
		[Vector2(590, 286),  Color(1.0, 0.76, 0.36), 0.90, 1.0],
		[Vector2(700, 236),  Color(1.0, 0.90, 0.62), 0.75, 1.0],
		[Vector2(1182, 268), Color(1.0, 0.68, 0.28), 1.35, 1.6],
		[Vector2(1476, 268), Color(1.0, 0.68, 0.28), 1.25, 1.5],
		[Vector2(1724, 268), Color(1.0, 0.68, 0.28), 1.25, 1.5],
	]
	for item in lights:
		var l := PointLight2D.new()
		l.position = item[0]
		l.color = item[1]
		l.energy = item[2]
		l.height = 26.0
		l.texture = gt
		l.texture_scale = item[3]
		add_child(l)


func _add_solid_rect(x0: float, y0: float, w: float, h: float) -> void:
	var sb := StaticBody2D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(w, h)
	col.shape = sh
	col.position = Vector2(x0 + w * 0.5, y0 + h * 0.5)
	sb.add_child(col)
	add_child(sb)


func _add_solid_poly(pts: PackedVector2Array) -> void:
	var sb := StaticBody2D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var col := CollisionPolygon2D.new()
	col.polygon = pts
	sb.add_child(col)
	add_child(sb)


func _add_oneway_rect(x0: float, y0: float, w: float) -> void:
	var sb := StaticBody2D.new()
	sb.collision_layer = 32
	sb.collision_mask = 0
	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(w, 6.0)
	col.shape = sh
	col.one_way_collision = true
	col.position = Vector2(x0 + w * 0.5, y0 + 3.0)
	sb.add_child(col)
	add_child(sb)


func _build_exact_physics_geometry() -> void:
	# Outer bounds
	_add_solid_rect(-16, 0, 16, WORLD_H)
	_add_solid_rect(1884, 0, 36, WORLD_H)
	_add_solid_rect(0, 0, WORLD_W, 86) # Ruined ceiling
	_add_solid_rect(0, 348, WORLD_W, 24) # Safety pit bottom

	# Room 0 (x: 0..640): Sloped mushroom terrace (0..104 y=236 -> 216 y=296 -> 482 y=296)
	_add_solid_poly(PackedVector2Array([
		Vector2(0, 236), Vector2(104, 236), Vector2(216, 296),
		Vector2(482, 296), Vector2(482, 360), Vector2(0, 360),
	]))
	# Pit water bridge & right raised bunker (x: 546..640, y=248)
	_add_oneway_rect(482, 294, 64)
	_add_solid_rect(546, 248, 94, 112)
	# Ribbed iron girder bridge (x: 224..356, y=216)
	_add_oneway_rect(224, 216, 132)

	# Room 1 (x: 640..1280): Sloped descent (640..736 y=248 -> 808 y=296 -> 1280 y=296)
	_add_solid_poly(PackedVector2Array([
		Vector2(640, 248), Vector2(736, 248), Vector2(808, 296),
		Vector2(1280, 296), Vector2(1280, 360), Vector2(640, 360),
	]))
	# Elevated iron girders
	_add_oneway_rect(816, 196, 148)
	_add_oneway_rect(1028, 172, 152)

	# Room 2 (x: 1280..1920): Sanctum floor flanking central sunken pool (1504..1696)
	_add_solid_rect(1280, 296, 224, 64)
	_add_solid_rect(1696, 296, 224, 64)
	_add_oneway_rect(1524, 286, 152) # Battle girder over sunken pool
	_add_oneway_rect(1348, 204, 136) # Left combat ledge
	_add_oneway_rect(1716, 204, 136) # Right combat ledge


func _place_water_pools() -> void:
	# Room 0 subterranean pit canal
	var w1 := WaterPool.new()
	w1.setup(Vector2(482, 306), Vector2(64, 44))
	add_child(w1)

	# Room 2 Sanctum central reflecting pool
	var w2 := WaterPool.new()
	w2.setup(Vector2(1504, 304), Vector2(192, 46))
	add_child(w2)


func _place_interactables_and_gates() -> void:
	var rn := InteractableProp.new()
	rn.setup(InteractableProp.Kind.ROOT_NODE, Vector2(56, 236))
	add_child(rn)

	var jade := InteractableProp.new()
	jade.setup(InteractableProp.Kind.JADE_RELIC, Vector2(1104, 172))
	add_child(jade)

	var seal := InteractableProp.new()
	seal.setup(InteractableProp.Kind.SOL_SEAL, Vector2(1836, 296))
	add_child(seal)

	_arena_gate = StaticBody2D.new()
	_arena_gate.position = Vector2(1288, 248)
	_arena_gate.collision_layer = 1
	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(16, 96)
	col.shape = sh
	_arena_gate.add_child(col)
	var spr := Sprite2D.new()
	spr.texture = load("res://assets/props/shortcut_gate.png")
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arena_gate.add_child(spr)
	_arena_gate.visible = false
	_arena_gate.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_arena_gate)


func _spawn_player_and_camera() -> void:
	_player = YI_SCENE.instantiate() as YiPlayer
	_player.position = Vector2(88, 236)
	add_child(_player)

	_camera = MetroidvaniaCamera.new()
	_camera.name = "MetroidvaniaCamera"
	_camera.target = _player
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = WORLD_W
	_camera.limit_bottom = WORLD_H
	add_child(_camera)
	_camera.make_current()


func _spawn_enemies() -> void:
	# Room 0: Overgrown Terrace
	_add_enemy(MINION_SCENE, Vector2(310, 296), false)
	_add_enemy(GUNBOY_SCENE, Vector2(290, 216), false)

	# Room 1: Broken Aqueduct
	_add_enemy(MINION_SCENE, Vector2(920, 296), false)
	_add_enemy(SPEARMAN_SCENE, Vector2(1110, 296), false)
	_add_enemy(GUNBOY_SCENE, Vector2(890, 196), false)

	# Room 2: Sanctum of the Ancient Root (Vanguard Arena!)
	_add_enemy(MINION_SCENE, Vector2(1420, 296), true)
	_add_enemy(SPEARMAN_SCENE, Vector2(1600, 286), true)
	_add_enemy(GUNBOY_SCENE, Vector2(1780, 204), true)


func _add_enemy(scene: PackedScene, pos: Vector2, is_arena: bool) -> void:
	var e := scene.instantiate()
	e.position = pos
	add_child(e)
	if is_arena:
		_arena_enemies.append(e)


func _setup_hud() -> void:
	var hud := PixelHUD.new()
	hud.name = "PixelHUD"
	add_child(hud)


func _on_enemy_killed(_etype: String, _pos: Vector2) -> void:
	if _arena_started and not _arena_cleared:
		var alive := 0
		for e in _arena_enemies:
			if is_instance_valid(e) and e.visible:
				alive += 1
		if alive == 0:
			_arena_cleared = true
			_arena_gate.visible = false
			_arena_gate.process_mode = Node.PROCESS_MODE_DISABLED
			Events.arena_locked.emit(false)
			Events.banner_message.emit("RUINS VANGUARD DEFEATED - CLAIM THE SOL SEAL!", 3.5)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var px := _player.global_position.x

	var z := _current_zone
	if px < 640.0:
		z = "Sunken Ruins - Overgrown Terrace"
	elif px < 1280.0:
		z = "Sunken Ruins - Broken Aqueduct"
	else:
		z = "Sanctum of the Ancient Root"

	if z != _current_zone:
		_current_zone = z
		Events.zone_entered.emit(z)

	if not _arena_started and px >= 1330.0:
		_arena_started = true
		_arena_gate.visible = true
		_arena_gate.process_mode = Node.PROCESS_MODE_INHERIT
		Events.arena_locked.emit(true)
		Events.banner_message.emit("ANCIENT RUINS VANGUARD AWAKENS!", 2.5)
