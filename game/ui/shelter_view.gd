extends Control
class_name ShelterView

const CharacterPortraitScript = preload("res://game/characters/character_portrait.gd")
const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterInformationLayerScript = preload("res://game/ui/character_information_layer.gd")

signal choice_selected(choice_id: String)
signal continue_selected
signal save_requested
signal return_to_title_requested

var day_label: Label
var phase_label: Label
var resource_label: Label
var save_button: Button
var title_button: Button
var story_kicker: Label
var story_title: Label
var story_body: RichTextLabel
var dialogue_panel: PanelContainer
var dialogue_name: Label
var dialogue_text: Label
var choice_list: VBoxContainer
var continue_button: Button
var character_list: VBoxContainer
var character_rail: ScrollContainer
var phase_dots: HBoxContainer
var action_prompt: Label
var story_insights: VBoxContainer
var background: TextureRect
var shade: ColorRect
var vignette: ColorRect
var story_panel: PanelContainer
var conversation_layer: Control
var conversation_portrait: CharacterPortrait
var conversation_title: Label
var conversation_name: Label
var conversation_text: RichTextLabel
var conversation_choice_list: VBoxContainer
var conversation_continue: Button
var conversation_prompt: Label
var conversation_caption: Label
var conversation_insights: VBoxContainer
var character_information_layer
var background_material: ShaderMaterial
var appearance_catalog := AppearanceCatalogScript.new()
var current_state: ShelterState

var character_cards: Dictionary[String, Dictionary] = {}
var visible_choice_ids: Array[String] = []
var roster_signature := ""


func _ready() -> void:
	_build_interface()


func present_phase(scene: Dictionary, state: ShelterState) -> void:
	_set_conversation_mode(false)
	_update_header(state, String(scene.get("stage", "")))
	_update_characters(state)
	story_kicker.text = String(scene.get("kicker", ""))
	story_title.text = String(scene.get("title", ""))
	story_body.text = String(scene.get("body", ""))
	_fill_insights(story_insights, scene.get("insights", []), Color("d1a862"))
	dialogue_panel.visible = false
	action_prompt.text = "你要怎么做？"
	continue_button.visible = false
	_clear_choices()

	var choices: Array = scene.get("choices", [])
	for index in choices.size():
		var choice: Dictionary = choices[index]
		visible_choice_ids.append(String(choice["id"]))
		var button := Button.new()
		button.text = "[%d]  %s\n      %s" % [index + 1, choice["title"], choice.get("tag", "")]
		button.tooltip_text = "%s\n%s" % [choice.get("detail", ""), choice.get("tag", "")]
		button.custom_minimum_size = Vector2(0, 62)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 17)
		button.add_theme_color_override("font_color", Color("e8e3d8"))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_stylebox_override("normal", _button_style(Color("20272bdb"), Color("596166")))
		button.add_theme_stylebox_override("hover", _button_style(Color("344148f2"), Color("d1a862")))
		button.add_theme_stylebox_override("pressed", _button_style(Color("171c1f"), Color("d1a862")))
		button.pressed.connect(func(): choice_selected.emit(String(choice["id"])))
		choice_list.add_child(button)


func present_outcome(outcome: Dictionary, state: ShelterState) -> void:
	_set_conversation_mode(false)
	_update_header(state, String(outcome.get("stage", "")))
	_update_characters(state)
	story_kicker.text = String(outcome.get("kicker", "后续"))
	story_title.text = String(outcome.get("headline", ""))
	story_body.text = String(outcome.get("narration", ""))
	_fill_insights(story_insights, [], Color("d1a862"))
	action_prompt.text = String(outcome.get("prompt", "发生了什么变化？"))
	_clear_choices()

	var speaker_id := String(outcome.get("speaker_id", ""))
	var dialogue := String(outcome.get("dialogue", ""))
	dialogue_panel.visible = not dialogue.is_empty()
	if not dialogue.is_empty():
		var speaker: ShelterCharacter = state.character(speaker_id)
		dialogue_name.text = speaker.display_name.to_upper()
		dialogue_name.add_theme_color_override("font_color", speaker.color)
		dialogue_text.text = "“%s”" % dialogue

	for whisper in outcome.get("whispers", []):
		var consequence := Label.new()
		consequence.text = "—  %s" % String(whisper)
		consequence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		consequence.add_theme_font_size_override("font_size", 14)
		consequence.add_theme_color_override("font_color", Color("b7ae9e"))
		choice_list.add_child(consequence)

	var default_continue := "开始第 %d 天  →" % (state.day + 1) if state.current_phase_id() == "night" else "继续  →"
	continue_button.text = String(outcome.get("continue_text", default_continue))
	continue_button.visible = bool(outcome.get("continue_visible", true))
	_pulse_changed_cards()


