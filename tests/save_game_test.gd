extends SceneTree

const GameScene := preload("res://scenes/game.tscn")
const AppScene := preload("res://scenes/app.tscn")
const CharacterGeneratorScript := preload("res://game/characters/character_generator.gd")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(
		SaveGameStore.storage_directory() == ProjectSettings.globalize_path("res://saves"),
		"editor saves should resolve to the project saves directory"
	)
	SaveGameStore.set_storage_root_for_tests("user://save_game_test")
	SaveGameStore.clear_all_slots()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://save_game_test"))
	var corrupt_file := FileAccess.open("user://save_game_test/slot_06.json", FileAccess.WRITE)
	if corrupt_file:
		corrupt_file.store_string("{not valid json")
		corrupt_file.close()
	_expect(not bool(SaveGameStore.load_slot(6).get("ok", false)), "corrupt saves should be rejected")
	_expect(bool(SaveGameStore.slot_summaries()[5].get("corrupt", false)), "corrupt slots should be marked in the slot list")
	SaveGameStore.delete_slot(6)

	var profile: CharacterProfile = CharacterGeneratorScript.random_profile(775533, "custom_player")
	profile.display_name = "存档测试主角"
	var game = GameScene.instantiate()
	game.configure_new_game(profile)
	root.add_child(game)
	await process_frame
	_complete_initial_meal(game)

	_expect(game.view.save_button != null, "dialogue demo should expose a save button")
	_expect(not game.view.save_button.disabled, "save button should be enabled on the player-turn screen")
	game.state.day = 3
	game.state.phase_index = 2
	game.state.food = 14
	game.state.medicine = 5
	game.state.facility = 0.73
	game.state.hope = 0.42
	var player: ShelterCharacter = game.state.character(game.state.player_id)
	var npc: ShelterCharacter = game.state.npc_characters()[0]
	player.stress = 0.61
	player.favor[npc.id] = 0.37
	player.remember("conversation", player.id, npc.id, 0.6, 0.8, game.state.day, "一次值得保存的谈话。")
	game.state.remember_event({"kind": "test", "text": "存档测试事件"})
	game.state.mark_action_spent(game.state.player_id)
	game.player_action_text = "你完成了一次测试行动。"
	game.phase_records.append({"stage": "player", "action": {"kind": "idle", "initiator_id": player.id}})
	game._present_player_turn()

	var snapshot: Dictionary = game.build_save_data()
	var expected_next_roll: int = game.state.roll_d20()
	var save_result := SaveGameStore.save_slot(2, snapshot)
	_expect(bool(save_result.get("ok", false)), "save store should write an occupied slot")
	var summaries := SaveGameStore.slot_summaries()
	_expect(summaries.size() == SaveGameStore.SLOT_COUNT, "save store should report all six slots")
	_expect(bool(summaries[1].get("exists", false)), "slot 02 should be occupied")
	_expect(String(summaries[1].get("player_name", "")) == profile.display_name, "slot summary should show the protagonist")
	_expect(int(summaries[1].get("day", 0)) == 3, "slot summary should show the saved day")

	var loaded := SaveGameStore.load_slot(2)
	_expect(bool(loaded.get("ok", false)), "saved slot should load from disk")
	var restored_game = GameScene.instantiate()
	if bool(loaded.get("ok", false)):
		restored_game.configure_loaded_game(loaded["game"])
	root.add_child(restored_game)
	await process_frame

	var restored_player: ShelterCharacter = restored_game.state.character(restored_game.state.player_id)
	_expect(restored_game.state.day == 3, "load should restore the current day")
	_expect(restored_game.state.phase_index == 2, "load should restore the current phase")
	_expect(restored_game.state.food == 14 and restored_game.state.medicine == 5, "load should restore shelter resources")
	_expect(is_equal_approx(restored_game.state.facility, 0.73), "load should restore facility condition")
	_expect(restored_player.display_name == profile.display_name, "load should restore the custom protagonist")
	_expect(restored_player.appearance.to_dictionary() == profile.appearance.to_dictionary(), "load should restore appearance")
	_expect(is_equal_approx(restored_player.stress, 0.61), "load should restore dynamic condition")
	_expect(is_equal_approx(restored_player.get_favor(npc.id), 0.37), "load should restore relationships")
	_expect(restored_player.memories.size() == 1, "load should restore character memories")
	_expect(restored_game.state.shelter_memories.size() == 1, "load should restore shelter memories")
	_expect(restored_game.state.has_acted(restored_game.state.player_id), "load should restore action-spent state")
	_expect(restored_game.state.has_completed_scheduled_meal("breakfast"), "load should retain the completed scheduled breakfast marker")
	_expect(restored_game.player_action_text == "你完成了一次测试行动。", "load should restore player action narration")
	_expect(restored_game.phase_records.size() == 1, "load should restore phase records")
	_expect(restored_game.state.roll_d20() == expected_next_roll, "load should restore the deterministic RNG state")

	restored_game.view.save_button.pressed.emit()
	_expect(restored_game.save_slots_panel is SaveSlotsPanel, "save button should open the shared slot panel")
	if restored_game.save_slots_panel:
		_expect(restored_game.save_slots_panel.panel_mode == SaveSlotsPanel.MODE_SAVE, "dialogue demo should open slots in save mode")
		restored_game.save_slots_panel.slot_buttons[3].pressed.emit()
		_expect(bool(SaveGameStore.slot_summaries()[2].get("exists", false)), "selecting an empty slot should save immediately")
		restored_game.save_slots_panel.close_panel()
		await process_frame
	restored_game._set_flow_state(restored_game.FlowState.PHASE_REPORT)
	_expect(restored_game.view.save_button.disabled, "save button should be disabled outside a stable player turn")
	restored_game._present_player_turn()

	var app: GameApp = AppScene.instantiate()
	root.add_child(app)
	await process_frame
	var title := app.current_screen as TitleScreen
	title.load_button.pressed.emit()
	await process_frame
	_expect(app.active_save_slots_panel is SaveSlotsPanel, "title Load Game should open save slots")
	if app.active_save_slots_panel:
		app.active_save_slots_panel.slot_buttons[2].pressed.emit()
		await process_frame
		_expect(app.current_screen != title, "choosing an occupied title slot should enter the game")
		var title_loaded_game = app.current_screen
		_expect(title_loaded_game.state.day == 3, "title load flow should restore saved state")
		_expect(title_loaded_game.state.character(title_loaded_game.state.player_id).display_name == profile.display_name, "title load flow should restore the protagonist")

	game.queue_free()
	restored_game.queue_free()
	app.queue_free()
	await process_frame
	_finish()


func _complete_initial_meal(game) -> void:
	if game.flow_state == game.FlowState.PLAYER_TURN and "scheduled_meal" in game.view.visible_choice_ids:
		game._on_choice_selected("scheduled_meal")
	if game.flow_state == game.FlowState.MEAL_READY:
		game._on_choice_selected("meal_resolve")
		game._on_continue_selected()


func _finish() -> void:
	SaveGameStore.clear_all_slots()
	SaveGameStore.reset_storage_root()
	if _failed:
		quit(1)
		return
	print("save game test passed")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error(message)
