extends Control
class_name CharacterInformationLayer

const CharacterPortraitScript = preload("res://game/characters/character_portrait.gd")
const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterHealthSystemScript = preload("res://game/systems/character_health_system.gd")

## Read-only character information presenter used by the conversation demo.
## It never owns or mutates character data: every opening reads the current
## ShelterCharacter and ShelterState values again.

signal details_closed

const HOVER_POPUP_SIZE := Vector2(350.0, 286.0)

var hover_popup: PanelContainer
var hover_name: Label
var hover_identity: Label
var hover_personality: Label
var hover_abilities: Label
var hover_state: Label
var hover_relation: Label
var hover_hint: Label

var details_layer: Control
var details_panel: PanelContainer
var details_title: Label
var details_subtitle: Label
var details_portrait: CharacterPortrait
var details_text: RichTextLabel
var return_button: Button

var _catalog := AppearanceCatalogScript.new()
var _hovered_character: ShelterCharacter
var _current_state: ShelterState


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hover_popup()
	_build_details_layer()
	set_process(false)


func show_hover(character: ShelterCharacter, state: ShelterState) -> void:
	if not character or not state or details_layer.visible:
		return
	_hovered_character = character
	_current_state = state
	_populate_hover(character, state)
	# Autowrap labels briefly report a tall minimum while their width is still
	# zero during construction. Reapply the intended size after content exists.
	hover_popup.size = HOVER_POPUP_SIZE
	hover_popup.visible = true
	_position_hover_popup()
	set_process(true)


func hide_hover(character_id: String = "") -> void:
	if (
		not character_id.is_empty()
		and _hovered_character
		and _hovered_character.id != character_id
	):
		return
	hover_popup.visible = false
	_hovered_character = null
	set_process(false)


func show_details(character: ShelterCharacter, state: ShelterState) -> void:
	if not character or not state:
		return
	hide_hover()
	_current_state = state
	_populate_details(character, state)
	details_layer.visible = true
	return_button.grab_focus()


func close_details() -> void:
	if not details_layer.visible:
		return
	details_layer.visible = false
	details_closed.emit()


func close_all() -> void:
	hide_hover()
	close_details()


func is_details_open() -> bool:
	return details_layer.visible


func _process(_delta: float) -> void:
	if hover_popup.visible:
		_position_hover_popup()


func _unhandled_key_input(event: InputEvent) -> void:
	if not details_layer.visible or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.is_pressed() and not key_event.is_echo() and key_event.keycode == KEY_ESCAPE:
		close_details()
		get_viewport().set_input_as_handled()


