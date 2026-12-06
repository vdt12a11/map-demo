extends Node2D
## Nine Sols Hit Feel & Parry Ripple Controller
## Combines SecondBrain [[godot-hit-feedback-setup]] (8 hit effects, local hitstop)
## and [[nine-sols-parry-and-hit-vfx-architecture]] (3-Droplet screen-space RippleEffect).

const RIPPLE_SHADER := preload("res://shaders/parry_ripple.gdshader")
const PIXEL_FONT := preload("res://assets/fonts/pixel_font.fnt")

var _freezes: Dictionary = {} # Node -> int ticks remaining
var _flashes: Array[Dictionary] = [] # {sprite, ticks, color}
var _knocks: Array[Dictionary] = [] # {body, dir, total, ticks, elapsed}
var _sparks: Array[Dictionary] = [] # {pos, ticks, max_ticks, color, radius}
var _trails: Array[Dictionary] = [] # {pos, dir, ticks, max_ticks, color, radius}
var _numbers: Array[Dictionary] = [] # {label, pos, vel, ticks, max_ticks}

var _shake_amp := 0.0
var _shake_ticks := 0
var _shake_max := 1
var _slow_ticks := 0

# Screen-Space Parry Ripple (3 rotating droplets like Nine Sols RippleEffect)
var _ripple_layer: CanvasLayer
var _ripple_rect: ColorRect
var _ripple_mat: ShaderMaterial
var _droplets: Array[Vector4] = [
	Vector4(0.5, 0.5, -1.0, 0.0),
	Vector4(0.5, 0.5, -1.0, 0.0),
	Vector4(0.5, 0.5, -1.0, 0.0),
]
var _drop_idx := 0
const RIPPLE_CLEAR_TIME := 0.22


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	z_index = 120
	_setup_ripple_overlay()
	Events.camera_shake_requested.connect(add_shake)
	Events.parry_triggered.connect(_on_parry_triggered)
	Events.talisman_detonated.connect(_on_talisman_detonated)


func _setup_ripple_overlay() -> void:
	_ripple_layer = CanvasLayer.new()
	_ripple_layer.layer = 50
	add_child(_ripple_layer)

	_ripple_rect = ColorRect.new()
	_ripple_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ripple_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ripple_mat = ShaderMaterial.new()
	_ripple_mat.shader = RIPPLE_SHADER
	_ripple_rect.material = _ripple_mat
	_ripple_layer.add_child(_ripple_rect)


func emit_ripple(world_pos: Vector2, strength: float = 1.0) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var screen_pos: Vector2 = vp.get_canvas_transform() * world_pos
	var vp_size := Vector2(vp.get_visible_rect().size)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	var uv := Vector2(clampf(screen_pos.x / vp_size.x, 0.0, 1.0), clampf(screen_pos.y / vp_size.y, 0.0, 1.0))
	_droplets[_drop_idx] = Vector4(uv.x, uv.y, 0.0, strength)
	_drop_idx = (_drop_idx + 1) % 3


func _on_parry_triggered(world_pos: Vector2, accurate: bool, is_unbounded: bool) -> void:
	var strength := 1.45 if is_unbounded else (1.0 if accurate else 0.55)
	emit_ripple(world_pos, strength)
	var col := Color(1.0, 0.35, 0.28) if is_unbounded else (Color(1.0, 0.92, 0.52) if accurate else Color(0.62, 0.94, 0.85))
	spawn_spark(world_pos, col, 6 if is_unbounded else 4, 18.0 if is_unbounded else 11.0)
	spawn_particles(world_pos, Vector2.UP, col, 18 if is_unbounded else 10, 180.0)
	add_shake(4.0 if is_unbounded else (2.5 if accurate else 1.5), 10 if is_unbounded else 7)


func _on_talisman_detonated(world_pos: Vector2, damage: float) -> void:
	emit_ripple(world_pos, 1.35)
	spawn_spark(world_pos, Color(0.55, 0.98, 0.85), 6, 20.0)
	spawn_particles(world_pos, Vector2.UP, Color(1.0, 0.85, 0.38), 22, 180.0)
	spawn_damage_number(world_pos + Vector2(0, -14), int(roundf(damage)), Color(0.62, 0.98, 0.85))
	add_shake(4.0, 10)


