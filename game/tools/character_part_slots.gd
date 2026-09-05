extends RefCounted
class_name CharacterPartSlots

## Central extension point for the character-parts workbench.
##
## A slot becomes available in the UI when `enabled` is true and its catalog
## and profile documents exist. Keeping storage paths and rendering metadata
## here prevents the controller from growing one hard-coded branch per part.

const SLOT_ORDER := [
	"hair_back",
	"outfit",
	"eye_white",
	"eye_pupil",
	"eye_frame",
	"eye_brow",
	"nose",
	"mouth",
	"hair_front",
	"accessory",
]

## Generic repeated layers are deliberately outside SLOT_ORDER: unlike a body
## part slot, one appearance may contain any number of instances of the same
## asset. The workbench still uses this definition to import and calibrate the
## asset defaults shared by all instances.
const EXTRA_LAYER_ID := "extra_layers"

const DEFINITIONS := {
	"hair_back": {
		"label": "后发",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/hair/catalog.json",
		"profile_path": "res://assets/character_parts/hair/fit_profiles.json",
		"catalog_key": "back",
		"canonical_root": "res://assets/character_parts/hair/canonical/back",
		"filename_prefix": "hair_back",
		"anchor": "top_center",
		"family_anchor": "head_top",
		"default_offset": [0.0, -4.0],
		"default_scale": [1.3, 1.3],
		"draw_order": 1000,
		"tint_group": "hair",
		"shade": 0.12,
		"import_enabled": true,
		"import_processor": "tint_mask",
		"import_target_width": 205.0,
		"scale_hint": "back",
	},
	"outfit": {
		"label": "衣服",
		"enabled": false,
		"catalog_path": "res://assets/character_parts/outfit/catalog.json",
		"profile_path": "res://assets/character_parts/outfit/fit_profiles.json",
		"catalog_key": "items",
		"canonical_root": "res://assets/character_parts/outfit/canonical",
		"filename_prefix": "outfit",
		"anchor": "top_center",
		"family_anchor": "body_top",
		"default_offset": [0.0, 0.0],
		"default_scale": [1.0, 1.0],
		"draw_order": 3000,
		"tint_group": "none",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "preserve_rgba",
	},
	"eye_white": {
		"label": "眼白",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/eyes/catalog.json",
		"profile_path": "res://assets/character_parts/eyes/fit_profiles.json",
		"catalog_key": "sclera",
		"canonical_root": "res://assets/character_parts/eyes/canonical/sclera",
		"filename_prefix": "eyes_sclera",
		"anchor": "center",
		"family_anchor": "eye_line",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.26, 0.26],
		"draw_order": 4500,
		"tint_group": "eye_white",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "aligned_layer_set",
		"import_target_width": 65.0,
		"pair_spacing_factor": 1.144,
	},
	"eye_pupil": {
		"label": "瞳孔",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/eyes/catalog.json",
		"profile_path": "res://assets/character_parts/eyes/fit_profiles.json",
		"catalog_key": "pupil",
		"canonical_root": "res://assets/character_parts/eyes/canonical/pupil",
		"filename_prefix": "eyes_pupil",
		"anchor": "center",
		"family_anchor": "eye_line",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.26, 0.26],
		"draw_order": 5000,
		"tint_group": "eye_color",
		"shade": 0.0,
		"alpha_mask_slot": "eye_white",
		"import_enabled": true,
		"import_processor": "aligned_layer_set",
		"import_target_width": 65.0,
		"pair_spacing_factor": 1.144,
	},
	"eye_frame": {
		"label": "眼眶",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/eyes/catalog.json",
		"profile_path": "res://assets/character_parts/eyes/fit_profiles.json",
		"catalog_key": "frame",
		"canonical_root": "res://assets/character_parts/eyes/canonical/frame",
		"filename_prefix": "eyes_frame",
		"anchor": "center",
		"family_anchor": "eye_line",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.26, 0.26],
		"draw_order": 5500,
		"tint_group": "eye_line",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "aligned_layer_set",
		"import_target_width": 65.0,
		"pair_spacing_factor": 1.144,
	},
	"eye_brow": {
		"label": "眉毛",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/eyes/catalog.json",
		"profile_path": "res://assets/character_parts/eyes/fit_profiles.json",
		"catalog_key": "brow",
		"canonical_root": "res://assets/character_parts/eyes/canonical/brow",
		"filename_prefix": "eyebrow",
		"anchor": "center",
		"family_anchor": "eyebrow_line",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.25, 0.25],
		"draw_order": 5600,
		"tint_group": "hair",
		"shade": 0.12,
		"import_enabled": true,
		"import_processor": "tint_mask",
		"import_pair_mode": "mirror_x",
		"import_target_width": 45.0,
		"pair_spacing_factor": 1.65,
		"transform_group": "eyebrows",
	},
	"nose": {
		"label": "鼻子",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/nose/catalog.json",
		"profile_path": "res://assets/character_parts/nose/fit_profiles.json",
		"catalog_key": "items",
		"canonical_root": "res://assets/character_parts/nose/canonical",
		"filename_prefix": "nose",
		"anchor": "center",
		"family_anchor": "nose_center",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.22, 0.22],
		"draw_order": 5700,
		"tint_group": "nose_line",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "tint_mask",
		"import_target_width": 14.0,
	},
	"mouth": {
		"label": "嘴",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/mouth/catalog.json",
		"profile_path": "res://assets/character_parts/mouth/fit_profiles.json",
		"catalog_key": "items",
		"canonical_root": "res://assets/character_parts/mouth/canonical",
		"filename_prefix": "mouth",
		"anchor": "center",
		"family_anchor": "mouth_center",
		"default_offset": [0.0, 0.0],
		"default_scale": [0.2, 0.2],
		"draw_order": 6000,
		"tint_group": "mouth_line",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "tint_mask",
		"import_target_width": 42.0,
	},
	"hair_front": {
		"label": "前发",
		"enabled": true,
		"catalog_path": "res://assets/character_parts/hair/catalog.json",
		"profile_path": "res://assets/character_parts/hair/fit_profiles.json",
		"catalog_key": "front",
		"canonical_root": "res://assets/character_parts/hair/canonical/front",
		"filename_prefix": "hair_front",
		"anchor": "top_center",
		"family_anchor": "head_top",
		"default_offset": [0.0, -6.0],
		"default_scale": [1.3, 1.3],
		"draw_order": 8000,
		"tint_group": "hair",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "tint_mask",
		"import_target_width": 190.0,
		"scale_hint": "front",
	},
	"accessory": {
		"label": "配饰",
		"enabled": false,
		"catalog_path": "res://assets/character_parts/accessory/catalog.json",
		"profile_path": "res://assets/character_parts/accessory/fit_profiles.json",
		"catalog_key": "items",
		"canonical_root": "res://assets/character_parts/accessory/canonical",
		"filename_prefix": "accessory",
		"anchor": "center",
		"family_anchor": "head_center",
		"default_offset": [0.0, 0.0],
		"default_scale": [1.0, 1.0],
		"draw_order": 9000,
		"tint_group": "none",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "preserve_rgba",
	},
	"extra_layers": {
		"label": "通用附加图层",
		"enabled": true,
		"repeated": true,
		"catalog_path": "res://assets/character_parts/extra_layers/catalog.json",
		"profile_path": "res://assets/character_parts/extra_layers/fit_profiles.json",
		"catalog_key": "items",
		"canonical_root": "res://assets/character_parts/extra_layers/canonical",
		"filename_prefix": "extra_layer",
		"anchor": "center",
		"family_anchor": "head_top",
		"default_offset": [0.0, 0.0],
		"default_scale": [1.0, 1.0],
		"draw_order": 7000,
		"tint_group": "none",
		"shade": 0.0,
		"import_enabled": true,
		"import_processor": "preserve_rgba",
	},
}


static func all_slot_ids() -> Array[String]:
	var result: Array[String] = []
	for slot_id in SLOT_ORDER:
		result.append(slot_id)
	return result


static func enabled_slot_ids() -> Array[String]:
	var result: Array[String] = []
	for slot_id in SLOT_ORDER:
		if is_enabled(slot_id):
			result.append(slot_id)
	return result


static func definition(slot_id: String) -> Dictionary:
	var value = DEFINITIONS.get(slot_id, {})
	return value if value is Dictionary else {}


static func is_enabled(slot_id: String) -> bool:
	return bool(definition(slot_id).get("enabled", false))


static func extra_layer_definition() -> Dictionary:
	return definition(EXTRA_LAYER_ID)
