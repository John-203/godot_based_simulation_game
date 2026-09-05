extends Control
class_name ExplorationView

const CharacterPortraitScript = preload("res://game/characters/character_portrait.gd")
const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterInformationLayerScript = preload("res://game/ui/character_information_layer.gd")

## Dedicated production-facing view for an active exploration scene.
## The shelter screen is hidden while this view is active. The rail on the left
## is built exclusively from participant_ids supplied by the gameplay flow.

signal choice_selected(choice_id: String)
signal continue_selected

var location_label: Label
var time_label: Label
var resource_label: Label
var participant_heading: Label
var participant_list: VBoxContainer
var scene_kicker: Label
var scene_title: Label
var scene_body: RichTextLabel
var action_prompt: Label
var choice_list: VBoxContainer
var continue_button: Button
var character_information_layer: CharacterInformationLayer

var current_state: ShelterState
var participant_ids: Array[String] = []
var scene_leader_id := ""
var temporary_characters: Dictionary = {}
var character_cards: Dictionary[String, Dictionary] = {}
var visible_choice_ids: Array[String] = []
var hotkey_choice_ids: Array[String] = []
var appearance_catalog := AppearanceCatalogScript.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	visible = false


func present_scene(
		content: Dictionary,
		state: ShelterState,
		participants: Array[String],
		is_outcome: bool = false,
		leader_id: String = "",
		scene_guests: Dictionary = {}
	) -> void:
	current_state = state
	temporary_characters = scene_guests.duplicate()
	scene_leader_id = leader_id if not leader_id.is_empty() else (participants[0] if not participants.is_empty() else "")
	visible = true
	_update_header(state, String(content.get("stage", "")))
	_update_participants(state, participants)
	scene_kicker.text = String(content.get("kicker", "外出探索"))
	scene_title.text = String(content.get("headline", content.get("title", "")))
	scene_body.text = String(content.get("narration", content.get("body", "")))
	action_prompt.text = String(content.get("prompt", "选择外出方式"))
	_clear_actions()

	if is_outcome:
		for whisper in content.get("whispers", []):
			var consequence := Label.new()
			consequence.text = "—  %s" % String(whisper)
			consequence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			consequence.add_theme_font_size_override("font_size", 13)
			consequence.add_theme_color_override("font_color", Color("bcb7a7"))
			choice_list.add_child(consequence)
		continue_button.text = String(content.get("continue_text", "返回聚居地  →"))
		continue_button.visible = true
		_pulse_participants()
		return

	var choices: Array = content.get("choices", [])
	for index in choices.size():
		var choice: Dictionary = choices[index]
		var enabled := bool(choice.get("enabled", true))
		hotkey_choice_ids.append(String(choice["id"]) if enabled else "")
		if enabled:
			visible_choice_ids.append(String(choice["id"]))
		var button := Button.new()
		button.text = "[%d]  %s\n      %s" % [index + 1, choice["title"], choice.get("tag", "")]
		button.tooltip_text = String(
			choice.get("detail", "")
			if enabled
			else choice.get("disabled_reason", "当前不能选择")
		)
		button.disabled = not enabled
		button.custom_minimum_size = Vector2(0, 58)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color("e7e2d6"))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_stylebox_override("normal", _button_style(Color("17201fe8"), Color("5d6860")))
		button.add_theme_stylebox_override("hover", _button_style(Color("283530f5"), Color("c7aa6b")))
		button.add_theme_stylebox_override("pressed", _button_style(Color("101715"), Color("d8bd7b")))
		button.pressed.connect(func(): choice_selected.emit(String(choice["id"])))
		choice_list.add_child(button)
	continue_button.visible = false


func leave_scene() -> void:
	if character_information_layer:
		character_information_layer.close_all()
	visible_choice_ids.clear()
	temporary_characters.clear()
	visible = false


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("09100f")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_build_store_silhouette()

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("07100dd1")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_build_header()
	_build_participant_rail()
	_build_scene_panel()

	character_information_layer = CharacterInformationLayerScript.new()
	add_child(character_information_layer)


