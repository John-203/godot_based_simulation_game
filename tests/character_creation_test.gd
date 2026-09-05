extends SceneTree

const AppearanceSpecScript = preload("res://game/characters/character_appearance_spec.gd")
const CharacterProfileScript = preload("res://game/characters/character_profile.gd")
const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterGeneratorScript = preload("res://game/characters/character_generator.gd")
const CharacterPortraitScript = preload("res://game/characters/character_portrait.gd")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := AppearanceCatalogScript.new()
	_expect(catalog.load_sources(), "production appearance catalog should load workbench-managed data")
	if not catalog.load_sources():
		_finish()
		return
	_test_default_and_serialization(catalog)
	_test_generic_extra_layers(catalog)
	_test_deterministic_generation(catalog)
	_test_temporary_male_presentation_rules(catalog)
	_test_transform_extension(catalog)
	_test_portrait_resolution(catalog)
	await _test_creation_scene()
	_finish()


func _test_default_and_serialization(catalog: CharacterAppearanceCatalog) -> void:
	var spec := catalog.new_default_spec(1501)
	_expect(catalog.validation_errors(spec).is_empty(), "default appearance should be valid")
	_expect(spec.transform_overrides.is_empty(), "default appearance should not vary calibrated transforms")
	var restored := AppearanceSpecScript.from_dictionary(spec.to_dictionary())
	_expect(restored.to_dictionary() == spec.to_dictionary(), "appearance should survive a dictionary round trip")
	var incomplete_frame := catalog.part("eye_frame", "2")
	if not incomplete_frame.is_empty():
		var incomplete_set_id := String(incomplete_frame.get("set_id", incomplete_frame.get("id", "")))
		_expect(
			not catalog.eye_shape_set_ids().has(incomplete_set_id),
			"a frame without a matching sclera should stay out of production eye-shape choices"
		)
		var mismatched := spec.duplicate_spec()
		var original_pupil := String(mismatched.parts.get("eye_pupil", ""))
		mismatched.parts["eye_frame"] = "2"
		_expect(not catalog.validation_errors(mismatched).is_empty(), "mismatched eye white/frame should be rejected")
		var normalized := catalog.normalize(mismatched)
		_expect(normalized.parts["eye_frame"] == spec.parts["eye_frame"], "normalization should restore a compatible frame")
		_expect(normalized.parts["eye_pupil"] == original_pupil, "eye-shape normalization should not replace the pupil")
	var profile := CharacterProfileScript.new().configure("test", "测试角色", spec, Color("557799"))
	profile.configure_traits(-0.70, 0.40, 0.90, 0.80, 0.30, 0.60)
	var restored_profile := CharacterProfileScript.from_dictionary(profile.to_dictionary())
	_expect(restored_profile.to_dictionary() == profile.to_dictionary(), "profile should survive a dictionary round trip")


func _test_generic_extra_layers(catalog: CharacterAppearanceCatalog) -> void:
	var source_item := catalog.items_for_slot("hair_front")[0] as Dictionary
	catalog.extra_layer_assets().append({
		"id": "test_generic_asset",
		"display_name": "测试通用素材",
		"canonical": source_item.get("canonical", ""),
		"anchor": "center",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.5, 0.5],
	})
	var spec := catalog.new_default_spec(1510)
	var first := catalog.new_extra_layer_instance(
		"test_generic_asset",
		spec.body_family,
		spec.extra_layers,
		4999,
		{"pair_mode": "mirror_x", "pair_spacing": 144.0}
	)
	spec.extra_layers.append(first)
	var second := catalog.new_extra_layer_instance("test_generic_asset", spec.body_family, spec.extra_layers, 8001)
	second["position"] = [420.0, 160.0]
	second["color"] = Color("88ccffff")
	spec.extra_layers.append(second)
	_expect(first["instance_id"] != second["instance_id"], "the same generic asset should support independent stable instances")
	_expect(catalog.validation_errors(spec).is_empty(), "valid generic instances should pass appearance validation")
	var restored := AppearanceSpecScript.from_dictionary(spec.to_dictionary())
	_expect(restored.extra_layers.size() == 2, "generic instances should survive serialization")
	_expect(restored.to_dictionary() == spec.to_dictionary(), "generic instance transforms, tint, and order should round trip")
	_expect(String(restored.extra_layers[0]["pair_mode"]) == "mirror_x", "generic mirror choice should survive serialization")
	_expect(is_equal_approx(float(restored.extra_layers[0]["pair_spacing"]), 144.0), "generic pair spacing should survive serialization")
	var render_data := catalog.resolve_render_data(restored)
	var states: Dictionary = render_data.get("extra_layer_states", {})
	_expect(states.size() == 2, "runtime render data should keep every generic layer instance")
	_expect(int(states[first["instance_id"]]["draw_order"]) == 4999, "generic layers should keep absolute draw order")
	_expect(String(states[first["instance_id"]]["pair_mode"]) == "mirror_x", "runtime generic layer should use mirror rendering")
	var portrait := CharacterPortraitScript.new()
	portrait._view_scale = 1.0
	portrait._view_origin = Vector2.ZERO
	_expect(portrait._part_instances(states[first["instance_id"]]).size() == 2, "mirrored generic layer should render source and mirrored instances")
	portrait.free()
	var legacy := AppearanceSpecScript.from_dictionary({"version": 1, "body_family": "female_medium"})
	_expect(legacy.extra_layers.is_empty(), "older appearances should migrate with an empty generic layer collection")
	var legacy_v2 := AppearanceSpecScript.from_dictionary({
		"version": 2,
		"body_family": "female_medium",
		"extra_layers": [{"instance_id": "old_extra", "asset_id": "test_generic_asset"}],
	})
	_expect(String(legacy_v2.extra_layers[0]["pair_mode"]) == "single", "version-2 generic layers should migrate as single images")


