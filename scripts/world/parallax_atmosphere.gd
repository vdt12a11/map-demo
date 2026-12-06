class_name ParallaxAtmosphere
extends Node2D
## Multi-layer Parallax2D with per-row sky-color atmospheric perspective haze
## Reference: SecondBrain [[godot-parallax-atmospheric-perspective-setup]]

const HAZE_SHADER := preload("res://shaders/parallax_haze.gdshader")


func _ready() -> void:
	z_index = 0 # Each Parallax2D child sets its own absolute z_index (-50..-40 behind, +40 in front!)
	var sky_tex: Texture2D = load("res://assets/environment/bg_sky.png")
	var sky_col_tex := _build_sky_colors_1xh(sky_tex)

	# Layer 0: Golden Afternoon Sky + Dithered Sun Disc + Volumetric Shafts (768x288)
	_add_layer("Sky", sky_tex, Vector2(0.02, 0.01), 0.0, 0.0, sky_col_tex, -50)
	# Layer 1: Far Misty Kunlun Hills, Pagoda Spires & Hedge Line
	_add_layer("FarMonoliths", load("res://assets/environment/bg_far_monoliths.png"), Vector2(0.10, 0.03), 0.12, 0.06, sky_col_tex, -45)
	# Layer 2: Mid Conservatory Lattice, Brick Parapet, Palm/Banana/Bench+Cat, Lantern, Pot Shelf & Ladder
	_add_layer("MidPagodas", load("res://assets/environment/bg_mid_pagodas.png"), Vector2(0.28, 0.06), 0.0, 0.0, sky_col_tex, -40)
	# Layer 3: Foreground Cast-Iron Dome Arch & Corner Framing Leaves IN FRONT of Yi!
	_add_layer("ForeFraming", load("res://assets/environment/bg_near_pillars.png"), Vector2(1.10, 0.15), 0.0, 0.0, sky_col_tex, 40)


func _add_layer(lname: String, tex: Texture2D, scale_scroll: Vector2, amount: float, mist: float, sky_cols: ImageTexture, layer_z: int = -50) -> void:
	var p := Parallax2D.new()
	p.name = lname
	p.z_index = layer_z
	p.scroll_scale = scale_scroll
	p.repeat_size = Vector2(768, 0)
	p.repeat_times = 4
	p.ignore_camera_scroll = false
	add_child(p)

	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.position = Vector2(0, 0)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sm := ShaderMaterial.new()
	sm.shader = HAZE_SHADER
	sm.set_shader_parameter("sky_colors", sky_cols)
	sm.set_shader_parameter("amount", amount)
	sm.set_shader_parameter("mist", mist)
	sm.set_shader_parameter("art_top", 0.0)
	sm.set_shader_parameter("art_bottom", 1.0)
	spr.material = sm
	p.add_child(spr)


static func _build_sky_colors_1xh(tex: Texture2D) -> ImageTexture:
	var img := tex.get_image()
	var h := img.get_height()
	var w := img.get_width()
	var out := Image.create(1, h, false, Image.FORMAT_RGB8)
	for y in h:
		var r := 0.0
		var g := 0.0
		var b := 0.0
		for x in range(0, w, 8):
			var c := img.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
		var samples := float((w + 7) / 8)
		out.set_pixel(0, y, Color(r / samples, g / samples, b / samples))
	return ImageTexture.create_from_image(out)
