extends SceneTree

const WorkbenchScript = preload("res://game/tools/character_part_workbench.gd")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var workbench = WorkbenchScript.new()
	root.add_child(workbench)
	await process_frame
	_expect(workbench.edit_group_select.item_count == 5, "workbench should expose base categories and generic extra layers")
	_expect(workbench.edit_select.item_count == 2, "hair category should expose front and back hair")
	_expect(
		workbench.edit_group_select.get_parent().get_index() < workbench.body_select.get_parent().get_index(),
		"part category should appear before body and part options"
	)
	_expect(workbench.part_selector_rows["hair_back"].visible, "hair category should show back-hair styles")
	_expect(workbench.part_selector_rows["hair_front"].visible, "hair category should show front-hair styles")
	_expect(not workbench.part_selector_rows["eye_brow"].visible, "hair category should hide eye styles")
	_expect(workbench.visibility_toggles["hair_back"].visible, "hair category should show hair visibility controls")
	_expect(not workbench.visibility_toggles["mouth"].visible, "hair category should hide mouth visibility controls")
	_expect(not workbench.eyebrow_above_front_toggle.visible, "hair category should hide eyebrow-only options")
	_expect(not workbench.body_selector_row.visible, "hair category should hide body styles")
	_expect(workbench.tint_pickers["hair"].visible, "hair category should show hair color")
	_expect(not workbench.tint_pickers["skin"].visible, "hair category should hide skin color")
	_expect(not workbench.tint_pickers["eye_color"].visible, "hair category should hide eye colors")
	_expect(workbench.rotation_field != null, "rotation field should exist")
	_expect(workbench.output_text.editable, "current parameter JSON should be directly editable")
	_expect(workbench.apply_json_button != null, "editable JSON should provide an explicit apply action")
	_expect(workbench.eyebrow_above_front_toggle != null, "eyebrow layer toggle should exist")
	_expect(workbench._current_entry().has("rotation"), "current profile should initialize rotation")
	workbench._on_rotation_changed(15.0)
	_expect(
		is_equal_approx(float(workbench._current_entry().get("rotation", 0.0)), 15.0),
		"rotation control should write the current fitting profile"
	)
	_expect(
		is_equal_approx(float(workbench.preview.part_states["hair_front"].get("rotation_degrees", 0.0)), 15.0),
		"rotation control should update preview state"
	)
	var json_payload = JSON.parse_string(workbench.output_text.text)
	_expect(json_payload is Dictionary, "current parameter output should remain valid JSON")
	if json_payload is Dictionary:
		json_payload["position"] = [444.0, 123.0]
		json_payload["scale"] = [1.25, 0.75]
		json_payload["rotation"] = -12.0
		workbench.output_text.text = JSON.stringify(json_payload)
		workbench._apply_output_json()
		var applied_transform: Dictionary = workbench._entry_transform(workbench._current_entry())
		_expect(applied_transform["position"] == Vector2(444.0, 123.0), "applying edited JSON should update position")
		_expect(applied_transform["scale"] == Vector2(1.25, 0.75), "applying edited JSON should update non-uniform scale")
		_expect(is_equal_approx(float(applied_transform["rotation_degrees"]), -12.0), "applying edited JSON should update rotation")
		var valid_entry: Dictionary = workbench._current_entry().duplicate(true)
		workbench.output_text.text = "{ invalid json"
		workbench._apply_output_json()
		_expect(workbench._current_entry() == valid_entry, "invalid JSON should leave fitting data unchanged")
		_expect(workbench.status_label.text.contains("解析失败"), "invalid JSON should report its parse error")
		workbench._update_output()

	var eye_group_index := _group_index(workbench, "eyes")
	workbench.edit_group_select.select(eye_group_index)
	workbench._on_edit_group_changed(eye_group_index)
	_expect(workbench.edit_select.item_count == 4, "eye category should expose brow and three eye layers")
	_expect(not workbench.part_selector_rows["hair_back"].visible, "eye category should hide hair styles")
	_expect(workbench.part_selector_rows["eye_brow"].visible, "eye category should show eyebrow styles")
	_expect(workbench.part_selector_rows["eye_white"].visible, "eye category should show eye-layer styles")
	_expect(not workbench.visibility_toggles["nose"].visible, "eye category should hide nose visibility controls")
	_expect(workbench.eyebrow_above_front_toggle.visible, "eye category should show eyebrow layer option")
	_expect(not workbench.body_selector_row.visible, "eye category should hide body styles")
	_expect(workbench.rotation_field.visible, "position and transform controls should remain visible")
	_expect(workbench.tint_pickers["eye_white"].visible, "eye category should show eye-white color")
	_expect(workbench.tint_pickers["eye_color"].visible, "eye category should show pupil color")
	_expect(workbench.tint_pickers["eye_line"].visible, "eye category should show eye-frame color")
	_expect(not workbench.tint_pickers["hair"].visible, "eye category should hide hair color")
	_expect(not workbench.tint_pickers["nose_line"].visible, "eye category should hide face colors")
	_expect(
		String(workbench.edit_select.get_item_metadata(0)) == "eye_brow",
		"eyebrow should be available inside the eye category"
	)

	var pupil_index := _slot_index(workbench, "eye_pupil")
	_expect(pupil_index >= 0, "eye category should expose the pupil fitting slot")
	if pupil_index < 0:
		workbench.queue_free()
		await process_frame
		quit(1)
		return
	workbench.edit_select.select(pupil_index)
	workbench._on_edit_slot_changed(pupil_index)
	_expect(workbench.linked_toggle.visible, "eye fitting should expose optional three-layer transform linking")
	_expect(not workbench.linked_toggle.button_pressed, "eye-layer linking should remain off by default")
	_expect(workbench.linked_toggle.text.contains("眼睛三层"), "eye-layer linking should clearly identify its scope")
	var family: String = workbench._selected_family()
	var pupil_entry: Dictionary = workbench._current_entry()
	var white_entry: Dictionary = workbench._ensure_profile(
		family,
		"eye_white",
		workbench._selected_part_id("eye_white")
	)
	var frame_entry: Dictionary = workbench._ensure_profile(
		family,
		"eye_frame",
		workbench._selected_part_id("eye_frame")
	)
	var white_before: Dictionary = white_entry.duplicate(true)
	var frame_before: Dictionary = frame_entry.duplicate(true)
	var pupil_transform: Dictionary = workbench._entry_transform(pupil_entry)
	workbench._write_current(
		pupil_transform["position"] + Vector2(3.0, -2.0),
		pupil_transform["scale"] * Vector2(1.1, 0.9),
		float(pupil_transform["rotation_degrees"]) + 4.0
	)
	_expect(white_entry == white_before, "moving or transforming the pupil should not alter eye-white fitting")
	_expect(frame_entry == frame_before, "moving or transforming the pupil should not alter eye-frame fitting")
	var pupil_spacing_before := float(pupil_entry.get("pair_spacing", 0.0))
	workbench._on_pair_spacing_changed(pupil_spacing_before + 7.0)
	_expect(
		is_equal_approx(float(pupil_entry.get("pair_spacing", 0.0)), pupil_spacing_before + 7.0),
		"pupil pair spacing should update its own fitting profile"
	)
	_expect(white_entry == white_before, "pupil spacing should not alter eye-white spacing")
	_expect(frame_entry == frame_before, "pupil spacing should not alter eye-frame spacing")
	workbench._reset_current()
	_expect(white_entry == white_before, "resetting the pupil should not reset eye-white fitting")
	_expect(frame_entry == frame_before, "resetting the pupil should not reset eye-frame fitting")

	var linked_pupil_before := workbench._entry_transform(pupil_entry)
	var linked_white_before := workbench._entry_transform(white_entry)
	var linked_frame_before := workbench._entry_transform(frame_entry)
	workbench.linked_toggle.button_pressed = true
	var linked_delta := Vector2(9.0, -6.0)
	workbench._write_current(
		linked_pupil_before["position"] + linked_delta,
		linked_pupil_before["scale"] * Vector2(1.05, 0.95),
		float(linked_pupil_before["rotation_degrees"]) + 3.0
	)
	var linked_white_after := workbench._entry_transform(white_entry)
	var linked_frame_after := workbench._entry_transform(frame_entry)
	_expect(linked_white_after["position"] == linked_white_before["position"] + linked_delta, "linked eye movement should move eye white by the same delta")
	_expect(linked_frame_after["position"] == linked_frame_before["position"] + linked_delta, "linked eye movement should move eye frame by the same delta")
	_expect(is_equal_approx(float(linked_white_after["rotation_degrees"]), float(linked_white_before["rotation_degrees"]) + 3.0), "linked eye rotation should rotate eye white by the same delta")
	_expect(is_equal_approx(float(linked_frame_after["rotation_degrees"]), float(linked_frame_before["rotation_degrees"]) + 3.0), "linked eye rotation should rotate eye frame by the same delta")
	var linked_spacing := float(pupil_entry.get("pair_spacing", 0.0)) + 5.0
	workbench._on_pair_spacing_changed(linked_spacing)
	_expect(is_equal_approx(float(white_entry.get("pair_spacing", 0.0)), linked_spacing), "linked eye spacing should update eye white")
	_expect(is_equal_approx(float(frame_entry.get("pair_spacing", 0.0)), linked_spacing), "linked eye spacing should update eye frame")
	workbench.linked_toggle.button_pressed = false

	workbench.edit_select.select(0)
	workbench._on_edit_slot_changed(0)
	workbench.eyebrow_above_front_toggle.button_pressed = false
	workbench._refresh_preview()
	var lower_order := int(workbench.preview.part_states["eye_brow"]["draw_order"])
	workbench.eyebrow_above_front_toggle.button_pressed = true
	workbench._refresh_preview()
	var upper_order := int(workbench.preview.part_states["eye_brow"]["draw_order"])
	var front_order := int(workbench.preview.part_states["hair_front"]["draw_order"])
	_expect(lower_order < front_order, "eyebrow should default below front hair")
	_expect(upper_order > front_order, "toggle should draw eyebrow above front hair")

	var body_group_index := _group_index(workbench, "body")
	workbench.edit_group_select.select(body_group_index)
	workbench._on_edit_group_changed(body_group_index)
	_expect(workbench.body_selector_row.visible, "body category should show body styles")
	_expect(not workbench.edit_selector_row.visible, "body category should not show an empty part editor")
	_expect(workbench.edit_select.item_count == 0, "body category should not expose accessory slots")
	_expect(workbench.tint_pickers["skin"].visible, "body category should show skin color")
	_expect(not workbench.tint_pickers["hair"].visible, "body category should hide hair color")
	_expect(not workbench.tint_pickers["eye_white"].visible, "body category should hide eye colors")
	_expect(workbench.import_button.disabled, "body category should not import into the previously edited accessory")
	_expect(not workbench.position_x.editable, "body category should not transform the previously edited accessory")
	_expect(workbench.preview.edit_slot_id.is_empty(), "body category should clear the accessory selection outline")
	for nodes in workbench.tint_control_nodes.values():
		var controls: Array = nodes
		_expect(
			(controls[0] as Control).visible == (controls[1] as Control).visible,
			"color labels and pickers should be filtered together"
		)

	var extra_group_index := _group_index(workbench, "extra_layers")
	workbench.edit_group_select.select(extra_group_index)
	workbench._on_edit_group_changed(extra_group_index)
	_expect(workbench.edit_select.item_count == 1, "generic layer category should expose its asset calibration target")
	_expect(String(workbench.edit_select.get_item_metadata(0)) == "extra_layers", "generic layers should stay outside semantic base slots")
	_expect(workbench.part_selector_rows["extra_layers"].visible, "generic layer category should expose its imported asset selector")
	_expect(workbench.import_button.disabled == false, "generic layers should accept arbitrary PNG imports")
	_expect(not workbench.body_selector_row.visible, "generic layer category should keep body selection hidden")
	var source_hair_id: String = workbench._selected_part_id("hair_front")
	var source_hair: Dictionary = workbench._catalog_part("hair_front", source_hair_id)
	workbench._catalog_items("extra_layers").append({
		"id": "ui_mirror_extra",
		"display_name": "镜像测试素材",
		"canonical": source_hair.get("canonical", ""),
		"default_offset": [0.0, 0.0],
		"default_scale": [0.5, 0.5],
	})
	for extra_family in workbench.FAMILIES:
		workbench._ensure_profile(extra_family, "extra_layers", "ui_mirror_extra")
	workbench._rebuild_part_selector("extra_layers", "ui_mirror_extra")
	workbench._refresh_preview()
	_expect(workbench.extra_pair_toggle.visible, "generic layer workbench should expose a mirror-pair default option")
	workbench.extra_pair_toggle.button_pressed = true
	var extra_part: Dictionary = workbench._catalog_part("extra_layers", "ui_mirror_extra")
	_expect(String(extra_part.get("pair_mode", "single")) == "mirror_x", "workbench mirror option should update generic asset defaults")
	_expect(workbench.pair_spacing.editable, "mirrored generic asset should expose pair spacing calibration")
	_expect(String(workbench.preview.part_states["extra_layers"].get("pair_mode", "single")) == "mirror_x", "workbench preview should use generic mirror rendering")
	_expect(workbench.preview._part_instances(workbench.preview.part_states["extra_layers"]).size() == 2, "workbench preview should draw both generic instances")
	workbench.extra_pair_toggle.button_pressed = false
	_expect(String(extra_part.get("pair_mode", "mirror_x")) == "single", "generic asset mirror default should be reversible")

	workbench.queue_free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("character part workbench UI test passed")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error(message)


func _group_index(workbench, group_id: String) -> int:
	for index in workbench.edit_group_select.item_count:
		if String(workbench.edit_group_select.get_item_metadata(index)) == group_id:
			return index
	return -1


func _slot_index(workbench, slot_id: String) -> int:
	for index in workbench.edit_select.item_count:
		if String(workbench.edit_select.get_item_metadata(index)) == slot_id:
			return index
	return -1
