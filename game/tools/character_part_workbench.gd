extends Control
class_name CharacterPartWorkbench

signal exit_requested

const CharacterPartFitPreviewScript = preload("res://game/tools/character_part_fit_preview.gd")
const CharacterPartSlotsScript = preload("res://game/tools/character_part_slots.gd")
const CharacterPartCatalogOpsScript = preload("res://game/tools/character_part_catalog_ops.gd")
const CharacterPartAssetImporterScript = preload("res://game/tools/character_part_asset_importer.gd")
const CharacterPartExternalStorageScript = preload("res://game/systems/character_part_external_storage.gd")

const FAMILIES := [
	"female_small",
	"female_medium",
	"female_large",
	"male_small",
	"male_medium",
	"male_large",
]
const FAMILY_LABELS := {
	"female_small": "女性 / 小型",
	"female_medium": "女性 / 中型",
	"female_large": "女性 / 大型",
	"male_small": "男性 / 小型",
	"male_medium": "男性 / 中型",
	"male_large": "男性 / 大型",
}
const EDIT_GROUP_ORDER := ["body", "hair", "eyes", "face", "extra_layers"]
const EYE_COMPOSITE_SLOT_IDS: Array[String] = ["eye_white", "eye_pupil", "eye_frame"]
const EDIT_GROUPS := {
	"body": {
		"label": "身体",
		"slots": [],
		"colors": ["skin"],
	},
	"hair": {
		"label": "头发",
		"slots": ["hair_back", "hair_front"],
		"colors": ["hair"],
	},
	"eyes": {
		"label": "眼睛",
		"slots": ["eye_brow", "eye_white", "eye_pupil", "eye_frame"],
		"colors": ["eye_white", "eye_color", "eye_line"],
	},
	"face": {
		"label": "口鼻",
		"slots": ["mouth", "nose"],
		"colors": ["nose_line", "mouth_line"],
	},
	"extra_layers": {
		"label": "通用附加图层",
		"slots": ["extra_layers"],
		"colors": [],
	},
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
const EYEBROW_LINES := {
	"female_small": 338.0,
	"female_medium": 118.0,
	"female_large": 135.0,
	"male_small": 280.0,
	"male_medium": 136.0,
	"male_large": 124.0,
}

var catalog_documents: Dictionary = {}
var profile_documents: Dictionary = {}
var edit_slot_id := "hair_front"
var _syncing_controls := false
var _loaded_profile_files := 0
var _pending_import_slot := "hair_front"
var _pending_delete: Dictionary = {}
var _runtime_textures: Dictionary = {}
var _load_error := ""
var _has_unsaved_changes := false

var preview: CharacterPartFitPreview
var body_select: OptionButton
var body_selector_row: Control
var part_selectors: Dictionary = {}
var part_selector_rows: Dictionary = {}
var edit_group_select: OptionButton
var edit_select: OptionButton
var edit_selector_row: Control
var visibility_toggles: Dictionary = {}
var uniform_toggle: CheckButton
var linked_toggle: CheckButton
var extra_pair_toggle: CheckButton
var guides_toggle: CheckButton
var full_body_toggle: CheckButton
var eyebrow_above_front_toggle: CheckButton
var position_x: SpinBox
var position_y: SpinBox
var scale_x: SpinBox
var scale_y: SpinBox
var rotation_field: SpinBox
var pair_spacing: SpinBox
var nudge_step: SpinBox
var scale_step: SpinBox
var output_text: TextEdit
var apply_json_button: Button
var status_label: Label
var skin_picker: ColorPickerButton
var hair_picker: ColorPickerButton
var tint_pickers: Dictionary = {}
var tint_control_nodes: Dictionary = {}
var import_dialog: FileDialog
var import_button: Button
var delete_dialog: ConfirmationDialog
var delete_button: Button
var exit_dialog: ConfirmationDialog
var transform_buttons: Array[BaseButton] = []
var _syncing_output_text := false


func _ready() -> void:
	if not _load_data_sources():
		_build_error_screen(_load_error)
		return
	_build_interface()
	_populate_selectors()
	_refresh_preview()
	status_label.text = (
		"已加载角色配件目录与适配参数"
		if _loaded_profile_files > 0
		else "使用默认适配值；调整后可保存为项目配置"
	)


func _load_data_sources() -> bool:
	var active_slots := _workbench_slot_ids()
	if active_slots.is_empty():
		_load_error = "角色配件槽位注册表中没有启用的槽位"
		return false
	for slot_id in active_slots:
		var definition := _slot_definition(slot_id)
		var catalog_path := String(definition.get("catalog_path", ""))
		var profile_path := String(definition.get("profile_path", ""))
		var catalog_key := String(definition.get("catalog_key", ""))
		if catalog_path.is_empty() or profile_path.is_empty() or catalog_key.is_empty():
			_load_error = "配件槽位配置不完整：%s" % slot_id
			return false

		if not catalog_documents.has(catalog_path):
			var catalog_result := _read_json_document(catalog_path)
			if not bool(catalog_result.get("ok", false)) and CharacterPartExternalStorageScript.uses_external_storage() and not FileAccess.file_exists(catalog_path):
				var bundled_catalog_path := String(CharacterPartSlotsScript.definition(slot_id).get("catalog_path", ""))
				catalog_result = _read_json_document(bundled_catalog_path)
			if not bool(catalog_result.get("ok", false)):
				_load_error = "无法读取配件目录：%s" % catalog_path
				return false
			catalog_documents[catalog_path] = catalog_result["document"]
		var catalog_document: Dictionary = catalog_documents[catalog_path]
		if not catalog_document.has(catalog_key) or catalog_document[catalog_key] is not Array:
			_load_error = "配件目录缺少数组槽位：%s / %s" % [catalog_path, catalog_key]
			return false

		if not profile_documents.has(profile_path):
			if FileAccess.file_exists(profile_path):
				var profile_result := _read_json_document(profile_path)
				if not bool(profile_result.get("ok", false)):
					_load_error = "无法读取适配参数：%s" % profile_path
					return false
				profile_documents[profile_path] = profile_result["document"]
				_loaded_profile_files += 1
			else:
				var bundled_profile_path := String(CharacterPartSlotsScript.definition(slot_id).get("profile_path", ""))
				var bundled_profile_result := _read_json_document(bundled_profile_path)
				if CharacterPartExternalStorageScript.uses_external_storage() and bool(bundled_profile_result.get("ok", false)):
					profile_documents[profile_path] = bundled_profile_result["document"]
				else:
					profile_documents[profile_path] = _new_profile_document()
		var profile_document: Dictionary = profile_documents[profile_path]
		if not profile_document.has("profiles") or profile_document["profiles"] is not Dictionary:
			_load_error = "适配参数缺少 profiles 对象：%s" % profile_path
			return false
	return true


func _read_json_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		return {"ok": false}
	return {"ok": true, "document": parsed}


func _new_profile_document() -> Dictionary:
	return {
		"schema_version": 1,
		"canvas": {"width": 1024, "height": 1536},
		"anchor_convention": "per_slot",
		"profiles": {},
	}


func _build_error_screen(message: String) -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.position = Vector2(-260.0, -70.0)
	column.size = Vector2(520.0, 140.0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	var label := Label.new()
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	var back_button := Button.new()
	back_button.text = "返回标题画面"
	back_button.custom_minimum_size.y = 42.0
	back_button.pressed.connect(_request_exit)
	column.add_child(back_button)


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("081015")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 54
	page.add_child(header)
	var title := Label.new()
	title.text = "角色配件适配工作台"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("eadfc8"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var hint := Label.new()
	hint.text = "拖拽移动 · 滚轮等比缩放 · 方向键微调"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color("9daeb5"))
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(hint)
	var back_button := Button.new()
	back_button.text = "返回标题"
	back_button.custom_minimum_size = Vector2(112.0, 38.0)
	back_button.pressed.connect(_request_exit)
	header.add_child(back_button)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	page.add_child(content)

	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.add_theme_stylebox_override("panel", _panel_style(Color("101a20"), Color("40535d"), 8))
	content.add_child(preview_panel)
	preview = CharacterPartFitPreviewScript.new()
	preview.custom_minimum_size = Vector2(650.0, 560.0)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.move_requested.connect(_on_preview_move_requested)
	preview.uniform_scale_requested.connect(_on_preview_scale_requested)
	preview_panel.add_child(preview)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size.x = 420.0
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_stylebox_override("panel", _panel_style(Color("111a1f"), Color("40535d"), 8))
	content.add_child(side_panel)
	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 16)
	side_margin.add_theme_constant_override("margin_right", 12)
	side_margin.add_theme_constant_override("margin_top", 14)
	side_margin.add_theme_constant_override("margin_bottom", 14)
	side_panel.add_child(side_margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_margin.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 370.0
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 9)
	scroll.add_child(controls)

	controls.add_child(_section_label("预览组合"))
	edit_group_select = _option_row(controls, "配件类别")
	for group_id in EDIT_GROUP_ORDER:
		var group: Dictionary = EDIT_GROUPS[group_id]
		edit_group_select.add_item(String(group.get("label", group_id)))
		var group_index := edit_group_select.item_count - 1
		edit_group_select.set_item_metadata(group_index, group_id)
		if _group_for_slot(edit_slot_id) == group_id:
			edit_group_select.select(group_index)
	body_select = _option_row(controls, "身体体型")
	body_selector_row = body_select.get_parent()
	for slot_id in _workbench_slot_ids():
		var definition := _slot_definition(slot_id)
		var selector := _option_row(controls, String(definition.get("label", slot_id)))
		part_selectors[slot_id] = selector
		part_selector_rows[slot_id] = selector.get_parent()
	edit_select = _option_row(controls, "具体部件")
	edit_selector_row = edit_select.get_parent()
	_rebuild_edit_slot_options(edit_slot_id)

	var visibility_grid := GridContainer.new()
	visibility_grid.columns = 3
	visibility_grid.add_theme_constant_override("h_separation", 12)
	controls.add_child(visibility_grid)
	for slot_id in _workbench_slot_ids():
		var definition := _slot_definition(slot_id)
		var toggle := CheckButton.new()
		toggle.text = "显示%s" % String(definition.get("label", slot_id))
		toggle.button_pressed = true
		toggle.focus_mode = Control.FOCUS_NONE
		visibility_toggles[slot_id] = toggle
		visibility_grid.add_child(toggle)

	var view_row := HBoxContainer.new()
	controls.add_child(view_row)
	guides_toggle = CheckButton.new()
	guides_toggle.text = "网格与边界"
	guides_toggle.button_pressed = true
	guides_toggle.focus_mode = Control.FOCUS_NONE
	guides_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_row.add_child(guides_toggle)
	full_body_toggle = CheckButton.new()
	full_body_toggle.text = "全身视图"
	full_body_toggle.focus_mode = Control.FOCUS_NONE
	view_row.add_child(full_body_toggle)
	eyebrow_above_front_toggle = CheckButton.new()
	eyebrow_above_front_toggle.text = "眉毛显示在前发上方"
	eyebrow_above_front_toggle.tooltip_text = "仅改变预览绘制层级，不改变眉毛适配参数"
	eyebrow_above_front_toggle.focus_mode = Control.FOCUS_NONE
	controls.add_child(eyebrow_above_front_toggle)
	_update_group_visibility()

	var color_grid := GridContainer.new()
	color_grid.columns = 4
	color_grid.add_theme_constant_override("h_separation", 10)
	color_grid.add_theme_constant_override("v_separation", 6)
	controls.add_child(color_grid)
	skin_picker = _add_color_picker(color_grid, "肤色", "skin", Color("d39c7c"))
	hair_picker = _add_color_picker(color_grid, "发色", "hair", Color("4a2731"))
	_add_color_picker(color_grid, "眼白", "eye_white", Color("f3efe5"))
	_add_color_picker(color_grid, "瞳色", "eye_color", Color("4b3028"))
	_add_color_picker(color_grid, "眼线", "eye_line", Color("28171d"))
	_add_color_picker(color_grid, "鼻子", "nose_line", Color("3a2025"))
	_add_color_picker(color_grid, "嘴", "mouth_line", Color("6e303c"))
	_update_group_visibility()

	controls.add_child(HSeparator.new())
	controls.add_child(_section_label("配件素材管理"))
	var import_grid := GridContainer.new()
	import_grid.columns = 2
	import_grid.add_theme_constant_override("h_separation", 8)
	import_grid.add_theme_constant_override("v_separation", 6)
	controls.add_child(import_grid)
	import_button = _compact_button("导入当前编辑配件")
	import_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_button.pressed.connect(_begin_import_current)
	import_grid.add_child(import_button)
	delete_button = _danger_button("删除当前配件")
	delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_button.pressed.connect(_request_delete_current)
	import_grid.add_child(delete_button)
	var import_hint := Label.new()
	import_hint.text = "导入目标跟随“当前编辑”。普通配件紧边裁切；眼睛图层保留整张透明画布并镜像成对。"
	import_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	import_hint.add_theme_font_size_override("font_size", 11)
	import_hint.add_theme_color_override("font_color", Color("8fa2aa"))
	controls.add_child(import_hint)

	controls.add_child(HSeparator.new())
	controls.add_child(_section_label("适配参数（画布坐标）"))
	var fields := GridContainer.new()
	fields.columns = 2
	fields.add_theme_constant_override("h_separation", 12)
	fields.add_theme_constant_override("v_separation", 6)
	controls.add_child(fields)
	position_x = _spin_field(fields, "位置 X", -512.0, 1536.0, 1.0)
	position_y = _spin_field(fields, "位置 Y", -512.0, 2048.0, 1.0)
	scale_x = _spin_field(fields, "缩放 X", 0.01, 10.0, 0.01)
	scale_y = _spin_field(fields, "缩放 Y", 0.01, 10.0, 0.01)
	rotation_field = _spin_field(fields, "旋转角度 °", -180.0, 180.0, 1.0)
	pair_spacing = _spin_field(fields, "双眼中心间距", 0.0, 600.0, 1.0)
	uniform_toggle = CheckButton.new()
	uniform_toggle.text = "锁定等比缩放（推荐）"
	uniform_toggle.button_pressed = true
	uniform_toggle.focus_mode = Control.FOCUS_NONE
	controls.add_child(uniform_toggle)
	linked_toggle = CheckButton.new()
	linked_toggle.text = "临时联动同组图层"
	linked_toggle.tooltip_text = "默认关闭；开启后，本次调整会同步到当前组合内的其他图层，但各层参数仍分别保存"
	linked_toggle.button_pressed = false
	linked_toggle.focus_mode = Control.FOCUS_NONE
	controls.add_child(linked_toggle)
	extra_pair_toggle = CheckButton.new()
	extra_pair_toggle.text = "当前通用素材默认镜像成对"
	extra_pair_toggle.tooltip_text = "导入前可预设；已有素材修改后，角色创建会继承这个默认值"
	extra_pair_toggle.button_pressed = false
	extra_pair_toggle.focus_mode = Control.FOCUS_NONE
	extra_pair_toggle.visible = false
	extra_pair_toggle.toggled.connect(_on_extra_pair_mode_changed)
	controls.add_child(extra_pair_toggle)

	var nudge_config := HBoxContainer.new()
	controls.add_child(nudge_config)
	nudge_config.add_child(_small_label("移动步长"))
	nudge_step = SpinBox.new()
	nudge_step.min_value = 1.0
	nudge_step.max_value = 50.0
	nudge_step.step = 1.0
	nudge_step.value = 2.0
	nudge_step.custom_minimum_size.x = 78.0
	nudge_config.add_child(nudge_step)
	nudge_config.add_spacer(false)
	nudge_config.add_child(_small_label("缩放步长"))
	scale_step = SpinBox.new()
	scale_step.min_value = 0.01
	scale_step.max_value = 0.5
	scale_step.step = 0.01
	scale_step.value = 0.02
	scale_step.custom_minimum_size.x = 78.0
	nudge_config.add_child(scale_step)

	var nudge_grid := GridContainer.new()
	nudge_grid.columns = 5
	nudge_grid.add_theme_constant_override("h_separation", 5)
	nudge_grid.add_theme_constant_override("v_separation", 5)
	controls.add_child(nudge_grid)
	_add_nudge_button(nudge_grid, "↖", Vector2(-1, -1))
	_add_nudge_button(nudge_grid, "↑", Vector2(0, -1))
	_add_nudge_button(nudge_grid, "↗", Vector2(1, -1))
	_add_scale_button(nudge_grid, "−", -1.0)
	_add_scale_button(nudge_grid, "+", 1.0)
	_add_nudge_button(nudge_grid, "←", Vector2(-1, 0))
	_add_nudge_button(nudge_grid, "·", Vector2.ZERO)
	_add_nudge_button(nudge_grid, "→", Vector2(1, 0))
	var reset_button := _compact_button("重置当前")
	reset_button.pressed.connect(_reset_current)
	transform_buttons.append(reset_button)
	nudge_grid.add_child(reset_button)
	var copy_button := _compact_button("复制 JSON")
	copy_button.pressed.connect(_copy_current)
	transform_buttons.append(copy_button)
	nudge_grid.add_child(copy_button)
	_add_nudge_button(nudge_grid, "↙", Vector2(-1, 1))
	_add_nudge_button(nudge_grid, "↓", Vector2(0, 1))
	_add_nudge_button(nudge_grid, "↘", Vector2(1, 1))
	var save_button := _compact_button("保存全部参数")
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_profiles)
	transform_buttons.append(save_button)
	nudge_grid.add_child(save_button)

	controls.add_child(_section_label("当前参数 JSON（可编辑）"))
	output_text = TextEdit.new()
	output_text.custom_minimum_size.y = 172.0
	output_text.editable = true
	output_text.scroll_fit_content_height = false
	output_text.tooltip_text = "可直接修改 position、scale、rotation 和 pair_spacing；修改后点击“应用 JSON”"
	output_text.add_theme_font_size_override("font_size", 12)
	output_text.add_theme_color_override("font_color", Color("d7d2c7"))
	output_text.add_theme_color_override("background_color", Color("091116"))
	output_text.text_changed.connect(_on_output_text_changed)
	controls.add_child(output_text)
	var json_action_row := HBoxContainer.new()
	json_action_row.add_theme_constant_override("separation", 8)
	controls.add_child(json_action_row)
	apply_json_button = _compact_button("应用 JSON")
	apply_json_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_json_button.pressed.connect(_apply_output_json)
	json_action_row.add_child(apply_json_button)
	var reload_json_button := _compact_button("重新载入当前参数")
	reload_json_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reload_json_button.pressed.connect(_update_output)
	json_action_row.add_child(reload_json_button)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("a9b9be"))
	controls.add_child(status_label)

	body_select.item_selected.connect(_on_body_selector_changed)
	edit_group_select.item_selected.connect(_on_edit_group_changed)
	for slot_id in part_selectors:
		var selector: OptionButton = part_selectors[slot_id]
		selector.item_selected.connect(_on_part_selector_changed.bind(String(slot_id)))
	edit_select.item_selected.connect(_on_edit_slot_changed)
	for slot_id in visibility_toggles:
		var toggle: CheckButton = visibility_toggles[slot_id]
		toggle.toggled.connect(_on_visibility_changed.bind(String(slot_id)))
	guides_toggle.toggled.connect(_on_visual_option_changed)
	full_body_toggle.toggled.connect(_on_visual_option_changed)
	eyebrow_above_front_toggle.toggled.connect(_on_visual_option_changed)
	for tint_group in tint_pickers:
		var picker: ColorPickerButton = tint_pickers[tint_group]
		picker.color_changed.connect(_on_color_changed)
	position_x.value_changed.connect(_on_position_fields_changed)
	position_y.value_changed.connect(_on_position_fields_changed)
	scale_x.value_changed.connect(_on_scale_x_changed)
	scale_y.value_changed.connect(_on_scale_y_changed)
	rotation_field.value_changed.connect(_on_rotation_changed)
	pair_spacing.value_changed.connect(_on_pair_spacing_changed)

	import_dialog = FileDialog.new()
	import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.filters = PackedStringArray(["*.png ; PNG 图片"])
	import_dialog.use_native_dialog = true
	import_dialog.file_selected.connect(_on_import_file_selected)
	add_child(import_dialog)

	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = "删除角色配件"
	delete_dialog.ok_button_text = "永久删除"
	delete_dialog.confirmed.connect(_confirm_delete_current)
	add_child(delete_dialog)

	exit_dialog = ConfirmationDialog.new()
	exit_dialog.title = "返回标题画面"
	exit_dialog.dialog_text = "当前适配参数尚未保存。确定放弃这些调整并返回吗？"
	exit_dialog.ok_button_text = "放弃调整"
	exit_dialog.cancel_button_text = "继续编辑"
	exit_dialog.confirmed.connect(func(): exit_requested.emit())
	add_child(exit_dialog)