func register_hit(
	attacker: Node,
	target: Node,
	target_sprite: CanvasItem,
	contact_point: Vector2,
	direction: Vector2,
	damage: float,
	is_kill: bool = false,
	knock_px: float = 12.0,
	spark_color: Color = Color(1.0, 0.94, 0.72)
) -> void:
	# 1. Local Hitstop (5 ticks normal, 9 ticks kill — SecondBrain godot-hit-feedback-setup)
	var stop_ticks := 9 if is_kill else 5
	freeze_node(attacker, stop_ticks)
	freeze_node(target, stop_ticks)

	# 2. White Hit Flash (2 frames)
	if is_instance_valid(target_sprite):
		flash_sprite(target_sprite, 2, Color.WHITE)

	# 3. Wall-safe cubic ease-out knockback
	if is_instance_valid(target) and knock_px > 0.0:
		_knocks.append({
			"body": target,
			"dir": direction.normalized() if direction.length() > 0.01 else Vector2.RIGHT,
			"total": knock_px * (1.4 if is_kill else 1.0),
			"ticks": 8,
			"elapsed": 0,
			"delay": stop_ticks,
		})

	# 4. Screen Shake
	add_shake(3.5 if is_kill else 2.2, 10 if is_kill else 7)

	# 5. Directional Particles
	spawn_particles(contact_point, direction, spark_color, 22 if is_kill else 10, 140.0 if is_kill else 70.0)

	# 6. Impact Spark + Slash Arc
	spawn_spark(contact_point, spark_color, 4, 12.0 if is_kill else 9.0)
	spawn_trail(contact_point, direction, spark_color, 6, 16.0)

	# 7. Floating Damage Number
	if damage > 0.0:
		spawn_damage_number(contact_point + Vector2(0, -10), int(roundf(damage)), Color(1.0, 0.95, 0.82))

	# 8. Kill Slow-Mo (0.3x for 12 ticks)
	if is_kill:
		_slow_ticks = 12
		Engine.time_scale = 0.3


func freeze_node(node: Node, ticks: int) -> void:
	if not is_instance_valid(node) or ticks <= 0:
		return
	var prev: int = _freezes.get(node, 0)
	_freezes[node] = maxi(prev, ticks)
	node.process_mode = Node.PROCESS_MODE_DISABLED


func flash_sprite(sprite: CanvasItem, ticks: int = 2, col: Color = Color.WHITE) -> void:
	if not is_instance_valid(sprite):
		return
	if sprite.material is ShaderMaterial:
		var sm := sprite.material as ShaderMaterial
		sm.set_shader_parameter("flash", 1.0)
		sm.set_shader_parameter("flash_color", col)
		_flashes.append({"sprite": sprite, "ticks": ticks})


func add_shake(intensity: float, ticks: int = 8) -> void:
	if intensity >= _shake_amp:
		_shake_amp = intensity
		_shake_ticks = ticks
		_shake_max = maxi(ticks, 1)


func spawn_spark(pos: Vector2, col: Color, ticks: int = 4, radius: float = 10.0) -> void:
	_sparks.append({"pos": pos, "ticks": ticks, "max_ticks": ticks, "color": col, "radius": radius})


func spawn_trail(pos: Vector2, dir: Vector2, col: Color, ticks: int = 6, radius: float = 16.0) -> void:
	_trails.append({"pos": pos, "dir": dir.normalized(), "ticks": ticks, "max_ticks": ticks, "color": col, "radius": radius})


func spawn_particles(pos: Vector2, dir: Vector2, col: Color, amount: int = 10, spread_deg: float = 70.0) -> void:
	var p := CPUParticles2D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.28
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	p.direction = Vector2(d.x, d.y - 0.35).normalized()
	p.spread = spread_deg
	p.initial_velocity_min = 65.0
	p.initial_velocity_max = 155.0
	p.damping_min = 420.0
	p.damping_max = 580.0
	p.gravity = Vector2(0, 220.0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	p.color = col
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.z_index = 110
	add_child(p)
	p.finished.connect(p.queue_free)
	p.emitting = true


func spawn_damage_number(pos: Vector2, amount: int, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = str(amount)
	lbl.add_theme_font_override("font", PIXEL_FONT)
	lbl.add_theme_font_size_override("font_size", 8)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.09))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lbl.z_index = 125
	lbl.global_position = pos.round()
	add_child(lbl)
	_numbers.append({"label": lbl, "pos": pos, "vel": Vector2(randf_range(-10.0, 10.0), -28.0), "ticks": 38, "max_ticks": 38})


func _process(delta: float) -> void:
	# Advance ripple shader droplets in real time (unaffected by hitstop!)
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	var any_active := false
	for i in 3:
		var d := _droplets[i]
		if d.z >= 0.0:
			d.z += real_dt
			if d.z > RIPPLE_CLEAR_TIME:
				d.z = -1.0
			else:
				any_active = true
			_droplets[i] = d
		_ripple_mat.set_shader_parameter("drop%d" % i, _droplets[i])
	_ripple_rect.visible = any_active


