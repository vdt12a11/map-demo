class_name PixelHUD
extends CanvasLayer
## Crisp 1-bit pixel-art Nine Sols HUD:
## HP bar + Internal Damage bar, Qi Charge orbs, Medicine Pipe, Azure Bow, Zone Title & Controls.

const PIXEL_FONT := preload("res://assets/fonts/pixel_font.fnt")

var _hp: float = 100.0
var _internal: float = 0.0
var _max_hp: float = 100.0
var _qi: int = 1
var _max_qi: int = 3
var _pipes: int = 3
var _max_pipes: int = 3
var _arrows: int = 3
var _max_arrows: int = 3

var _canvas: Control
var _zone_label: Label
var _banner_label: Label
var _help_label: Label
var _banner_timer: float = 0.0
var _zone_timer: float = 0.0


func _ready() -> void:
	layer = 30
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw_hud)
	add_child(_canvas)

	_zone_label = _make_label(Vector2(0, 12), Vector2(640, 16), HORIZONTAL_ALIGNMENT_CENTER, Color(0.98, 0.94, 0.78))
	_banner_label = _make_label(Vector2(0, 32), Vector2(640, 16), HORIZONTAL_ALIGNMENT_CENTER, Color(0.62, 0.98, 0.85))
	_help_label = _make_label(Vector2(10, 346), Vector2(620, 12), HORIZONTAL_ALIGNMENT_LEFT, Color(0.92, 0.95, 0.98, 0.92))
	_help_label.text = "WASD:MOVE SPC:JUMP J:SLASH L:PARRY SHFT:DASH I:TALISMAN U:BOW R:HEAL E:USE T:HD/PX F1/F2:LEVEL"

	Events.player_stats_changed.connect(_on_stats_changed)
	Events.zone_entered.connect(_on_zone_entered)
	Events.banner_message.connect(_on_banner_message)


func _make_label(pos: Vector2, sz: Vector2, align: HorizontalAlignment, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.horizontal_alignment = align
	l.add_theme_font_override("font", PIXEL_FONT)
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.09))
	l.add_theme_constant_override("outline_size", 2)
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(l)
	return l


func _on_stats_changed(hp: float, internal_dmg: float, max_hp: float, qi: int, max_qi: int, pipes: int, max_pipes: int, arrows: int, max_arrows: int) -> void:
	_hp = hp
	_internal = internal_dmg
	_max_hp = max_hp
	_qi = qi
	_max_qi = max_qi
	_pipes = pipes
	_max_pipes = max_pipes
	_arrows = arrows
	_max_arrows = max_arrows
	_canvas.queue_redraw()


func _on_zone_entered(zname: String) -> void:
	_zone_label.text = "- " + zname.to_upper() + " -"
	_zone_label.modulate.a = 1.0
	_zone_timer = 2.8


func _on_banner_message(msg: String, duration: float) -> void:
	_banner_label.text = msg
	_banner_label.modulate.a = 1.0
	_banner_timer = duration


func _process(delta: float) -> void:
	if _zone_timer > 0.0:
		_zone_timer -= delta
		if _zone_timer < 0.6:
			_zone_label.modulate.a = maxf(0.0, _zone_timer / 0.6)
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer < 0.6:
			_banner_label.modulate.a = maxf(0.0, _banner_timer / 0.6)


func _on_draw_hud() -> void:
	# 1. HP Bar + Internal Damage Bar (Nine Sols signature!)
	var x0 := 10.0
	var y0 := 8.0
	var bw := 84.0
	var bh := 6.0
	_canvas.draw_rect(Rect2(x0 - 1, y0 - 1, bw + 2, bh + 2), Color(0.06, 0.05, 0.09))
	_canvas.draw_rect(Rect2(x0, y0, bw, bh), Color(0.16, 0.14, 0.20))

	var hp_w := bw * clampf(_hp / maxf(_max_hp, 1.0), 0.0, 1.0)
	var int_w := bw * clampf(_internal / maxf(_max_hp, 1.0), 0.0, 1.0)
	_canvas.draw_rect(Rect2(x0, y0, hp_w, bh), Color(0.32, 0.78, 0.62))
	if int_w > 0.5:
		# Orange-crimson internal damage segment
		var ix := maxf(x0, x0 + hp_w - int_w)
		_canvas.draw_rect(Rect2(ix, y0, minf(int_w, hp_w), bh), Color(0.92, 0.36, 0.24))

	# 2. Qi Charges (golden-jade diamonds below HP)
	for i in _max_qi:
		var qx := x0 + float(i) * 10.0
		var qy := y0 + 10.0
		_canvas.draw_rect(Rect2(qx - 1, qy - 1, 7, 7), Color(0.06, 0.05, 0.09))
		var col := Color(0.62, 0.98, 0.85) if i < _qi else Color(0.18, 0.22, 0.26)
		_canvas.draw_rect(Rect2(qx, qy, 5, 5), col)

	# 3. Medicine Pipes (green vials) & Azure Arrows (cyan ticks)
	for i in _max_pipes:
		var px := x0 + bw + 8.0 + float(i) * 6.0
		_canvas.draw_rect(Rect2(px - 1, y0 - 1, 5, 8), Color(0.06, 0.05, 0.09))
		_canvas.draw_rect(Rect2(px, y0, 3, 6), Color(0.45, 0.92, 0.55) if i < _pipes else Color(0.18, 0.20, 0.22))

	for i in _max_arrows:
		var ax := x0 + bw + 8.0 + float(i) * 6.0
		var ay := y0 + 10.0
		_canvas.draw_rect(Rect2(ax - 1, ay - 1, 5, 6), Color(0.06, 0.05, 0.09))
		_canvas.draw_rect(Rect2(ax, ay, 3, 4), Color(0.42, 0.84, 0.98) if i < _arrows else Color(0.18, 0.20, 0.26))