func _populate_selectors() -> void:
	for family in FAMILIES:
		body_select.add_item(FAMILY_LABELS[family])
		body_select.set_item_metadata(body_select.item_count - 1, family)
	for slot_id in _workbench_slot_ids():
		_rebuild_part_selector(slot_id)


func _group_for_slot(slot_id: String) -> String:
	for group_id in EDIT_GROUP_ORDER:
		var group: Dictionary = EDIT_GROUPS[group_id]
		var slots: Array = group.get("slots", [])
		if slots.has(slot_id):
			return group_id
	return EDIT_GROUP_ORDER[0]


func _current_edit_group_id() -> String:
	if not edit_group_select or edit_group_select.item_count == 0 or edit_group_select.selected < 0:
		return EDIT_GROUP_ORDER[0]
	return String(edit_group_select.get_item_metadata(edit_group_select.selected))


func _rebuild_edit_slot_options(preferred_slot := "") -> void:
	if not edit_select:
		return
	edit_select.clear()
	var group: Dictionary = EDIT_GROUPS.get(_current_edit_group_id(), {})
	var slots: Array = group.get("slots", [])
	var preferred_index := -1
	for slot_id in slots:
		var slot_name := String(slot_id)
		if not CharacterPartSlotsScript.is_enabled(slot_name):
			continue
		var definition := _slot_definition(slot_name)
		edit_select.add_item(String(definition.get("label", slot_name)))
		var item_index := edit_select.item_count - 1
		edit_select.set_item_metadata(item_index, slot_name)
		if slot_name == preferred_slot:
			preferred_index = item_index
	if edit_select.item_count > 0:
		edit_select.select(preferred_index if preferred_index >= 0 else 0)