func _test_deterministic_generation(catalog: CharacterAppearanceCatalog) -> void:
	var generator := CharacterGeneratorScript.new(catalog)
	var first := generator.generate_random_profile(882211)
	var second := generator.generate_random_profile(882211)
	var other := generator.generate_random_profile(882212)
	_expect(first.to_dictionary() == second.to_dictionary(), "the same seed should reproduce identity, appearance, personality, and abilities")
	_expect(first.to_dictionary() != other.to_dictionary(), "different seeds should produce a different profile payload")
	_expect(catalog.validation_errors(first.appearance).is_empty(), "generated appearance should use valid catalog IDs")
	_expect(first.appearance.transform_overrides.is_empty(), "built-in random generation should leave transforms calibrated")
	_expect(first.extroversion >= -1.0 and first.extroversion <= 1.0, "generated extroversion should be normalized")
	_expect(first.altruism >= -1.0 and first.altruism <= 1.0, "generated altruism should be normalized")
	_expect(first.rationality >= -1.0 and first.rationality <= 1.0, "generated rationality should be normalized")
	_expect(first.strength >= 0.25 and first.strength <= 0.90, "generated strength should use the baseline ability range")
	_expect(first.intelligence >= 0.25 and first.intelligence <= 0.90, "generated intelligence should use the baseline ability range")
	_expect(first.social >= 0.25 and first.social <= 0.90, "generated social ability should use the baseline ability range")
	for slot_id in catalog.enabled_slot_ids():
		var part_id := String(first.appearance.parts.get(slot_id, ""))
		_expect(not catalog.part(slot_id, part_id).is_empty(), "generated part should exist: %s" % slot_id)
	var set_ids: Array[String] = []
	for slot_id in AppearanceCatalogScript.EYE_SHAPE_SLOTS:
		var eye_part := catalog.part(slot_id, String(first.appearance.parts[slot_id]))
		set_ids.append(String(eye_part.get("set_id", "")))
	_expect(set_ids[0] == set_ids[1], "generated eye white and frame should remain one compatible eye shape")
	_expect(
		not catalog.part("eye_pupil", String(first.appearance.parts["eye_pupil"])).is_empty(),
		"generated pupil should be an independent valid part"
	)
	_expect(
		catalog.eye_set_ids() == catalog.eye_shape_set_ids(),
		"legacy eye-set callers should resolve to the white/frame eye-shape list"
	)
	var resident := generator.generate_random_character(882211, "arrival_test")
	_expect(resident.id == "arrival_test", "runtime generator should create a shelter-domain character on request")
	_expect(resident.display_name == first.display_name, "runtime character bridge should preserve the generated name")
	_expect(resident.appearance.to_dictionary() == first.appearance.to_dictionary(), "runtime character bridge should preserve appearance data")
	_expect(is_equal_approx(resident.extroversion, first.extroversion), "runtime bridge should preserve extroversion")
	_expect(is_equal_approx(resident.altruism, first.altruism), "runtime bridge should preserve altruism")
	_expect(is_equal_approx(resident.rationality, first.rationality), "runtime bridge should preserve rationality")
	_expect(is_equal_approx(resident.strength, first.strength), "runtime bridge should preserve strength")
	_expect(is_equal_approx(resident.intelligence, first.intelligence), "runtime bridge should preserve intelligence")
	_expect(is_equal_approx(resident.social, first.social), "runtime bridge should preserve social ability")


