extends RefCounted
class_name CharacterAppearanceCatalog

const AppearanceSpecScript = preload("res://game/characters/character_appearance_spec.gd")
const CharacterPartSlotsScript = preload("res://game/tools/character_part_slots.gd")
const CharacterPartExternalStorageScript = preload("res://game/systems/character_part_external_storage.gd")

## Runtime reader for the same catalogs and fitting profiles maintained by the
## character-parts workbench. It never instantiates or mutates the workbench.

const BODY_FAMILIES: Array[String] = [
	"female_small",
	"female_medium",
	"female_large",
	"male_small",
	"male_medium",
	"male_large",
]
const BODY_FAMILY_LABELS := {
	"female_small": "女性 / 小型",
	"female_medium": "女性 / 中型",
	"female_large": "女性 / 大型",
	"male_small": "男性 / 小型",
	"male_medium": "男性 / 中型",
	"male_large": "男性 / 大型",
}
## Temporary production presentation rule. Male facial assets are intentionally
## kept in CharacterAppearanceSpec for future calibration, but are not rendered
## until suitable male variants are available. The back layer is also hidden
## because the current male hairstyle is the self-contained spiky front layer.
const MALE_DEFAULT_HIDDEN_SLOTS: Array[String] = [
	"hair_back",
	"eye_white",
	"eye_pupil",
	"eye_frame",
	"eye_brow",
	"nose",
	"mouth",
]
## Eye shape is the only production compatibility pair. The pupil remains an
## independent choice even when its source image originally came from a set.
const EYE_SHAPE_SLOTS: Array[String] = ["eye_white", "eye_frame"]
const DEFAULT_PALETTE := {
	"skin": Color("d39c7c"),
	"hair": Color("4a2731"),
	"eye_white": Color("f3efe5"),
	"eye_color": Color("4b3028"),
	"eye_line": Color("38242a"),
	"nose_line": Color("9a5d55"),
	"mouth_line": Color("8d3f50"),
}
const HEAD_TOPS := {
	"female_small": 249.0,
	"female_medium": 69.0,
	"female_large": 50.0,
	"male_small": 234.0,
	"male_medium": 90.0,
	"male_large": 78.0,
}
const EYE_LINES := {
	"female_small": 329.0,
	"female_medium": 149.0,
	"female_large": 130.0,
	"male_small": 309.0,
	"male_medium": 165.0,
	"male_large": 153.0,
}
const EYEBROW_LINES := {
	"female_small": 338.0,
	"female_medium": 118.0,
	"female_large": 135.0,
	"male_small": 280.0,
	"male_medium": 136.0,
	"male_large": 124.0,
}
const NOSE_CENTERS := {
	"female_small": 392.0,
	"female_medium": 190.0,
	"female_large": 190.0,
	"male_small": 343.0,
	"male_medium": 198.0,
	"male_large": 186.0,
}
const MOUTH_CENTERS := {
	"female_small": 410.0,
	"female_medium": 225.0,
	"female_large": 211.0,
	"male_small": 374.0,
	"male_medium": 230.0,
	"male_large": 218.0,
}

var last_error := ""
var _catalog_documents: Dictionary = {}
var _profile_documents: Dictionary = {}
var _texture_cache: Dictionary = {}
var _loaded := false


