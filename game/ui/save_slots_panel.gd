extends Control
class_name SaveSlotsPanel

signal save_slot_requested(slot_id: int)
signal load_slot_requested(slot_id: int)
signal closed

const MODE_SAVE := "save"
const MODE_LOAD := "load"

var panel_mode := MODE_LOAD
var title_label: Label
var subtitle_label: Label
var slots_grid: GridContainer
var status_label: Label
var close_button: Button
var slot_buttons: Dictionary[int, Button] = {}
var slot_summaries: Dictionary[int, Dictionary] = {}
var overwrite_dialog: ConfirmationDialog
var _pending_overwrite_slot := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	visible = false


func open_for_save() -> void:
	panel_mode = MODE_SAVE
	title_label.text = "保存游戏"
	subtitle_label.text = "选择一个栏位保存当前聚居地进度。已有存档将被覆盖。"
	visible = true
	refresh()
	_focus_first_available()


func open_for_load() -> void:
	panel_mode = MODE_LOAD
	title_label.text = "读取存档"
	subtitle_label.text = "选择一个已有栏位，从保存时的玩家行动界面继续。"
	visible = true
	refresh()
	_focus_first_available()


func refresh() -> void:
	slot_summaries.clear()
	for summary in SaveGameStore.slot_summaries():
		var slot_id := int(summary.get("slot_id", 0))
		slot_summaries[slot_id] = summary
		var button: Button = slot_buttons.get(slot_id)
		if not button:
			continue
		button.text = _slot_text(summary)
		var load_unavailable := (
			panel_mode == MODE_LOAD
			and (not bool(summary.get("exists", false)) or bool(summary.get("corrupt", false)))
		)
		button.disabled = load_unavailable
		button.tooltip_text = _slot_tooltip(summary)


func set_status(message: String, is_error: bool = false) -> void:
	status_label.text = message
	status_label.add_theme_color_override(
		"font_color",
		Color("d97b72") if is_error else Color("d1a862")
	)


func close_panel() -> void:
	visible = false
	closed.emit()
	queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	if overwrite_dialog and overwrite_dialog.visible:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()


func _build_interface() -> void:
	var blocker := ColorRect.new()
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.color = Color("03070ad9")
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -455.0
	panel.offset_top = -300.0
	panel.offset_right = 455.0
	panel.offset_bottom = 300.0
	panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", Color("f1e7d2"))
	heading.add_child(title_label)
	subtitle_label = Label.new()
	subtitle_label.add_theme_font_size_override("font_size", 13)
	subtitle_label.add_theme_color_override("font_color", Color("9daeb5"))
	heading.add_child(subtitle_label)
	close_button = Button.new()
	close_button.text = "返回"
	close_button.custom_minimum_size = Vector2(92.0, 40.0)
	close_button.pressed.connect(close_panel)
	header.add_child(close_button)

	var divider := HSeparator.new()
	divider.modulate = Color("d1a86288")
	page.add_child(divider)

	slots_grid = GridContainer.new()
	slots_grid.columns = 2
	slots_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_grid.add_theme_constant_override("h_separation", 14)
	slots_grid.add_theme_constant_override("v_separation", 12)
	page.add_child(slots_grid)
	for slot_id in range(1, SaveGameStore.SLOT_COUNT + 1):
		var button := Button.new()
		button.name = "Slot%02d" % slot_id
		button.custom_minimum_size = Vector2(410.0, 126.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color("ddd9ce"))
		button.add_theme_color_override("font_hover_color", Color("fff0cf"))
		button.add_theme_stylebox_override("normal", _slot_style(Color("131d22ed"), Color("46565d")))
		button.add_theme_stylebox_override("hover", _slot_style(Color("202d31f5"), Color("d1a862")))
		button.add_theme_stylebox_override("focus", _slot_style(Color("202d31f5"), Color("d1a862")))
		button.add_theme_stylebox_override("pressed", _slot_style(Color("0c1418fa"), Color("e0bd7a")))
		button.pressed.connect(_on_slot_pressed.bind(slot_id))
		slot_buttons[slot_id] = button
		slots_grid.add_child(button)

	status_label = Label.new()
	status_label.text = "存档保存在游戏目录下的 saves 文件夹。"
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("8fa2aa"))
	page.add_child(status_label)

	overwrite_dialog = ConfirmationDialog.new()
	overwrite_dialog.title = "覆盖存档"
	overwrite_dialog.dialog_text = "这个栏位已经有存档。确定要覆盖吗？"
	overwrite_dialog.ok_button_text = "覆盖存档"
	overwrite_dialog.cancel_button_text = "取消"
	overwrite_dialog.confirmed.connect(_confirm_overwrite)
	add_child(overwrite_dialog)


func _on_slot_pressed(slot_id: int) -> void:
	var summary: Dictionary = slot_summaries.get(slot_id, {})
	if panel_mode == MODE_LOAD:
		if bool(summary.get("exists", false)) and not bool(summary.get("corrupt", false)):
			load_slot_requested.emit(slot_id)
		return
	if bool(summary.get("exists", false)):
		_pending_overwrite_slot = slot_id
		if DisplayServer.get_name() == "headless":
			_confirm_overwrite()
		else:
			overwrite_dialog.popup_centered(Vector2i(430, 170))
		return
	save_slot_requested.emit(slot_id)


func _confirm_overwrite() -> void:
	if _pending_overwrite_slot <= 0:
		return
	var slot_id := _pending_overwrite_slot
	_pending_overwrite_slot = 0
	save_slot_requested.emit(slot_id)


func _focus_first_available() -> void:
	for slot_id in range(1, SaveGameStore.SLOT_COUNT + 1):
		var button: Button = slot_buttons[slot_id]
		if not button.disabled:
			button.call_deferred("grab_focus")
			return
	if close_button:
		close_button.call_deferred("grab_focus")


func _slot_text(summary: Dictionary) -> String:
	var slot_id := int(summary.get("slot_id", 0))
	var heading := "栏位 %02d" % slot_id
	if not bool(summary.get("exists", false)):
		return "%s\n\n— 空栏位 —" % heading
	if bool(summary.get("corrupt", false)):
		return "%s\n\n— 存档损坏 —" % heading
	var player_name := String(summary.get("player_name", "未知角色"))
	var displayed_name := player_name if player_name.length() <= 14 else "%s…" % player_name.left(13)
	var day := int(summary.get("day", 1))
	var phase_label := String(summary.get("phase_label", "未知时段"))
	var action_text := "行动已完成" if bool(summary.get("player_acted", false)) else "等待行动"
	var saved_at := String(summary.get("saved_at", "时间未知"))
	return "%s\n%s　·　第 %d 天 / %s\n%s　　%s" % [
		heading,
		displayed_name,
		day,
		phase_label,
		action_text,
		saved_at,
	]


func _slot_tooltip(summary: Dictionary) -> String:
	if not bool(summary.get("exists", false)):
		return "点击写入这个空栏位" if panel_mode == MODE_SAVE else "这个栏位还没有存档"
	if bool(summary.get("corrupt", false)):
		return String(summary.get("error", "存档损坏"))
	return "点击覆盖此存档" if panel_mode == MODE_SAVE else "点击读取此存档"


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0d151af7")
	style.border_color = Color("8f7657")
	style.set_border_width_all(1)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	return style


func _slot_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 18.0
	style.content_margin_right = 14.0
	return style
