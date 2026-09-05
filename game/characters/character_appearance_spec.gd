extends Resource
class_name CharacterAppearanceSpec

## Serializable, renderer-independent description of one character appearance.
## Part IDs are stable catalog IDs. Runtime textures and fitting profiles never
## belong in this resource.

const CURRENT_VERSION := 3

@export var version: int = CURRENT_VERSION
@export var appearance_seed: int = 0
@export var body_family: String = "female_medium"
@export var parts: Dictionary = {}
@export var palette: Dictionary = {}

## Reserved production interface for per-character fitting variations.
## The current generator intentionally leaves this empty until every family and
## part has been calibrated. Supported keys already match fitting profile keys:
## position, scale, rotation and pair_spacing.
@export var transform_overrides: Dictionary = {}

## Repeated, semantically neutral image layers. Transforms and draw order are
## absolute portrait-space values so an instance remains independent from the
## base part it happens to be near in the render stack.
@export var extra_layers: Array[Dictionary] = []


func duplicate_spec() -> CharacterAppearanceSpec:
	var copy := CharacterAppearanceSpec.new()
	copy.version = version
	copy.appearance_seed = appearance_seed
	copy.body_family = body_family
	copy.parts = parts.duplicate(true)
	copy.palette = palette.duplicate(true)
	copy.transform_overrides = transform_overrides.duplicate(true)
	copy.extra_layers = normalize_extra_layers(extra_layers)
	return copy


func to_dictionary() -> Dictionary:
	var serialized_palette := {}
	for color_id in palette:
		var value = palette[color_id]
		serialized_palette[String(color_id)] = (
			(value as Color).to_html(true) if value is Color else String(value)
		)
	var serialized_extra_layers: Array[Dictionary] = []
	for layer in normalize_extra_layers(extra_layers):
		var stored := layer.duplicate(true)
		var tint = stored.get("color", Color.WHITE)
		stored["color"] = (tint as Color).to_html(true) if tint is Color else String(tint)
		serialized_extra_layers.append(stored)
	return {
		"version": version,
		"appearance_seed": appearance_seed,
		"body_family": body_family,
		"parts": parts.duplicate(true),
		"palette": serialized_palette,
		"transform_overrides": transform_overrides.duplicate(true),
		"extra_layers": serialized_extra_layers,
	}


static func from_dictionary(data: Dictionary) -> CharacterAppearanceSpec:
	var result := CharacterAppearanceSpec.new()
	result.version = int(data.get("version", CURRENT_VERSION))
	result.appearance_seed = int(data.get("appearance_seed", 0))
	result.body_family = String(data.get("body_family", "female_medium"))
	var stored_parts = data.get("parts", {})
	result.parts = stored_parts.duplicate(true) if stored_parts is Dictionary else {}
	var stored_palette = data.get("palette", {})
	if stored_palette is Dictionary:
		for color_id in stored_palette:
			var value = stored_palette[color_id]
			result.palette[String(color_id)] = value if value is Color else Color(String(value))
	var stored_overrides = data.get("transform_overrides", {})
	result.transform_overrides = (
		stored_overrides.duplicate(true) if stored_overrides is Dictionary else {}
	)
	result.extra_layers = normalize_extra_layers(data.get("extra_layers", []))
	return result


static func normalize_extra_layers(value) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is not Array:
		return result
	var used_ids: Dictionary = {}
	for index in value.size():
		var raw = value[index]
		if raw is not Dictionary:
			continue
		var layer: Dictionary = raw
		var instance_id := String(layer.get("instance_id", "")).strip_edges()
		if instance_id.is_empty() or used_ids.has(instance_id):
			instance_id = _next_instance_id(used_ids, index + 1)
		used_ids[instance_id] = true
		var tint = layer.get("color", Color.WHITE)
		var pair_mode := String(layer.get("pair_mode", "single"))
		if pair_mode != "mirror_x":
			pair_mode = "single"
		var source_side := String(layer.get("source_side", "screen_left"))
		if source_side not in ["screen_left", "screen_right"]:
			source_side = "screen_left"
		result.append({
			"instance_id": instance_id,
			"asset_id": String(layer.get("asset_id", "")).strip_edges(),
			"visible": bool(layer.get("visible", true)),
			"position": _vector2_array(layer.get("position", [512.0, 0.0]), [512.0, 0.0]),
			"scale": _vector2_array(layer.get("scale", [1.0, 1.0]), [1.0, 1.0]),
			"rotation": float(layer.get("rotation", 0.0)),
			"draw_order": int(layer.get("draw_order", 7000)),
			"color": tint if tint is Color else Color(String(tint)),
			"pair_mode": pair_mode,
			"source_side": source_side,
			"pair_anchor": _vector2_array(layer.get("pair_anchor", [-1.0, -1.0]), [-1.0, -1.0]),
			"pair_spacing": maxf(0.0, float(layer.get("pair_spacing", 100.0))),
		})
	return result


static func create_extra_layer(asset_id: String, defaults: Dictionary = {}, existing: Array = []) -> Dictionary:
	var used_ids: Dictionary = {}
	for raw in existing:
		if raw is Dictionary:
			used_ids[String(raw.get("instance_id", ""))] = true
	var result := {
		"instance_id": _next_instance_id(used_ids, existing.size() + 1),
		"asset_id": asset_id.strip_edges(),
		"visible": true,
		"position": defaults.get("position", [512.0, 0.0]),
		"scale": defaults.get("scale", [1.0, 1.0]),
		"rotation": float(defaults.get("rotation", 0.0)),
		"draw_order": int(defaults.get("draw_order", 7000)),
		"color": defaults.get("color", Color.WHITE),
		"pair_mode": defaults.get("pair_mode", "single"),
		"source_side": defaults.get("source_side", "screen_left"),
		"pair_anchor": defaults.get("pair_anchor", [-1.0, -1.0]),
		"pair_spacing": float(defaults.get("pair_spacing", 100.0)),
	}
	return normalize_extra_layers([result])[0]


static func _next_instance_id(used_ids: Dictionary, start: int) -> String:
	var number := maxi(start, 1)
	var candidate := "extra_%03d" % number
	while used_ids.has(candidate):
		number += 1
		candidate = "extra_%03d" % number
	return candidate


static func _vector2_array(value, fallback: Array) -> Array:
	if value is Vector2:
		return [float(value.x), float(value.y)]
	if value is Array and value.size() >= 2:
		return [float(value[0]), float(value[1])]
	return fallback.duplicate()
