extends SceneTree

const CharacterPartSlotsScript = preload("res://game/tools/character_part_slots.gd")
const CharacterPartCatalogOpsScript = preload("res://game/tools/character_part_catalog_ops.gd")
const CharacterPartAlphaMaskScript = preload("res://game/tools/character_part_alpha_mask.gd")
const CharacterPartFitPreviewScript = preload("res://game/tools/character_part_fit_preview.gd")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_slot_registry()
	_test_in_memory_deletion()
	_test_eye_layer_set()
	_test_eyebrows()
	_test_face_parts()
	_test_mirror_pair_geometry()
	_test_eye_alpha_mask()
	_test_scene_resources()
	if _failed:
		quit(1)
		return
	print("character part workbench test passed")
	quit(0)


func _test_slot_registry() -> void:
	var enabled := CharacterPartSlotsScript.enabled_slot_ids()
	_expect(
		enabled == ["hair_back", "eye_white", "eye_pupil", "eye_frame", "eye_brow", "nose", "mouth", "hair_front"],
		"hair, eye, eyebrow, nose, and mouth slots should be enabled"
	)
	for planned_slot in ["outfit", "accessory"]:
		_expect(
			CharacterPartSlotsScript.all_slot_ids().has(planned_slot),
			"planned slot should be registered: %s" % planned_slot
		)
		_expect(not CharacterPartSlotsScript.is_enabled(planned_slot), "planned slot should stay disabled")
	for slot_id in enabled:
		var definition := CharacterPartSlotsScript.definition(slot_id)
		_expect(String(definition.get("canonical_root", "")).begins_with("res://assets/character_parts/"), "enabled slot should use managed asset root")
		_expect(bool(definition.get("import_enabled", false)), "every enabled slot should support current-slot import")
		if slot_id.begins_with("hair_"):
			_expect(String(definition.get("import_processor", "")) == "tint_mask", "hair should use tight tint-mask import")
		elif slot_id == "eye_brow":
			_expect(String(definition.get("import_processor", "")) == "tint_mask", "eyebrows should use tight tint-mask import")
			_expect(String(definition.get("import_pair_mode", "")) == "mirror_x", "eyebrow imports should default to mirrored pairs")
			_expect(String(definition.get("transform_group", "")) == "eyebrows", "eyebrow spacing should remain independent")
			_expect(String(definition.get("tint_group", "")) == "hair", "eyebrows should reuse the hair tint")
			_expect(
				is_equal_approx(float(definition.get("shade", 0.0)), float(CharacterPartSlotsScript.definition("hair_back").get("shade", 0.0))),
				"eyebrows should use the same shade as back hair"
			)
		elif slot_id.begins_with("eye_"):
			_expect(
				String(definition.get("transform_group", "")).is_empty(),
				"eye white, pupil, and frame transforms should remain independent"
			)
			_expect(
				String(definition.get("import_processor", "")) == "aligned_layer_set",
				"eye layers should require aligned set import"
			)
		else:
			_expect(String(definition.get("import_processor", "")) == "tint_mask", "face parts should use tint-mask import")
			_expect(
				String(definition.get("tint_group", "")) == "%s_line" % slot_id,
				"nose and mouth should use separate tint groups"
			)
	_expect(
		String(CharacterPartSlotsScript.definition("eye_pupil").get("alpha_mask_slot", "")) == "eye_white",
		"the pupil should use the sclera layer as its alpha mask"
	)


func _test_in_memory_deletion() -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/hair/catalog.json"))
	var profiles = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/hair/fit_profiles.json"))
	_expect(catalog is Dictionary, "hair catalog should parse")
	_expect(profiles is Dictionary, "hair profiles should parse")
	if catalog is not Dictionary or profiles is not Dictionary:
		return
	var catalog_copy: Dictionary = catalog.duplicate(true)
	var profile_copy: Dictionary = profiles.duplicate(true)
	var target_id := String(catalog_copy["front"][-1].get("id", ""))
	var result := CharacterPartCatalogOpsScript.remove_part(
		catalog_copy,
		profile_copy,
		["female_small", "female_medium", "female_large", "male_small", "male_medium", "male_large"],
		"front",
		target_id
	)
	_expect(bool(result.get("ok", false)), "in-memory deletion should succeed")
	_expect(int(result.get("removed_catalog_entries", 0)) == 1, "one catalog entry should be removed")
	_expect(int(result.get("removed_profiles", 0)) == 6, "all six fitting profiles should be removed")
	for item in catalog_copy["front"]:
		_expect(String(item.get("id", "")) != target_id, "deleted ID should leave the catalog copy")
	for family in profile_copy["profiles"]:
		_expect(not profile_copy["profiles"][family]["front"].has(target_id), "deleted ID should leave every profile copy")


