class_name MainLevelBuilder
extends Node2D
## Builds the Native 640x360 Hi-Bit 4-Chamber Kunlun Clockwork Sol-Tower (1920 x 720 px)
## Exact Blasphemous / clocktower-interior-dusk pixel density (Yi = ~9.7% of viewport height!):
##   Chamber 0 (0, 360):    Lower Belfry & Root Node Vault (Reflective Water Canal, Root Node)
##   Chamber 1 (640, 360):  Grand Sol-Clockwork Hall (Giant Backlit Sol Dial, 6 Rotating Bronze Gears!)
##   Chamber 2 (1280, 360): Clockwork Furnace & Sanctum Arena (Sanctum Vanguard, Reflective Pool, Sol Seal)
##   Chamber 3 (640, 0):    Upper Belfry Gallery (Jade Relic, High Bell Balcony)

const YI_SCENE := preload("res://scenes/player/yi_player.tscn")
const MINION_SCENE := preload("res://scenes/enemies/enemy_minion.tscn")
const SPEARMAN_SCENE := preload("res://scenes/enemies/enemy_spearman.tscn")
const GUNBOY_SCENE := preload("res://scenes/enemies/enemy_gunboy.tscn")

const WORLD_W := 1920
const WORLD_H := 720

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
		elif event.keycode == KEY_F2:
			ScreenTransition.fade_and_call(func():
				get_tree().change_scene_to_file("res://scenes/world/ruins_level.tscn")
			)


func _ready() -> void:
	_setup_chambers_and_lighting()
	_build_exact_physics_geometry()
	_place_rotating_clockwork_gears()
	_place_water_pools()
	_place_interactables_and_gates()
	_spawn_player_and_camera()
	_spawn_enemies()
	_setup_hud()

	Events.enemy_killed.connect(_on_enemy_killed)
	Events.zone_entered.emit("Lower Belfry - Root Node Vault")


func _setup_chambers_and_lighting() -> void:
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	var chamber_placements := [
		["res://assets/environment/chambers/room_0.png", Vector2(0, 360)],
		["res://assets/environment/chambers/room_1.png", Vector2(640, 360)],
		["res://assets/environment/chambers/room_2.png", Vector2(1280, 360)],
		["res://assets/environment/chambers/room_3.png", Vector2(640, 0)],
	]
	for item in chamber_placements:
		var spr := Sprite2D.new()
		spr.texture = load(item[0])
		spr.centered = false
		spr.position = item[1]
		spr.z_index = -10
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.material = unshaded
		add_child(spr)

	var mod := CanvasModulate.new()
	mod.name = "AmbientLight"
	mod.color = Color(0.96, 0.91, 0.86, 1.0)
	add_child(mod)

	var beams := AfternoonSunbeams.new()
	beams.name = "AfternoonSunbeams"
	add_child(beams)

	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	gt.gradient = gr
	gt.width = 256
	gt.height = 256

	var lamp_positions: Array[Vector2] = [
		Vector2(144, 648), Vector2(356, 648), Vector2(102, 516), Vector2(526, 556),
		Vector2(730, 504), Vector2(848, 648), Vector2(1104, 648), Vector2(1236, 524), Vector2(1032, 520),
		Vector2(1392, 648), Vector2(1812, 648), Vector2(1422, 536), Vector2(1776, 536),
		Vector2(712, 288), Vector2(960, 184), Vector2(1158, 288),
	]
	for pos in lamp_positions:
		var l := PointLight2D.new()
		l.position = pos
		l.color = Color(1.0, 0.80, 0.48)
		l.energy = 0.65
		l.height = 28.0
		l.texture = gt
		l.texture_scale = 1.55
		add_child(l)


func _add_solid_rect(x0: float, y0: float, w: float, h: float) -> void:
	var sb := StaticBody2D.new()
	sb.collision_layer = 1 # World
	sb.collision_mask = 0
	var col := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(w, h)
	col.shape = sh
	col.position = Vector2(x0 + w * 0.5, y0 + h * 0.5)
	sb.add_child(col)
	add_child(sb)


func _add_oneway_rect(x0: float, y0: float, w: float) -> void:
	var sb := StaticBody2D.new()
	sb.collision_layer = 32 # OneWay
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
	# Outer world bounds
	_add_solid_rect(0, 360, 24, 360)      # Chamber 0 left wall
	_add_solid_rect(1896, 360, 24, 360)   # Chamber 2 right wall
	_add_solid_rect(0, 360, 640, 14)      # Chamber 0 ceiling
	_add_solid_rect(1280, 360, 640, 14)   # Chamber 2 ceiling
	_add_solid_rect(640, 0, 640, 14)      # Chamber 3 ceiling
	_add_solid_rect(624, 0, 16, 360)      # Chamber 3 left wall
	_add_solid_rect(1280, 0, 16, 360)     # Chamber 3 right wall
	_add_solid_rect(0, 706, WORLD_W, 24)  # Safety bottom floor under water basins

	# Chamber 0 main stone floor decks (y=656) + water canal pit (x: 432..592)
	_add_solid_rect(24, 656, 408, 64)
	_add_solid_rect(592, 656, 48, 64)
	_add_oneway_rect(446, 646, 132)       # Footbridge over canal
	_add_oneway_rect(24, 524, 208)        # Left balcony
	_add_oneway_rect(384, 564, 184)       # Right balcony
	_add_oneway_rect(178, 592, 32)        # Mid-ladder step

	# Chamber 1 Grand Sol-Clockwork Hall main floor (y=656) + balconies + ladder climb shaft
	_add_solid_rect(640, 656, 640, 64)
	_add_oneway_rect(640, 512, 184)       # Left balcony
	_add_oneway_rect(1168, 532, 112)      # Right balcony
	# Stepped ladder rungs allowing easy vertical climb up to Chamber 3!
	_add_oneway_rect(780, 594, 32)
	_add_oneway_rect(780, 462, 32)
	_add_oneway_rect(780, 404, 32)
	_add_oneway_rect(780, 344, 32)

	# Chamber 2 Clockwork Sanctum Arena (y=656) + central Reflecting Pool (x: 1504..1672)
	_add_solid_rect(1280, 656, 224, 64)
	_add_solid_rect(1672, 656, 224, 64)
	_add_oneway_rect(1520, 646, 136)      # Battle bridge over Sanctum pool
	_add_oneway_rect(1328, 544, 160)      # Left sniper balcony
	_add_oneway_rect(1688, 544, 180)      # Right sniper balcony

	# Chamber 3 Upper Belfry floor decks (y=296) with ladder shaft opening at x: 760..832
	_add_solid_rect(640, 296, 120, 16)
	_add_solid_rect(832, 296, 448, 16)
	_add_oneway_rect(868, 192, 206)       # High central bell balcony
	_add_oneway_rect(780, 246, 32)        # Upper ladder step


