extends Control
class_name CharacterPartFitPreview

const CharacterPartAlphaMaskScript = preload("res://game/tools/character_part_alpha_mask.gd")

signal move_requested(delta_portrait: Vector2)
signal uniform_scale_requested(factor: float)

const PORTRAIT_SIZE := Vector2(1024.0, 1536.0)
const UPPER_VIEW := Rect2(192.0, 0.0, 640.0, 900.0)
const FULL_VIEW := Rect2(Vector2.ZERO, PORTRAIT_SIZE)
const BODY_DRAW_ORDER := 2000

var body_texture: Texture2D
var part_states: Dictionary = {}
var edit_slot_id := "hair_front"
var full_body_view := false
var show_guides := true
var skin_color := Color("d39c7c")

var _view_scale := 1.0
var _view_origin := Vector2.ZERO
var _selected_screen_rect := Rect2()
var _selected_anchor := Vector2.ZERO
var _dragging := false
var _mask_cache: Dictionary = {}
var _mirror_texture_cache: Dictionary = {}


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_MOVE


func set_content(body: Texture2D, parts: Dictionary) -> void:
	body_texture = body
	part_states = parts
	queue_redraw()


func refresh_visuals() -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a1217"))
	var view_rect := FULL_VIEW if full_body_view else UPPER_VIEW
	_view_scale = minf(size.x / view_rect.size.x, size.y / view_rect.size.y)
	var displayed_size := view_rect.size * _view_scale
	_view_origin = (size - displayed_size) * 0.5 - view_rect.position * _view_scale

	var canvas_rect := Rect2(_portrait_to_screen(Vector2.ZERO), PORTRAIT_SIZE * _view_scale)
	draw_rect(canvas_rect, Color("111e24"))
	_draw_grid(view_rect)

	var ordered_slots := _ordered_slots()
	var body_drawn := false
	for slot_id in ordered_slots:
		var state: Dictionary = part_states[slot_id]
		if not body_drawn and int(state.get("draw_order", 0)) >= BODY_DRAW_ORDER:
			_draw_body(canvas_rect)
			body_drawn = true
		_draw_part(slot_id, state)
	if not body_drawn:
		_draw_body(canvas_rect)

	var selected := _selected_state()
	_selected_screen_rect = _part_screen_rect(selected)
	_selected_anchor = _portrait_to_screen(_state_position(selected))
	if show_guides and bool(selected.get("visible", false)) and _selected_screen_rect.size.length_squared() > 0.0:
		_draw_selection_guides()

	var border_rect := Rect2(Vector2.ONE * 2.0, size - Vector2.ONE * 4.0)
	draw_rect(border_rect, Color("7f949d"), false, 1.0)


func _ordered_slots() -> Array[String]:
	var result: Array[String] = []
	for slot_id in part_states:
		result.append(String(slot_id))
	result.sort_custom(func(left: String, right: String) -> bool:
		var left_order := int(part_states[left].get("draw_order", 0))
		var right_order := int(part_states[right].get("draw_order", 0))
		return left_order < right_order if left_order != right_order else left < right
	)
	return result


func _draw_body(canvas_rect: Rect2) -> void:
	if body_texture:
		draw_texture_rect(body_texture, canvas_rect, false, skin_color)


func _draw_part(slot_id: String, state: Dictionary) -> void:
	if not bool(state.get("visible", false)):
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


func _selected_state() -> Dictionary:
	var state = part_states.get(edit_slot_id, {})
	return state if state is Dictionary else {}


func _state_position(state: Dictionary) -> Vector2:
	return state.get("position", Vector2.ZERO)


func _part_screen_rect(state: Dictionary) -> Rect2:
	var instances := _part_instances(state)
	if instances.is_empty():
		return Rect2()
	var result: Rect2 = instances[0].get("bounds", instances[0]["rect"])
	for index in range(1, instances.size()):
		result = result.merge(instances[index].get("bounds", instances[index]["rect"]))
	return result


