extends SceneTree

const HairAssetImporterScript = preload("res://game/tools/hair_asset_importer.gd")
const CharacterPartAssetImporterScript = preload("res://game/tools/character_part_asset_importer.gd")


func _initialize() -> void:
	var source := ProjectSettings.globalize_path(
		"res://assets/character_parts/hair/canonical/front/hair_front_01_spiky_short.png"
	)
	var result: Dictionary = HairAssetImporterScript.prepare_png(source)
	_expect(bool(result.get("ok", false)), "canonical transparent PNG should import")
	if bool(result.get("ok", false)):
		var image: Image = result["image"]
		_expect(not image.is_empty(), "prepared image should contain pixels")
		_expect(image.detect_alpha() != Image.ALPHA_NONE, "prepared image should retain alpha")
		_expect(image.get_used_rect().size.x > 0, "prepared image should retain visible content")
	_expect(
		HairAssetImporterScript.normalized_id("New Hair-01.png", "fallback") == "new_hair_01_png",
		"ASCII filenames should receive stable IDs"
	)
	_expect(
		HairAssetImporterScript.normalized_id("新发型", "front_custom_06") == "front_custom_06",
		"non-ASCII filenames should receive deterministic fallback IDs"
	)
	var eye_source := ProjectSettings.globalize_path(
		"res://assets/character_parts/eyes/canonical/frame/eyes_frame_01_anime_basic_01.png"
	)
	var eye_result := CharacterPartAssetImporterScript.prepare_png(eye_source, "aligned_layer_set")
	_expect(bool(eye_result.get("ok", false)), "aligned eye-layer importer should accept transparent PNG")
	if bool(eye_result.get("ok", false)):
		_expect(
			eye_result["image"].get_size() == Vector2i(250, 173),
			"aligned eye-layer import should preserve the complete source canvas"
		)
	print("hair asset importer test passed")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	push_error(message)
	quit(1)