func _place_rotating_clockwork_gears() -> void:
	var lg := "res://assets/environment/chambers/gear_large.png"
	var md := "res://assets/environment/chambers/gear_med.png"
	var sm := "res://assets/environment/chambers/gear_small.png"

	var gears := [
		# Chamber 1: Grand Sol-Clockwork Hall
		[lg, Vector2(796, 526),  0.18, -4, Color(0.75, 0.68, 0.72, 0.82)],
		[lg, Vector2(936, 554), -0.22, -4, Color(0.88, 0.78, 0.72, 0.88)],
		[md, Vector2(1032, 520), 0.34, -3, Color(1.0,  0.90, 0.78, 0.92)],
		[lg, Vector2(1124, 544),-0.20, -4, Color(0.85, 0.76, 0.70, 0.85)],
		[sm, Vector2(936, 602),  0.55, -2, Color(1.0,  0.84, 0.62, 0.95)],
		[md, Vector2(1210, 584), 0.36, -3, Color(0.90, 0.80, 0.70, 0.88)],
		# Chamber 0: Belfry drive gears
		[lg, Vector2(294, 532), -0.16, -4, Color(0.72, 0.66, 0.74, 0.75)],
		[md, Vector2(394, 578),  0.28, -4, Color(0.82, 0.74, 0.74, 0.80)],
		# Chamber 3: Upper Belfry drive gear
		[lg, Vector2(960, 168),  0.18, -4, Color(0.78, 0.70, 0.74, 0.78)],
	]
	for g in gears:
		var node := ClockworkGear.new()
		node.setup(g[0], g[1], g[2], g[3], g[4])
		add_child(node)


func _place_water_pools() -> void:
	var w1 := WaterPool.new()
	w1.setup(Vector2(432, 662), Vector2(160, 44))
	add_child(w1)

	var w2 := WaterPool.new()
	w2.setup(Vector2(1504, 662), Vector2(168, 44))
	add_child(w2)


func _place_interactables_and_gates() -> void:
	var rn := InteractableProp.new()
	rn.setup(InteractableProp.Kind.ROOT_NODE, Vector2(98, 656))
	add_child(rn)

	var jade := InteractableProp.new()
	jade.setup(InteractableProp.Kind.JADE_RELIC, Vector2(1200, 296))
	add_child(jade)

	var seal := InteractableProp.new()
	seal.setup(InteractableProp.Kind.SOL_SEAL, Vector2(1840, 656))
	add_child(seal)

	_arena_gate = StaticBody2D.new()
	_arena_gate.position = Vector2(1284, 608)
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
	_player.position = Vector2(164, 656)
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
	# Chamber 0: Lower Belfry
	_add_enemy(MINION_SCENE, Vector2(310, 656), false)
	_add_enemy(GUNBOY_SCENE, Vector2(486, 564), false)

	# Chamber 1: Grand Sol-Clockwork Hall
	_add_enemy(MINION_SCENE, Vector2(900, 656), false)
	_add_enemy(SPEARMAN_SCENE, Vector2(1100, 656), false)
	_add_enemy(GUNBOY_SCENE, Vector2(1216, 532), false)

	# Chamber 3: Upper Belfry
	_add_enemy(SPEARMAN_SCENE, Vector2(990, 296), false)
	_add_enemy(GUNBOY_SCENE, Vector2(960, 192), false)

	# Chamber 2: Sanctum Vanguard Arena
	_add_enemy(MINION_SCENE, Vector2(1420, 656), true)
	_add_enemy(SPEARMAN_SCENE, Vector2(1588, 646), true)
	_add_enemy(GUNBOY_SCENE, Vector2(1776, 544), true)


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
			Events.banner_message.emit("SANCTUM VANGUARD DEFEATED - CLAIM THE SOL SEAL!", 3.5)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var px := _player.global_position.x
	var py := _player.global_position.y

	var z := _current_zone
	if py < 352.0:
		z = "Upper Belfry Gallery"
	elif px < 640.0:
		z = "Lower Belfry - Root Node Vault"
	elif px < 1280.0:
		z = "Grand Sol-Clockwork Hall"
	else:
		z = "Clockwork Sanctum Arena"

	if z != _current_zone:
		_current_zone = z
		Events.zone_entered.emit(z)

	if not _arena_started and px >= 1330.0 and py >= 360.0:
		_arena_started = true
		_arena_gate.visible = true
		_arena_gate.process_mode = Node.PROCESS_MODE_INHERIT
		Events.arena_locked.emit(true)
		Events.banner_message.emit("CLOCKWORK VANGUARD AWAKENS!", 2.5)