func load_sources() -> bool:
	if _loaded:
		return true
	last_error = ""
	for slot_id in CharacterPartSlotsScript.enabled_slot_ids():
		var definition := _slot_definition(slot_id)
		var catalog_path := String(definition.get("catalog_path", ""))
		var profile_path := String(definition.get("profile_path", ""))
		var catalog_key := String(definition.get("catalog_key", ""))
		if catalog_path.is_empty() or profile_path.is_empty() or catalog_key.is_empty():
			last_error = "角色部件槽位配置不完整：%s" % slot_id
			return false
		if not _catalog_documents.has(catalog_path):
			var catalog = _read_json(catalog_path)
			if catalog is not Dictionary:
				last_error = "无法读取角色部件目录：%s" % catalog_path
				return false
			_catalog_documents[catalog_path] = catalog
		if not _profile_documents.has(profile_path):
			var profiles = _read_json(profile_path)
			if profiles is not Dictionary:
				last_error = "无法读取角色适配参数：%s" % profile_path
				return false
			_profile_documents[profile_path] = profiles
		var document: Dictionary = _catalog_documents[catalog_path]
		if document.get(catalog_key, null) is not Array:
			last_error = "角色部件目录缺少数组：%s / %s" % [catalog_path, catalog_key]
			return false
	var extra_definition := _slot_definition(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	var extra_catalog_path := String(extra_definition.get("catalog_path", ""))
	var extra_profile_path := String(extra_definition.get("profile_path", ""))
	var extra_catalog_key := String(extra_definition.get("catalog_key", "items"))
	var extra_catalog = _read_json(extra_catalog_path)
	var extra_profiles = _read_json(extra_profile_path)
	if extra_catalog is not Dictionary or extra_catalog.get(extra_catalog_key, null) is not Array:
		last_error = "无法读取通用附加图层目录：%s" % extra_catalog_path
		return false
	if extra_profiles is not Dictionary:
		last_error = "无法读取通用附加图层适配参数：%s" % extra_profile_path
		return false
	_catalog_documents[extra_catalog_path] = extra_catalog
	_profile_documents[extra_profile_path] = extra_profiles
	_loaded = true
	return true


func enabled_slot_ids() -> Array[String]:
	return CharacterPartSlotsScript.enabled_slot_ids()


func family_label(family: String) -> String:
	return String(BODY_FAMILY_LABELS.get(family, family))


func default_slot_visible(body_family: String, slot_id: String) -> bool:
	return not (
		body_family.begins_with("male_")
		and MALE_DEFAULT_HIDDEN_SLOTS.has(slot_id)
	)


func items_for_slot(slot_id: String) -> Array:
	if not load_sources():
		return []
	var definition := _slot_definition(slot_id)
	var path := String(definition.get("catalog_path", ""))
	var key := String(definition.get("catalog_key", ""))
	var document: Dictionary = _catalog_documents.get(path, {})
	var items = document.get(key, [])
	return items if items is Array else []


func part(slot_id: String, part_id: String) -> Dictionary:
	for item in items_for_slot(slot_id):
		if item is Dictionary and String(item.get("id", "")) == part_id:
			return item
	return {}


func part_ids(slot_id: String) -> Array[String]:
	var result: Array[String] = []
	for item in items_for_slot(slot_id):
		if item is Dictionary:
			var part_id := String(item.get("id", ""))
			if not part_id.is_empty():
				result.append(part_id)
	return result


func part_display_name(slot_id: String, part_id: String) -> String:
	var definition := part(slot_id, part_id)
	return String(definition.get("display_name", part_id))


func extra_layer_assets() -> Array:
	if not load_sources():
		return []
	var definition := _slot_definition(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	var document: Dictionary = _catalog_documents.get(String(definition.get("catalog_path", "")), {})
	var items = document.get(String(definition.get("catalog_key", "items")), [])
	return items if items is Array else []


func extra_layer_asset(asset_id: String) -> Dictionary:
	for item in extra_layer_assets():
		if item is Dictionary and String(item.get("id", "")) == asset_id:
			return item
	return {}


func extra_layer_asset_ids() -> Array[String]:
	var result: Array[String] = []
	for item in extra_layer_assets():
		if item is Dictionary:
			var asset_id := String(item.get("id", ""))
			if not asset_id.is_empty():
				result.append(asset_id)
	return result


func extra_layer_display_name(asset_id: String) -> String:
	return String(extra_layer_asset(asset_id).get("display_name", asset_id))


func new_extra_layer_instance(
		asset_id: String,
		body_family: String,
		existing: Array = [],
		draw_order_override: int = -1,
		options: Dictionary = {}
	) -> Dictionary:
	var entry := _extra_layer_profile_entry(body_family, asset_id)
	var definition := _slot_definition(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	var item := extra_layer_asset(asset_id)
	var requested_pair_mode := String(options.get("pair_mode", item.get("pair_mode", "single")))
	var defaults := {
		"position": entry.get("position", [512.0, 0.0]),
		"scale": entry.get("scale", [1.0, 1.0]),
		"rotation": float(entry.get("rotation", 0.0)),
		"draw_order": (
			draw_order_override
			if draw_order_override >= 0
			else int(entry.get("draw_order", definition.get("draw_order", 7000)))
		),
		"color": Color.WHITE,
		"pair_mode": "mirror_x" if requested_pair_mode == "mirror_x" else "single",
		"source_side": String(options.get("source_side", item.get("source_side", "screen_left"))),
		"pair_anchor": options.get("pair_anchor", item.get("pair_anchor", [-1.0, -1.0])),
		"pair_spacing": float(options.get(
			"pair_spacing",
			entry.get("pair_spacing", item.get("default_pair_spacing", 100.0))
		)),
	}
	return AppearanceSpecScript.create_extra_layer(asset_id, defaults, existing)


func eye_shape_set_ids() -> Array[String]:
	var common: Array[String] = []
	var is_first_slot := true
	for slot_id in EYE_SHAPE_SLOTS:
		var slot_sets: Array[String] = []
		for item in items_for_slot(slot_id):
			if item is Dictionary:
				var set_id := String(item.get("set_id", item.get("id", "")))
				if not set_id.is_empty() and not slot_sets.has(set_id):
					slot_sets.append(set_id)
		if is_first_slot:
			common = slot_sets
			is_first_slot = false
		else:
			for index in range(common.size() - 1, -1, -1):
				if not slot_sets.has(common[index]):
					common.remove_at(index)
	return common


## Compatibility alias for older gameplay callers. New code should use the
## eye-shape name because pupils are no longer part of this set.
func eye_set_ids() -> Array[String]:
	return eye_shape_set_ids()


func part_id_for_set(slot_id: String, set_id: String) -> String:
	for item in items_for_slot(slot_id):
		if item is Dictionary and String(item.get("set_id", item.get("id", ""))) == set_id:
			return String(item.get("id", ""))
	return ""


func eye_shape_display_name(set_id: String) -> String:
	var part_id := part_id_for_set("eye_white", set_id)
	var label := part_display_name("eye_white", part_id)
	return label.replace(" · 眼白", "")


## Compatibility alias paired with eye_set_ids().
func eye_set_display_name(set_id: String) -> String:
	return eye_shape_display_name(set_id)


func new_default_spec(seed: int = 0) -> CharacterAppearanceSpec:
	var spec := AppearanceSpecScript.new()
	spec.appearance_seed = seed
	spec.body_family = BODY_FAMILIES[1]
	for slot_id in enabled_slot_ids():
		var ids := part_ids(slot_id)
		spec.parts[slot_id] = ids[0] if not ids.is_empty() else ""
	spec.palette = DEFAULT_PALETTE.duplicate(true)
	return spec


func normalize(spec: CharacterAppearanceSpec) -> CharacterAppearanceSpec:
	var result := spec.duplicate_spec() if spec else new_default_spec()
	result.version = AppearanceSpecScript.CURRENT_VERSION
	if not BODY_FAMILIES.has(result.body_family):
		result.body_family = BODY_FAMILIES[1]
	for slot_id in enabled_slot_ids():
		var selected_id := String(result.parts.get(slot_id, ""))
		if part(slot_id, selected_id).is_empty():
			var ids := part_ids(slot_id)
			result.parts[slot_id] = ids[0] if not ids.is_empty() else ""
	# Eye white and frame form one production eye shape. Pupil identity and all
	# three fitting profiles remain independent.
	var compatible_eye_shapes := eye_shape_set_ids()
	if not compatible_eye_shapes.is_empty():
		var white_part := part("eye_white", String(result.parts.get("eye_white", "")))
		var selected_set := String(white_part.get("set_id", white_part.get("id", "")))
		if not compatible_eye_shapes.has(selected_set):
			selected_set = compatible_eye_shapes[0]
		for slot_id in EYE_SHAPE_SLOTS:
			result.parts[slot_id] = part_id_for_set(slot_id, selected_set)
	for color_id in DEFAULT_PALETTE:
		var color_value = result.palette.get(color_id, DEFAULT_PALETTE[color_id])
		result.palette[color_id] = (
			color_value if color_value is Color else Color(String(color_value))
		)
	var normalized_overrides := {}
	for slot_id in result.transform_overrides:
		var slot_name := String(slot_id)
		var entry = result.transform_overrides[slot_id]
		if enabled_slot_ids().has(slot_name) and entry is Dictionary:
			normalized_overrides[slot_name] = entry.duplicate(true)
	result.transform_overrides = normalized_overrides
	result.extra_layers = AppearanceSpecScript.normalize_extra_layers(result.extra_layers)
	return result


func validation_errors(spec: CharacterAppearanceSpec) -> Array[String]:
	var errors: Array[String] = []
	if not spec:
		return ["缺少角色外观数据"]
	if not BODY_FAMILIES.has(spec.body_family):
		errors.append("未知体型：%s" % spec.body_family)
	for slot_id in enabled_slot_ids():
		var part_id := String(spec.parts.get(slot_id, ""))
		if part_id.is_empty() or part(slot_id, part_id).is_empty():
			errors.append("%s 缺少合法部件" % String(CharacterPartSlotsScript.definition(slot_id).get("label", slot_id)))
	var selected_eye_shape_sets: Array[String] = []
	for slot_id in EYE_SHAPE_SLOTS:
		var eye_part := part(slot_id, String(spec.parts.get(slot_id, "")))
		if not eye_part.is_empty():
			selected_eye_shape_sets.append(String(eye_part.get("set_id", eye_part.get("id", ""))))
	if (
		selected_eye_shape_sets.size() == EYE_SHAPE_SLOTS.size()
		and selected_eye_shape_sets[0] != selected_eye_shape_sets[1]
	):
		errors.append("眼白与眼眶不属于同一兼容眼型")
	var seen_instance_ids: Dictionary = {}
	for layer in AppearanceSpecScript.normalize_extra_layers(spec.extra_layers):
		var instance_id := String(layer.get("instance_id", ""))
		if seen_instance_ids.has(instance_id):
			errors.append("通用附加图层实例 ID 重复：%s" % instance_id)
		seen_instance_ids[instance_id] = true
		var asset_id := String(layer.get("asset_id", ""))
		if asset_id.is_empty() or extra_layer_asset(asset_id).is_empty():
			errors.append("通用附加图层缺少合法素材：%s" % asset_id)
	return errors


func resolve_render_data(spec: CharacterAppearanceSpec) -> Dictionary:
	if not load_sources():
		return {}
	var safe_spec := normalize(spec)
	var body_path := "res://assets/character_parts/body/body_%s.png" % safe_spec.body_family
	var states := {}
	for slot_id in enabled_slot_ids():
		var definition := _slot_definition(slot_id)
		var part_id := String(safe_spec.parts.get(slot_id, ""))
		var item := part(slot_id, part_id)
		var entry := _profile_entry(safe_spec.body_family, slot_id, part_id)
		var state := {
			"texture": _part_texture(item),
			"position": _vector2(entry.get("position", [512.0, 0.0]), Vector2(512.0, 0.0)),
			"scale": _vector2(entry.get("scale", [1.0, 1.0]), Vector2.ONE),
			"rotation_degrees": float(entry.get("rotation", 0.0)),
			"anchor": String(definition.get("anchor", "top_center")),
			"draw_order": int(definition.get("draw_order", 0)),
			"color": _slot_color(safe_spec, definition),
			"visible": default_slot_visible(safe_spec.body_family, slot_id),
			"alpha_mask_slot": String(definition.get("alpha_mask_slot", "")),
			"pair_mode": String(item.get("pair_mode", "single")),
			"source_side": String(item.get("source_side", "screen_left")),
			"pair_anchor": _vector2(item.get("pair_anchor", []), Vector2(-1.0, -1.0)),
			"pair_spacing": float(entry.get("pair_spacing", item.get("default_pair_spacing", 0.0))),
		}
		_apply_transform_override(state, safe_spec.transform_overrides.get(slot_id, {}))
		states[slot_id] = state
	var extra_states := {}
	for index in safe_spec.extra_layers.size():
		var layer: Dictionary = safe_spec.extra_layers[index]
		var asset_id := String(layer.get("asset_id", ""))
		var item := extra_layer_asset(asset_id)
		if item.is_empty():
			continue
		var instance_id := String(layer.get("instance_id", "extra_%03d" % (index + 1)))
		extra_states[instance_id] = {
			"texture": _part_texture(item),
			"position": _vector2(layer.get("position", [512.0, 0.0]), Vector2(512.0, 0.0)),
			"scale": _vector2(layer.get("scale", [1.0, 1.0]), Vector2.ONE),
			"rotation_degrees": float(layer.get("rotation", 0.0)),
			"anchor": String(item.get("anchor", "center")),
			"draw_order": int(layer.get("draw_order", 7000)),
			"color": layer.get("color", Color.WHITE),
			"visible": bool(layer.get("visible", true)),
			"alpha_mask_slot": "",
			"pair_mode": String(layer.get("pair_mode", "single")),
			"source_side": String(layer.get("source_side", "screen_left")),
			"pair_anchor": _vector2(layer.get("pair_anchor", [-1.0, -1.0]), Vector2(-1.0, -1.0)),
			"pair_spacing": float(layer.get("pair_spacing", 100.0)),
			"asset_id": asset_id,
			"instance_id": instance_id,
			"stable_order": index,
		}
	return {
		"body_texture": _texture(body_path),
		"skin_color": safe_spec.palette.get("skin", DEFAULT_PALETTE["skin"]),
		"part_states": states,
		"extra_layer_states": extra_states,
		"appearance": safe_spec,
	}


func _extra_layer_profile_entry(family: String, asset_id: String) -> Dictionary:
	var definition := _slot_definition(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	var path := String(definition.get("profile_path", ""))
	var key := String(definition.get("catalog_key", "items"))
	var document: Dictionary = _profile_documents.get(path, {})
	var profiles = document.get("profiles", {})
	if profiles is Dictionary:
		var family_profiles = profiles.get(family, {})
		if family_profiles is Dictionary:
			var items = family_profiles.get(key, {})
			if items is Dictionary and items.get(asset_id, null) is Dictionary:
				return items[asset_id].duplicate(true)
	var item := extra_layer_asset(asset_id)
	var offset := _vector2(item.get("default_offset", [0.0, 0.0]), Vector2.ZERO)
	var scale := _vector2(item.get("default_scale", [1.0, 1.0]), Vector2.ONE)
	var base := _family_anchor(family, String(definition.get("family_anchor", "head_top")))
	return {
		"position": [base.x + offset.x, base.y + offset.y],
		"scale": [scale.x, scale.y],
		"rotation": 0.0,
		"draw_order": int(definition.get("draw_order", 7000)),
	}


func _profile_entry(family: String, slot_id: String, part_id: String) -> Dictionary:
	var definition := _slot_definition(slot_id)
	var path := String(definition.get("profile_path", ""))
	var key := String(definition.get("catalog_key", ""))
	var document: Dictionary = _profile_documents.get(path, {})
	var profiles = document.get("profiles", {})
	if profiles is Dictionary:
		var family_profiles = profiles.get(family, {})
		if family_profiles is Dictionary:
			var slot_profiles = family_profiles.get(key, {})
			if slot_profiles is Dictionary:
				var entry = slot_profiles.get(part_id, {})
				if entry is Dictionary:
					return entry.duplicate(true)
	return _default_profile(family, slot_id, part_id)


func _default_profile(family: String, slot_id: String, part_id: String) -> Dictionary:
	var definition := _slot_definition(slot_id)
	var item := part(slot_id, part_id)
	var offset := _vector2(item.get("default_offset", definition.get("default_offset", [0.0, 0.0])), Vector2.ZERO)
	var scale := _vector2(item.get("default_scale", definition.get("default_scale", [1.0, 1.0])), Vector2.ONE)
	var anchor := _family_anchor(family, String(definition.get("family_anchor", "head_top")))
	var result := {
		"position": [anchor.x + offset.x, anchor.y + offset.y],
		"scale": [scale.x, scale.y],
		"rotation": 0.0,
	}
	if String(item.get("pair_mode", "single")) == "mirror_x":
		result["pair_spacing"] = float(item.get("default_pair_spacing", 0.0))
	return result


func _family_anchor(family: String, anchor_group: String) -> Vector2:
	match anchor_group:
		"body_top": return Vector2(512.0, 0.0)
		"eye_line": return Vector2(512.0, float(EYE_LINES.get(family, HEAD_TOPS.get(family, 0.0))))
		"eyebrow_line": return Vector2(512.0, float(EYEBROW_LINES.get(family, HEAD_TOPS.get(family, 0.0))))
		"nose_center": return Vector2(512.0, float(NOSE_CENTERS.get(family, HEAD_TOPS.get(family, 0.0))))
		"mouth_center": return Vector2(512.0, float(MOUTH_CENTERS.get(family, HEAD_TOPS.get(family, 0.0))))
		_: return Vector2(512.0, float(HEAD_TOPS.get(family, 0.0)))


func _apply_transform_override(state: Dictionary, override_value) -> void:
	if override_value is not Dictionary:
		return
	var override: Dictionary = override_value
	if override.has("position"):
		state["position"] = _vector2(override["position"], state["position"])
	if override.has("scale"):
		state["scale"] = _vector2(override["scale"], state["scale"])
	if override.has("rotation"):
		state["rotation_degrees"] = float(override["rotation"])
	if override.has("pair_spacing"):
		state["pair_spacing"] = float(override["pair_spacing"])


func _slot_color(spec: CharacterAppearanceSpec, definition: Dictionary) -> Color:
	var tint_group := String(definition.get("tint_group", "none"))
	var value = spec.palette.get(tint_group, Color.WHITE)
	var color: Color = value if value is Color else Color(String(value))
	var shade := float(definition.get("shade", 0.0))
	return color.darkened(shade) if shade > 0.0 else color


func _part_texture(item: Dictionary) -> Texture2D:
	var path := String(item.get("canonical", ""))
	if path.is_empty():
		return null
	if not path.begins_with("res://") and not path.begins_with(CharacterPartExternalStorageScript.EXTERNAL_ASSETS_PREFIX) and not path.is_absolute_path():
		path = "res://" + path
	return _texture(path)


func _texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path]
	if path.begins_with("res://"):
		var imported := load(path) as Texture2D
		if imported:
			_texture_cache[path] = imported
			return imported
	var image := Image.load_from_file(CharacterPartExternalStorageScript.resolve_asset_path(path))
	if not image.is_empty():
		var runtime_texture := ImageTexture.create_from_image(image)
		_texture_cache[path] = runtime_texture
		return runtime_texture
	return null


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _slot_definition(slot_id: String) -> Dictionary:
	return CharacterPartExternalStorageScript.readable_definition(CharacterPartSlotsScript.definition(slot_id))


func _vector2(value, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback
