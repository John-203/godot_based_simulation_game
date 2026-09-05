extends Node
class_name GameApp

const TitleScene := preload("res://scenes/title_screen.tscn")
const CharacterCreationScene := preload("res://scenes/character_creation.tscn")
const GameScene := preload("res://scenes/game.tscn")
const WorkbenchScene := preload("res://scenes/character_part_workbench.tscn")
const SaveSlotsScene := preload("res://scenes/save_slots_panel.tscn")

var current_screen: Node
var created_player_profile: CharacterProfile
var active_save_slots_panel: SaveSlotsPanel


func _ready() -> void:
	show_title()


func show_title() -> void:
	active_save_slots_panel = null
	var title: TitleScreen = TitleScene.instantiate()
	title.start_game_requested.connect(show_character_creation)
	title.load_game_requested.connect(_on_load_game_requested)
	title.workbench_requested.connect(show_workbench)
	title.settings_requested.connect(_on_settings_requested)
	_replace_screen(title)


func show_character_creation() -> void:
	var creation: CharacterCreationScreen = CharacterCreationScene.instantiate()
	creation.character_created.connect(_on_character_created)
	creation.creation_cancelled.connect(show_title)
	_replace_screen(creation)


func show_workbench() -> void:
	var workbench: CharacterPartWorkbench = WorkbenchScene.instantiate()
	workbench.exit_requested.connect(show_title)
	_replace_screen(workbench)


func _on_character_created(profile: CharacterProfile) -> void:
	created_player_profile = profile.duplicate_profile()
	var game = GameScene.instantiate()
	game.configure_new_game(created_player_profile)
	game.return_to_title_requested.connect(show_title)
	_replace_screen(game)


func _on_load_game_requested() -> void:
	var title := current_screen as TitleScreen
	if not title or (active_save_slots_panel and is_instance_valid(active_save_slots_panel)):
		return
	active_save_slots_panel = SaveSlotsScene.instantiate()
	active_save_slots_panel.load_slot_requested.connect(_on_load_slot_selected)
	active_save_slots_panel.closed.connect(_on_load_panel_closed)
	title.add_child(active_save_slots_panel)
	active_save_slots_panel.open_for_load()


func _on_load_slot_selected(slot_id: int) -> void:
	if not active_save_slots_panel or not is_instance_valid(active_save_slots_panel):
		return
	var result := SaveGameStore.load_slot(slot_id)
	if not bool(result.get("ok", false)):
		active_save_slots_panel.set_status(String(result.get("error", "读取失败")), true)
		active_save_slots_panel.refresh()
		return
	var game = GameScene.instantiate()
	game.configure_loaded_game(result["game"])
	game.return_to_title_requested.connect(show_title)
	active_save_slots_panel = null
	_replace_screen(game)


func _on_load_panel_closed() -> void:
	active_save_slots_panel = null


func _on_settings_requested() -> void:
	var title := current_screen as TitleScreen
	if title:
		title.show_notice("设置", "设置界面尚未实现。\n\n该入口及导航接口已经保留，后续可接入音量、显示与操作选项。")


func _replace_screen(next_screen: Node) -> void:
	if current_screen:
		remove_child(current_screen)
		current_screen.queue_free()
	current_screen = next_screen
	add_child(current_screen)