func _build_hover_popup() -> void:
	hover_popup = PanelContainer.new()
	hover_popup.custom_minimum_size = HOVER_POPUP_SIZE
	hover_popup.size = HOVER_POPUP_SIZE
	hover_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_popup.add_theme_stylebox_override(
		"panel",
		_panel_style(Color("10191ff5"), Color("d1a862"), 9)
	)
	hover_popup.visible = false
	add_child(hover_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	hover_popup.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	margin.add_child(content)

	hover_name = _hover_label(content, 20, Color("f1e6d2"))
	hover_identity = _hover_label(content, 11, Color("9faeb3"))
	var divider := HSeparator.new()
	divider.modulate = Color("d1a86255")
	content.add_child(divider)
	hover_personality = _hover_label(content, 13, Color("ddcaa6"))
	hover_abilities = _hover_label(content, 13, Color("c9d0d0"))
	hover_state = _hover_label(content, 13, Color("c9d0d0"))
	hover_relation = _hover_label(content, 12, Color("bcae96"))
	hover_hint = _hover_label(content, 11, Color("d1a862"))
	hover_hint.text = "点击查看当前完整参数"


func _build_details_layer() -> void:
	details_layer = Control.new()
	details_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	details_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	details_layer.visible = false
	add_child(details_layer)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("05090cdd")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	details_layer.add_child(shade)

	details_panel = PanelContainer.new()
	details_panel.anchor_left = 0.10
	details_panel.anchor_top = 0.065
	details_panel.anchor_right = 0.90
	details_panel.anchor_bottom = 0.935
	details_panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color("10191ffb"), Color("6f7b80"), 12)
	)
	details_layer.add_child(details_panel)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 24)
	outer_margin.add_theme_constant_override("margin_right", 24)
	outer_margin.add_theme_constant_override("margin_top", 20)
	outer_margin.add_theme_constant_override("margin_bottom", 20)
	details_panel.add_child(outer_margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	outer_margin.add_child(layout)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	layout.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	details_title = Label.new()
	details_title.add_theme_font_size_override("font_size", 27)
	details_title.add_theme_color_override("font_color", Color("f1e6d2"))
	heading.add_child(details_title)
	details_subtitle = Label.new()
	details_subtitle.add_theme_font_size_override("font_size", 12)
	details_subtitle.add_theme_color_override("font_color", Color("9fadb2"))
	heading.add_child(details_subtitle)
	return_button = Button.new()
	return_button.text = "返回对话 Demo"
	return_button.custom_minimum_size = Vector2(176.0, 44.0)
	return_button.add_theme_font_size_override("font_size", 14)
	return_button.add_theme_stylebox_override("normal", _button_style(Color("202a2f"), Color("6f7b80")))
	return_button.add_theme_stylebox_override("hover", _button_style(Color("3a352a"), Color("d1a862")))
	return_button.add_theme_stylebox_override("pressed", _button_style(Color("171c1f"), Color("d1a862")))
	return_button.pressed.connect(close_details)
	header.add_child(return_button)

	var divider := HSeparator.new()
	divider.modulate = Color("d1a86255")
	layout.add_child(divider)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 20)
	layout.add_child(content)

	var portrait_panel := PanelContainer.new()
	portrait_panel.custom_minimum_size.x = 315.0
	portrait_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color("0b1419"), Color("405158"), 8)
	)
	content.add_child(portrait_panel)
	details_portrait = CharacterPortraitScript.new()
	details_portrait.full_body_view = true
	details_portrait.background_color = Color.TRANSPARENT
	details_portrait.catalog = _catalog
	details_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_panel.add_child(details_portrait)

	details_text = RichTextLabel.new()
	details_text.bbcode_enabled = true
	details_text.scroll_active = true
	details_text.selection_enabled = true
	details_text.context_menu_enabled = true
	details_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_text.add_theme_font_size_override("normal_font_size", 14)
	details_text.add_theme_color_override("default_color", Color("cbd0cf"))
	content.add_child(details_text)


