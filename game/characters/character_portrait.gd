extends Control
class_name CharacterPortrait

const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterPartAlphaMaskScript = preload("res://game/tools/character_part_alpha_mask.gd")

## Read-only production portrait presenter. Callers provide a profile or an
## AppearanceSpec; they never address individual textures or render layers.

const PORTRAIT_SIZE := Vector2(1024.0, 1536.0)
const UPPER_VIEW := Rect2(192.0, 0.0, 640.0, 900.0)
const FULL_VIEW := Rect2(Vector2.ZERO, PORTRAIT_SIZE)
const BODY_DRAW_ORDER := 2000

@export var full_body_view := false:
	set(value):
		full_body_view = value
		queue_redraw()
@export var background_color := Color("101a20"):
	set(value):
		background_color = value
		queue_redraw()

var catalog: CharacterAppearanceCatalog
var appearance: CharacterAppearanceSpec
var body_texture: Texture2D
var part_states: Dictionary = {}
var extra_layer_states: Dictionary = {}
var skin_color := Color("d39c7c")

var _view_scale := 1.0
var _view_origin := Vector2.ZERO
var _mask_cache: Dictionary = {}
var _mirror_texture_cache: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if not catalog:
		catalog = AppearanceCatalogScript.new()
	queue_redraw()


func show_profile(profile: CharacterProfile) -> void:
	if not profile:
		clear()
		return
	show_appearance(profile.appearance)


func show_character(character) -> void:
	if character is CharacterProfile:
		show_profile(character)
	elif character is CharacterAppearanceSpec:
		show_appearance(character)
	else:
		clear()


func show_appearance(spec: CharacterAppearanceSpec) -> void:
	if not spec:
		clear()
		return
	if not catalog:
		catalog = AppearanceCatalogScript.new()
	appearance = catalog.normalize(spec)
	var render_data := catalog.resolve_render_data(appearance)
	body_texture = render_data.get("body_texture") as Texture2D
	part_states = render_data.get("part_states", {})
	extra_layer_states = render_data.get("extra_layer_states", {})
	skin_color = render_data.get("skin_color", Color("d39c7c"))
	_mask_cache.clear()
	queue_redraw()


func clear() -> void:
	appearance = null
	body_texture = null
	part_states.clear()
	extra_layer_states.clear()
	_mask_cache.clear()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background_color)
	if not body_texture and part_states.is_empty() and extra_layer_states.is_empty():
		return
	var view_rect := FULL_VIEW if full_body_view else UPPER_VIEW
	_view_scale = minf(size.x / view_rect.size.x, size.y / view_rect.size.y)
	var displayed_size := view_rect.size * _view_scale
	_view_origin = (size - displayed_size) * 0.5 - view_rect.position * _view_scale
	var canvas_rect := Rect2(_portrait_to_screen(Vector2.ZERO), PORTRAIT_SIZE * _view_scale)
	var body_drawn := false
	for layer_id in _ordered_layers():
		var state: Dictionary = _layer_state(layer_id)
		if not body_drawn and int(state.get("draw_order", 0)) >= BODY_DRAW_ORDER:
			_draw_body(canvas_rect)
			body_drawn = true
		_draw_part(layer_id, state)
	if not body_drawn:
		_draw_body(canvas_rect)


func _ordered_layers() -> Array[String]:
	var result: Array[String] = []
	for slot_id in part_states:
		result.append("base:%s" % String(slot_id))
	for instance_id in extra_layer_states:
		result.append("extra:%s" % String(instance_id))
	result.sort_custom(func(left: String, right: String) -> bool:
		var left_order := int(_layer_state(left).get("draw_order", 0))
		var right_order := int(_layer_state(right).get("draw_order", 0))
		return left_order < right_order if left_order != right_order else left < right
	)
	return result


