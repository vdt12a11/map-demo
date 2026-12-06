class_name SpriteSheetBuilder
extends RefCounted
## Builds AnimatedSprite2D SpriteFrames from a PixelCook manifest.json,
## pairing each horizontal sprite strip with its 2D outline normal map via CanvasTexture!

static func build_from_manifest(folder_res: String, loop_states: Array[String] = []) -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	var manifest_path := folder_res.path_join("manifest.json")
	var txt := FileAccess.get_file_as_string(manifest_path)
	if txt.is_empty():
		push_error("SpriteSheetBuilder: Missing manifest at %s" % manifest_path)
		return sf
	var data = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("SpriteSheetBuilder: Invalid JSON at %s" % manifest_path)
		return sf

	var frame_size: Array = data.get("frame_size", [48, 48])
	var fw := int(frame_size[0])
	var fh := int(frame_size[1])

	for st in data.get("states", []):
		var sname: String = st["state"]
		var count: int = int(st["frames"])
		var fps: float = float(st.get("fps", 10))
		var sheet_rel: String = st["sheet"]
		# Yi's manifest has "sheets_48x48/Idle_sheet_48x48.png", enemy manifests have "Idle_sheet.png"
		var sheet_file := sheet_rel.get_file()
		var diff_path := folder_res.path_join(sheet_file)
		var norm_file := sheet_file.replace("_sheet_48x48.png", "_normal_48x48.png").replace("_sheet.png", "_normal.png")
		var norm_path := folder_res.path_join("normals").path_join(norm_file)

		var diff_tex: Texture2D = load(diff_path)
		if diff_tex == null:
			push_warning("SpriteSheetBuilder: Could not load %s" % diff_path)
			continue
		var norm_tex: Texture2D = load(norm_path) if ResourceLoader.exists(norm_path) else null

		var combined_tex: Texture2D = diff_tex
		if norm_tex != null:
			var ct := CanvasTexture.new()
			ct.diffuse_texture = diff_tex
			ct.normal_texture = norm_tex
			ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			combined_tex = ct

		sf.add_animation(sname)
		sf.set_animation_speed(sname, fps)
		sf.set_animation_loop(sname, sname in loop_states)

		for i in count:
			var at := AtlasTexture.new()
			at.atlas = combined_tex
			at.region = Rect2(i * fw, 0, fw, fh)
			sf.add_frame(sname, at)

	return sf
