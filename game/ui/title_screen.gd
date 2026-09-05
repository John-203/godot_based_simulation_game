extends Control
class_name TitleScreen

signal start_game_requested
signal load_game_requested
signal workbench_requested
signal settings_requested

const BACKGROUND_TEXTURE := preload("res://assets/art/shelter_common_room.png")

var start_button: Button
var load_button: Button
var workbench_button: Button
var settings_button: Button
var notice_dialog: AcceptDialog


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	start_button.call_deferred("grab_focus")


func show_notice(title_text: String, message: String) -> void:
	if not notice_dialog:
		return
	notice_dialog.title = title_text
	notice_dialog.dialog_text = message
	# Headless test runners cannot safely create a native-backed popup window on
	# every platform. Keeping the payload set still makes the placeholder API
	# testable without changing desktop behavior.
	if DisplayServer.get_name() == "headless":
		return
	notice_dialog.popup_centered(Vector2i(440, 190))


func _build_interface() -> void:
	var background := TextureRect.new()
	background.name = "ShelterBackground"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.texture = BACKGROUND_TEXTURE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var shade := ColorRect.new()
	shade.name = "Vignette"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("05090d6b")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var left_gradient := TextureRect.new()
	left_gradient.name = "MenuShade"
	left_gradient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left_gradient.texture = _menu_gradient()
	left_gradient.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_gradient.stretch_mode = TextureRect.STRETCH_SCALE
	left_gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_gradient)

	var safe_area := MarginContainer.new()
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_area.add_theme_constant_override("margin_left", 72)
	safe_area.add_theme_constant_override("margin_right", 56)
	safe_area.add_theme_constant_override("margin_top", 46)
	safe_area.add_theme_constant_override("margin_bottom", 42)
	add_child(safe_area)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	safe_area.add_child(columns)

	var menu_column := VBoxContainer.new()
	menu_column.custom_minimum_size.x = 470.0
	menu_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_column.add_theme_constant_override("separation", 8)
	columns.add_child(menu_column)

	var kicker := Label.new()
	kicker.text = "SHELTER / 01"
	kicker.add_theme_font_size_override("font_size", 13)
	kicker.add_theme_color_override("font_color", Color("d7b879"))
	kicker.add_theme_constant_override("outline_size", 5)
	kicker.add_theme_color_override("font_outline_color", Color("000000b0"))
	menu_column.add_child(kicker)

	var title := Label.new()
	title.text = "余烬避难所"
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color("f1e7d2"))
	title.add_theme_constant_override("outline_size", 9)
	title.add_theme_color_override("font_outline_color", Color("06090bd0"))
	menu_column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "在门外的世界熄灭之后，人与人仍在彼此照亮。"
	subtitle.custom_minimum_size.y = 38.0
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color("c7c4ba"))
	subtitle.add_theme_constant_override("outline_size", 5)
	subtitle.add_theme_color_override("font_outline_color", Color("000000c0"))
	menu_column.add_child(subtitle)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(82.0, 2.0)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	divider.color = Color("c79a54")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_column.add_child(divider)

	var intro := Label.new()
	intro.text = "建立你的幸存者，然后走进避难所居民尚未说出口的故事。"
	intro.custom_minimum_size.y = 54.0
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 14)
	intro.add_theme_color_override("font_color", Color("aeb5b5"))
	intro.add_theme_constant_override("outline_size", 4)
	intro.add_theme_color_override("font_outline_color", Color("000000b0"))
	menu_column.add_child(intro)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 8.0
	menu_column.add_child(spacer)

	start_button = _menu_button("01", "开始游戏", "创建一名角色并进入避难所")
	start_button.name = "StartGameButton"
	start_button.pressed.connect(func(): start_game_requested.emit())
	menu_column.add_child(start_button)

	load_button = _menu_button("02", "读取存档", "从六个本地存档栏位继续游戏")
	load_button.name = "LoadGameButton"
	load_button.pressed.connect(func(): load_game_requested.emit())
	menu_column.add_child(load_button)

	workbench_button = _menu_button("03", "配件工作台", "调整角色身体与配件适配参数")
	workbench_button.name = "WorkbenchButton"
	workbench_button.pressed.connect(func(): workbench_requested.emit())
	menu_column.add_child(workbench_button)

	settings_button = _menu_button("04", "设置", "设置界面接口预留")
	settings_button.name = "SettingsButton"
	settings_button.pressed.connect(func(): settings_requested.emit())
	menu_column.add_child(settings_button)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_column.add_child(bottom_spacer)

	var status := Label.new()
	status.text = "原型版本 0.1  ·  避难所对话沙盒"
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color("7f8d90"))
	status.add_theme_constant_override("outline_size", 4)
	status.add_theme_color_override("font_outline_color", Color("000000b0"))
	menu_column.add_child(status)

	var art_spacer := Control.new()
	art_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(art_spacer)

	var location := Label.new()
	location.text = "地下公共区  /  07:10"
	location.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	location.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	location.add_theme_font_size_override("font_size", 12)
	location.add_theme_color_override("font_color", Color("a58f69"))
	location.add_theme_constant_override("outline_size", 5)
	location.add_theme_color_override("font_outline_color", Color("000000c0"))
	columns.add_child(location)

	notice_dialog = AcceptDialog.new()
	notice_dialog.name = "PlaceholderNotice"
	notice_dialog.ok_button_text = "返回标题画面"
	add_child(notice_dialog)


func _menu_button(index_text: String, title_text: String, hint_text: String) -> Button:
	var button := Button.new()
	button.text = "%s      %s" % [index_text, title_text]
	button.tooltip_text = hint_text
	button.custom_minimum_size = Vector2(450.0, 58.0)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color("d8d6cd"))
	button.add_theme_color_override("font_hover_color", Color("fff2d5"))
	button.add_theme_color_override("font_focus_color", Color("fff2d5"))
	button.add_theme_color_override("font_pressed_color", Color("e0bd7a"))
	button.add_theme_stylebox_override("normal", _button_style(Color("0b1318a3"), Color("5f6970"), 1))
	button.add_theme_stylebox_override("hover", _button_style(Color("1a2528d1"), Color("c79a54"), 2))
	button.add_theme_stylebox_override("focus", _button_style(Color("1a2528d1"), Color("c79a54"), 2))
	button.add_theme_stylebox_override("pressed", _button_style(Color("0a1014e1"), Color("e0bd7a"), 2))
	return button


func _button_style(fill: Color, border: Color, left_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.border_width_left = left_width
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.content_margin_left = 20.0
	style.content_margin_right = 16.0
	return style


func _menu_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	gradient.colors = PackedColorArray([
		Color("080c0ff2"),
		Color("080c0fdc"),
		Color("080c0f70"),
		Color("080c0f08"),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 1280
	texture.height = 16
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