func present_conversation(scene: Dictionary, state: ShelterState) -> void:
	_set_conversation_mode(true)
	_update_header(state, String(scene.get("stage", "")))
	_clear_conversation_choices()
	visible_choice_ids.clear()

	var speaker_id := String(scene.get("speaker_id", ""))
	var speaker: ShelterCharacter = state.character(speaker_id)
	conversation_portrait.show_appearance(speaker.appearance)
	conversation_title.text = String(scene.get("title", ""))
	conversation_name.text = speaker.display_name.to_upper()
	conversation_name.add_theme_color_override("font_color", speaker.color.lightened(0.18))
	conversation_caption.text = String(scene.get("speaker_caption", ""))
	conversation_text.text = String(scene.get("opening", ""))
	_fill_insights(conversation_insights, scene.get("insights", []), speaker.color.lightened(0.12))
	conversation_prompt.text = String(scene.get("prompt", "选择你的回应"))
	conversation_continue.visible = false

	var choices: Array = scene.get("choices", [])
	for index in choices.size():
		var choice: Dictionary = choices[index]
		visible_choice_ids.append(String(choice["id"]))
		var button := Button.new()
		button.text = "[%d]  %s\n      %s" % [index + 1, choice["title"], choice.get("tag", "")]
		button.tooltip_text = String(choice.get("detail", ""))
		button.custom_minimum_size = Vector2(0, 52)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color("ece7dc"))
		button.add_theme_stylebox_override("normal", _button_style(Color("171f24e8"), Color("596166")))
		button.add_theme_stylebox_override("hover", _button_style(Color("313d44f2"), speaker.color))
		button.pressed.connect(func(): choice_selected.emit(String(choice["id"])))
		conversation_choice_list.add_child(button)

	conversation_portrait.modulate = Color(1, 1, 1, 0)
	conversation_portrait.position.y += 18.0
	var tween := conversation_portrait.create_tween().set_parallel(true)
	tween.tween_property(conversation_portrait, "modulate", Color.WHITE, 0.28)
	tween.tween_property(conversation_portrait, "position:y", conversation_portrait.position.y - 18.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func present_conversation_outcome(outcome: Dictionary, state: ShelterState) -> void:
	_set_conversation_mode(true)
	_update_header(state, String(outcome.get("stage", "")))
	_clear_conversation_choices()
	visible_choice_ids.clear()

	var speaker_id := String(outcome.get("speaker_id", ""))
	if not speaker_id.is_empty():
		var speaker: ShelterCharacter = state.character(speaker_id)
		conversation_portrait.show_appearance(speaker.appearance)
		conversation_name.text = speaker.display_name.to_upper()
		conversation_name.add_theme_color_override("font_color", speaker.color.lightened(0.18))
		conversation_caption.text = String(outcome.get("speaker_caption", ""))
	var dialogue := String(outcome.get("dialogue", ""))
	var narration := String(outcome.get("narration", ""))
	conversation_title.text = String(outcome.get("headline", "")).to_upper()
	conversation_prompt.text = "事后"
	var exchange_text := String(outcome.get("exchange_text", ""))
	if exchange_text.is_empty():
		conversation_text.text = "[font_size=20]“%s”[/font_size]\n[color=#b8b4aa]%s[/color]" % [dialogue, narration]
	else:
		conversation_text.text = "[font_size=17]%s[/font_size]\n\n[color=#aaa69d][font_size=13]%s[/font_size][/color]" % [exchange_text, narration]
	_fill_insights(conversation_insights, [], Color("d1a862"))

	for whisper in outcome.get("whispers", []):
		var consequence := Label.new()
		consequence.text = "—  %s" % String(whisper)
		consequence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		consequence.add_theme_font_size_override("font_size", 13)
		consequence.add_theme_color_override("font_color", Color("b9ae9b"))
		conversation_choice_list.add_child(consequence)
	conversation_continue.text = String(outcome.get("continue_text", "继续  →"))
	conversation_continue.visible = true


func set_save_enabled(enabled: bool, reason: String = "") -> void:
	if not save_button:
		return
	save_button.disabled = not enabled
	save_button.tooltip_text = "选择存档栏位" if enabled else reason


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	background = TextureRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.texture = load("res://assets/art/shelter_common_room.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_shader := Shader.new()
	blur_shader.code = """
shader_type canvas_item;
uniform float blur_strength : hint_range(0.0, 8.0) = 0.0;
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * blur_strength;
	vec4 c = texture(TEXTURE, UV) * 0.28;
	c += texture(TEXTURE, UV + vec2(px.x, 0.0)) * 0.12;
	c += texture(TEXTURE, UV - vec2(px.x, 0.0)) * 0.12;
	c += texture(TEXTURE, UV + vec2(0.0, px.y)) * 0.12;
	c += texture(TEXTURE, UV - vec2(0.0, px.y)) * 0.12;
	c += texture(TEXTURE, UV + px) * 0.06;
	c += texture(TEXTURE, UV - px) * 0.06;
	c += texture(TEXTURE, UV + vec2(px.x, -px.y)) * 0.06;
	c += texture(TEXTURE, UV + vec2(-px.x, px.y)) * 0.06;
	COLOR = c;
}
"""
	background_material = ShaderMaterial.new()
	background_material.shader = blur_shader
	background.material = background_material
	add_child(background)
	move_child(background, 0)

	shade = ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("07101466")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	vignette = ColorRect.new()
	vignette.anchor_left = 0.0
	vignette.anchor_top = 0.0
	vignette.anchor_right = 0.26
	vignette.anchor_bottom = 1.0
	vignette.color = Color("071014b8")
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	_build_header()
	_build_character_rail()
	_build_story_panel()
	_build_conversation_layer()
	character_information_layer = CharacterInformationLayerScript.new()
	add_child(character_information_layer)


func _build_header() -> void:
	var header := PanelContainer.new()
	header.anchor_right = 1.0
	header.offset_bottom = 82.0
	header.add_theme_stylebox_override("panel", _panel_style(Color("10181ccc"), Color("66717655"), 0))
	add_child(header)

	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 28)
	header_margin.add_theme_constant_override("margin_right", 28)
	header_margin.add_theme_constant_override("margin_top", 15)
	header_margin.add_theme_constant_override("margin_bottom", 12)
	header.add_child(header_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	header_margin.add_child(row)

	day_label = Label.new()
	day_label.add_theme_font_size_override("font_size", 27)
	day_label.add_theme_color_override("font_color", Color("e9ddc5"))
	row.add_child(day_label)

	var divider := VSeparator.new()
	divider.modulate = Color("ffffff44")
	row.add_child(divider)

	phase_label = Label.new()
	phase_label.add_theme_font_size_override("font_size", 13)
	phase_label.add_theme_color_override("font_color", Color("d1a862"))
	row.add_child(phase_label)

	phase_dots = HBoxContainer.new()
	phase_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	phase_dots.add_theme_constant_override("separation", 8)
	row.add_child(phase_dots)
	for index in ShelterState.PHASES.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(26, 3)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Color("ffffff33")
		phase_dots.add_child(dot)

	resource_label = Label.new()
	resource_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	resource_label.add_theme_font_size_override("font_size", 12)
	resource_label.add_theme_color_override("font_color", Color("c6c4bd"))
	row.add_child(resource_label)

	title_button = Button.new()
	title_button.name = "ReturnToTitleButton"
	title_button.text = "返回标题"
	title_button.tooltip_text = "返回标题界面；未存档的进度不会保留"
	title_button.custom_minimum_size = Vector2(96.0, 38.0)
	title_button.add_theme_font_size_override("font_size", 13)
	title_button.add_theme_color_override("font_color", Color("d8d3c9"))
	title_button.add_theme_color_override("font_hover_color", Color("fff2d5"))
	title_button.add_theme_stylebox_override("normal", _button_style(Color("172027e8"), Color("59676d")))
	title_button.add_theme_stylebox_override("hover", _button_style(Color("27343bf2"), Color("d1a862")))
	title_button.add_theme_stylebox_override("pressed", _button_style(Color("10171b"), Color("e0bd7a")))
	title_button.pressed.connect(func(): return_to_title_requested.emit())
	row.add_child(title_button)

	save_button = Button.new()
	save_button.name = "SaveButton"
	save_button.text = "存档"
	save_button.custom_minimum_size = Vector2(86.0, 38.0)
	save_button.add_theme_font_size_override("font_size", 13)
	save_button.add_theme_color_override("font_color", Color("e6dcc7"))
	save_button.add_theme_color_override("font_hover_color", Color("fff2d5"))
	save_button.add_theme_stylebox_override("normal", _button_style(Color("172027e8"), Color("59676d")))
	save_button.add_theme_stylebox_override("hover", _button_style(Color("27343bf2"), Color("d1a862")))
	save_button.add_theme_stylebox_override("pressed", _button_style(Color("10171b"), Color("e0bd7a")))
	save_button.pressed.connect(func(): save_requested.emit())
	row.add_child(save_button)


func _build_character_rail() -> void:
	character_rail = ScrollContainer.new()
	character_rail.anchor_left = 0.025
	character_rail.anchor_top = 0.145
	character_rail.anchor_right = 0.245
	character_rail.anchor_bottom = 0.965
	character_rail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(character_rail)

	character_list = VBoxContainer.new()
	character_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	character_list.add_theme_constant_override("separation", 12)
	character_rail.add_child(character_list)

	var label := Label.new()
	label.text = "屋内的人"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("aeb5b7"))
	character_list.add_child(label)


func _build_story_panel() -> void:
	story_panel = PanelContainer.new()
	story_panel.anchor_left = 0.27
	story_panel.anchor_top = 0.33
	story_panel.anchor_right = 0.965
	story_panel.anchor_bottom = 0.955
	story_panel.add_theme_stylebox_override("panel", _panel_style(Color("11191eea"), Color("a48b624f"), 12))
	add_child(story_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	story_panel.add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	margin.add_child(columns)

	var prose := VBoxContainer.new()
	prose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prose.size_flags_stretch_ratio = 0.95
	prose.add_theme_constant_override("separation", 9)
	columns.add_child(prose)

	story_kicker = Label.new()
	story_kicker.add_theme_font_size_override("font_size", 11)
	story_kicker.add_theme_color_override("font_color", Color("d1a862"))
	prose.add_child(story_kicker)

	story_title = Label.new()
	story_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_title.add_theme_font_size_override("font_size", 27)
	story_title.add_theme_color_override("font_color", Color("f2eadb"))
	prose.add_child(story_title)

	story_body = RichTextLabel.new()
	story_body.bbcode_enabled = true
	story_body.fit_content = false
	story_body.scroll_active = true
	story_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story_body.add_theme_font_size_override("normal_font_size", 16)
	story_body.add_theme_color_override("default_color", Color("c9c8c2"))
	prose.add_child(story_body)

	dialogue_panel = PanelContainer.new()
	dialogue_panel.add_theme_stylebox_override("panel", _panel_style(Color("283036b8"), Color("d1a86255"), 7))
	prose.add_child(dialogue_panel)
	var dialogue_margin := MarginContainer.new()
	dialogue_margin.add_theme_constant_override("margin_left", 14)
	dialogue_margin.add_theme_constant_override("margin_right", 14)
	dialogue_margin.add_theme_constant_override("margin_top", 10)
	dialogue_margin.add_theme_constant_override("margin_bottom", 10)
	dialogue_panel.add_child(dialogue_margin)
	var dialogue_box := VBoxContainer.new()
	dialogue_margin.add_child(dialogue_box)
	dialogue_name = Label.new()
	dialogue_name.add_theme_font_size_override("font_size", 11)
	dialogue_box.add_child(dialogue_name)
	dialogue_text = Label.new()
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.add_theme_font_size_override("font_size", 15)
	dialogue_text.add_theme_color_override("font_color", Color("eee9df"))
	dialogue_box.add_child(dialogue_text)

	var actions := VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_stretch_ratio = 1.35
	actions.add_theme_constant_override("separation", 10)
	columns.add_child(actions)

	story_insights = VBoxContainer.new()
	story_insights.add_theme_constant_override("separation", 3)
	actions.add_child(story_insights)

	action_prompt = Label.new()
	action_prompt.text = "你要怎么做？"
	action_prompt.add_theme_font_size_override("font_size", 11)
	action_prompt.add_theme_color_override("font_color", Color("aeb5b7"))
	actions.add_child(action_prompt)

	var choice_scroll := ScrollContainer.new()
	choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	choice_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.add_child(choice_scroll)
	choice_list = VBoxContainer.new()
	choice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice_list.add_theme_constant_override("separation", 9)
	choice_scroll.add_child(choice_list)

	continue_button = Button.new()
	continue_button.custom_minimum_size = Vector2(0, 48)
	continue_button.add_theme_font_size_override("font_size", 14)
	continue_button.add_theme_color_override("font_color", Color("17120b"))
	continue_button.add_theme_stylebox_override("normal", _button_style(Color("d1a862"), Color("f1d39c")))
	continue_button.add_theme_stylebox_override("hover", _button_style(Color("e0b96f"), Color.WHITE))
	continue_button.pressed.connect(func(): continue_selected.emit())
	actions.add_child(continue_button)


func _build_conversation_layer() -> void:
	conversation_layer = Control.new()
	conversation_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	conversation_layer.visible = false
	add_child(conversation_layer)

	conversation_portrait = CharacterPortraitScript.new()
	conversation_portrait.anchor_left = 0.24
	conversation_portrait.anchor_top = 0.10
	conversation_portrait.anchor_right = 0.76
	conversation_portrait.anchor_bottom = 0.935
	conversation_portrait.background_color = Color.TRANSPARENT
	conversation_portrait.catalog = appearance_catalog
	conversation_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conversation_layer.add_child(conversation_portrait)

	var dialogue_shell := PanelContainer.new()
	dialogue_shell.anchor_left = 0.065
	dialogue_shell.anchor_top = 0.50
	dialogue_shell.anchor_right = 0.935
	dialogue_shell.anchor_bottom = 0.965
	dialogue_shell.add_theme_stylebox_override("panel", _panel_style(Color("0b1217f5"), Color("d1a86288"), 11))
	conversation_layer.add_child(dialogue_shell)

	var dialogue_margin := MarginContainer.new()
	dialogue_margin.add_theme_constant_override("margin_left", 24)
	dialogue_margin.add_theme_constant_override("margin_right", 24)
	dialogue_margin.add_theme_constant_override("margin_top", 17)
	dialogue_margin.add_theme_constant_override("margin_bottom", 17)
	dialogue_shell.add_child(dialogue_margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	dialogue_margin.add_child(columns)

	var speech := VBoxContainer.new()
	speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speech.size_flags_stretch_ratio = 1.2
	speech.add_theme_constant_override("separation", 5)
	columns.add_child(speech)

	conversation_title = Label.new()
	conversation_title.add_theme_font_size_override("font_size", 10)
	conversation_title.add_theme_color_override("font_color", Color("a99a7f"))
	speech.add_child(conversation_title)

	conversation_name = Label.new()
	conversation_name.add_theme_font_size_override("font_size", 22)
	speech.add_child(conversation_name)

	conversation_caption = Label.new()
	conversation_caption.add_theme_font_size_override("font_size", 11)
	conversation_caption.add_theme_color_override("font_color", Color("b8ad98"))
	speech.add_child(conversation_caption)

	conversation_text = RichTextLabel.new()
	conversation_text.bbcode_enabled = true
	conversation_text.fit_content = false
	conversation_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	conversation_text.add_theme_font_size_override("normal_font_size", 17)
	conversation_text.add_theme_color_override("default_color", Color("eee9df"))
	speech.add_child(conversation_text)

	var actions := VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_stretch_ratio = 1.0
	actions.add_theme_constant_override("separation", 7)
	columns.add_child(actions)

	conversation_insights = VBoxContainer.new()
	conversation_insights.add_theme_constant_override("separation", 2)
	actions.add_child(conversation_insights)

	conversation_prompt = Label.new()
	conversation_prompt.text = "选择你的态度"
	conversation_prompt.add_theme_font_size_override("font_size", 10)
	conversation_prompt.add_theme_color_override("font_color", Color("aeb5b7"))
	actions.add_child(conversation_prompt)

	conversation_choice_list = VBoxContainer.new()
	conversation_choice_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	conversation_choice_list.add_theme_constant_override("separation", 6)
	actions.add_child(conversation_choice_list)

	conversation_continue = Button.new()
	conversation_continue.custom_minimum_size = Vector2(0, 44)
	conversation_continue.add_theme_font_size_override("font_size", 14)
	conversation_continue.add_theme_color_override("font_color", Color("17120b"))
	conversation_continue.add_theme_stylebox_override("normal", _button_style(Color("d1a862"), Color("f1d39c")))
	conversation_continue.add_theme_stylebox_override("hover", _button_style(Color("e0b96f"), Color.WHITE))
	conversation_continue.pressed.connect(func(): continue_selected.emit())
	conversation_continue.visible = false
	actions.add_child(conversation_continue)


func _update_header(state: ShelterState, stage: String = "") -> void:
	day_label.text = "第 %02d 天" % state.day
	phase_label.text = "%s\n%s%s" % [state.current_phase()["time"], state.current_phase()["label"], " · %s" % stage if not stage.is_empty() else ""]
	resource_label.text = "对话沙盒\n随机种子  %d" % state.seed_value
	for index in phase_dots.get_child_count():
		var dot: ColorRect = phase_dots.get_child(index)
		dot.color = Color("d1a862") if index <= state.phase_index else Color("ffffff2b")


func _update_characters(state: ShelterState) -> void:
	current_state = state
	var signature_parts: Array[String] = []
	for resident in state.all_characters():
		signature_parts.append("%s:%s:%d" % [
			resident.id,
			resident.display_name,
			resident.appearance.appearance_seed if resident.appearance else 0,
		])
	var next_signature := "|".join(signature_parts)
	if next_signature != roster_signature:
		if character_information_layer:
			character_information_layer.close_all()
		for card in character_cards.values():
			(card["panel"] as Control).queue_free()
		character_cards.clear()
		roster_signature = next_signature
	for resident in state.all_characters():
		if not character_cards.has(resident.id):
			character_cards[resident.id] = _create_character_card(resident)
		var card: Dictionary = character_cards[resident.id]
		(card["name"] as Label).text = resident.display_name
		(card["portrait"] as CharacterPortrait).show_appearance(resident.appearance)
		(card["impression"] as Label).text = resident.personality_impression(state.seed_value)
		(card["ability"] as Label).text = resident.ability_impression()
		(card["presence"] as Label).text = resident.presence_toward(state.player_id)
		if resident.id == state.player_id:
			(card["relation"] as Label).text = "当前由你扮演　·　饱食 %d　压力 %d" % [roundi(resident.satiety * 100.0), roundi(resident.stress * 100.0)]
		else:
			(card["relation"] as Label).text = "对你：%s（%+d）　·　饱食 %d" % [resident.relation_label(state.player_id), roundi(resident.get_favor(state.player_id) * 100.0), roundi(resident.satiety * 100.0)]
		(card["memory"] as Label).text = resident.recent_memory_text()


func _create_character_card(resident: ShelterCharacter) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 164)
	panel.add_theme_stylebox_override("panel", _panel_style(Color("162127dc"), resident.color.darkened(0.35), 8))
	character_list.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var portrait := CharacterPortraitScript.new()
	portrait.custom_minimum_size = Vector2(76, 146)
	portrait.background_color = Color.TRANSPARENT
	portrait.catalog = appearance_catalog
	portrait.show_appearance(resident.appearance)
	row.add_child(portrait)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	row.add_child(box)

	var name := Label.new()
	name.text = resident.display_name
	name.add_theme_font_size_override("font_size", 18)
	name.add_theme_color_override("font_color", resident.color.lightened(0.22))
	box.add_child(name)

	var identity_row := HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 6)
	box.add_child(identity_row)
	var impression := Label.new()
	impression.add_theme_font_size_override("font_size", 12)
	impression.add_theme_color_override("font_color", resident.color.lightened(0.12))
	identity_row.add_child(impression)
	var ability := Label.new()
	ability.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ability.add_theme_font_size_override("font_size", 10)
	ability.add_theme_color_override("font_color", Color("899398"))
	identity_row.add_child(ability)

	var presence := Label.new()
	presence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	presence.add_theme_font_size_override("font_size", 13)
	presence.add_theme_color_override("font_color", Color("d8d4cb"))
	box.add_child(presence)

	var relation := Label.new()
	relation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relation.add_theme_font_size_override("font_size", 10)
	relation.add_theme_color_override("font_color", Color("b9ae9b"))
	box.add_child(relation)

	var memory := Label.new()
	memory.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	memory.max_lines_visible = 2
	memory.add_theme_font_size_override("font_size", 10)
	memory.add_theme_color_override("font_color", Color("8f9696"))
	box.add_child(memory)

	var interaction := Button.new()
	interaction.text = ""
	interaction.focus_mode = Control.FOCUS_ALL
	interaction.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	interaction.add_theme_stylebox_override("normal", _panel_style(Color.TRANSPARENT, Color.TRANSPARENT, 8))
	interaction.add_theme_stylebox_override("hover", _panel_style(Color("d1a86212"), Color("d1a86288"), 8))
	interaction.add_theme_stylebox_override("pressed", _panel_style(Color("d1a86220"), Color("d1a862"), 8))
	interaction.add_theme_stylebox_override("focus", _panel_style(Color.TRANSPARENT, Color("e2bd78"), 8))
	interaction.mouse_entered.connect(_on_character_card_mouse_entered.bind(resident.id))
	interaction.mouse_exited.connect(_on_character_card_mouse_exited.bind(resident.id))
	interaction.pressed.connect(_on_character_card_pressed.bind(resident.id))
	panel.add_child(interaction)

	return {
		"panel": panel,
		"name": name,
		"portrait": portrait,
		"impression": impression,
		"ability": ability,
		"presence": presence,
		"relation": relation,
		"memory": memory,
		"interaction": interaction,
	}


func _on_character_card_mouse_entered(character_id: String) -> void:
	if not current_state or not character_information_layer:
		return
	var character := current_state.character(character_id)
	if character:
		character_information_layer.show_hover(character, current_state)


func _on_character_card_mouse_exited(character_id: String) -> void:
	if character_information_layer:
		character_information_layer.hide_hover(character_id)


func _on_character_card_pressed(character_id: String) -> void:
	if not current_state or not character_information_layer:
		return
	var character := current_state.character(character_id)
	if character:
		character_information_layer.show_details(character, current_state)


func _fill_insights(container: VBoxContainer, insights: Array, accent: Color) -> void:
	for child in container.get_children():
		child.queue_free()
	if insights.is_empty():
		return
	var heading := Label.new()
	heading.text = "这件事为什么发生"
	heading.add_theme_font_size_override("font_size", 10)
	heading.add_theme_color_override("font_color", accent)
	container.add_child(heading)
	for insight in insights:
		var line := Label.new()
		line.text = "◆  %s" % String(insight)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_font_size_override("font_size", 11)
		line.add_theme_color_override("font_color", Color("aaa99f"))
		container.add_child(line)


func _clear_choices() -> void:
	visible_choice_ids.clear()
	for child in choice_list.get_children():
		child.queue_free()


func _clear_conversation_choices() -> void:
	for child in conversation_choice_list.get_children():
		child.queue_free()


func _set_conversation_mode(enabled: bool) -> void:
	if enabled and character_information_layer:
		character_information_layer.hide_hover()
	conversation_layer.visible = enabled
	story_panel.visible = not enabled
	character_rail.visible = not enabled
	vignette.visible = not enabled
	background_material.set_shader_parameter("blur_strength", 4.5 if enabled else 0.0)
	shade.color = Color("0710149c") if enabled else Color("07101466")


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.is_pressed() or key_event.is_echo():
		return
	if (continue_button.visible or (conversation_layer.visible and conversation_continue.visible)) and key_event.keycode in [KEY_ENTER, KEY_SPACE]:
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
	if index >= 0 and index < visible_choice_ids.size():
		choice_selected.emit(visible_choice_ids[index])
		get_viewport().set_input_as_handled()


func _pulse_changed_cards() -> void:
	for card in character_cards.values():
		var panel: PanelContainer = card["panel"]
		var tween := panel.create_tween()
		panel.modulate = Color("fff4d8")
		tween.tween_property(panel, "modulate", Color.WHITE, 0.55)


func _panel_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := _panel_style(fill, border, 6)
	style.content_margin_left = 17
	style.content_margin_right = 17
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style