func _part_instances(state: Dictionary) -> Array[Dictionary]:
	var texture := state.get("texture") as Texture2D
	if not texture:
		return []
	var position: Vector2 = state.get("position", Vector2.ZERO)
	var base_rotation := deg_to_rad(float(state.get("rotation_degrees", 0.0)))
	if String(state.get("pair_mode", "single")) != "mirror_x":
		var single_rect := _single_part_screen_rect(state)
		var single_pivot := _portrait_to_screen(position)
		return [{
			"side": "single",
			"texture": texture,
			"rect": single_rect,
			"pivot": single_pivot,
			"rotation": base_rotation,
			"bounds": _rotated_bounding_rect(single_rect, single_pivot, base_rotation),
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
		var instance_center := position + Vector2(side_sign * pair_spacing * 0.5, 0.0)
		var mirrored: bool = side_name != source_side
		var instance_texture: Texture2D = _mirrored_texture(texture) if mirrored else texture
		var instance_anchor := pair_anchor
		if mirrored:
			instance_anchor.x = texture.get_width() - pair_anchor.x
		var instance_rect := _anchored_screen_rect(instance_texture, instance_center, layer_scale, instance_anchor)
		var instance_pivot := _portrait_to_screen(instance_center)
		var instance_rotation := -base_rotation if mirrored else base_rotation
		result.append({
			"side": side_name,
			"texture": instance_texture,
			"rect": instance_rect,
			"pivot": instance_pivot,
			"rotation": instance_rotation,
			"bounds": _rotated_bounding_rect(instance_rect, instance_pivot, instance_rotation),
		})
	return result


func _rotated_bounding_rect(rect: Rect2, pivot: Vector2, rotation_radians: float) -> Rect2:
	if is_zero_approx(rotation_radians):
		return rect
	var corners := [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	var first: Vector2 = pivot + (corners[0] - pivot).rotated(rotation_radians)
	var minimum := first
	var maximum := first
	for index in range(1, corners.size()):
		var rotated: Vector2 = pivot + (corners[index] - pivot).rotated(rotation_radians)
		minimum = minimum.min(rotated)
		maximum = maximum.max(rotated)
	return Rect2(minimum, maximum - minimum)


func _single_part_screen_rect(state: Dictionary) -> Rect2:
	var texture := state.get("texture") as Texture2D
	if not texture:
		return Rect2()
	var position: Vector2 = state.get("position", Vector2.ZERO)
	var layer_scale: Vector2 = state.get("scale", Vector2.ONE)
	var portrait_size := texture.get_size() * layer_scale
	var portrait_top_left := position
	match String(state.get("anchor", "top_center")):
		"center":
			portrait_top_left -= portrait_size * 0.5
		"top_left":
			pass
		_:
			portrait_top_left -= Vector2(portrait_size.x * 0.5, 0.0)
	return Rect2(_portrait_to_screen(portrait_top_left), portrait_size * _view_scale)


func _anchored_screen_rect(
		texture: Texture2D,
		center: Vector2,
		layer_scale: Vector2,
		anchor: Vector2
	) -> Rect2:
	var portrait_size := texture.get_size() * layer_scale
	var portrait_top_left := center - anchor * layer_scale
	return Rect2(_portrait_to_screen(portrait_top_left), portrait_size * _view_scale)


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


func _draw_grid(view_rect: Rect2) -> void:
	if not show_guides:
		return
	var minor := Color("ffffff0b")
	var major := Color("d1a86220")
	var start_x := int(ceil(view_rect.position.x / 64.0)) * 64
	var end_x := int(view_rect.end.x)
	for x in range(start_x, end_x + 1, 64):
		var color := major if x % 256 == 0 else minor
		draw_line(
			_portrait_to_screen(Vector2(x, view_rect.position.y)),
			_portrait_to_screen(Vector2(x, view_rect.end.y)),
			color,
			1.0
		)
	var start_y := int(ceil(view_rect.position.y / 64.0)) * 64
	var end_y := int(view_rect.end.y)
	for y in range(start_y, end_y + 1, 64):
		var color := major if y % 256 == 0 else minor
		draw_line(
			_portrait_to_screen(Vector2(view_rect.position.x, y)),
			_portrait_to_screen(Vector2(view_rect.end.x, y)),
			color,
			1.0
		)
	var center_x := _portrait_to_screen(Vector2(512.0, 0.0)).x
	draw_line(Vector2(center_x, 0.0), Vector2(center_x, size.y), Color("d1a86255"), 1.0)


func _draw_selection_guides() -> void:
	var accent := Color("e5b764")
	draw_rect(_selected_screen_rect, Color("e5b76418"), true)
	draw_rect(_selected_screen_rect, accent, false, 2.0)
	draw_line(_selected_anchor - Vector2(10.0, 0.0), _selected_anchor + Vector2(10.0, 0.0), accent, 2.0)
	draw_line(_selected_anchor - Vector2(0.0, 10.0), _selected_anchor + Vector2(0.0, 10.0), accent, 2.0)
	draw_circle(_selected_anchor, 4.0, Color("0a1217"))
	draw_circle(_selected_anchor, 3.0, accent)


func _portrait_to_screen(point: Vector2) -> Vector2:
	return _view_origin + point * _view_scale


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if mouse_event.pressed and _selected_screen_rect.has_point(mouse_event.position):
				_dragging = true
				grab_focus()
				accept_event()
			elif not mouse_event.pressed:
				_dragging = false
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if _selected_screen_rect.size.length_squared() > 0.0:
				uniform_scale_requested.emit(1.02)
				grab_focus()
				accept_event()
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _selected_screen_rect.size.length_squared() > 0.0:
				uniform_scale_requested.emit(1.0 / 1.02)
				grab_focus()
				accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		move_requested.emit(motion.relative / maxf(_view_scale, 0.001))
		accept_event()