func _update_group_visibility() -> void:
	var group_id := _current_edit_group_id()
	var group: Dictionary = EDIT_GROUPS.get(group_id, {})
	var group_slots: Array = group.get("slots", [])
	var group_colors: Array = group.get("colors", [])
	if body_selector_row:
		body_selector_row.visible = group_id == "body"
	if edit_selector_row:
		edit_selector_row.visible = not group_slots.is_empty()
	for slot_id in part_selector_rows:
		var row := part_selector_rows[slot_id] as Control
		if row:
			row.visible = group_slots.has(String(slot_id))
	for slot_id in visibility_toggles:
		var toggle := visibility_toggles[slot_id] as Control
		if toggle:
			toggle.visible = group_slots.has(String(slot_id))
	for tint_group in tint_control_nodes:
		var visible := group_colors.has(String(tint_group))
		var nodes: Array = tint_control_nodes[tint_group]
		for node in nodes:
			if node is Control:
				(node as Control).visible = visible
	if eyebrow_above_front_toggle:
		eyebrow_above_front_toggle.visible = group_id == "eyes"
	if extra_pair_toggle:
		extra_pair_toggle.visible = group_id == "extra_layers"


func _rebuild_part_selector(slot_id: String, preferred_id := "", fallback_index := 0) -> void:
	var selector: OptionButton = part_selectors[slot_id]
	selector.clear()
	var preferred_index := -1
	for part in _catalog_items(slot_id):
		var part_id := String(part.get("id", ""))
		selector.add_item(String(part.get("display_name", part_id)))
		var item_index := selector.item_count - 1
		selector.set_item_metadata(item_index, part_id)
		if part_id == preferred_id:
			preferred_index = item_index
	if selector.item_count > 0:
		selector.select(preferred_index if preferred_index >= 0 else mini(fallback_index, selector.item_count - 1))


