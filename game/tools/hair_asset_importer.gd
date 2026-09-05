extends RefCounted
class_name HairAssetImporter

const EDGE_PADDING := 3
const MAX_IMPORT_DIMENSION := 1024


static func prepare_png(source_path: String) -> Dictionary:
	var image := Image.new()
	var load_error := image.load(source_path)
	if load_error != OK or image.is_empty():
		return {"ok": false, "message": "无法读取 PNG：%s" % error_string(load_error)}
	if image.detect_alpha() == Image.ALPHA_NONE:
		return {"ok": false, "message": "图片没有透明区域；请先提供已去背的透明 PNG"}

	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return {"ok": false, "message": "图片中没有可见的配件像素"}

	var padded := Rect2i(
		Vector2i(maxi(0, used.position.x - EDGE_PADDING), maxi(0, used.position.y - EDGE_PADDING)),
		Vector2i(
			mini(image.get_width(), used.end.x + EDGE_PADDING) - maxi(0, used.position.x - EDGE_PADDING),
			mini(image.get_height(), used.end.y + EDGE_PADDING) - maxi(0, used.position.y - EDGE_PADDING)
		)
	)
	var cropped := image.get_region(padded)
	var largest_dimension := maxi(cropped.get_width(), cropped.get_height())
	if largest_dimension > MAX_IMPORT_DIMENSION:
		var resize_factor := float(MAX_IMPORT_DIMENSION) / float(largest_dimension)
		cropped.resize(
			maxi(1, roundi(cropped.get_width() * resize_factor)),
			maxi(1, roundi(cropped.get_height() * resize_factor)),
			Image.INTERPOLATE_LANCZOS
		)

	# Canonical tint-mask textures are white masks. Keeping RGB zero when alpha is zero
	# prevents colored fringes after Godot filtering and texture modulation.
	cropped.convert(Image.FORMAT_RGBA8)
	var data := cropped.get_data()
	for index in range(0, data.size(), 4):
		if data[index + 3] == 0:
			data[index] = 0
			data[index + 1] = 0
			data[index + 2] = 0
		else:
			data[index] = 255
			data[index + 1] = 255
			data[index + 2] = 255
	cropped.set_data(cropped.get_width(), cropped.get_height(), false, Image.FORMAT_RGBA8, data)

	return {
		"ok": true,
		"image": cropped,
		"source_size": image.get_size(),
		"cropped_size": cropped.get_size(),
	}


static func normalized_id(raw_name: String, fallback: String) -> String:
	var source := raw_name.to_lower().strip_edges()
	var result := ""
	var previous_was_separator := false
	for index in source.length():
		var character := source.substr(index, 1)
		var code := source.unicode_at(index)
		var is_ascii_letter := code >= 97 and code <= 122
		var is_digit := code >= 48 and code <= 57
		if is_ascii_letter or is_digit:
			result += character
			previous_was_separator = false
		elif not previous_was_separator and not result.is_empty():
			result += "_"
			previous_was_separator = true
	while result.ends_with("_"):
		result = result.trim_suffix("_")
	return fallback if result.is_empty() else result


static func suggested_scale(layer: String, image_size: Vector2i) -> float:
	var target_width := 190.0 if layer == "front" else 205.0
	return clampf(target_width / maxf(float(image_size.x), 1.0), 0.05, 8.0)