## Compatibility helper retained for tests and callers that inspect only base
## slots. Rendering itself uses _ordered_layers().
func _ordered_slots() -> Array[String]:
	var result: Array[String] = []
	for layer_id in _ordered_layers():
		if layer_id.begins_with("base:"):
			result.append(layer_id.trim_prefix("base:"))
	return result


func _layer_state(layer_id: String) -> Dictionary:
	if layer_id.begins_with("extra:"):
		var extra = extra_layer_states.get(layer_id.trim_prefix("extra:"), {})
		return extra if extra is Dictionary else {}
	var base_id := layer_id.trim_prefix("base:")
	var base = part_states.get(base_id, {})
	return base if base is Dictionary else {}


func _draw_body(canvas_rect: Rect2) -> void:
	if body_texture:
		draw_texture_rect(body_texture, canvas_rect, false, skin_color)


func _draw_part(slot_id: String, state: Dictionary) -> void:
	if not bool(state.get("visible", true)):
		return
	var texture := state.get("texture") as Texture2D
	if not texture:
		return
	var color: Color = state.get("color", Color.WHITE)
	var mask_slot_id := String(state.get("alpha_mask_slot", ""))
	if not mask_slot_id.is_empty():
		_draw_alpha_masked_part(slot_id, state, color, mask_slot_id)
		return
	for instance in _part_instances(state):
		var instance_texture := instance.get("texture") as Texture2D
		if instance_texture:
			_draw_instance_texture(
				instance_texture,
				instance["rect"],
				instance["pivot"],
				float(instance.get("rotation", 0.0)),
				color
			)


func _draw_alpha_masked_part(
		slot_id: String,
		state: Dictionary,
		color: Color,
		mask_slot_id: String
	) -> void:
	var mask_state = part_states.get(mask_slot_id, {})
	if mask_state is not Dictionary:
		return
	var clip_rect := Rect2(Vector2.ZERO, size)
	var mask_instances := _part_instances(mask_state)
	for source_instance in _part_instances(state):
		var side := String(source_instance.get("side", "single"))
		var mask_instance := _instance_for_side(mask_instances, side)
		if mask_instance.is_empty():
			continue
		var source_texture := source_instance.get("texture") as Texture2D
		var mask_texture := mask_instance.get("texture") as Texture2D
		if not source_texture or not mask_texture:
			continue
		var source_rect: Rect2 = source_instance["rect"]
		var mask_rect: Rect2 = mask_instance["rect"]
		var key := CharacterPartAlphaMaskScript.cache_key(
			source_texture,
			source_rect,
			mask_texture,
			mask_rect,
			clip_rect
		) + "|%.6f|%.6f" % [
			float(source_instance.get("rotation", 0.0)),
			float(mask_instance.get("rotation", 0.0)),
		]
		var cache_id := "%s:%s" % [slot_id, side]
		var cached = _mask_cache.get(cache_id, {})
		if cached is not Dictionary or String(cached.get("key", "")) != key:
			var result := CharacterPartAlphaMaskScript.build_intersection(
				source_texture,
				source_rect,
				mask_texture,
				mask_rect,
				clip_rect
			)
			if result.is_empty():
				_mask_cache.erase(cache_id)
				continue
			cached = {
				"key": key,
				"texture": ImageTexture.create_from_image(result["image"]),
				"draw_rect": result["draw_rect"],
			}
			_mask_cache[cache_id] = cached
		var masked_texture := cached.get("texture") as Texture2D
		if masked_texture:
			_draw_instance_texture(
				masked_texture,
				cached["draw_rect"],
				source_instance["pivot"],
				float(source_instance.get("rotation", 0.0)),
				color
			)


