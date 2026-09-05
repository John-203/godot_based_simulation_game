extends SceneTree

const AppScene := preload("res://scenes/app.tscn")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGameStore.set_storage_root_for_tests("user://title_flow_test")
	SaveGameStore.clear_all_slots()
	var app: GameApp = AppScene.instantiate()
	root.add_child(app)
	await process_frame

	_expect(app.current_screen is TitleScreen, "app should open on the title screen")
	var title := app.current_screen as TitleScreen
	if not title:
		_finish()
		return
	_expect(title.start_button != null, "title should expose Start Game")
	_expect(title.load_button != null, "title should expose Load Game")
	_expect(title.workbench_button != null, "title should expose the workbench")
	_expect(title.settings_button != null, "title should expose Settings")
	var viewport_size := title.get_viewport_rect().size
	for button in [title.start_button, title.load_button, title.workbench_button, title.settings_button]:
		var button_rect: Rect2 = button.get_global_rect()
		_expect(
			button_rect.position.x >= 0.0
			and button_rect.position.y >= 0.0
			and button_rect.end.x <= viewport_size.x
			and button_rect.end.y <= viewport_size.y,
			"title menu buttons should remain inside the 1280x720 viewport"
		)

	title.load_button.pressed.emit()
	_expect(app.current_screen == title, "opening load slots should keep the title screen active")
	_expect(app.active_save_slots_panel is SaveSlotsPanel, "Load Game should open the shared save-slot panel")
	if app.active_save_slots_panel:
		_expect(app.active_save_slots_panel.panel_mode == SaveSlotsPanel.MODE_LOAD, "title should open slots in load mode")
		_expect(app.active_save_slots_panel.slot_buttons.size() == SaveGameStore.SLOT_COUNT, "load panel should expose every slot")
		app.active_save_slots_panel.close_panel()
		await process_frame
	title.settings_button.pressed.emit()
	_expect(app.current_screen == title, "settings placeholder should keep the title screen active")
	_expect("设置界面尚未实现" in title.notice_dialog.dialog_text, "settings placeholder should provide feedback")
	title.notice_dialog.hide()

	title.start_button.pressed.emit()
	await process_frame
	_expect(app.current_screen is CharacterCreationScreen, "Start Game should open character creation")
	var creation := app.current_screen as CharacterCreationScreen
	if not creation:
		_finish()
		return
	creation.creation_cancelled.emit()
	await process_frame
	_expect(app.current_screen is TitleScreen, "cancelling creation should return to title")

	(app.current_screen as TitleScreen).start_button.pressed.emit()
	await process_frame
	creation = app.current_screen as CharacterCreationScreen
	_expect(creation != null, "character creation should reopen")
	if not creation:
		_finish()
		return
	creation.name_edit.text = "自定义主角"
	var expected := creation.current_profile()
	var created := creation.confirm_character()
	_expect(created != null, "a valid custom profile should be confirmed")
	await process_frame
	var game = app.current_screen
	_expect(game != null and game.has_method("configure_new_game"), "character confirmation should enter the dialogue demo")
	if not game or not game.has_method("configure_new_game"):
		_finish()
		return
	var player: ShelterCharacter = game.state.character(game.state.player_id)
	_expect(game.state.all_characters().size() == 4, "custom game should retain the four-resident cast")
	_expect(game.state.player_id == "resident_01", "custom protagonist should retain the stable runtime ID")
	_expect(player.display_name == expected.display_name, "custom name should reach the dialogue demo")
	_expect(player.appearance.to_dictionary() == expected.appearance.to_dictionary(), "custom appearance should reach the dialogue demo")
	_expect(is_equal_approx(player.extroversion, expected.extroversion), "custom personality should reach the dialogue demo")
	_expect(is_equal_approx(player.strength, expected.strength), "custom abilities should reach the dialogue demo")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "new game should open the normal interaction screen")
	_expect(game.view.title_button != null, "the interaction screen should expose a return-to-title button")
	game._reroll_cast()
	player = game.state.character(game.state.player_id)
	_expect(player.display_name == expected.display_name, "rerolling residents should retain the custom protagonist")
	_expect(player.appearance.to_dictionary() == expected.appearance.to_dictionary(), "rerolling residents should retain custom appearance")

	game.view.title_button.pressed.emit()
	await process_frame
	_expect(app.current_screen is TitleScreen, "the in-game title button should return through the app navigation flow")
	title = app.current_screen as TitleScreen
	title.workbench_button.pressed.emit()
	await process_frame
	_expect(app.current_screen is CharacterPartWorkbench, "workbench button should open the existing workbench")
	var workbench := app.current_screen as CharacterPartWorkbench
	if workbench:
		workbench._request_exit()
		await process_frame
		_expect(app.current_screen is TitleScreen, "workbench exit should return to title")

	app.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	SaveGameStore.clear_all_slots()
	SaveGameStore.reset_storage_root()
	if _failed:
		quit(1)
		return
	print("title flow test passed")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error(message)
