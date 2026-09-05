extends Control
class_name CharacterCreationScreen

const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterGeneratorScript = preload("res://game/characters/character_generator.gd")
const CharacterPortraitScript = preload("res://game/characters/character_portrait.gd")
const AppearanceSpecScript = preload("res://game/characters/character_appearance_spec.gd")
const CharacterPartSlots = preload("res://game/tools/character_part_slots.gd")

signal character_created(profile: CharacterProfile)
signal creation_cancelled

const EDITABLE_SLOTS: Array[String] = [
	"hair_back",
	"hair_front",
	"eye_pupil",
	"eye_brow",
	"nose",
	"mouth",
]
const SLOT_LABELS := {
	"hair_back": "后发",
	"hair_front": "前发",
	"eye_pupil": "瞳孔",
	"eye_brow": "眉毛",
	"nose": "鼻子",
	"mouth": "嘴型",
}
const COLOR_LABELS := {
	"skin": "肤色",
	"hair": "发色",
	"eye_white": "眼白",
	"eye_color": "瞳色",
	"eye_line": "眼线",
	"nose_line": "鼻部线条",
	"mouth_line": "唇色",
}
const PERSONALITY_ORDER: Array[String] = ["extroversion", "altruism", "rationality"]
const ABILITY_ORDER: Array[String] = ["strength", "intelligence", "social"]
const STAT_LABELS := {
	"extroversion": "外向性",
	"altruism": "利他性",
	"rationality": "理性",
	"strength": "力量",
	"intelligence": "智力",
	"social": "社交",
}
const STAT_HINTS := {
	"extroversion": "负值偏内向，正值偏外向",
	"altruism": "负值偏利己，正值偏利他",
	"rationality": "负值偏感性，正值偏理性",
	"strength": "角色的基础体能与力量水平",
	"intelligence": "角色的基础理解与分析水平",
	"social": "角色的基础沟通与社交水平",
}

var catalog := AppearanceCatalogScript.new()
var generator: CharacterGenerator
var draft_profile: CharacterProfile
var last_created_profile: CharacterProfile

var portrait: CharacterPortrait
var name_edit: LineEdit
var body_select: OptionButton
var eye_set_select: OptionButton
var part_selectors: Dictionary = {}
var color_pickers: Dictionary = {}
var stat_fields: Dictionary = {}
var status_label: Label
var create_button: Button
var extra_asset_select: OptionButton
var extra_instance_select: OptionButton
var extra_visible_toggle: CheckButton
var extra_add_mirror_toggle: CheckButton
var extra_mirror_toggle: CheckButton
var extra_pair_spacing: SpinBox
var extra_position_x: SpinBox
var extra_position_y: SpinBox
var extra_scale_x: SpinBox
var extra_scale_y: SpinBox
var extra_rotation: SpinBox
var extra_draw_order: SpinBox
var extra_color: ColorPickerButton
var extra_neighbor_label: Label
var extra_controls: Array[Control] = []
var _syncing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not catalog.load_sources():
		_build_error_screen(catalog.last_error)
		return
	generator = CharacterGeneratorScript.new(catalog)
	_build_interface()
	_populate_selectors()
	randomize_character()


## Replaces the draft with a reproducible random character. This is also useful
## for an owning menu that wants to present a known seed.
func randomize_character(seed: int = 0) -> CharacterProfile:
	if not generator:
		generator = CharacterGeneratorScript.new(catalog)
	draft_profile = generator.generate_random_profile(seed)
	_sync_controls_from_draft()
	_refresh_portrait()
	if status_label:
		status_label.text = "已生成随机角色 · 角色种子 %d" % draft_profile.appearance.appearance_seed
	return draft_profile.duplicate_profile()


## Returns a detached snapshot. Callers can save or further enrich it without
## mutating the creation screen's draft.
func current_profile() -> CharacterProfile:
	if not draft_profile:
		return null
	var result := draft_profile.duplicate_profile()
	result.display_name = name_edit.text.strip_edges() if name_edit else result.display_name
	result.appearance = catalog.normalize(result.appearance)
	return result