func _draw_instance_texture(
		texture: Texture2D,
		rect: Rect2,
		pivot: Vector2,
		rotation_radians: float,
		color: Color
	) -> void:
	if is_zero_approx(rotation_radians):
		draw_texture_rect(texture, rect, false, color)
		return
	draw_set_transform(pivot, rotation_radians, Vector2.ONE)
	draw_texture_rect(texture, Rect2(rect.position - pivot, rect.size), false, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _part_instances(state: Dictionary) -> Array[Dictionary]:
	var texture := state.get("texture") as Texture2D
	if not texture:
		return []
	var position: Vector2 = state.get("position", Vector2.ZERO)
	var base_rotation := deg_to_rad(float(state.get("rotation_degrees", 0.0)))
	if String(state.get("pair_mode", "single")) != "mirror_x":
		var rect := _single_part_screen_rect(state)
		var pivot := _portrait_to_screen(position)
		return [{
			"side": "single",
			"texture": texture,
			"rect": rect,
			"pivot": pivot,
			"rotation": base_rotation,
		}]
	var layer_scale: Vector2 = state.get("scale", Vector2.ONE)
	var pair_spacing := float(state.get("pair_spacing", 0.0))
	var pair_anchor: Vector2 = state.get("pair_anchor", texture.get_size() * 0.5)
	if pair_anchor.x < 0.0 or pair_anchor.y < 0.0:
		pair_anchor = texture.get_size() * 0.5
	var source_side := String(state.get("source_side", "screen_left"))
	var result: Array[Dictionary] = []
	for side in ["screen_left", "screen_right"]:
		var side_name := String(side)
		var side_sign := -1.0 if side_name == "screen_left" else 1.0
		var center := position + Vector2(side_sign * pair_spacing * 0.5, 0.0)
		var mirrored := side_name != source_side
		var instance_texture: Texture2D = _mirrored_texture(texture) if mirrored else texture
		var instance_anchor := pair_anchor
		if mirrored:
			instance_anchor.x = texture.get_width() - pair_anchor.x
		var rect := _anchored_screen_rect(instance_texture, center, layer_scale, instance_anchor)
		result.append({
			"side": side_name,
			"texture": instance_texture,
			"rect": rect,
			"pivot": _portrait_to_screen(center),
			"rotation": -base_rotation if mirrored else base_rotation,
		})
	return result


func _single_part_screen_rect(state: Dictionary) -> Rect2:
	var texture := state.get("texture") as Texture2D
	if not texture:
		return Rect2()
	var position: Vector2 = state.get("position", Vector2.ZERO)
	var layer_scale: Vector2 = state.get("scale", Vector2.ONE)
	var portrait_size := texture.get_size() * layer_scale
	var top_left := position
	match String(state.get("anchor", "top_center")):
		"center": top_left -= portrait_size * 0.5
		"top_left": pass
		_: top_left -= Vector2(portrait_size.x * 0.5, 0.0)
	return Rect2(_portrait_to_screen(top_left), portrait_size * _view_scale)


func _anchored_screen_rect(
		texture: Texture2D,
		center: Vector2,
		layer_scale: Vector2,
		anchor: Vector2
	) -> Rect2:
	var portrait_size := texture.get_size() * layer_scale
	var top_left := center - anchor * layer_scale
	return Rect2(_portrait_to_screen(top_left), portrait_size * _view_scale)


func _instance_for_side(instances: Array[Dictionary], side: String) -> Dictionary:
	for instance in instances:
		if String(instance.get("side", "single")) == side:
			return instance
	if instances.size() == 1:
		return instances[0]
	return {}


func _mirrored_texture(texture: Texture2D) -> Texture2D:
	var cache_id := texture.get_instance_id()
	if _mirror_texture_cache.has(cache_id):
		return _mirror_texture_cache[cache_id]
	var image := texture.get_image()
	if image.is_empty():
		return texture
	if image.is_compressed() and image.decompress() != OK:
		return texture
	image.flip_x()
	var mirrored := ImageTexture.create_from_image(image)
	_mirror_texture_cache[cache_id] = mirrored
	return mirrored


func _portrait_to_screen(point: Vector2) -> Vector2:
	return _view_origin + point * _view_scale