func _refresh_preview() -> void:
	if not preview:
		return
	var family := _selected_family()
	var body: Texture2D = load("res://assets/character_parts/body/body_%s.png" % family)
	var states: Dictionary = {}
	for slot_id in _workbench_slot_ids():
		var definition := _slot_definition(slot_id)
		var part_id := _selected_part_id(slot_id)
		var part := _catalog_part(slot_id, part_id)
		var draw_order := int(definition.get("draw_order", 0))
		if slot_id == "eye_brow" and eyebrow_above_front_toggle.button_pressed:
			draw_order = int(_slot_definition("hair_front").get("draw_order", 8000)) + 1
		var state := {
			"texture": null,
			"position": Vector2.ZERO,
			"scale": Vector2.ONE,
			"anchor": String(definition.get("anchor", "top_center")),
			"draw_order": draw_order,
			"color": _slot_color(definition),
			"visible": _slot_visible(slot_id),
			"alpha_mask_slot": String(definition.get("alpha_mask_slot", "")),
			"pair_mode": String(part.get("pair_mode", "single")),
			"source_side": String(part.get("source_side", "screen_left")),
			"pair_anchor": _vector2_data(part.get("pair_anchor", []), Vector2(-1.0, -1.0)),
			"pair_spacing": float(part.get("default_pair_spacing", 0.0)),
			"rotation_degrees": 0.0,
		}
		if not part_id.is_empty():
			var entry := _ensure_profile(family, slot_id, part_id)
			var transform := _entry_transform(entry)
			state["texture"] = _load_part_texture(slot_id, part_id)
			state["position"] = transform["position"]
			state["scale"] = transform["scale"]
			state["rotation_degrees"] = transform["rotation_degrees"]
			state["pair_spacing"] = float(entry.get("pair_spacing", state["pair_spacing"]))
		states[slot_id] = state
	preview.edit_slot_id = "" if _current_edit_group_id() == "body" else edit_slot_id
	preview.show_guides = guides_toggle.button_pressed
	preview.full_body_view = full_body_toggle.button_pressed
	preview.skin_color = skin_picker.color
	preview.set_content(body, states)
	_update_import_button()
	_sync_controls()


func _slot_definition(slot_id: String) -> Dictionary:
	return CharacterPartExternalStorageScript.writable_definition(CharacterPartSlotsScript.definition(slot_id))