func _build_store_silhouette() -> void:
	var wall := ColorRect.new()
	wall.anchor_top = 0.13
	wall.anchor_right = 1.0
	wall.anchor_bottom = 1.0
	wall.color = Color("28302b")
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wall)

	var sign := Label.new()
	sign.position = Vector2(790, 105)
	sign.rotation = -0.045
	sign.text = "M A R K E T"
	sign.add_theme_font_size_override("font_size", 48)
	sign.add_theme_color_override("font_color", Color("8b79554f"))
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sign)

	for x in [370.0, 610.0, 850.0, 1090.0]:
		var upright := ColorRect.new()
		upright.position = Vector2(x, 180)
		upright.size = Vector2(13, 540)
		upright.color = Color("111816")
		upright.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(upright)
	for y in [270.0, 410.0, 555.0]:
		var shelf := ColorRect.new()
		shelf.position = Vector2(345, y)
		shelf.size = Vector2(820, 17)
		shelf.rotation = -0.008 if int(y) == 410 else 0.0
		shelf.color = Color("121a17")
		shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shelf)


func _build_header() -> void:
	var header := PanelContainer.new()
	header.anchor_right = 1.0
	header.offset_bottom = 90.0
	header.add_theme_stylebox_override("panel", _panel_style(Color("0c1513f2"), Color("6c765c77"), 0))
	add_child(header)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	header.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	margin.add_child(row)

	location_label = Label.new()
	location_label.text = "外出探索\n附近的废弃商店"
	location_label.add_theme_font_size_override("font_size", 18)
	location_label.add_theme_color_override("font_color", Color("e8dcc2"))
	row.add_child(location_label)
	var divider := VSeparator.new()
	divider.modulate = Color("d6bd8455")
	row.add_child(divider)
	time_label = Label.new()
	time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_label.add_theme_font_size_override("font_size", 13)
	time_label.add_theme_color_override("font_color", Color("c7aa6b"))
	row.add_child(time_label)
	resource_label = Label.new()
	resource_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	resource_label.add_theme_font_size_override("font_size", 13)
	resource_label.add_theme_color_override("font_color", Color("d0cec2"))
	row.add_child(resource_label)


func _build_participant_rail() -> void:
	var rail := PanelContainer.new()
	rail.anchor_left = 0.025
	rail.anchor_top = 0.155
	rail.anchor_right = 0.245
	rail.anchor_bottom = 0.955
	rail.add_theme_stylebox_override("panel", _panel_style(Color("0c1513e8"), Color("69725d66"), 10))
	add_child(rail)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	rail.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	participant_heading = Label.new()
	participant_heading.text = "本次外出 · 1 人"
	participant_heading.add_theme_font_size_override("font_size", 13)
	participant_heading.add_theme_color_override("font_color", Color("c7aa6b"))
	layout.add_child(participant_heading)
	var divider := HSeparator.new()
	divider.modulate = Color("c7aa6b44")
	layout.add_child(divider)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	participant_list = VBoxContainer.new()
	participant_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	participant_list.add_theme_constant_override("separation", 10)
	scroll.add_child(participant_list)


