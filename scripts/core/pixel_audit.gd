class_name PixelAudit
extends RefCounted
## Pixel-Perfect Scene Auditor from SecondBrain [[godot-pixel-perfect-setup]].

static func audit(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var window := root.get_window()
	var viewport := root.get_viewport()
	if viewport.canvas_item_default_texture_filter != Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST:
		out.append("Project: Default Texture Filter is not Nearest")
	if window.content_scale_mode != Window.CONTENT_SCALE_MODE_VIEWPORT:
		out.append("Project: Stretch Mode is not viewport")
	if window.content_scale_stretch != Window.CONTENT_SCALE_STRETCH_INTEGER:
		out.append("Project: Stretch Scale Mode is not integer")
	if not viewport.snap_2d_transforms_to_pixel:
		out.append("Project: Snap 2D Transforms to Pixel is off")
	if not viewport.snap_2d_vertices_to_pixel:
		out.append("Project: Snap 2D Vertices to Pixel is off")
	_walk(root, out)
	return out


static func _walk(node: Node, out: PackedStringArray) -> void:
	if node is CanvasItem and not node.texture_filter in [CanvasItem.TEXTURE_FILTER_PARENT_NODE, CanvasItem.TEXTURE_FILTER_NEAREST]:
		out.append("%s: texture filter is not Nearest" % node.get_path())
	if node is Sprite2D or node is AnimatedSprite2D or node is TileMapLayer:
		var sz: Vector2 = node.global_scale.abs()
		if not sz.is_equal_approx(Vector2.ONE):
			out.append("%s: drawn at non-1x scale %s" % [node.get_path(), sz])
	if node is Camera2D and not node.zoom.is_equal_approx(node.zoom.round()):
		out.append("%s: zoom %s is not integer" % [node.get_path(), node.zoom])
	for child in node.get_children():
		_walk(child, out)