func _test_temporary_male_presentation_rules(catalog: CharacterAppearanceCatalog) -> void:
	var generator := CharacterGeneratorScript.new(catalog)
	var male_profile: CharacterProfile
	var female_profile: CharacterProfile
	for seed in range(1, 129):
		var profile := generator.generate_random_profile(seed)
		if profile.appearance.body_family.begins_with("male_") and not male_profile:
			male_profile = profile
		elif profile.appearance.body_family.begins_with("female_") and not female_profile:
			female_profile = profile
		if male_profile and female_profile:
			break
	_expect(male_profile != null, "test seeds should include a generated male profile")
	_expect(female_profile != null, "test seeds should include a generated female profile")
	if not male_profile or not female_profile:
		return
	_expect(
		String(male_profile.appearance.parts.get("hair_front", "")) == "spiky_short",
		"male random generation should lock the front hairstyle to the first spiky option"
	)
	var male_states: Dictionary = catalog.resolve_render_data(male_profile.appearance)["part_states"]
	for slot_id in CharacterAppearanceCatalog.MALE_DEFAULT_HIDDEN_SLOTS:
		_expect(not bool(male_states[slot_id]["visible"]), "male production portraits should hide %s" % slot_id)
	var female_states: Dictionary = catalog.resolve_render_data(female_profile.appearance)["part_states"]
	for slot_id in ["eye_white", "eye_pupil", "eye_frame", "eye_brow", "nose", "mouth"]:
		_expect(bool(female_states[slot_id]["visible"]), "female production portraits should keep %s visible" % slot_id)


func _test_transform_extension(catalog: CharacterAppearanceCatalog) -> void:
	var generator := CharacterGeneratorScript.new(catalog)
	generator.set_transform_randomizer(_fake_transform_randomizer)
	var unchanged := generator.generate_random_appearance(3301)
	_expect(unchanged.transform_overrides.is_empty(), "transform hook should stay opt-in")
	var varied := generator.generate_random_appearance(3301, {"randomize_transforms": true})
	_expect(varied.transform_overrides.has("mouth"), "future transform hook should have a stable injection point")
	var render_data := catalog.resolve_render_data(varied)
	var mouth_state: Dictionary = render_data["part_states"]["mouth"]
	_expect(mouth_state["position"] == Vector2(510.0, 220.0), "runtime renderer should consume transform overrides")
	_expect(is_equal_approx(float(mouth_state["rotation_degrees"]), 3.0), "runtime renderer should consume rotation overrides")


func _fake_transform_randomizer(
		_spec: CharacterAppearanceSpec,
		_rng: RandomNumberGenerator,
		_options: Dictionary
	) -> Dictionary:
	return {
		"mouth": {
			"position": [510.0, 220.0],
			"rotation": 3.0,
		}
	}


func _test_portrait_resolution(catalog: CharacterAppearanceCatalog) -> void:
	var profile := CharacterGeneratorScript.new(catalog).generate_random_profile(55119)
	var render_data := catalog.resolve_render_data(profile.appearance)
	_expect(render_data.get("body_texture") is Texture2D, "resolved portrait should include a body texture")
	_expect(render_data.get("part_states", {}).size() == catalog.enabled_slot_ids().size(), "resolved portrait should include every enabled layer")
	var portrait := CharacterPortraitScript.new()
	portrait.catalog = catalog
	portrait.show_profile(profile)
	_expect(portrait.part_states.size() == catalog.enabled_slot_ids().size(), "production portrait should accept a profile")
	portrait.free()