func _physics_process(_delta: float) -> void:
	# 1. Tick local freezes
	var to_unfreeze: Array = []
	for node in _freezes.keys():
		if not is_instance_valid(node):
			to_unfreeze.append(node)
			continue
		_freezes[node] -= 1
		if _freezes[node] <= 0:
			node.process_mode = Node.PROCESS_MODE_INHERIT
			to_unfreeze.append(node)
	for node in to_unfreeze:
		_freezes.erase(node)

	# 2. Tick hit flashes
	for i in range(_flashes.size() - 1, -1, -1):
		var f := _flashes[i]
		f["ticks"] -= 1
		if f["ticks"] <= 0:
			if is_instance_valid(f["sprite"]) and f["sprite"].material is ShaderMaterial:
				(f["sprite"].material as ShaderMaterial).set_shader_parameter("flash", 0.0)
			_flashes.remove_at(i)

	# 3. Tick knockbacks (after freeze ends)
	for i in range(_knocks.size() - 1, -1, -1):
		var k := _knocks[i]
		if not is_instance_valid(k["body"]):
			_knocks.remove_at(i)
			continue
		if k["delay"] > 0:
			k["delay"] -= 1
			continue
		var t0 := float(k["elapsed"]) / float(k["ticks"])
		k["elapsed"] += 1
		var t1 := float(k["elapsed"]) / float(k["ticks"])
		# Cubic ease-out delta
		var e0 := 1.0 - pow(1.0 - t0, 3.0)
		var e1 := 1.0 - pow(1.0 - t1, 3.0)
		var step: Vector2 = k["dir"] * (k["total"] * (e1 - e0))
		if k["body"] is PhysicsBody2D:
			(k["body"] as PhysicsBody2D).move_and_collide(step)
		else:
			k["body"].global_position += step
		if k["elapsed"] >= k["ticks"]:
			_knocks.remove_at(i)

	# 4. Tick camera shake (additive via metroidvania_camera.set_shake_offset)
	var cam := get_viewport().get_camera_2d()
	if _shake_ticks > 0:
		_shake_ticks -= 1
		var decay := float(_shake_ticks) / float(_shake_max)
		var sign_x := 1.0 if (_shake_ticks % 2 == 0) else -1.0
		var ox := roundf(_shake_amp * decay * sign_x)
		var oy := roundf(_shake_amp * decay * randf_range(-0.6, 0.6))
		if cam and cam.has_method("set_shake_offset"):
			cam.set_shake_offset(Vector2(ox, oy))
		elif cam:
			cam.offset = Vector2(ox, oy)
		if _shake_ticks <= 0:
			_shake_amp = 0.0
			if cam and cam.has_method("set_shake_offset"):
				cam.set_shake_offset(Vector2.ZERO)
			elif cam:
				cam.offset = Vector2.ZERO

	# 5. Tick sparks, trails, numbers
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["ticks"] -= 1
		if _sparks[i]["ticks"] <= 0:
			_sparks.remove_at(i)
	for i in range(_trails.size() - 1, -1, -1):
		_trails[i]["ticks"] -= 1
		if _trails[i]["ticks"] <= 0:
			_trails.remove_at(i)
	for i in range(_numbers.size() - 1, -1, -1):
		var n := _numbers[i]
		n["ticks"] -= 1
		if not is_instance_valid(n["label"]):
			_numbers.remove_at(i)
			continue
		n["vel"].y += 65.0 * (1.0 / 60.0)
		n["pos"] += n["vel"] * (1.0 / 60.0)
		n["label"].global_position = n["pos"].round()
		if n["ticks"] < 8:
			n["label"].visible = (n["ticks"] % 2 == 0)
		if n["ticks"] <= 0:
			n["label"].queue_free()
			_numbers.remove_at(i)

	# 6. Kill slow-mo restore
	if _slow_ticks > 0:
		_slow_ticks -= 1
		if _slow_ticks <= 0:
			Engine.time_scale = 1.0

	queue_redraw()


func _draw() -> void:
	for s in _sparks:
		var t := float(s["ticks"]) / float(s["max_ticks"])
		var r: float = s["radius"] * (0.4 + 0.8 * (1.0 - t))
		var p: Vector2 = s["pos"].round()
		var c: Color = s["color"]
		draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), c, 1.0)
		draw_line(p + Vector2(0, -r), p + Vector2(0, r), c, 1.0)
		var d := r * 0.65
		draw_line(p + Vector2(-d, -d), p + Vector2(d, d), c, 1.0)
		draw_line(p + Vector2(d, -d), p + Vector2(-d, d), c, 1.0)
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color.WHITE)

	for tr in _trails:
		var t := float(tr["ticks"]) / float(tr["max_ticks"])
		var p: Vector2 = tr["pos"].round()
		var ang: float = tr["dir"].angle()
		var r: float = tr["radius"]
		var c: Color = tr["color"]
		c.a = t
		draw_arc(p, r, ang - 0.85, ang + 0.85, 10, c, 2.0)