## Validates and emits character_created. The signal payload contains only
## serializable production data, never nodes or Texture2D objects.
func confirm_character() -> CharacterProfile:
	var result := current_profile()
	if not result:
		_set_status("尚未建立角色数据", true)
		return null
	if result.display_name.is_empty():
		_set_status("请输入角色姓名", true)
		if name_edit:
			name_edit.grab_focus()
		return null
	var errors := catalog.validation_errors(result.appearance)
	if not errors.is_empty():
		_set_status("；".join(errors), true)
		return null
	last_created_profile = result.duplicate_profile()
	_set_status("角色“%s”已创建" % result.display_name, false)
	character_created.emit(result)
	return result


func set_draft_profile(profile: CharacterProfile) -> void:
	if not profile:
		return
	draft_profile = profile.duplicate_profile()
	draft_profile.appearance = catalog.normalize(draft_profile.appearance)
	_sync_controls_from_draft()
	_refresh_portrait()
	_set_status("已载入角色草稿", false)


func _build_error_screen(message: String) -> void:
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("081015")
	add_child(background)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("d97b72"))
	add_child(label)


func _build_interface() -> void:
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("081015")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 56
	page.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var title := Label.new()
	title.text = "创建角色"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("eadfc8"))
	heading.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "定义姓名、性格、基础能力与外观。创建结果可直接进入游戏角色系统。"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color("9daeb5"))
	heading.add_child(subtitle)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	page.add_child(content)

	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.add_theme_stylebox_override("panel", _panel_style(Color("101a20"), Color("40535d"), 10))
	content.add_child(preview_panel)
	portrait = CharacterPortraitScript.new()
	portrait.custom_minimum_size = Vector2(650.0, 540.0)
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.add_child(portrait)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size.x = 430.0
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_stylebox_override("panel", _panel_style(Color("111a1f"), Color("40535d"), 10))
	content.add_child(side_panel)
	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 18)
	side_margin.add_theme_constant_override("margin_right", 12)
	side_margin.add_theme_constant_override("margin_top", 16)
	side_margin.add_theme_constant_override("margin_bottom", 16)
	side_panel.add_child(side_margin)
	var side_layout := VBoxContainer.new()
	side_layout.add_theme_constant_override("separation", 10)
	side_margin.add_child(side_layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_layout.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 382.0
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 10)
	scroll.add_child(controls)

	controls.add_child(_section_label("角色身份"))
	name_edit = _line_row(controls, "姓名")
	name_edit.max_length = 24
	name_edit.placeholder_text = "输入角色姓名"
	name_edit.text_changed.connect(_on_name_changed)

	controls.add_child(_section_label("性格三维"))
	for stat_id in PERSONALITY_ORDER:
		var field := _stat_row(
			controls,
			String(STAT_LABELS[stat_id]),
			-100.0,
			100.0,
			String(STAT_HINTS[stat_id])
		)
		stat_fields[stat_id] = field
		field.value_changed.connect(_on_stat_changed.bind(stat_id))

	controls.add_child(_section_label("基础能力"))
	for stat_id in ABILITY_ORDER:
		var field := _stat_row(
			controls,
			String(STAT_LABELS[stat_id]),
			0.0,
			100.0,
			String(STAT_HINTS[stat_id])
		)
		stat_fields[stat_id] = field
		field.value_changed.connect(_on_stat_changed.bind(stat_id))

	controls.add_child(_section_label("体型与部件"))
	body_select = _option_row(controls, "体型")
	body_select.item_selected.connect(_on_body_selected)
	for slot_id in EDITABLE_SLOTS:
		var selector := _option_row(controls, String(SLOT_LABELS[slot_id]))
		part_selectors[slot_id] = selector
		selector.item_selected.connect(_on_part_selected.bind(slot_id))
	eye_set_select = _option_row(controls, "眼型（眼白 + 眼眶）")
	eye_set_select.item_selected.connect(_on_eye_set_selected)
	# Eye shape is selected as a compatible white/frame pair; pupil stays beside
	# it as an ordinary independent part selector.
	controls.move_child(eye_set_select.get_parent(), part_selectors["eye_pupil"].get_parent().get_index())

	controls.add_child(_section_label("通用附加图层"))
	var extra_hint := Label.new()
	extra_hint.text = "可重复添加任意素材实例；名称不限定其用途，位置与覆盖顺序保存在当前角色中。"
	extra_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra_hint.add_theme_font_size_override("font_size", 11)
	extra_hint.add_theme_color_override("font_color", Color("8fa2aa"))
	controls.add_child(extra_hint)
	extra_asset_select = _option_row(controls, "素材")
	extra_asset_select.item_selected.connect(_on_extra_asset_selected)
	extra_add_mirror_toggle = CheckButton.new()
	extra_add_mirror_toggle.text = "添加时镜像成对"
	extra_add_mirror_toggle.tooltip_text = "以当前素材作为画面左侧来源，并自动生成水平镜像的另一侧"
	controls.add_child(extra_add_mirror_toggle)
	var add_extra_button := Button.new()
	add_extra_button.text = "添加实例"
	add_extra_button.pressed.connect(_add_selected_extra_asset)
	(extra_asset_select.get_parent() as HBoxContainer).add_child(add_extra_button)
	extra_instance_select = _option_row(controls, "当前实例")
	extra_instance_select.item_selected.connect(_on_extra_instance_selected)
	var extra_action_row := HBoxContainer.new()
	extra_action_row.add_theme_constant_override("separation", 6)
	controls.add_child(extra_action_row)
	for action in [
		["复制", _duplicate_selected_extra],
		["删除", _remove_selected_extra],
		["下移一层", _move_selected_extra_down],
		["上移一层", _move_selected_extra_up],
	]:
		var button := Button.new()
		button.text = String(action[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(action[1])
		extra_action_row.add_child(button)
		extra_controls.append(button)
	extra_neighbor_label = Label.new()
	extra_neighbor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra_neighbor_label.add_theme_font_size_override("font_size", 11)
	extra_neighbor_label.add_theme_color_override("font_color", Color("9daeb5"))
	controls.add_child(extra_neighbor_label)
	extra_visible_toggle = CheckButton.new()
	extra_visible_toggle.text = "显示当前实例"
	extra_visible_toggle.toggled.connect(_on_extra_visible_changed)
	controls.add_child(extra_visible_toggle)
	extra_controls.append(extra_visible_toggle)
	extra_mirror_toggle = CheckButton.new()
	extra_mirror_toggle.text = "镜像生成另一侧"
	extra_mirror_toggle.tooltip_text = "只改变当前实例；关闭后恢复为单张素材"
	extra_mirror_toggle.toggled.connect(_on_extra_mirror_changed)
	controls.add_child(extra_mirror_toggle)
	extra_controls.append(extra_mirror_toggle)
	var extra_fields := GridContainer.new()
	extra_fields.columns = 4
	extra_fields.add_theme_constant_override("h_separation", 8)
	extra_fields.add_theme_constant_override("v_separation", 6)
	controls.add_child(extra_fields)
	extra_position_x = _compact_spin(extra_fields, "X", -512.0, 1536.0, 1.0)
	extra_position_y = _compact_spin(extra_fields, "Y", -512.0, 2048.0, 1.0)
	extra_scale_x = _compact_spin(extra_fields, "缩放 X", 0.01, 10.0, 0.01)
	extra_scale_y = _compact_spin(extra_fields, "缩放 Y", 0.01, 10.0, 0.01)
	extra_rotation = _compact_spin(extra_fields, "旋转 °", -180.0, 180.0, 1.0)
	extra_draw_order = _compact_spin(extra_fields, "绘制序号", -10000.0, 20000.0, 1.0)
	extra_pair_spacing = _compact_spin(extra_fields, "双件中心间距", 0.0, 1536.0, 1.0)
	for field in [extra_position_x, extra_position_y, extra_scale_x, extra_scale_y, extra_rotation, extra_draw_order]:
		field.value_changed.connect(_on_extra_transform_changed)
		extra_controls.append(field)
	extra_pair_spacing.value_changed.connect(_on_extra_pair_spacing_changed)
	extra_controls.append(extra_pair_spacing)
	var extra_color_row := HBoxContainer.new()
	controls.add_child(extra_color_row)
	var extra_color_label := Label.new()
	extra_color_label.text = "实例颜色"
	extra_color_label.custom_minimum_size.x = 92.0
	extra_color_row.add_child(extra_color_label)
	extra_color = ColorPickerButton.new()
	extra_color.custom_minimum_size = Vector2(110.0, 34.0)
	extra_color.color_changed.connect(_on_extra_color_changed)
	extra_color_row.add_child(extra_color)
	extra_controls.append(extra_color)

	controls.add_child(_section_label("配色"))
	var color_grid := GridContainer.new()
	color_grid.columns = 4
	color_grid.add_theme_constant_override("h_separation", 12)
	color_grid.add_theme_constant_override("v_separation", 8)
	controls.add_child(color_grid)
	for color_id in COLOR_LABELS:
		var color_label := Label.new()
		color_label.text = String(COLOR_LABELS[color_id])
		color_label.custom_minimum_size.x = 58.0
		color_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		color_label.add_theme_font_size_override("font_size", 13)
		color_label.add_theme_color_override("font_color", Color("b9c3c7"))
		color_grid.add_child(color_label)
		var picker := ColorPickerButton.new()
		picker.tooltip_text = "调整%s" % String(COLOR_LABELS[color_id])
		picker.custom_minimum_size = Vector2(110.0, 34.0)
		picker.color_changed.connect(_on_color_changed.bind(String(color_id)))
		color_grid.add_child(picker)
		color_pickers[color_id] = picker

	var divider := HSeparator.new()
	side_layout.add_child(divider)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color("aebbc0"))
	side_layout.add_child(status_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	side_layout.add_child(action_row)
	var random_button := Button.new()
	random_button.text = "随机生成"
	random_button.custom_minimum_size.y = 44.0
	random_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	random_button.pressed.connect(func(): randomize_character())
	action_row.add_child(random_button)
	var cancel_button := Button.new()
	cancel_button.text = "取消"
	cancel_button.custom_minimum_size.y = 44.0
	cancel_button.pressed.connect(func(): creation_cancelled.emit())
	action_row.add_child(cancel_button)
	create_button = Button.new()
	create_button.text = "创建角色"
	create_button.custom_minimum_size = Vector2(150.0, 46.0)
	create_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_button.pressed.connect(confirm_character)
	side_layout.add_child(create_button)


func _populate_selectors() -> void:
	for family in AppearanceCatalogScript.BODY_FAMILIES:
		body_select.add_item(catalog.family_label(family))
		body_select.set_item_metadata(body_select.item_count - 1, family)
	for slot_id in EDITABLE_SLOTS:
		var selector: OptionButton = part_selectors[slot_id]
		for part_id in catalog.part_ids(slot_id):
			selector.add_item(catalog.part_display_name(slot_id, part_id))
			selector.set_item_metadata(selector.item_count - 1, part_id)
	for set_id in catalog.eye_shape_set_ids():
		eye_set_select.add_item(catalog.eye_shape_display_name(set_id))
		eye_set_select.set_item_metadata(eye_set_select.item_count - 1, set_id)
	for asset_id in catalog.extra_layer_asset_ids():
		extra_asset_select.add_item(catalog.extra_layer_display_name(asset_id))
		extra_asset_select.set_item_metadata(extra_asset_select.item_count - 1, asset_id)
	(extra_asset_select.get_parent() as Control).tooltip_text = (
		"请先在角色配件工作台导入通用素材" if extra_asset_select.item_count == 0 else ""
	)
	extra_add_mirror_toggle.disabled = extra_asset_select.item_count == 0
	if extra_asset_select.item_count > 0:
		_on_extra_asset_selected(extra_asset_select.selected)


func _sync_controls_from_draft() -> void:
	if not draft_profile or not draft_profile.appearance:
		return
	_syncing = true
	name_edit.text = draft_profile.display_name
	for stat_id in stat_fields:
		var field: SpinBox = stat_fields[stat_id]
		field.value = draft_profile.stat_value(String(stat_id)) * 100.0
	_select_metadata(body_select, draft_profile.appearance.body_family)
	for slot_id in EDITABLE_SLOTS:
		_select_metadata(part_selectors[slot_id], String(draft_profile.appearance.parts.get(slot_id, "")))
	var eye_part := catalog.part("eye_white", String(draft_profile.appearance.parts.get("eye_white", "")))
	_select_metadata(eye_set_select, String(eye_part.get("set_id", eye_part.get("id", ""))))
	for color_id in color_pickers:
		var picker: ColorPickerButton = color_pickers[color_id]
		picker.color = draft_profile.appearance.palette.get(color_id, Color.WHITE)
	_rebuild_extra_instance_selector()
	_syncing = false


func _refresh_portrait() -> void:
	if portrait and draft_profile:
		portrait.show_profile(draft_profile)


func _on_name_changed(value: String) -> void:
	if _syncing or not draft_profile:
		return
	draft_profile.display_name = value
	_set_status("正在编辑角色", false)


func _on_stat_changed(value: float, stat_id: String) -> void:
	if _syncing or not draft_profile:
		return
	draft_profile.set_stat_value(stat_id, value / 100.0)
	_set_status("已更新%s" % String(STAT_LABELS.get(stat_id, stat_id)), false)


func _on_body_selected(index: int) -> void:
	if _syncing or not draft_profile or index < 0:
		return
	draft_profile.appearance.body_family = String(body_select.get_item_metadata(index))
	_refresh_portrait()
	_set_status("已切换体型，并应用该体型的校准参数", false)


func _on_part_selected(index: int, slot_id: String) -> void:
	if _syncing or not draft_profile or index < 0:
		return
	var selector: OptionButton = part_selectors[slot_id]
	draft_profile.appearance.parts[slot_id] = String(selector.get_item_metadata(index))
	_refresh_portrait()
	_set_status("已更新%s" % String(SLOT_LABELS[slot_id]), false)


func _on_eye_set_selected(index: int) -> void:
	if _syncing or not draft_profile or index < 0:
		return
	var set_id := String(eye_set_select.get_item_metadata(index))
	for slot_id in AppearanceCatalogScript.EYE_SHAPE_SLOTS:
		draft_profile.appearance.parts[slot_id] = catalog.part_id_for_set(slot_id, set_id)
	_refresh_portrait()
	_set_status("已更新眼型，瞳孔选择保持不变", false)


func _on_color_changed(color: Color, color_id: String) -> void:
	if _syncing or not draft_profile:
		return
	draft_profile.appearance.palette[color_id] = color
	_refresh_portrait()
	_set_status("已更新%s" % String(COLOR_LABELS[color_id]), false)


func add_extra_layer(asset_id: String, mirrored := false) -> String:
	if not draft_profile or catalog.extra_layer_asset(asset_id).is_empty():
		return ""
	var layers: Array[Dictionary] = draft_profile.appearance.extra_layers
	var layer := catalog.new_extra_layer_instance(
		asset_id,
		draft_profile.appearance.body_family,
		layers,
		-1,
		{"pair_mode": "mirror_x" if mirrored else "single"}
	)
	layers.append(layer)
	draft_profile.appearance.extra_layers = layers
	_rebuild_extra_instance_selector(String(layer["instance_id"]))
	_refresh_portrait()
	_set_status("已添加通用图层实例：%s" % catalog.extra_layer_display_name(asset_id), false)
	return String(layer["instance_id"])


func _add_selected_extra_asset() -> void:
	if not extra_asset_select or extra_asset_select.selected < 0:
		_set_status("当前没有可用的通用图层素材；请先在配件工作台导入", true)
		return
	add_extra_layer(
		String(extra_asset_select.get_item_metadata(extra_asset_select.selected)),
		extra_add_mirror_toggle.button_pressed
	)


func _on_extra_asset_selected(index: int) -> void:
	if not extra_add_mirror_toggle or index < 0:
		return
	var asset_id := String(extra_asset_select.get_item_metadata(index))
	var item := catalog.extra_layer_asset(asset_id)
	extra_add_mirror_toggle.button_pressed = String(item.get("pair_mode", "single")) == "mirror_x"


func _duplicate_selected_extra() -> void:
	var index := _selected_extra_index()
	if index < 0:
		return
	var source: Dictionary = draft_profile.appearance.extra_layers[index]
	var copy := AppearanceSpecScript.create_extra_layer(
		String(source.get("asset_id", "")), source, draft_profile.appearance.extra_layers
	)
	copy["draw_order"] = int(source.get("draw_order", 7000)) + 1
	draft_profile.appearance.extra_layers.append(copy)
	_rebuild_extra_instance_selector(String(copy["instance_id"]))
	_refresh_portrait()


func _remove_selected_extra() -> void:
	var index := _selected_extra_index()
	if index < 0:
		return
	draft_profile.appearance.extra_layers.remove_at(index)
	_rebuild_extra_instance_selector()
	_refresh_portrait()


func _move_selected_extra_up() -> void:
	_move_selected_extra(1)


func _move_selected_extra_down() -> void:
	_move_selected_extra(-1)


func _move_selected_extra(direction: int) -> void:
	var index := _selected_extra_index()
	if index < 0:
		return
	var layer: Dictionary = draft_profile.appearance.extra_layers[index]
	var current_order := int(layer.get("draw_order", 7000))
	var candidates: Array[Dictionary] = []
	candidates.append({"kind": "base", "order": CharacterPortraitScript.BODY_DRAW_ORDER})
	for slot_id in catalog.enabled_slot_ids():
		candidates.append({"kind": "base", "order": int(CharacterPartSlots.definition(slot_id).get("draw_order", 0))})
	for extra_index in draft_profile.appearance.extra_layers.size():
		if extra_index != index:
			candidates.append({
				"kind": "extra",
				"index": extra_index,
				"order": int(draft_profile.appearance.extra_layers[extra_index].get("draw_order", 7000)),
			})
	var neighbor: Dictionary = {}
	for candidate in candidates:
		var order := int(candidate["order"])
		if direction > 0 and order > current_order and (neighbor.is_empty() or order < int(neighbor["order"])):
			neighbor = candidate
		elif direction < 0 and order < current_order and (neighbor.is_empty() or order > int(neighbor["order"])):
			neighbor = candidate
	if neighbor.is_empty():
		layer["draw_order"] = current_order + direction * 100
	elif String(neighbor["kind"]) == "extra":
		var other: Dictionary = draft_profile.appearance.extra_layers[int(neighbor["index"])]
		other["draw_order"] = current_order
		layer["draw_order"] = int(neighbor["order"])
	else:
		layer["draw_order"] = int(neighbor["order"]) + direction
	_sync_extra_controls()
	_refresh_portrait()


func _on_extra_instance_selected(_index: int) -> void:
	if not _syncing:
		_sync_extra_controls()


func _on_extra_visible_changed(value: bool) -> void:
	var layer := _selected_extra_layer()
	if _syncing or layer.is_empty():
		return
	layer["visible"] = value
	_refresh_portrait()


func _on_extra_mirror_changed(value: bool) -> void:
	var layer := _selected_extra_layer()
	if _syncing or layer.is_empty():
		return
	layer["pair_mode"] = "mirror_x" if value else "single"
	layer["source_side"] = "screen_left"
	if value and float(layer.get("pair_spacing", 0.0)) <= 0.0:
		layer["pair_spacing"] = 100.0
	extra_pair_spacing.editable = value
	_refresh_portrait()
	_set_status("当前附加图层已%s镜像配对" % ("启用" if value else "关闭"), false)


func _on_extra_pair_spacing_changed(value: float) -> void:
	var layer := _selected_extra_layer()
	if _syncing or layer.is_empty() or String(layer.get("pair_mode", "single")) != "mirror_x":
		return
	layer["pair_spacing"] = maxf(0.0, value)
	_refresh_portrait()


func _on_extra_transform_changed(_value: float) -> void:
	var layer := _selected_extra_layer()
	if _syncing or layer.is_empty():
		return
	layer["position"] = [extra_position_x.value, extra_position_y.value]
	layer["scale"] = [extra_scale_x.value, extra_scale_y.value]
	layer["rotation"] = extra_rotation.value
	layer["draw_order"] = int(extra_draw_order.value)
	extra_neighbor_label.text = _extra_neighbor_text(layer)
	_refresh_portrait()


func _on_extra_color_changed(value: Color) -> void:
	var layer := _selected_extra_layer()
	if _syncing or layer.is_empty():
		return
	layer["color"] = value
	_refresh_portrait()


func _rebuild_extra_instance_selector(preferred_id := "") -> void:
	if not extra_instance_select:
		return
	var previous_sync := _syncing
	_syncing = true
	extra_instance_select.clear()
	if draft_profile and draft_profile.appearance:
		for index in draft_profile.appearance.extra_layers.size():
			var layer: Dictionary = draft_profile.appearance.extra_layers[index]
			var instance_id := String(layer.get("instance_id", ""))
			var asset_id := String(layer.get("asset_id", ""))
			extra_instance_select.add_item("%s · %s" % [catalog.extra_layer_display_name(asset_id), instance_id])
			extra_instance_select.set_item_metadata(extra_instance_select.item_count - 1, index)
			if instance_id == preferred_id:
				extra_instance_select.select(extra_instance_select.item_count - 1)
	_syncing = previous_sync
	_sync_extra_controls()


func _selected_extra_index() -> int:
	if not extra_instance_select or extra_instance_select.selected < 0:
		return -1
	return int(extra_instance_select.get_item_metadata(extra_instance_select.selected))


func _selected_extra_layer() -> Dictionary:
	var index := _selected_extra_index()
	if not draft_profile or not draft_profile.appearance or index < 0 or index >= draft_profile.appearance.extra_layers.size():
		return {}
	return draft_profile.appearance.extra_layers[index]


func _sync_extra_controls() -> void:
	var layer := _selected_extra_layer()
	var enabled := not layer.is_empty()
	for control in extra_controls:
		if control is BaseButton:
			(control as BaseButton).disabled = not enabled
		elif control is SpinBox:
			(control as SpinBox).editable = enabled
	var previous_sync := _syncing
	_syncing = true
	if enabled:
		var position := layer.get("position", [512.0, 0.0]) as Array
		var layer_scale := layer.get("scale", [1.0, 1.0]) as Array
		extra_visible_toggle.button_pressed = bool(layer.get("visible", true))
		extra_mirror_toggle.button_pressed = String(layer.get("pair_mode", "single")) == "mirror_x"
		extra_position_x.value = float(position[0])
		extra_position_y.value = float(position[1])
		extra_scale_x.value = float(layer_scale[0])
		extra_scale_y.value = float(layer_scale[1])
		extra_rotation.value = float(layer.get("rotation", 0.0))
		extra_draw_order.value = int(layer.get("draw_order", 7000))
		extra_pair_spacing.value = float(layer.get("pair_spacing", 100.0))
		extra_color.color = layer.get("color", Color.WHITE)
	extra_pair_spacing.editable = enabled and String(layer.get("pair_mode", "single")) == "mirror_x"
	extra_neighbor_label.text = _extra_neighbor_text(layer) if enabled else "尚未添加附加图层实例"
	_syncing = previous_sync


func _extra_neighbor_text(layer: Dictionary) -> String:
	var current_order := int(layer.get("draw_order", 7000))
	var lower_label := "无（最底层）"
	var upper_label := "无（最顶层）"
	var lower_order := -2147483648
	var upper_order := 2147483647
	if CharacterPortraitScript.BODY_DRAW_ORDER <= current_order:
		lower_order = CharacterPortraitScript.BODY_DRAW_ORDER
		lower_label = "身体 (%d)" % CharacterPortraitScript.BODY_DRAW_ORDER
	else:
		upper_order = CharacterPortraitScript.BODY_DRAW_ORDER
		upper_label = "身体 (%d)" % CharacterPortraitScript.BODY_DRAW_ORDER
	for slot_id in catalog.enabled_slot_ids():
		var order := int(CharacterPartSlots.definition(slot_id).get("draw_order", 0))
		var label := String(CharacterPartSlots.definition(slot_id).get("label", slot_id))
		if order <= current_order and order > lower_order:
			lower_order = order
			lower_label = "%s (%d)" % [label, order]
		if order > current_order and order < upper_order:
			upper_order = order
			upper_label = "%s (%d)" % [label, order]
	for other in draft_profile.appearance.extra_layers:
		if other is not Dictionary or String(other.get("instance_id", "")) == String(layer.get("instance_id", "")):
			continue
		var order := int(other.get("draw_order", 7000))
		var label := "%s · %s" % [
			catalog.extra_layer_display_name(String(other.get("asset_id", ""))),
			String(other.get("instance_id", "")),
		]
		if order <= current_order and order > lower_order:
			lower_order = order
			lower_label = "%s (%d)" % [label, order]
		if order > current_order and order < upper_order:
			upper_order = order
			upper_label = "%s (%d)" % [label, order]
	return "下一层：%s\n上一层：%s" % [lower_label, upper_label]


func _select_metadata(selector: OptionButton, value: String) -> void:
	for index in selector.item_count:
		if String(selector.get_item_metadata(index)) == value:
			selector.select(index)
			return
	if selector.item_count > 0:
		selector.select(0)


func _set_status(text: String, is_error: bool) -> void:
	if not status_label:
		return
	status_label.text = text
	status_label.add_theme_color_override(
		"font_color",
		Color("d97b72") if is_error else Color("aebbc0")
	)


func _option_row(parent: VBoxContainer, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 92.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("b9c3c7"))
	row.add_child(label)
	var selector := OptionButton.new()
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.custom_minimum_size.y = 36.0
	row.add_child(selector)
	return selector


func _line_row(parent: VBoxContainer, label_text: String) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 92.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("b9c3c7"))
	row.add_child(label)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size.y = 38.0
	row.add_child(edit)
	return edit


func _stat_row(
		parent: VBoxContainer,
		label_text: String,
		minimum: float,
		maximum: float,
		hint: String
	) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 92.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.tooltip_text = hint
	label.add_theme_color_override("font_color", Color("b9c3c7"))
	row.add_child(label)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = 1.0
	field.suffix = "%"
	field.allow_greater = false
	field.allow_lesser = false
	field.tooltip_text = hint
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 36.0
	row.add_child(field)
	return field


func _compact_spin(
		parent: GridContainer,
		label_text: String,
		minimum: float,
		maximum: float,
		step_value: float
	) -> SpinBox:
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 12)
	parent.add_child(label)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = step_value
	field.allow_greater = true
	field.allow_lesser = true
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.x = 92.0
	parent.add_child(field)
	return field


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color("e0c99f"))
	return label


func _panel_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style