func _test_creation_scene() -> void:
	var packed := load("res://scenes/character_creation.tscn") as PackedScene
	_expect(packed != null, "character creation scene should load")
	if not packed:
		return
	var screen = packed.instantiate()
	root.add_child(screen)
	await process_frame
	_expect(screen.draft_profile != null, "creation screen should start with a random draft")
	_expect(screen.body_select.item_count == AppearanceCatalogScript.BODY_FAMILIES.size(), "creation screen should expose every body family")
	_expect(screen.eye_set_select.item_count > 0, "creation screen should expose compatible white/frame eye shapes")
	_expect(screen.part_selectors.size() == 6, "creation screen should expose pupil as an independent part alongside facial and hair slots")
	_expect(screen.part_selectors.has("eye_pupil"), "creation screen should include an independent pupil selector")
	_expect(screen.stat_fields.size() == 6, "creation screen should expose three personality axes and three baseline abilities")
	var source_item := screen.catalog.items_for_slot("hair_front")[0] as Dictionary
	screen.catalog.extra_layer_assets().append({
		"id": "ui_test_extra",
		"display_name": "界面测试素材",
		"canonical": source_item.get("canonical", ""),
		"anchor": "center",
	})
	var first_extra_id: String = screen.add_extra_layer("ui_test_extra")
	var second_extra_id: String = screen.add_extra_layer("ui_test_extra", true)
	_expect(not first_extra_id.is_empty() and first_extra_id != second_extra_id, "creation screen should add the same generic asset more than once")
	_expect(screen.draft_profile.appearance.extra_layers.size() == 2, "creation draft should own both generic instances")
	_expect(String(screen._selected_extra_layer()["pair_mode"]) == "mirror_x", "creation screen should add a mirrored generic instance on request")
	_expect(screen.extra_pair_spacing.editable, "mirrored generic instance should expose pair spacing")
	screen.extra_pair_spacing.value = 132.0
	screen._on_extra_pair_spacing_changed(132.0)
	_expect(is_equal_approx(float(screen._selected_extra_layer()["pair_spacing"]), 132.0), "creation screen should edit generic pair spacing")
	screen.extra_mirror_toggle.button_pressed = false
	_expect(String(screen._selected_extra_layer()["pair_mode"]) == "single", "generic mirror mode should be reversible per instance")
	_expect(not screen.extra_pair_spacing.editable, "single generic instance should disable pair spacing editing")
	screen.extra_mirror_toggle.button_pressed = true
	screen.extra_draw_order.value = 5501
	screen._on_extra_transform_changed(5501.0)
	_expect(int(screen._selected_extra_layer()["draw_order"]) == 5501, "creation screen should edit absolute draw order")
	_expect(screen.extra_neighbor_label.text.contains("眼眶"), "creation screen should expose adjacent fixed layers")
	screen._move_selected_extra_up()
	_expect(int(screen._selected_extra_layer()["draw_order"]) > 5501, "relative layer controls should move an instance across its upper neighbor")
	var pupil_before_eye_shape := String(screen.draft_profile.appearance.parts.get("eye_pupil", ""))
	var eye_shape_index: int = screen.eye_set_select.selected
	screen._on_eye_set_selected(eye_shape_index)
	_expect(
		String(screen.draft_profile.appearance.parts.get("eye_pupil", "")) == pupil_before_eye_shape,
		"changing eye shape should not replace the selected pupil"
	)
	var emitted: Array = []
	screen.character_created.connect(func(profile): emitted.append(profile))
	screen.name_edit.text = "自定义角色"
	var body_index: int = screen.body_select.item_count - 1
	screen.body_select.select(body_index)
	screen._on_body_selected(body_index)
	for slot_id in ["eye_white", "eye_pupil", "eye_frame", "eye_brow", "nose", "mouth"]:
		_expect(not bool(screen.portrait.part_states[slot_id]["visible"]), "male creation preview should hide %s" % slot_id)
	var hair_selector: OptionButton = screen.part_selectors["hair_front"]
	var hair_index: int = hair_selector.item_count - 1
	hair_selector.select(hair_index)
	screen._on_part_selected(hair_index, "hair_front")
	var custom_hair_color := Color("31506f")
	screen._on_color_changed(custom_hair_color, "hair")
	var extroversion_field: SpinBox = screen.stat_fields["extroversion"]
	var strength_field: SpinBox = screen.stat_fields["strength"]
	extroversion_field.value = -75.0
	strength_field.value = 88.0
	var created = screen.confirm_character()
	_expect(created != null, "valid custom profile should be created")
	_expect(created.display_name == "自定义角色", "custom name should be included in the created profile")
	_expect(created.appearance.body_family == "male_large", "custom body-family selection should be included")
	_expect(created.appearance.parts["hair_front"] == String(hair_selector.get_item_metadata(hair_index)), "custom part selection should be included")
	_expect(created.appearance.palette["hair"] == custom_hair_color, "custom color selection should be included")
	_expect(is_equal_approx(created.extroversion, -0.75), "custom personality selection should be included")
	_expect(is_equal_approx(created.strength, 0.88), "custom baseline ability should be included (got %.4f, syncing=%s)" % [created.strength, screen._syncing])
	_expect(emitted.size() == 1, "creation screen should emit exactly one production profile")
	if created:
		_expect(screen.catalog.validation_errors(created.appearance).is_empty(), "custom profile should remain catalog-valid")
	screen.queue_free()
	await process_frame


func _finish() -> void:
	if _failed:
		quit(1)
		return
	print("character creation test passed")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error(message)