func _workbench_slot_ids() -> Array[String]:
	var result := CharacterPartSlotsScript.enabled_slot_ids()
	result.append(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	return result


func _catalog_document(slot_id: String) -> Dictionary:
	var path := String(_slot_definition(slot_id).get("catalog_path", ""))
	return catalog_documents.get(path, {})


func _profile_document(slot_id: String) -> Dictionary:
	var path := String(_slot_definition(slot_id).get("profile_path", ""))
	return profile_documents.get(path, {})


func _catalog_items(slot_id: String) -> Array:
	var definition := _slot_definition(slot_id)
	var document := _catalog_document(slot_id)
	var items = document.get(String(definition.get("catalog_key", "")), [])
	return items if items is Array else []


func _catalog_part(slot_id: String, part_id: String) -> Dictionary:
	for part in _catalog_items(slot_id):
		if part is Dictionary and String(part.get("id", "")) == part_id:
			return part
	return {}


func _canonical_path(slot_id: String, part_id: String) -> String:
	var part := _catalog_part(slot_id, part_id)
	if part.is_empty():
		return ""
	var path := String(part.get("canonical", ""))
	if path.begins_with("res://") or path.begins_with(CharacterPartExternalStorageScript.EXTERNAL_ASSETS_PREFIX) or path.is_absolute_path():
		return path
	return "res://" + path


func _load_part_texture(slot_id: String, part_id: String) -> Texture2D:
	var path := _canonical_path(slot_id, part_id)
	if path.is_empty():
		return null
	if _runtime_textures.has(path):
		return _runtime_textures[path]
	if path.begins_with("res://"):
		var imported := load(path) as Texture2D
		if imported:
			return imported
	var image := Image.load_from_file(CharacterPartExternalStorageScript.resolve_asset_path(path))
	if image and not image.is_empty():
		var runtime_texture := ImageTexture.create_from_image(image)
		_runtime_textures[path] = runtime_texture
		return runtime_texture
	return null


func _selected_family() -> String:
	if body_select.item_count == 0 or body_select.selected < 0:
		return FAMILIES[0]
	return String(body_select.get_item_metadata(body_select.selected))


func _selected_part_id(slot_id: String) -> String:
	if not part_selectors.has(slot_id):
		return ""
	var selector: OptionButton = part_selectors[slot_id]
	if selector.item_count == 0 or selector.selected < 0:
		return ""
	return String(selector.get_item_metadata(selector.selected))


func _slot_visible(slot_id: String) -> bool:
	if not visibility_toggles.has(slot_id):
		return true
	var toggle: CheckButton = visibility_toggles[slot_id]
	return toggle.button_pressed


func _slot_color(definition: Dictionary) -> Color:
	var color := Color.WHITE
	var tint_group := String(definition.get("tint_group", "none"))
	if tint_pickers.has(tint_group):
		var picker: ColorPickerButton = tint_pickers[tint_group]
		color = picker.color
	var shade := float(definition.get("shade", 0.0))
	return color.darkened(shade) if shade > 0.0 else color


func _ensure_profile(family: String, slot_id: String, part_id: String) -> Dictionary:
	var definition := _slot_definition(slot_id)
	var catalog_key := String(definition.get("catalog_key", ""))
	var document := _profile_document(slot_id)
	if not document.has("profiles") or document["profiles"] is not Dictionary:
		document["profiles"] = {}
	var root: Dictionary = document["profiles"]
	if not root.has(family) or root[family] is not Dictionary:
		root[family] = {}
	var family_profiles: Dictionary = root[family]
	if not family_profiles.has(catalog_key) or family_profiles[catalog_key] is not Dictionary:
		family_profiles[catalog_key] = {}
	var slot_profiles: Dictionary = family_profiles[catalog_key]
	var defaults := _default_profile(family, slot_id, part_id)
	if not slot_profiles.has(part_id) or slot_profiles[part_id] is not Dictionary:
		slot_profiles[part_id] = defaults
	var entry: Dictionary = slot_profiles[part_id]
	for key in defaults:
		if not entry.has(key):
			entry[key] = defaults[key]
	return entry


func _default_profile(family: String, slot_id: String, part_id: String) -> Dictionary:
	var definition := _slot_definition(slot_id)
	var part := _catalog_part(slot_id, part_id)
	var offset_data: Array = part.get("default_offset", definition.get("default_offset", [0.0, 0.0]))
	var scale_data: Array = part.get("default_scale", definition.get("default_scale", [1.0, 1.0]))
	var base := _family_anchor(family, String(definition.get("family_anchor", "head_top")))
	var result := {
		"position": [base.x + float(offset_data[0]), base.y + float(offset_data[1])],
		"scale": [float(scale_data[0]), float(scale_data[1])],
		"rotation": 0.0,
	}
	if String(part.get("pair_mode", "single")) == "mirror_x":
		result["pair_spacing"] = float(part.get("default_pair_spacing", 0.0))
	return result


func _family_anchor(family: String, anchor_group: String) -> Vector2:
	match anchor_group:
		"body_top":
			return Vector2(512.0, 0.0)
		"eye_line":
			return Vector2(512.0, float(EYE_LINES.get(family, HEAD_TOPS.get(family, 0.0))))
		"eyebrow_line":
			return Vector2(512.0, float(EYEBROW_LINES.get(family, HEAD_TOPS.get(family, 0.0))))
		"nose_center":
			return Vector2(512.0, float(NOSE_CENTERS.get(family, HEAD_TOPS.get(family, 0.0))))
		"mouth_center":
			return Vector2(512.0, float(MOUTH_CENTERS.get(family, HEAD_TOPS.get(family, 0.0))))
		_:
			# Uncalibrated extension slots fall back to the head-top landmark.
			return Vector2(512.0, float(HEAD_TOPS.get(family, 0.0)))


func _entry_transform(entry: Dictionary) -> Dictionary:
	var position: Array = entry.get("position", [512.0, 0.0])
	var layer_scale: Array = entry.get("scale", [1.0, 1.0])
	return {
		"position": Vector2(float(position[0]), float(position[1])),
		"scale": Vector2(float(layer_scale[0]), float(layer_scale[1])),
		"rotation_degrees": float(entry.get("rotation", 0.0)),
	}


func _vector2_data(value, fallback: Vector2) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


func _current_entry() -> Dictionary:
	if _current_edit_group_id() == "body":
		return {}
	var part_id := _selected_part_id(edit_slot_id)
	if part_id.is_empty():
		return {}
	return _ensure_profile(_selected_family(), edit_slot_id, part_id)


func _linked_slot_ids(slot_id: String) -> Array[String]:
	var result: Array[String] = []
	if EYE_COMPOSITE_SLOT_IDS.has(slot_id):
		for eye_slot_id in EYE_COMPOSITE_SLOT_IDS:
			if not _selected_part_id(eye_slot_id).is_empty():
				result.append(eye_slot_id)
		return result
	var transform_group := String(_slot_definition(slot_id).get("transform_group", ""))
	if transform_group.is_empty():
		return result
	for candidate in _workbench_slot_ids():
		if (
			String(_slot_definition(candidate).get("transform_group", "")) == transform_group
			and not _selected_part_id(candidate).is_empty()
		):
			result.append(candidate)
	return result


func _sync_controls() -> void:
	var entry := _current_entry()
	var has_part := not entry.is_empty()
	_set_transform_controls_enabled(has_part)
	if apply_json_button:
		apply_json_button.disabled = not has_part
	delete_button.disabled = not has_part
	if not has_part:
		output_text.text = "当前槽位没有可编辑配件"
		return
	_syncing_controls = true
	var transform := _entry_transform(entry)
	var position: Vector2 = transform["position"]
	var layer_scale: Vector2 = transform["scale"]
	position_x.set_value_no_signal(position.x)
	position_y.set_value_no_signal(position.y)
	scale_x.set_value_no_signal(layer_scale.x)
	scale_y.set_value_no_signal(layer_scale.y)
	rotation_field.set_value_no_signal(float(transform["rotation_degrees"]))
	pair_spacing.set_value_no_signal(float(entry.get("pair_spacing", 0.0)))
	if extra_pair_toggle and edit_slot_id == CharacterPartSlotsScript.EXTRA_LAYER_ID:
		var extra_part := _catalog_part(edit_slot_id, _selected_part_id(edit_slot_id))
		extra_pair_toggle.set_pressed_no_signal(String(extra_part.get("pair_mode", "single")) == "mirror_x")
	_syncing_controls = false
	_update_output()


func _set_transform_controls_enabled(enabled: bool) -> void:
	position_x.editable = enabled
	position_y.editable = enabled
	scale_x.editable = enabled
	scale_y.editable = enabled
	rotation_field.editable = enabled
	var current_part := _catalog_part(edit_slot_id, _selected_part_id(edit_slot_id))
	var pair_enabled := enabled and String(current_part.get("pair_mode", "single")) == "mirror_x"
	pair_spacing.editable = pair_enabled
	uniform_toggle.disabled = not enabled
	var has_linked_slots := enabled and _linked_slot_ids(edit_slot_id).size() > 1
	linked_toggle.text = (
		"临时联动眼睛三层"
		if EYE_COMPOSITE_SLOT_IDS.has(edit_slot_id)
		else "临时联动同组图层"
	)
	linked_toggle.visible = has_linked_slots
	linked_toggle.disabled = not has_linked_slots
	nudge_step.editable = enabled
	scale_step.editable = enabled
	for button in transform_buttons:
		button.disabled = not enabled


func _write_current(position: Vector2, layer_scale: Vector2, rotation_value: float) -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var previous := _entry_transform(entry)
	var position_delta: Vector2 = position - previous["position"]
	var previous_scale: Vector2 = previous["scale"]
	var rotation_delta := rotation_value - float(previous["rotation_degrees"])
	var scale_ratio := Vector2(
		layer_scale.x / maxf(previous_scale.x, 0.0001),
		layer_scale.y / maxf(previous_scale.y, 0.0001)
	)
	if linked_toggle.button_pressed and not linked_toggle.disabled:
		for slot_id in _linked_slot_ids(edit_slot_id):
			if slot_id == edit_slot_id:
				continue
			var linked_part_id := _selected_part_id(slot_id)
			var linked_entry := _ensure_profile(_selected_family(), slot_id, linked_part_id)
			var linked_transform := _entry_transform(linked_entry)
			var linked_position: Vector2 = linked_transform["position"] + position_delta
			var linked_scale: Vector2 = linked_transform["scale"] * scale_ratio
			var linked_rotation := float(linked_transform["rotation_degrees"]) + rotation_delta
			linked_entry["position"] = [_rounded(linked_position.x), _rounded(linked_position.y)]
			linked_entry["scale"] = [_rounded(linked_scale.x), _rounded(linked_scale.y)]
			linked_entry["rotation"] = _rounded(linked_rotation)
	entry["position"] = [_rounded(position.x), _rounded(position.y)]
	entry["scale"] = [_rounded(layer_scale.x), _rounded(layer_scale.y)]
	entry["rotation"] = _rounded(rotation_value)
	_mark_dirty()
	_refresh_preview()


func _on_body_selector_changed(_index: int) -> void:
	_refresh_preview()


func _on_part_selector_changed(_index: int, _slot_id: String) -> void:
	_refresh_preview()


func _on_edit_slot_changed(index: int) -> void:
	var slot_id := String(edit_select.get_item_metadata(index))
	if not CharacterPartSlotsScript.is_enabled(slot_id):
		return
	edit_slot_id = slot_id
	_refresh_preview()


func _on_edit_group_changed(_index: int) -> void:
	_rebuild_edit_slot_options()
	_update_group_visibility()
	if edit_select.item_count == 0 or edit_select.selected < 0:
		_refresh_preview()
		return
	edit_slot_id = String(edit_select.get_item_metadata(edit_select.selected))
	_refresh_preview()


func _on_visibility_changed(_enabled: bool, _slot_id: String) -> void:
	_refresh_preview()


func _on_visual_option_changed(_enabled: bool) -> void:
	_refresh_preview()


func _on_color_changed(_color: Color) -> void:
	_refresh_preview()


func _begin_import_current() -> void:
	if _current_edit_group_id() == "body":
		return
	_begin_import(edit_slot_id)


func _update_import_button() -> void:
	if not import_button:
		return
	if _current_edit_group_id() == "body":
		import_button.text = "身体素材暂不支持导入"
		import_button.disabled = true
		import_button.tooltip_text = "身体类别当前只负责切换六种体型与肤色"
		return
	var definition := _slot_definition(edit_slot_id)
	var label := String(definition.get("label", edit_slot_id))
	import_button.text = "导入当前：%s" % label
	import_button.disabled = not bool(definition.get("import_enabled", false))
	import_button.tooltip_text = "导入图片并登记到%s槽位" % label


func _begin_import(slot_id: String) -> void:
	var definition := _slot_definition(slot_id)
	if not bool(definition.get("import_enabled", false)):
		status_label.text = "%s槽位尚未开放导入" % String(definition.get("label", slot_id))
		return
	_pending_import_slot = slot_id
	import_dialog.title = "导入为%s" % String(definition.get("label", slot_id))
	import_dialog.popup_centered_ratio(0.72)


func _on_import_file_selected(source_path: String) -> void:
	var definition := _slot_definition(_pending_import_slot)
	var processor := String(definition.get("import_processor", ""))
	var prepared: Dictionary = CharacterPartAssetImporterScript.prepare_png(source_path, processor)
	if not bool(prepared.get("ok", false)):
		status_label.text = "导入失败：%s" % String(prepared.get("message", "未知错误"))
		return

	var image: Image = prepared["image"]
	var display_name := source_path.get_file().get_basename().strip_edges()
	if display_name.is_empty():
		display_name = "Imported part"
	var catalog_key := String(definition.get("catalog_key", _pending_import_slot))
	var fallback_id := "%s_custom_%02d" % [catalog_key, _catalog_items(_pending_import_slot).size() + 1]
	var part_id := CharacterPartAssetImporterScript.normalized_id(display_name, fallback_id)
	part_id = _unique_part_id(_pending_import_slot, part_id)
	var item_number := _catalog_items(_pending_import_slot).size() + 1
	var filename := "%s_%02d_%s.png" % [
		String(definition.get("filename_prefix", _pending_import_slot)),
		item_number,
		part_id,
	]
	var canonical_root := String(definition.get("canonical_root", ""))
	var destination := "%s/%s" % [canonical_root, filename]

	var directory_error := DirAccess.make_dir_recursive_absolute(CharacterPartExternalStorageScript.resolve_asset_path(canonical_root))
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		status_label.text = "导入失败：无法创建 canonical 目录（%s）" % error_string(directory_error)
		return
	var save_error := image.save_png(CharacterPartExternalStorageScript.resolve_asset_path(destination))
	if save_error != OK:
		status_label.text = "导入失败：无法写入 PNG（%s）" % error_string(save_error)
		return

	var initial_scale := CharacterPartAssetImporterScript.suggested_scale(definition, image.get_size())
	var default_offset: Array = definition.get("default_offset", [0.0, 0.0])
	var catalog_entry := {
		"id": part_id,
		"display_name": display_name,
		"canonical": CharacterPartExternalStorageScript.catalog_asset_path(destination),
		"slot": _pending_import_slot,
		"default_offset": [float(default_offset[0]), float(default_offset[1])],
		"default_scale": [_rounded(initial_scale), _rounded(initial_scale)],
		"source": "workbench_import",
	}
	if _pending_import_slot == CharacterPartSlotsScript.EXTRA_LAYER_ID and extra_pair_toggle.button_pressed:
		catalog_entry["pair_mode"] = "mirror_x"
		catalog_entry["source_side"] = "screen_left"
		catalog_entry["pair_anchor"] = [image.get_width() * 0.5, image.get_height() * 0.5]
		catalog_entry["default_pair_spacing"] = _rounded(maxf(100.0, image.get_width() * initial_scale * 1.2))
	var import_pair_mode := String(definition.get(
		"import_pair_mode",
		"mirror_x" if processor == "aligned_layer_set" else "single"
	))
	if import_pair_mode == "mirror_x":
		catalog_entry["set_id"] = part_id
		catalog_entry["pair_mode"] = "mirror_x"
		catalog_entry["source_side"] = "screen_left"
		catalog_entry["pair_anchor"] = [image.get_width() * 0.5, image.get_height() * 0.5]
		catalog_entry["default_pair_spacing"] = _rounded(
			image.get_width() * initial_scale * float(definition.get("pair_spacing_factor", 1.144))
		)
	_catalog_items(_pending_import_slot).append(catalog_entry)
	for family in FAMILIES:
		_ensure_profile(family, _pending_import_slot, part_id)

	_runtime_textures[destination] = ImageTexture.create_from_image(image)
	_rebuild_part_selector(_pending_import_slot, part_id)
	edit_slot_id = _pending_import_slot
	_select_edit_slot(edit_slot_id)
	var toggle: CheckButton = visibility_toggles[edit_slot_id]
	toggle.button_pressed = true

	if not _write_slot_documents(_pending_import_slot):
		return
	_refresh_preview()
	var source_size: Vector2i = prepared["source_size"]
	var cropped_size: Vector2i = prepared["cropped_size"]
	status_label.text = "已导入%s %s：%s → %s，并创建六体型参数" % [
		String(definition.get("label", edit_slot_id)),
		display_name,
		"%d×%d" % [source_size.x, source_size.y],
		"%d×%d" % [cropped_size.x, cropped_size.y],
	]


func _unique_part_id(slot_id: String, requested_id: String) -> String:
	var candidate := requested_id
	var suffix := 2
	while not _catalog_part(slot_id, candidate).is_empty():
		candidate = "%s_%d" % [requested_id, suffix]
		suffix += 1
	return candidate


func _select_edit_slot(slot_id: String) -> void:
	var target_group := _group_for_slot(slot_id)
	for group_index in edit_group_select.item_count:
		if String(edit_group_select.get_item_metadata(group_index)) == target_group:
			edit_group_select.select(group_index)
			break
	_rebuild_edit_slot_options(slot_id)
	_update_group_visibility()
	for index in edit_select.item_count:
		if String(edit_select.get_item_metadata(index)) == slot_id:
			edit_select.select(index)
			return


func _request_delete_current() -> void:
	var part_id := _selected_part_id(edit_slot_id)
	var part := _catalog_part(edit_slot_id, part_id)
	if part.is_empty():
		status_label.text = "当前槽位没有可删除的配件"
		return
	var definition := _slot_definition(edit_slot_id)
	var canonical_path := _canonical_path(edit_slot_id, part_id)
	if not _is_managed_asset_path(edit_slot_id, canonical_path):
		status_label.text = "拒绝删除：素材路径不在该槽位的 canonical 目录内"
		return
	_pending_delete = {
		"slot_id": edit_slot_id,
		"part_id": part_id,
		"display_name": String(part.get("display_name", part_id)),
		"canonical_path": canonical_path,
		"selector_index": (part_selectors[edit_slot_id] as OptionButton).selected,
	}
	delete_dialog.dialog_text = (
		"确认永久删除%s“%s”？\n\n"
		+ "将同步删除：\n"
		+ "• 配件目录中的登记\n"
		+ "• 六种体型的适配参数\n"
		+ "• canonical PNG 与导入边车文件\n\n"
		+ "%s\n\n此操作不能在工作台中撤销。"
	) % [
		String(definition.get("label", edit_slot_id)),
		String(_pending_delete["display_name"]),
		canonical_path,
	]
	delete_dialog.popup_centered(Vector2i(560, 340))


func _confirm_delete_current() -> void:
	if _pending_delete.is_empty():
		return
	var slot_id := String(_pending_delete.get("slot_id", ""))
	var part_id := String(_pending_delete.get("part_id", ""))
	var canonical_path := String(_pending_delete.get("canonical_path", ""))
	var fallback_index := int(_pending_delete.get("selector_index", 0))
	var display_name := String(_pending_delete.get("display_name", part_id))
	_pending_delete.clear()
	if not CharacterPartSlotsScript.is_enabled(slot_id) or _catalog_part(slot_id, part_id).is_empty():
		status_label.text = "删除取消：配件目录已发生变化"
		return
	if not _is_managed_asset_path(slot_id, canonical_path):
		status_label.text = "删除取消：素材路径安全检查失败"
		return

	var definition := _slot_definition(slot_id)
	var catalog_path := String(definition.get("catalog_path", ""))
	var profile_path := String(definition.get("profile_path", ""))
	var catalog_key := String(definition.get("catalog_key", ""))
	var catalog_backup: Dictionary = (catalog_documents[catalog_path] as Dictionary).duplicate(true)
	var profile_backup: Dictionary = (profile_documents[profile_path] as Dictionary).duplicate(true)
	var result: Dictionary = CharacterPartCatalogOpsScript.remove_part(
		catalog_documents[catalog_path],
		profile_documents[profile_path],
		FAMILIES,
		catalog_key,
		part_id
	)
	if not bool(result.get("ok", false)):
		status_label.text = "删除失败：%s" % String(result.get("message", "目录更新失败"))
		return
	if not _write_catalog_document(catalog_path) or not _write_profile_document(profile_path):
		catalog_documents[catalog_path] = catalog_backup
		profile_documents[profile_path] = profile_backup
		_write_json_file(catalog_path, catalog_backup)
		_write_json_file(profile_path, profile_backup)
		status_label.text = "删除失败：无法同步保存目录和参数，已尝试恢复原数据"
		return

	_runtime_textures.erase(canonical_path)
	var asset_error := _remove_managed_file(canonical_path)
	var sidecar_error := _remove_managed_file(canonical_path + ".import")
	_rebuild_part_selector(slot_id, "", fallback_index)
	_refresh_preview()
	if asset_error == OK and sidecar_error == OK:
		status_label.text = "已删除%s %s，并清理 %d 份体型参数" % [
			String(definition.get("label", slot_id)),
			display_name,
			int(result.get("removed_profiles", 0)),
		]
	else:
		status_label.text = "目录与参数已删除；素材文件未能完全移除，请检查：%s" % canonical_path


func _is_managed_asset_path(slot_id: String, path: String) -> bool:
	if path.is_empty() or not path.ends_with(".png") or path.contains(".."):
		return false
	var root := String(_slot_definition(slot_id).get("canonical_root", "")).simplify_path()
	var normalized := path.simplify_path()
	var managed_root := root.begins_with("res://assets/character_parts/") or root.begins_with(CharacterPartExternalStorageScript.EXTERNAL_ASSETS_PREFIX + "character_parts/")
	return managed_root and normalized.begins_with(root + "/")


func _remove_managed_file(path: String) -> Error:
	var absolute := CharacterPartExternalStorageScript.resolve_asset_path(path)
	if not FileAccess.file_exists(absolute):
		return OK
	return DirAccess.remove_absolute(absolute)


func _on_position_fields_changed(_value: float) -> void:
	if _syncing_controls:
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	_write_current(
		Vector2(position_x.value, position_y.value),
		transform["scale"],
		float(transform["rotation_degrees"])
	)


func _on_scale_x_changed(value: float) -> void:
	if _syncing_controls:
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	var new_scale := Vector2(value, value if uniform_toggle.button_pressed else transform["scale"].y)
	_write_current(transform["position"], new_scale, float(transform["rotation_degrees"]))


func _on_scale_y_changed(value: float) -> void:
	if _syncing_controls:
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	var new_scale := Vector2(value if uniform_toggle.button_pressed else transform["scale"].x, value)
	_write_current(transform["position"], new_scale, float(transform["rotation_degrees"]))


func _on_rotation_changed(value: float) -> void:
	if _syncing_controls:
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	_write_current(transform["position"], transform["scale"], value)


func _on_pair_spacing_changed(value: float) -> void:
	if _syncing_controls:
		return
	var part := _catalog_part(edit_slot_id, _selected_part_id(edit_slot_id))
	if String(part.get("pair_mode", "single")) != "mirror_x":
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	entry["pair_spacing"] = _rounded(value)
	if linked_toggle.button_pressed and not linked_toggle.disabled:
		for slot_id in _linked_slot_ids(edit_slot_id):
			if slot_id == edit_slot_id:
				continue
			var linked_part_id := _selected_part_id(slot_id)
			var linked_part := _catalog_part(slot_id, linked_part_id)
			if String(linked_part.get("pair_mode", "single")) != "mirror_x":
				continue
			var linked_entry := _ensure_profile(_selected_family(), slot_id, linked_part_id)
			linked_entry["pair_spacing"] = _rounded(value)
	_mark_dirty()
	_refresh_preview()


func _on_extra_pair_mode_changed(enabled: bool) -> void:
	if _current_edit_group_id() != "extra_layers":
		return
	var part_id := _selected_part_id(CharacterPartSlotsScript.EXTRA_LAYER_ID)
	var part := _catalog_part(CharacterPartSlotsScript.EXTRA_LAYER_ID, part_id)
	if part.is_empty():
		# Keep the chosen value as an import preset when the catalog is empty.
		return
	part["pair_mode"] = "mirror_x" if enabled else "single"
	if enabled:
		part["source_side"] = "screen_left"
		var texture := _load_part_texture(CharacterPartSlotsScript.EXTRA_LAYER_ID, part_id)
		if texture:
			part["pair_anchor"] = [texture.get_width() * 0.5, texture.get_height() * 0.5]
		if not part.has("default_pair_spacing"):
			part["default_pair_spacing"] = 100.0
		for family in FAMILIES:
			var entry := _ensure_profile(family, CharacterPartSlotsScript.EXTRA_LAYER_ID, part_id)
			if not entry.has("pair_spacing"):
				entry["pair_spacing"] = float(part["default_pair_spacing"])
	_mark_dirty()
	_refresh_preview()


func _on_preview_move_requested(delta: Vector2) -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	_write_current(
		transform["position"] + delta,
		transform["scale"],
		float(transform["rotation_degrees"])
	)


func _on_preview_scale_requested(factor: float) -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	_write_current(
		transform["position"],
		transform["scale"] * factor,
		float(transform["rotation_degrees"])
	)


func _nudge(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		return
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	_write_current(
		transform["position"] + direction * float(nudge_step.value),
		transform["scale"],
		float(transform["rotation_degrees"])
	)
	preview.grab_focus()


func _scale_by_step(direction: float) -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var transform := _entry_transform(entry)
	var amount := float(scale_step.value) * direction
	var new_scale: Vector2 = transform["scale"] + Vector2(amount, amount)
	new_scale.x = maxf(new_scale.x, 0.01)
	new_scale.y = maxf(new_scale.y, 0.01)
	_write_current(transform["position"], new_scale, float(transform["rotation_degrees"]))
	preview.grab_focus()


func _reset_current() -> void:
	var part_id := _selected_part_id(edit_slot_id)
	var entry := _current_entry()
	if part_id.is_empty() or entry.is_empty():
		return
	var reset_slots: Array[String] = [edit_slot_id]
	if linked_toggle.button_pressed and not linked_toggle.disabled:
		reset_slots = _linked_slot_ids(edit_slot_id)
	for slot_id in reset_slots:
		var slot_part_id := _selected_part_id(slot_id)
		var slot_entry := _ensure_profile(_selected_family(), slot_id, slot_part_id)
		slot_entry.clear()
		slot_entry.merge(_default_profile(_selected_family(), slot_id, slot_part_id))
	_mark_dirty()
	_refresh_preview()


func _copy_current() -> void:
	if _current_entry().is_empty():
		return
	DisplayServer.clipboard_set(output_text.text)
	status_label.text = "已复制当前参数 JSON"


func _on_output_text_changed() -> void:
	if _syncing_output_text or not status_label:
		return
	status_label.text = "JSON 已修改，点击“应用 JSON”后才会写入当前适配参数"


func _apply_output_json() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		status_label.text = "当前槽位没有可应用 JSON 的配件"
		return
	var parser := JSON.new()
	var parse_error := parser.parse(output_text.text)
	if parse_error != OK:
		status_label.text = "JSON 解析失败（第 %d 行）：%s" % [
			parser.get_error_line(),
			parser.get_error_message(),
		]
		return
	var value = parser.data
	if value is not Dictionary:
		status_label.text = "JSON 应为对象，不能是数组或单个数值"
		return
	var payload: Dictionary = value
	var context_error := _json_context_error(payload)
	if not context_error.is_empty():
		status_label.text = context_error
		return
	var validation := _validated_json_transform(payload)
	if not bool(validation.get("ok", false)):
		status_label.text = "JSON 参数无效：%s" % String(validation.get("message", "未知错误"))
		return
	_write_current(
		validation["position"],
		validation["scale"],
		float(validation["rotation"])
	)
	if validation.has("pair_spacing"):
		_on_pair_spacing_changed(float(validation["pair_spacing"]))
	_update_output()
	status_label.text = "已应用 JSON 到当前体型与部件"


func _json_context_error(payload: Dictionary) -> String:
	var expected := {
		"family": _selected_family(),
		"slot": edit_slot_id,
		"part": _selected_part_id(edit_slot_id),
	}
	for key in expected:
		if payload.has(key) and String(payload[key]) != String(expected[key]):
			return "JSON 中的 %s 与当前选择不一致；请重新载入当前参数后再编辑" % key
	return ""


func _validated_json_transform(payload: Dictionary) -> Dictionary:
	for key in ["position", "scale"]:
		var pair = payload.get(key, null)
		if pair is not Array or pair.size() < 2 or not _is_json_number(pair[0]) or not _is_json_number(pair[1]):
			return {"ok": false, "message": "%s 必须是包含两个数字的数组" % key}
	if not _is_json_number(payload.get("rotation", null)):
		return {"ok": false, "message": "rotation 必须是数字"}
	var position_data: Array = payload["position"]
	var scale_data: Array = payload["scale"]
	var layer_scale := Vector2(float(scale_data[0]), float(scale_data[1]))
	if layer_scale.x <= 0.0 or layer_scale.y <= 0.0:
		return {"ok": false, "message": "scale 的两个值都必须大于 0"}
	var result := {
		"ok": true,
		"position": Vector2(float(position_data[0]), float(position_data[1])),
		"scale": layer_scale,
		"rotation": float(payload["rotation"]),
	}
	if payload.has("pair_spacing"):
		if not _is_json_number(payload["pair_spacing"]) or float(payload["pair_spacing"]) < 0.0:
			return {"ok": false, "message": "pair_spacing 必须是大于等于 0 的数字"}
		var current_part := _catalog_part(edit_slot_id, _selected_part_id(edit_slot_id))
		if String(current_part.get("pair_mode", "single")) != "mirror_x":
			return {"ok": false, "message": "当前部件不是镜像双件，不能设置 pair_spacing"}
		result["pair_spacing"] = float(payload["pair_spacing"])
	return result


func _is_json_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _save_profiles() -> void:
	_materialize_all_profiles()
	for catalog_path in catalog_documents:
		if not _write_catalog_document(String(catalog_path)):
			return
	for profile_path in profile_documents:
		if not _write_profile_document(String(profile_path)):
			return
	_has_unsaved_changes = false
	status_label.text = "已保存全部角色配件适配参数"
	_update_output()


func _write_slot_documents(slot_id: String) -> bool:
	var definition := _slot_definition(slot_id)
	return (
		_write_catalog_document(String(definition.get("catalog_path", "")))
		and _write_profile_document(String(definition.get("profile_path", "")))
	)


func _write_catalog_document(path: String) -> bool:
	if not catalog_documents.has(path):
		return false
	var document: Dictionary = catalog_documents[path]
	if not document.has("schema_version"):
		document["schema_version"] = 1
	return _write_json_file(path, document)


func _write_profile_document(path: String) -> bool:
	if not profile_documents.has(path):
		return false
	var document: Dictionary = profile_documents[path]
	document["schema_version"] = int(document.get("schema_version", 1))
	document["canvas"] = document.get("canvas", {"width": 1024, "height": 1536})
	if not document.has("anchor_convention"):
		document["anchor_convention"] = "per_slot"
	return _write_json_file(path, document)


func _write_json_file(path: String, payload: Dictionary) -> bool:
	var directory_error := CharacterPartExternalStorageScript.ensure_parent_directory(path)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		if status_label:
			status_label.text = "保存失败：无法创建目录（%s）" % error_string(directory_error)
		return false
	var file := FileAccess.open(CharacterPartExternalStorageScript.resolve_asset_path(path), FileAccess.WRITE)
	if file == null:
		if status_label:
			status_label.text = "保存失败：%s（%s）" % [path, error_string(FileAccess.get_open_error())]
		return false
	file.store_string(JSON.stringify(payload, "\t", false) + "\n")
	file.close()
	return true


func _materialize_all_profiles() -> void:
	for family in FAMILIES:
		for slot_id in _workbench_slot_ids():
			for part in _catalog_items(slot_id):
				_ensure_profile(family, slot_id, String(part.get("id", "")))


func _mark_dirty() -> void:
	_has_unsaved_changes = true
	status_label.text = "参数已修改，尚未保存"


func _request_exit() -> void:
	if _has_unsaved_changes and exit_dialog:
		exit_dialog.popup_centered(Vector2i(460, 180))
		return
	exit_requested.emit()


func _update_output() -> void:
	if not output_text:
		return
	var entry := _current_entry()
	if entry.is_empty():
		_syncing_output_text = true
		output_text.text = "当前槽位没有可编辑配件"
		_syncing_output_text = false
		return
	var definition := _slot_definition(edit_slot_id)
	var payload := {
		"family": _selected_family(),
		"slot": edit_slot_id,
		"storage_key": String(definition.get("catalog_key", "")),
		"part": _selected_part_id(edit_slot_id),
		"position": entry["position"],
		"scale": entry["scale"],
		"rotation": float(entry.get("rotation", 0.0)),
	}
	var current_part := _catalog_part(edit_slot_id, _selected_part_id(edit_slot_id))
	if entry.has("pair_spacing") and String(current_part.get("pair_mode", "single")) == "mirror_x":
		payload["pair_spacing"] = entry["pair_spacing"]
	_syncing_output_text = true
	output_text.text = JSON.stringify(payload, "\t", false)
	_syncing_output_text = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		_request_exit()
		get_viewport().set_input_as_handled()
		return
	if not preview:
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	if not key_event.pressed or key_event.echo:
		return
	var multiplier := 10.0 if key_event.shift_pressed else 1.0
	match key_event.keycode:
		KEY_LEFT:
			_nudge(Vector2.LEFT * multiplier)
		KEY_RIGHT:
			_nudge(Vector2.RIGHT * multiplier)
		KEY_UP:
			_nudge(Vector2.UP * multiplier)
		KEY_DOWN:
			_nudge(Vector2.DOWN * multiplier)


func _option_row(parent: VBoxContainer, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := _small_label(label_text)
	label.custom_minimum_size.x = 78.0
	row.add_child(label)
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(option)
	return option


func _add_color_picker(
	parent: GridContainer,
	label_text: String,
	tint_group: String,
	initial_color: Color
) -> ColorPickerButton:
	var label := _small_label(label_text)
	parent.add_child(label)
	var picker := ColorPickerButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.color = initial_color
	picker.custom_minimum_size = Vector2(55.0, 30.0)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(picker)
	tint_pickers[tint_group] = picker
	tint_control_nodes[tint_group] = [label, picker]
	return picker


func _spin_field(parent: GridContainer, label_text: String, minimum: float, maximum: float, step_value: float) -> SpinBox:
	parent.add_child(_small_label(label_text))
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step_value
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin


func _add_nudge_button(parent: GridContainer, text: String, direction: Vector2) -> void:
	var button := _compact_button(text)
	button.pressed.connect(_nudge.bind(direction))
	transform_buttons.append(button)
	parent.add_child(button)


func _add_scale_button(parent: GridContainer, text: String, direction: float) -> void:
	var button := _compact_button(text)
	button.tooltip_text = "缩小" if direction < 0.0 else "放大"
	button.pressed.connect(_scale_by_step.bind(direction))
	transform_buttons.append(button)
	parent.add_child(button)


func _compact_button(text: String) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.text = text
	button.custom_minimum_size = Vector2(62.0, 34.0)
	button.add_theme_stylebox_override("normal", _panel_style(Color("1c292f"), Color("4f626b"), 5))
	button.add_theme_stylebox_override("hover", _panel_style(Color("33434a"), Color("d1a862"), 5))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("0c1418"), Color("d1a862"), 5))
	return button


func _danger_button(text: String) -> Button:
	var button := _compact_button(text)
	button.add_theme_color_override("font_color", Color("f3c2ba"))
	button.add_theme_stylebox_override("normal", _panel_style(Color("382126"), Color("92545b"), 5))
	button.add_theme_stylebox_override("hover", _panel_style(Color("573037"), Color("d78678"), 5))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("261419"), Color("d78678"), 5))
	return button


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("d8c59d"))
	return label


func _small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color("b9c2c4"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _panel_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _rounded(value: float) -> float:
	return roundf(value * 1000.0) / 1000.0
