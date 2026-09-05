extends SceneTree

const MealSessionScript = preload("res://game/systems/meal_session.gd")
const MealResolverScript = preload("res://game/systems/meal_resolver.gd")
const GameScene := preload("res://scenes/game.tscn")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_ordered_shortage_resolution()
	_test_scheduled_meal_persistence_and_new_day_reset()
	await _test_independent_meal_ui_and_phase_entry()
	_finish()


func _test_ordered_shortage_resolution() -> void:
	var state := DemoContent.create_new_game(7101)
	state.food = 2
	var order: Array[String] = []
	for resident in state.all_characters():
		resident.satiety = 0.30
		order.push_front(resident.id)
	var original_phase := state.phase_index
	var session = MealSessionScript.new().configure({
		"meal_id": "test_shortage",
		"meal_label": "测试配给",
		"participant_ids": order,
		"food_cost_per_person": 1,
		"satiety_gain": 0.14,
		"presentation_mode": "background",
	}, state)
	var result := MealResolverScript.new().resolve_all(state, session)
	_expect(not result.has("error"), "ordered shortage meal should resolve")
	_expect(result["participant_ids"] == order, "meal resolution should preserve the caller-provided order")
	_expect(int(result["fed_count"]) == 2 and int(result["unfed_count"]) == order.size() - 2, "only available rations should be distributed")
	_expect(state.food == 0 and int(result["food_consumed"]) == 2, "meal resolution should consume every available ration without making food negative")
	for index in order.size():
		var resident := state.character(order[index])
		var entry: Dictionary = result["results"][index]
		if index < 2:
			_expect(bool(entry["ate"]), "the first residents in the supplied order should eat while food remains")
			_expect(is_equal_approx(resident.satiety, 0.44), "fed residents should gain the configured satiety")
		else:
			_expect(not bool(entry["ate"]), "later residents should be unfed after food runs out")
			_expect(is_equal_approx(resident.satiety, 0.30), "unfed residents should not receive a hidden satiety change")
	_expect(state.phase_index == original_phase, "meal resolution must not advance the phase")
	_expect(state.acted_character_ids.is_empty(), "eating must not spend resident actions")
	var repeated := MealResolverScript.new().resolve_all(state, session)
	_expect(repeated == result and state.food == 0, "resolving a completed meal session should be idempotent")


func _test_scheduled_meal_persistence_and_new_day_reset() -> void:
	var state := DemoContent.create_new_game(7201)
	state.mark_scheduled_meal_completed("breakfast")
	state.mark_scheduled_meal_completed("dinner")
	var restored := ShelterState.from_dictionary(state.to_dictionary())
	_expect(restored.has_completed_scheduled_meal("breakfast"), "save data should retain the completed breakfast marker")
	_expect(restored.has_completed_scheduled_meal("dinner"), "save data should retain the completed dinner marker")
	var food_before := restored.food
	restored.phase_index = ShelterState.PHASES.size() - 1
	restored.advance_phase()
	_expect(restored.day == 2 and restored.phase_index == 0, "advancing from night should enter the next breakfast phase")
	_expect(not restored.has_completed_scheduled_meal("breakfast") and not restored.has_completed_scheduled_meal("dinner"), "a new day should reset scheduled meal markers")
	_expect(restored.food == food_before, "new-day pressure should not apply the removed legacy flat food charge")


