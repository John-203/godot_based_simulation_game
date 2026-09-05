extends RefCounted
class_name CharacterPartAlphaMask

## Builds a temporary texture containing only the screen-space alpha
## intersection of one part and its mask. Source assets remain untouched.


static func build_intersection(
		source_texture: Texture2D,
		source_rect: Rect2,
		mask_texture: Texture2D,
		mask_rect: Rect2,
		clip_rect: Rect2
	) -> Dictionary:
	if not source_texture or not mask_texture:
		return {}
	if source_rect.size.x <= 0.0 or source_rect.size.y <= 0.0:
		return {}
	if mask_rect.size.x <= 0.0 or mask_rect.size.y <= 0.0:
		return {}

	var source_bounds := _outer_pixel_rect(source_rect)
	var mask_bounds := _outer_pixel_rect(mask_rect)
	var clip_bounds := _inner_pixel_rect(clip_rect)
	var intersection := source_bounds.intersection(mask_bounds).intersection(clip_bounds)
	if intersection.size.x <= 0 or intersection.size.y <= 0:
		return {}

	var output_size := intersection.size
	var source_image := _sample_region(source_texture, source_rect, intersection, output_size)
	var mask_image := _sample_region(mask_texture, mask_rect, intersection, output_size)
	if source_image.is_empty() or mask_image.is_empty():
		return {}

	var output := _multiply_alpha(source_image, mask_image)
	return {
		"image": output,
		"draw_rect": Rect2(intersection),
	}


static func _multiply_alpha(source_image: Image, mask_image: Image) -> Image:
	var output_data := source_image.get_data()
	var mask_data := mask_image.get_data()
	var pixel_count := source_image.get_width() * source_image.get_height()
	for pixel_index in range(pixel_count):
		var byte_index := pixel_index * 4
		var alpha_index := byte_index + 3
		var output_alpha := (int(output_data[alpha_index]) * int(mask_data[alpha_index]) + 127) / 255
		output_data[alpha_index] = output_alpha
		if output_alpha == 0:
			output_data[byte_index] = 0
			output_data[byte_index + 1] = 0
			output_data[byte_index + 2] = 0
	return Image.create_from_data(
		source_image.get_width(),
		source_image.get_height(),
		false,
		Image.FORMAT_RGBA8,
		output_data
	)


static func cache_key(
		source_texture: Texture2D,
		source_rect: Rect2,
		mask_texture: Texture2D,
		mask_rect: Rect2,
		clip_rect: Rect2
	) -> String:
	return "%d|%.3f,%.3f,%.3f,%.3f|%d|%.3f,%.3f,%.3f,%.3f|%.3f,%.3f" % [
		source_texture.get_instance_id(),
		source_rect.position.x,
		source_rect.position.y,
		source_rect.size.x,
		source_rect.size.y,
		mask_texture.get_instance_id(),
		mask_rect.position.x,
		mask_rect.position.y,
		mask_rect.size.x,
		mask_rect.size.y,
		clip_rect.size.x,
		clip_rect.size.y,
	]


static func _sample_region(
		texture: Texture2D,
		full_rect: Rect2,
		intersection: Rect2i,
		output_size: Vector2i
	) -> Image:
	var image := texture.get_image()
	if image.is_empty():
		return Image.new()
	if image.is_compressed() and image.decompress() != OK:
		return Image.new()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)

	var intersection_rect := Rect2(intersection)
	var uv_start := (intersection_rect.position - full_rect.position) / full_rect.size
	var uv_end := (intersection_rect.end - full_rect.position) / full_rect.size
	uv_start = uv_start.clamp(Vector2.ZERO, Vector2.ONE)
	uv_end = uv_end.clamp(Vector2.ZERO, Vector2.ONE)

	var image_size := image.get_size()
	var source_start := Vector2i(
		clampi(floori(uv_start.x * image_size.x), 0, image_size.x - 1),
		clampi(floori(uv_start.y * image_size.y), 0, image_size.y - 1)
	)
	var source_end := Vector2i(
		clampi(ceili(uv_end.x * image_size.x), source_start.x + 1, image_size.x),
		clampi(ceili(uv_end.y * image_size.y), source_start.y + 1, image_size.y)
	)
	var region := image.get_region(Rect2i(source_start, source_end - source_start))
	if region.get_size() != output_size:
		region.resize(output_size.x, output_size.y, Image.INTERPOLATE_LANCZOS)
	return region


static func _outer_pixel_rect(rect: Rect2) -> Rect2i:
	var start := Vector2i(floori(rect.position.x), floori(rect.position.y))
	var finish := Vector2i(ceili(rect.end.x), ceili(rect.end.y))
	return Rect2i(start, finish - start)


static func _inner_pixel_rect(rect: Rect2) -> Rect2i:
	var start := Vector2i(ceili(rect.position.x), ceili(rect.position.y))
	var finish := Vector2i(floori(rect.end.x), floori(rect.end.y))
	return Rect2i(start, Vector2i(maxi(0, finish.x - start.x), maxi(0, finish.y - start.y)))
