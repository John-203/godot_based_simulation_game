extends RefCounted
class_name CharacterPartAssetImporter

const LegacyTintImporterScript = preload("res://game/tools/hair_asset_importer.gd")
const MAX_IMPORT_DIMENSION := 1024


static func prepare_png(source_path: String, processor: String) -> Dictionary:
	if processor == "tint_mask":
		return LegacyTintImporterScript.prepare_png(source_path)
	if processor not in ["aligned_layer_set", "preserve_rgba"]:
		return {"ok": false, "message": "未知图片处理器：%s" % processor}

	var image := Image.new()
	var load_error := image.load(source_path)
	if load_error != OK or image.is_empty():
		return {"ok": false, "message": "无法读取 PNG：%s" % error_string(load_error)}
	if image.detect_alpha() == Image.ALPHA_NONE:
		return {"ok": false, "message": "图片没有透明区域；请先提供已去背的透明 PNG"}

	image.convert(Image.FORMAT_RGBA8)
	var source_size := image.get_size()
	if image.get_used_rect().size.x <= 0 or image.get_used_rect().size.y <= 0:
		return {"ok": false, "message": "图片中没有可见的配件像素"}

	if processor == "preserve_rgba":
		image = _crop_visible(image)
	image = _limit_size(image)
	_cleanup_rgb(image, processor == "aligned_layer_set")
	return {
		"ok": true,
		"image": image,
		"source_size": source_size,
		"cropped_size": image.get_size(),
	}


static func normalized_id(raw_name: String, fallback: String) -> String:
	return LegacyTintImporterScript.normalized_id(raw_name, fallback)


static func suggested_scale(definition: Dictionary, image_size: Vector2i) -> float:
	if definition.has("import_target_width"):
		return clampf(
			float(definition["import_target_width"]) / maxf(float(image_size.x), 1.0),
			0.01,
			10.0
		)
	var default_scale: Array = definition.get("default_scale", [1.0, 1.0])
	return float(default_scale[0])


static func _crop_visible(image: Image) -> Image:
	var used := image.get_used_rect()
	var padded := Rect2i(
		Vector2i(maxi(0, used.position.x - 3), maxi(0, used.position.y - 3)),
		Vector2i(
			mini(image.get_width(), used.end.x + 3) - maxi(0, used.position.x - 3),
			mini(image.get_height(), used.end.y + 3) - maxi(0, used.position.y - 3)
		)
	)
	return image.get_region(padded)


static func _limit_size(image: Image) -> Image:
	var largest_dimension := maxi(image.get_width(), image.get_height())
	if largest_dimension <= MAX_IMPORT_DIMENSION:
		return image
	var resize_factor := float(MAX_IMPORT_DIMENSION) / float(largest_dimension)
	image.resize(
		maxi(1, roundi(image.get_width() * resize_factor)),
		maxi(1, roundi(image.get_height() * resize_factor)),
		Image.INTERPOLATE_LANCZOS
	)
	return image


static func _cleanup_rgb(image: Image, tint_mask: bool) -> void:
	var data := image.get_data()
	for index in range(0, data.size(), 4):
		if data[index + 3] == 0:
			data[index] = 0
			data[index + 1] = 0
			data[index + 2] = 0
		elif tint_mask:
			data[index] = 255
			data[index + 1] = 255
			data[index + 2] = 255
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, data)