func _test_eye_layer_set() -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/eyes/catalog.json"))
	var profiles = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/eyes/fit_profiles.json"))
	_expect(catalog is Dictionary, "eye catalog should parse")
	_expect(profiles is Dictionary, "eye profiles should parse")
	if catalog is not Dictionary or profiles is not Dictionary:
		return
	var expected_base_size := Vector2i(250, 173)
	for catalog_key in ["sclera", "pupil", "frame"]:
		var items: Array = catalog.get(catalog_key, [])
		_expect(not items.is_empty(), "eye catalog should contain at least one %s layer" % catalog_key)
		var seen_ids := {}
		for item_variant in items:
			_expect(item_variant is Dictionary, "%s entries should be dictionaries" % catalog_key)
			if item_variant is not Dictionary:
				continue
			var part: Dictionary = item_variant
			var part_id := String(part.get("id", ""))
			_expect(not part_id.is_empty(), "%s layers should have stable IDs" % catalog_key)
			_expect(not seen_ids.has(part_id), "%s layer IDs should be unique: %s" % [catalog_key, part_id])
			seen_ids[part_id] = true
			_expect(String(part.get("pair_mode", "")) == "mirror_x", "eye layers should default to mirrored pairs")
			_expect(String(part.get("source_side", "")) == "screen_left", "the canonical eye should be screen-left")
			var path := "res://" + String(part.get("canonical", ""))
			var image := Image.load_from_file(ProjectSettings.globalize_path(path))
			_expect(not image.is_empty(), "canonical eye layer should load: %s" % path)
			_expect(load(path) is Texture2D, "Godot should import canonical eye layer: %s" % path)
			for family in profiles["profiles"]:
				_expect(
					profiles["profiles"][family][catalog_key].has(part_id),
					"every family should initialize %s/%s" % [catalog_key, part_id]
				)
				if profiles["profiles"][family][catalog_key].has(part_id):
					_expect(
						float(profiles["profiles"][family][catalog_key][part_id].get("pair_spacing", 0.0)) > 0.0,
						"every mirrored layer should initialize independent pair spacing"
					)

		var base_part := _part_by_id(items, "anime_basic_01")
		_expect(not base_part.is_empty(), "the original %s layer should remain registered" % catalog_key)
		if not base_part.is_empty():
			_expect(String(base_part.get("set_id", "")) == "anime_basic_01", "the original layers should retain their source set ID")
			_expect(base_part.get("pair_anchor", []) == [150.5, 92.0], "the original layers should retain their source anchor")
			var base_path := "res://" + String(base_part.get("canonical", ""))
			var base_image := Image.load_from_file(ProjectSettings.globalize_path(base_path))
			_expect(base_image.get_size() == expected_base_size, "the original aligned layer should retain its crop size")

	for family in profiles["profiles"]:
		for catalog_key in ["sclera", "pupil", "frame"]:
			_expect(
				profiles["profiles"][family][catalog_key].has("anime_basic_01"),
				"every family should initialize %s" % catalog_key
			)
		_expect(
			not profiles["profiles"][family]["pupil"]["anime_basic_01"].has("gaze"),
			"obsolete gaze fields should be removed"
		)


func _test_eye_alpha_mask() -> void:
	var source_image := Image.create(3, 1, false, Image.FORMAT_RGBA8)
	source_image.fill(Color.WHITE)
	var mask_image := Image.create(3, 1, false, Image.FORMAT_RGBA8)
	mask_image.set_pixel(0, 0, Color(1.0, 1.0, 1.0, 1.0))
	mask_image.set_pixel(1, 0, Color(1.0, 1.0, 1.0, 0.5))
	mask_image.set_pixel(2, 0, Color(1.0, 1.0, 1.0, 0.0))
	var result := CharacterPartAlphaMaskScript.build_intersection(
		ImageTexture.create_from_image(source_image),
		Rect2(0.0, 0.0, 3.0, 1.0),
		ImageTexture.create_from_image(mask_image),
		Rect2(0.0, 0.0, 3.0, 1.0),
		Rect2(0.0, 0.0, 3.0, 1.0)
	)
	_expect(not result.is_empty(), "alpha intersection should produce an image")
	if result.is_empty():
		return
	var output: Image = result["image"]
	_expect(output.get_pixel(0, 0).a > 0.99, "pupil should remain visible inside sclera alpha")
	var edge_alpha := output.get_pixel(1, 0).a
	_expect(
		absf(edge_alpha - 0.5) < 0.02,
		"sclera edge alpha should soften the pupil edge (got %.3f)" % edge_alpha
	)
	_expect(output.get_pixel(2, 0).a < 0.01, "pupil should disappear outside sclera alpha")