func _hover_label(parent: VBoxContainer, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = HOVER_POPUP_SIZE.x - 32.0
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _populate_hover(character: ShelterCharacter, state: ShelterState) -> void:
	hover_name.text = character.display_name
	hover_name.add_theme_color_override("font_color", character.color.lightened(0.22))
	hover_identity.text = "%s　·　%s" % [
		"当前由你扮演" if character.id == state.player_id else "避难所居民",
		character.personality_impression(state.seed_value),
	]
	hover_personality.text = "性格　%s" % character.personality_axes_text()
	hover_abilities.text = "能力　力量 %d　智力 %d　社交 %d" % [
		roundi(character.strength * 100.0),
		roundi(character.intelligence * 100.0),
		roundi(character.social * 100.0),
	]
	hover_state.text = "状态　饱食 %d　身心状态 %s　压力 %d" % [
		roundi(character.satiety * 100.0),
		character.health_state.summary(),
		roundi(character.stress * 100.0),
	]
	hover_relation.text = (
		"关系　这是当前玩家角色"
		if character.id == state.player_id
		else "关系　对玩家：%s（%+d）" % [
			character.relation_label(state.player_id),
			roundi(character.get_favor(state.player_id) * 100.0),
		]
	)


func _populate_details(character: ShelterCharacter, state: ShelterState) -> void:
	details_title.text = character.display_name
	details_title.add_theme_color_override("font_color", character.color.lightened(0.22))
	details_subtitle.text = "当前信息 · 第 %d 天 · %s · Esc 也可返回" % [
		state.day,
		String(state.current_phase().get("label", "")),
	]
	details_portrait.show_appearance(character.appearance)
	details_text.text = _details_bbcode(character, state)
	details_text.scroll_to_line(0)


func _details_bbcode(character: ShelterCharacter, state: ShelterState) -> String:
	var lines: Array[String] = []
	lines.append(_section("身份与外观"))
	lines.append("角色 ID　%s" % _safe(character.id))
	lines.append("身份　%s" % ("当前玩家角色" if character.id == state.player_id else "NPC"))
	lines.append("显示名　%s" % _safe(character.display_name))
	lines.append("强调色　#%s" % character.color.to_html(true))
	if character.appearance:
		lines.append("体型　%s" % _safe(character.appearance.body_family))
		lines.append("外观版本　%d　　外观种子　%d" % [
			character.appearance.version,
			character.appearance.appearance_seed,
		])
		var hidden_slots := _hidden_render_slots(character.appearance)
		lines.append("当前隐藏图层　%s" % ("无" if hidden_slots.is_empty() else "、".join(hidden_slots)))
	lines.append("")

	lines.append(_section("性格三维 · 连续原值"))
	lines.append("派生印象　%s" % character.personality_impression(state.seed_value))
	lines.append(_parameter_line("外向性", character.extroversion, true))
	lines.append(_parameter_line("利他性", character.altruism, true))
	lines.append(_parameter_line("理性", character.rationality, true))
	lines.append("")

	lines.append(_section("基础能力 · 连续原值"))
	lines.append(_parameter_line("力量", character.strength))
	lines.append(_parameter_line("智力", character.intelligence))
	lines.append(_parameter_line("社交", character.social))
	lines.append("")

	lines.append(_section("当前动态状态"))
	lines.append("本阶段行动　%s" % ("已消耗" if state.has_acted(character.id) else "可用"))
	lines.append(_parameter_line("饱食", character.satiety))
	lines.append(_parameter_line("压力", character.stress))
	lines.append(_parameter_line("全局声望", character.reputation, true))
	lines.append("")

	lines.append(_section("身心健康 · 当前状态与隐藏判定参数"))
	lines.append("总体　%s" % _safe(character.health_state.summary()))
	lines.append("营养状态　%s（%s）" % [
		_safe(character.health_state.nutrition_label()),
		_safe(character.health_state.nutrition_stage),
	])
	lines.append("连续低饱食判定　%d　　连续充足恢复判定　%d" % [
		character.health_state.consecutive_low_satiety_checks,
		character.health_state.consecutive_sufficient_satiety_checks,
	])
	lines.append("判定规则　饱食 < %.2f；%d 次饥饿 / %d 次营养不良 / %d 次移除；每 %d 次充足判定恢复一级" % [
		CharacterHealthSystemScript.LOW_SATIETY_THRESHOLD,
		CharacterHealthSystemScript.HUNGRY_AFTER_CHECKS,
		CharacterHealthSystemScript.MALNOURISHED_AFTER_CHECKS,
		CharacterHealthSystemScript.REMOVAL_AFTER_CHECKS,
		CharacterHealthSystemScript.RECOVERY_AFTER_CHECKS,
	])
	lines.append("营养状态起始　第 %d 天 / %s" % [
		character.health_state.nutrition_since_day,
		_safe(character.health_state.nutrition_since_phase_id if not character.health_state.nutrition_since_phase_id.is_empty() else "初始状态"),
	])
	lines.append("上次营养判定　第 %d 天 / %s / %s" % [
		character.health_state.nutrition_last_check_day,
		_safe(character.health_state.nutrition_last_check_phase_id if not character.health_state.nutrition_last_check_phase_id.is_empty() else "尚未判定"),
		(
			"低于阈值"
			if character.health_state.nutrition_last_check_day > 0 and character.health_state.nutrition_last_check_was_low
			else "达到阈值" if character.health_state.nutrition_last_check_day > 0 else "无结果"
		),
	])
	lines.append("心理状态　%s（%s）" % [
		_safe(character.health_state.mental_label()),
		_safe(character.health_state.mental_stage),
	])
	lines.append("连续高压判定　%d　　焦虑后持续高压　%d　　连续低压恢复　%d" % [
		character.health_state.consecutive_high_stress_checks,
		character.health_state.consecutive_anxious_high_stress_checks,
		character.health_state.consecutive_mental_recovery_checks,
	])
	lines.append("判定规则　压力 ≥ %.2f；%d 次不安 / %d 次焦虑 / 焦虑后 %d 次离去；压力 ≤ %.2f，每 %d 次恢复一级" % [
		CharacterHealthSystemScript.HIGH_STRESS_THRESHOLD,
		CharacterHealthSystemScript.UNEASY_AFTER_CHECKS,
		CharacterHealthSystemScript.ANXIOUS_AFTER_CHECKS,
		CharacterHealthSystemScript.ANXIOUS_REMOVAL_AFTER_CHECKS,
		CharacterHealthSystemScript.STRESS_RECOVERY_THRESHOLD,
		CharacterHealthSystemScript.MENTAL_RECOVERY_AFTER_CHECKS,
	])
	lines.append("心理状态起始　第 %d 天 / %s" % [
		character.health_state.mental_since_day,
		_safe(character.health_state.mental_since_phase_id if not character.health_state.mental_since_phase_id.is_empty() else "初始状态"),
	])
	lines.append("上次压力判定　第 %d 天 / %s / %s" % [
		character.health_state.mental_last_check_day,
		_safe(character.health_state.mental_last_check_phase_id if not character.health_state.mental_last_check_phase_id.is_empty() else "尚未判定"),
		_safe({
			"high": "高压",
			"middle": "中间区间",
			"recovery": "低压恢复",
		}.get(character.health_state.mental_last_check_band, "无结果")),
	])
	_append_condition_details(lines, "当前伤情", character.health_state.injuries)
	_append_condition_details(lines, "当前疾病", character.health_state.illnesses)
	lines.append("")

	lines.append(_section("当前单向关系"))
	var relation_count := 0
	for target in state.all_characters():
		if target.id == character.id:
			continue
		var favor_value := character.get_favor(target.id)
		lines.append("%s　%s　%+.4f（%+d%%）" % [
			_safe(target.display_name),
			character.relation_label(target.id),
			favor_value,
			roundi(favor_value * 100.0),
		])
		relation_count += 1
	for target_id in character.favor:
		if state.character(String(target_id)):
			continue
		var orphan_value := float(character.favor[target_id])
		lines.append("%s　未知目标　%+.4f（%+d%%）" % [
			_safe(String(target_id)),
			orphan_value,
			roundi(orphan_value * 100.0),
		])
		relation_count += 1
	if relation_count == 0:
		lines.append("无")
	lines.append("")

	lines.append(_section("当前生效记忆 · 非行动日志"))
	if character.memories.is_empty():
		lines.append("无")
	else:
		for memory in character.memories:
			var actor_id := String(memory.get("actor_id", ""))
			var target_id := String(memory.get("target_id", ""))
			lines.append("第 %d 天　%s　%s → %s" % [
				int(memory.get("day", 0)),
				_safe(String(memory.get("tag", ""))),
				_safe(_character_name(state, actor_id)),
				_safe(_character_name(state, target_id)),
			])
			lines.append("　效价 %+.4f　强度 %.4f　%s" % [
				float(memory.get("valence", 0.0)),
				float(memory.get("intensity", 0.0)),
				_safe(String(memory.get("text", ""))),
			])
	lines.append("")

	if character.appearance:
		lines.append(_section("外观部件 ID · Debug"))
		var part_keys: Array[String] = []
		for key in character.appearance.parts:
			part_keys.append(String(key))
		part_keys.sort()
		for key in part_keys:
			lines.append("%s　%s" % [_safe(key), _safe(String(character.appearance.parts[key]))])
		lines.append("")

		lines.append(_section("配色与变形覆盖 · Debug"))
		var color_keys: Array[String] = []
		for key in character.appearance.palette:
			color_keys.append(String(key))
		color_keys.sort()
		for key in color_keys:
			var value = character.appearance.palette[key]
			lines.append("%s　%s" % [
				_safe(key),
				"#%s" % (value as Color).to_html(true) if value is Color else _safe(String(value)),
			])
		lines.append("transform_overrides　%s" % _safe(JSON.stringify(character.appearance.transform_overrides)))
	lines.append("")
	lines.append(_section("当前运行上下文 · Debug"))
	lines.append("世界种子　%d" % state.seed_value)
	lines.append("日期/阶段　%d / %d（%s）" % [
		state.day,
		state.phase_index,
		_safe(state.current_phase_id()),
	])
	return "\n".join(lines)


func _position_hover_popup() -> void:
	var bounds := size
	if bounds.x <= 0.0 or bounds.y <= 0.0:
		bounds = get_viewport_rect().size
	var popup_size := hover_popup.size
	var desired := get_viewport().get_mouse_position() + Vector2(18.0, 18.0)
	if desired.x + popup_size.x > bounds.x - 10.0:
		desired.x = get_viewport().get_mouse_position().x - popup_size.x - 18.0
	if desired.y + popup_size.y > bounds.y - 10.0:
		desired.y = get_viewport().get_mouse_position().y - popup_size.y - 18.0
	hover_popup.position = Vector2(
		clampf(desired.x, 10.0, maxf(10.0, bounds.x - popup_size.x - 10.0)),
		clampf(desired.y, 10.0, maxf(10.0, bounds.y - popup_size.y - 10.0))
	)


func _hidden_render_slots(appearance: CharacterAppearanceSpec) -> Array[String]:
	var result: Array[String] = []
	var render_data := _catalog.resolve_render_data(appearance)
	var states = render_data.get("part_states", {})
	if states is Dictionary:
		for slot_id in states:
			var state = states[slot_id]
			if state is Dictionary and not bool(state.get("visible", true)):
				result.append(String(slot_id))
	result.sort()
	return result


func _character_name(state: ShelterState, character_id: String) -> String:
	if character_id.is_empty():
		return "—"
	var character := state.character(character_id)
	return character.display_name if character else character_id


func _append_condition_details(lines: Array[String], heading: String, conditions: Array[Dictionary]) -> void:
	if conditions.is_empty():
		lines.append("%s　无" % heading)
		return
	lines.append("%s" % heading)
	for condition in conditions:
		var remaining := int(condition.get("remaining_phase_checks", -1))
		var duration_text := "持续存在" if remaining < 0 else "剩余 %d 次阶段判定" % remaining
		var blocked_actions = condition.get("blocks_actions", [])
		var blocked_text := "无" if blocked_actions is not Array or blocked_actions.is_empty() else "、".join(blocked_actions)
		lines.append("　%s　id=%s　severity=%s　%s　禁止行动=%s" % [
			_safe(String(condition.get("label", "未命名状态"))),
			_safe(String(condition.get("id", ""))),
			_safe(String(condition.get("severity", ""))),
			duration_text,
			_safe(blocked_text),
		])


func _parameter_line(label: String, value: float, signed: bool = false) -> String:
	return "%s　%s　（raw %s）" % [
		label,
		"%+d%%" % roundi(value * 100.0) if signed else "%d%%" % roundi(value * 100.0),
		"%+.4f" % value if signed else "%.4f" % value,
	]


func _section(title: String) -> String:
	return "[font_size=17][color=#d1a862]%s[/color][/font_size]" % _safe(title)


func _safe(value: String) -> String:
	return value.replace("[", "（").replace("]", "）")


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
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style