func _test_independent_meal_ui_and_phase_entry() -> void:
	var game = GameScene.instantiate()
	root.add_child(game)
	await process_frame
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "a new game should open the normal action screen instead of forcing breakfast")
	_expect(game.view.visible and not game.meal_view.visible, "the shelter action view should remain visible until breakfast is chosen")
	_expect("scheduled_meal" in game.view.visible_choice_ids, "breakfast should appear as an explicit zero-action choice")
	var player: ShelterCharacter = game.state.character(game.state.player_id)
	var original_phase: int = game.state.phase_index
	var original_food: int = game.state.food
	var original_satiety: Dictionary[String, float] = {}
	for resident in game.state.all_characters():
		original_satiety[resident.id] = resident.satiety

	game._on_choice_selected("scheduled_meal")
	_expect(game.flow_state == game.FlowState.MEAL_READY, "choosing breakfast should enter its independent scene")
	_expect(game.meal_view.visible and not game.view.visible and not game.exploration_view.visible, "breakfast should use its own independent scene")
	_expect(game.meal_view.participant_ids.size() == game.state.all_characters().size(), "scheduled meals should include the whole resident roster")
	_expect("meal_resolve" in game.meal_view.visible_choice_ids, "meal scene should expose the explicit distribution action")
	_expect("meal_cancel" in game.meal_view.visible_choice_ids, "meal preparation should expose a return action before distribution")
	game.meal_view._on_character_card_pressed(player.id)
	_expect(game.meal_view.character_information_layer.is_details_open(), "meal participant cards should retain the full character inspector")
	_expect(game.meal_view.character_information_layer.return_button.text == "返回进食场景", "meal character details should return to the meal scene")
	game.meal_view.character_information_layer.close_details()

	game._on_choice_selected("meal_cancel")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and game.view.visible and not game.meal_view.visible, "returning before distribution should restore the same action screen")
	_expect(game.active_meal_session == null and game.state.food == original_food, "returning before distribution should clear only the temporary session and consume no food")
	_expect(not game.state.has_completed_scheduled_meal("breakfast"), "returning before distribution should not complete breakfast")
	for resident in game.state.all_characters():
		_expect(is_equal_approx(resident.satiety, float(original_satiety[resident.id])), "returning before distribution should not change any resident's satiety")
	_expect("scheduled_meal" in game.view.visible_choice_ids, "an unresolved breakfast should remain available for later")

	game._on_choice_selected("scheduled_meal")
	game._on_choice_selected("meal_resolve")
	_expect(game.flow_state == game.FlowState.MEAL_RESULT, "confirming distribution should resolve breakfast inside the meal scene")
	_expect(game.state.food == original_food - game.state.all_characters().size(), "a sufficient breakfast should consume one ration per resident")
	_expect(game.state.has_completed_scheduled_meal("breakfast"), "resolved breakfast should be recorded for duplicate prevention")
	_expect(game.state.phase_index == original_phase and game.state.acted_character_ids.is_empty(), "breakfast should neither advance time nor spend actions")
	for resident in game.state.all_characters():
		_expect(resident.satiety >= float(original_satiety[resident.id]), "fed residents should not lose satiety during meal resolution")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and game.view.visible and not game.meal_view.visible, "leaving breakfast should enter the normal action screen")
	var food_after_breakfast: int = game.state.food
	game._enter_current_phase()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and game.state.food == food_after_breakfast, "re-entering the same phase should not repeat a completed breakfast")

	game.state.phase_index = 2
	game._set_flow_state(game.FlowState.PHASE_REPORT)
	game._on_continue_selected()
	_expect(game.state.phase_index == 3 and game.flow_state == game.FlowState.PLAYER_TURN, "entering dinner should open the normal action screen")
	_expect("scheduled_meal" in game.view.visible_choice_ids, "dinner should be offered as a zero-action choice")
	game._on_choice_selected("scheduled_meal")
	_expect(game.flow_state == game.FlowState.MEAL_READY, "choosing the dinner action should enter the meal scene")
	_expect(game.active_meal_session.meal_id == "dinner", "the penultimate phase should schedule dinner rather than night rations")
	game.state.food = 1
	game._on_choice_selected("meal_resolve")
	_expect(int(game.active_meal["fed_count"]) == 1, "dinner UI should expose deterministic shortage allocation")
	_expect(int(game.active_meal["unfed_count"]) == game.state.all_characters().size() - 1, "residents after the last ration should remain unfed")
	_expect(game.state.food == 0, "shortage dinner should never overdraw public food")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "dinner should return to the dinner action phase")

	game.state.phase_index = 1
	game.state.food = 1
	var external_phase: int = game.state.phase_index
	var external: Dictionary = game.start_meal({
		"meal_id": "scripted_snack",
		"meal_label": "临时加餐",
		"participant_ids": [player.id],
		"presentation_mode": "background",
		"return_context": "external",
	})
	_expect(not external.has("error") and int(external["fed_count"]) == 1, "runtime meal entry should work outside scheduled meal phases")
	_expect(game.state.phase_index == external_phase and not game.state.has_acted(player.id), "externally triggered food events should remain phase- and action-independent")
	game.queue_free()
	await process_frame


func _finish() -> void:
	if failures.is_empty():
		print("MEAL EVENT TEST PASSED")
		quit(0)
		return
	for message in failures:
		push_error(message)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