func _test_eyebrows() -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/eyes/catalog.json"))
	var profiles = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_parts/eyes/fit_profiles.json"))
	_expect(catalog is Dictionary and catalog.get("brow", []) is Array, "eyebrow catalog should parse")
	_expect(profiles is Dictionary, "eyebrow profiles should parse")
	if catalog is not Dictionary or profiles is not Dictionary:
		return
	_expect(catalog["brow"].size() == 3, "three eyebrow styles should be registered")
	for part in catalog["brow"]:
		var part_id := String(part.get("id", ""))
		_expect(String(part.get("pair_mode", "")) == "mirror_x", "eyebrows should mirror from one source")
		_expect(String(part.get("source_side", "")) == "screen_left", "canonical eyebrow should be screen-left")
		var path := "res://" + String(part.get("canonical", ""))
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_expect(not image.is_empty(), "canonical eyebrow should load: %s" % path)
		_expect(image.detect_alpha() != Image.ALPHA_NONE, "canonical eyebrow should retain transparency")
		for family in profiles["profiles"]:
			_expect(profiles["profiles"][family]["brow"].has(part_id), "every family should initialize %s" % part_id)
			_expect(
				float(profiles["profiles"][family]["brow"][part_id].get("pair_spacing", 0.0)) > 0.0,
				"every eyebrow style should initialize pair spacing"
			)


func _test_face_parts() -> void:
	var expected_counts := {"nose": 1, "mouth": 4}
	for slot_id in expected_counts:
		var definition := CharacterPartSlotsScript.definition(slot_id)
		var catalog = JSON.parse_string(FileAccess.get_file_as_string(String(definition["catalog_path"])))
		var profiles = JSON.parse_string(FileAccess.get_file_as_string(String(definition["profile_path"])))
		_expect(catalog is Dictionary, "%s catalog should parse" % slot_id)
		_expect(profiles is Dictionary, "%s profiles should parse" % slot_id)
		if catalog is not Dictionary or profiles is not Dictionary:
			continue
		var catalog_key := String(definition["catalog_key"])
		_expect(catalog[catalog_key].size() == expected_counts[slot_id], "%s catalog count should match" % slot_id)
		for part in catalog[catalog_key]:
			var part_id := String(part.get("id", ""))
			var path := "res://" + String(part.get("canonical", ""))
			var image := Image.load_from_file(ProjectSettings.globalize_path(path))
			_expect(not image.is_empty(), "face-part PNG should load: %s" % path)
			_expect(image.detect_alpha() != Image.ALPHA_NONE, "face-part PNG should retain transparency")
			_expect(load(path) is Texture2D, "Godot should import face-part texture: %s" % path)
			for family in profiles["profiles"]:
				_expect(
					profiles["profiles"][family][catalog_key].has(part_id),
					"%s should initialize %s for %s" % [slot_id, part_id, family]
				)


func _test_mirror_pair_geometry() -> void:
	var source_image := Image.create(250, 173, false, Image.FORMAT_RGBA8)
	source_image.fill(Color.TRANSPARENT)
	source_image.set_pixel(10, 10, Color.WHITE)
	var source_texture := ImageTexture.create_from_image(source_image)
	var preview = CharacterPartFitPreviewScript.new()
	var state := {
		"texture": source_texture,
		"position": Vector2(293.5, 92.0),
		"scale": Vector2.ONE,
		"pair_mode": "mirror_x",
		"source_side": "screen_left",
		"pair_anchor": Vector2(150.5, 92.0),
		"pair_spacing": 286.0,
		"rotation_degrees": 12.0,
	}
	var instances: Array[Dictionary] = preview._part_instances(state)
	_expect(instances.size() == 2, "mirror mode should create two eye instances")
	if instances.size() != 2:
		preview.free()
		return
	_expect(instances[0]["side"] == "screen_left", "the retained source should draw on screen-left")
	_expect(instances[1]["side"] == "screen_right", "the mirrored copy should draw on screen-right")
	_expect(absf(instances[0]["rect"].position.x) < 0.001, "screen-left eye should retain its old pair geometry")
	_expect(absf(instances[1]["rect"].position.x - 337.0) < 0.001, "screen-right eye should mirror around the pair center")
	_expect(
		is_equal_approx(float(instances[0]["rotation"]), deg_to_rad(12.0)),
		"source-side rotation should use the stored angle"
	)
	_expect(
		is_equal_approx(float(instances[1]["rotation"]), deg_to_rad(-12.0)),
		"mirrored-side rotation should reverse for bilateral symmetry"
	)
	_expect(
		(instances[0]["bounds"] as Rect2).size.x > (instances[0]["rect"] as Rect2).size.x,
		"rotated selection bounds should include the transformed texture"
	)
	preview.free()


func _test_scene_resources() -> void:
	_expect(
		load("res://scenes/character_part_workbench.tscn") is PackedScene,
		"character-parts workbench scene should load"
	)
	_expect(
		load("res://scenes/hair_fit_workbench.tscn") is PackedScene,
		"legacy hair-workbench scene should remain loadable"
	)
	_expect(
		load("res://game/tools/character_part_workbench.gd") is GDScript,
		"workbench controller should load"
	)
	_expect(
		load("res://game/tools/character_part_alpha_mask.gd") is GDScript,
		"alpha-mask helper should load"
	)
	_expect(
		load("res://game/tools/character_part_asset_importer.gd") is GDScript,
		"generic part importer should load"
	)


func _part_by_id(items: Array, part_id: String) -> Dictionary:
	for item in items:
		if item is Dictionary and String(item.get("id", "")) == part_id:
			return item
	return {}


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error(message)