func _build_scene_panel() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.27
	panel.anchor_top = 0.20
	panel.anchor_right = 0.965
	panel.anchor_bottom = 0.955
	panel.add_theme_stylebox_override("panel", _panel_style(Color("0c1412f4"), Color("a38b5866"), 12))
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 25)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	margin.add_child(columns)

	var prose := VBoxContainer.new()
	prose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prose.size_flags_stretch_ratio = 0.9
	prose.add_theme_constant_override("separation", 10)
	columns.add_child(prose)
	scene_kicker = Label.new()
	scene_kicker.add_theme_font_size_override("font_size", 11)
	scene_kicker.add_theme_color_override("font_color", Color("c7aa6b"))
	prose.add_child(scene_kicker)
	scene_title = Label.new()
	scene_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scene_title.add_theme_font_size_override("font_size", 28)
	scene_title.add_theme_color_override("font_color", Color("f0e7d6"))
	prose.add_child(scene_title)
	scene_body = RichTextLabel.new()
	scene_body.bbcode_enabled = true
	scene_body.scroll_active = true
	scene_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene_body.add_theme_font_size_override("normal_font_size", 16)
	scene_body.add_theme_color_override("default_color", Color("cbc9bd"))
	prose.add_child(scene_body)

	var actions := VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_stretch_ratio = 1.2
	actions.add_theme_constant_override("separation", 10)
	columns.add_child(actions)
	action_prompt = Label.new()
	action_prompt.add_theme_font_size_override("font_size", 11)
	action_prompt.add_theme_color_override("font_color", Color("aeb7ad"))
	actions.add_child(action_prompt)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.add_child(scroll)
	choice_list = VBoxContainer.new()
	choice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice_list.add_theme_constant_override("separation", 8)
	scroll.add_child(choice_list)
	continue_button = Button.new()
	continue_button.custom_minimum_size = Vector2(0, 48)
	continue_button.add_theme_font_size_override("font_size", 14)
	continue_button.add_theme_color_override("font_color", Color("17150e"))
	continue_button.add_theme_stylebox_override("normal", _button_style(Color("c7aa6b"), Color("f2db9f")))
	continue_button.add_theme_stylebox_override("hover", _button_style(Color("d7ba75"), Color.WHITE))
	continue_button.pressed.connect(func(): continue_selected.emit())
	actions.add_child(continue_button)


func _update_header(state: ShelterState, stage: String) -> void:
	time_label.text = "第 %02d 天 · %s\n%s" % [state.day, state.current_phase()["time"], stage]
	resource_label.text = "公共食物  %d\n探索过程中时间暂停" % state.food


func _update_participants(state: ShelterState, ids: Array[String]) -> void:
	participant_ids.assign(ids)
	for card in character_cards.values():
		var old_panel := card["panel"] as Control
		if old_panel and old_panel.get_parent():
			old_panel.get_parent().remove_child(old_panel)
		old_panel.queue_free()
	character_cards.clear()
	if character_information_layer:
		character_information_layer.close_all()
	participant_heading.text = _participant_heading_text(participant_ids.size())
	for character_id in participant_ids:
		var character := _character_for_id(character_id)
		if character:
			character_cards[character.id] = _create_participant_card(character, state)


func _create_participant_card(character: ShelterCharacter, state: ShelterState) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 214)
	panel.add_theme_stylebox_override("panel", _panel_style(Color("14201cdd"), character.color.darkened(0.42), 8))
	participant_list.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 4)
	margin.add_child(layout)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	layout.add_child(row)
	var portrait := CharacterPortraitScript.new()
	portrait.custom_minimum_size = Vector2(82, 150)
	portrait.background_color = Color.TRANSPARENT
	portrait.catalog = appearance_catalog
	portrait.show_appearance(character.appearance)
	row.add_child(portrait)
	var summary := VBoxContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_constant_override("separation", 4)
	row.add_child(summary)
	var name := Label.new()
	name.text = character.display_name
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.add_theme_font_size_override("font_size", 18)
	name.add_theme_color_override("font_color", character.color.lightened(0.22))
	summary.add_child(name)
	var role := Label.new()
	role.text = _participant_role_text(character, state)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.add_theme_font_size_override("font_size", 11)
	role.add_theme_color_override("font_color", Color("c7aa6b"))
	summary.add_child(role)
	var abilities := Label.new()
	abilities.text = _participant_metrics_text(character)
	abilities.add_theme_font_size_override("font_size", 11)
	abilities.add_theme_color_override("font_color", Color("bfc5bd"))
	summary.add_child(abilities)
	var status := Label.new()
	status.text = character.recent_memory_text()
	status.max_lines_visible = 2
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.add_theme_font_size_override("font_size", 10)
	status.add_theme_color_override("font_color", Color("8f9990"))
	layout.add_child(status)
	var interaction := Button.new()
	interaction.text = ""
	interaction.focus_mode = Control.FOCUS_ALL
	interaction.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	interaction.add_theme_stylebox_override("normal", _panel_style(Color.TRANSPARENT, Color.TRANSPARENT, 8))
	interaction.add_theme_stylebox_override("hover", _panel_style(Color("c7aa6b12"), Color("c7aa6b99"), 8))
	interaction.add_theme_stylebox_override("pressed", _panel_style(Color("c7aa6b20"), Color("e0c782"), 8))
	interaction.mouse_entered.connect(_on_character_card_mouse_entered.bind(character.id))
	interaction.mouse_exited.connect(_on_character_card_mouse_exited.bind(character.id))
	interaction.pressed.connect(_on_character_card_pressed.bind(character.id))
	panel.add_child(interaction)
	return {"panel": panel, "portrait": portrait, "interaction": interaction}


func _participant_heading_text(count: int) -> String:
	return "本次外出 · %d 人" % count


func _participant_role_text(character: ShelterCharacter, state: ShelterState) -> String:
	if temporary_characters.has(character.id):
		return "途中遇到的幸存者 · 等待领队决定"
	if character.id == scene_leader_id:
		return "领队 · 当前由你扮演" if character.id == state.player_id else "领队"
	return "同行者 · 当前由你扮演" if character.id == state.player_id else "同行者"


func _participant_metrics_text(character: ShelterCharacter) -> String:
	return "力量 %d\n智力 %d\n身心 %s" % [
		roundi(character.strength * 100.0),
		roundi(character.intelligence * 100.0),
		character.health_state.summary(),
	]


func _details_return_text() -> String:
	return "返回外出探索"


func _on_character_card_mouse_entered(character_id: String) -> void:
	if not current_state or not character_information_layer:
		return
	var character := _character_for_id(character_id)
	if character:
		character_information_layer.show_hover(character, current_state)


func _on_character_card_mouse_exited(character_id: String) -> void:
	if character_information_layer:
		character_information_layer.hide_hover(character_id)


func _on_character_card_pressed(character_id: String) -> void:
	if not current_state or not character_information_layer:
		return
	var character := _character_for_id(character_id)
	if character:
		character_information_layer.return_button.text = _details_return_text()
		character_information_layer.show_details(character, current_state)


func _character_for_id(character_id: String) -> ShelterCharacter:
	if current_state:
		var resident := current_state.character(character_id)
		if resident:
			return resident
	return temporary_characters.get(character_id)


func _clear_actions() -> void:
	visible_choice_ids.clear()
	hotkey_choice_ids.clear()
	for child in choice_list.get_children():
		child.queue_free()


func _pulse_participants() -> void:
	for card in character_cards.values():
		var panel := card["panel"] as PanelContainer
		var tween := panel.create_tween()
		panel.modulate = Color("fff0c8")
		tween.tween_property(panel, "modulate", Color.WHITE, 0.55)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.is_pressed() or key_event.is_echo():
		return
	if continue_button.visible and key_event.keycode in [KEY_ENTER, KEY_SPACE]:
		continue_selected.emit()
		get_viewport().set_input_as_handled()
		return
	var index := -1
	match key_event.keycode:
		KEY_1: index = 0
		KEY_2: index = 1
		KEY_3: index = 2
		KEY_4: index = 3
		KEY_5: index = 4
		KEY_6: index = 5
		KEY_7: index = 6
		KEY_8: index = 7
		KEY_9: index = 8
	if index >= 0 and index < hotkey_choice_ids.size() and not hotkey_choice_ids[index].is_empty():
		choice_selected.emit(hotkey_choice_ids[index])
		get_viewport().set_input_as_handled()


func _panel_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := _panel_style(fill, border, 7)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	return style
