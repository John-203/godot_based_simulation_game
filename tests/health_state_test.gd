extends SceneTree

const HealthSystemScript = preload("res://game/systems/character_health_system.gd")
const ExplorationSimulatorScript = preload("res://game/systems/exploration_simulator.gd")
const ExplorationSessionScript = preload("res://game/systems/exploration_session.gd")
const GameScene := preload("res://scenes/game.tscn")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_nutrition_thresholds_idempotency_and_recovery()
	_test_mental_stress_stages_recovery_and_removal()
	_test_npc_removal_and_state_round_trip()
	_test_health_serialization_and_legacy_field()
	_test_exploration_modifiers_blocks_and_injuries()
	await _test_phase_order_ui_and_player_game_over()
	_finish()


func _test_nutrition_thresholds_idempotency_and_recovery() -> void:
	var state := DemoContent.create_new_game(9101)
	var target := state.character(state.player_id)
	for resident in state.all_characters():
		resident.satiety = 1.0
		resident.stress = 0.25
	var system = HealthSystemScript.new()
	var fifth_result: Dictionary = {}
	for ordinal in range(5):
		_set_phase_slot(state, ordinal)
		target.satiety = 0.10
		fifth_result = system.evaluate_phase_entry(state)
	_expect(target.health_state.nutrition_stage == CharacterHealthState.NUTRITION_HUNGRY, "five consecutive low-satiety checks should create hunger")
	_expect(target.health_state.consecutive_low_satiety_checks == 5, "hunger should retain its exact low-check streak")
	_expect(_has_nutrition_transition(fifth_result, target.id, CharacterHealthState.NUTRITION_HUNGRY), "the fifth check should report the hunger transition")
	var repeated := system.evaluate_phase_entry(state)
	_expect(bool(repeated.get("already_evaluated", false)), "re-entering the same phase should be idempotent")
	_expect(target.health_state.consecutive_low_satiety_checks == 5, "an idempotent phase entry must not add a second low check")

	for ordinal in range(5, 15):
		_set_phase_slot(state, ordinal)
		target.satiety = 0.10
		system.evaluate_phase_entry(state)
	_expect(target.health_state.nutrition_stage == CharacterHealthState.NUTRITION_MALNOURISHED, "fifteen consecutive low checks should create malnutrition")
	_expect(target.health_state.consecutive_low_satiety_checks == 15, "malnutrition should retain the full low-check streak")
	_expect(not target.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION), "malnutrition should prohibit exploration")

	for ordinal in range(15, 20):
		_set_phase_slot(state, ordinal)
		target.satiety = 0.80
		system.evaluate_phase_entry(state)
	_expect(target.health_state.nutrition_stage == CharacterHealthState.NUTRITION_HUNGRY, "five sufficient checks should recover malnutrition by exactly one level")
	_expect(target.health_state.consecutive_low_satiety_checks == 0, "one sufficient check should reset the low-satiety streak")
	for ordinal in range(20, 25):
		_set_phase_slot(state, ordinal)
		target.satiety = 0.80
		system.evaluate_phase_entry(state)
	_expect(target.health_state.nutrition_stage == CharacterHealthState.NUTRITION_NORMAL, "a second set of five sufficient checks should restore normal nutrition")
	_expect(target.health_state.is_well(), "a resident with normal nutrition and no conditions should derive as well")


func _test_mental_stress_stages_recovery_and_removal() -> void:
	var state := DemoContent.create_new_game(9151)
	var target := state.character(state.player_id)
	for resident in state.all_characters():
		resident.satiety = 1.0
		resident.stress = 0.25
	target.stress = 0.85
	var system = HealthSystemScript.new()
	var fifth_result: Dictionary = {}
	for ordinal in range(5):
		_set_phase_slot(state, ordinal)
		fifth_result = system.evaluate_phase_entry(state)
	_expect(target.health_state.mental_stage == CharacterHealthState.MENTAL_UNEASY, "five consecutive high-stress checks should create unease")
	_expect(target.health_state.consecutive_high_stress_checks == 5, "unease should retain its exact high-stress streak")
	_expect(_has_mental_transition(fifth_result, target.id, CharacterHealthState.MENTAL_UNEASY), "the fifth high-stress check should report the uneasy transition")
	for ordinal in range(5, 15):
		_set_phase_slot(state, ordinal)
		system.evaluate_phase_entry(state)
	_expect(target.health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS, "fifteen consecutive high-stress checks should create anxiety")
	_expect(target.health_state.consecutive_anxious_high_stress_checks == 0, "the anxiety departure streak should begin after anxiety is established")
	for ordinal in range(15, 18):
		_set_phase_slot(state, ordinal)
		system.evaluate_phase_entry(state)
	_expect(target.health_state.consecutive_anxious_high_stress_checks == 3, "continued high stress during anxiety should advance departure pressure")
	_set_phase_slot(state, 18)
	target.stress = 0.60
	system.evaluate_phase_entry(state)
	_expect(target.health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS, "middle-band stress should not instantly recover anxiety")
	_expect(target.health_state.consecutive_anxious_high_stress_checks == 3, "middle-band stress should pause rather than advance anxiety departure pressure")
	for ordinal in range(19, 24):
		_set_phase_slot(state, ordinal)
		target.stress = 0.35
		system.evaluate_phase_entry(state)
	_expect(target.health_state.mental_stage == CharacterHealthState.MENTAL_UNEASY, "five low-stress checks should recover anxiety by exactly one level")
	_expect(target.health_state.consecutive_anxious_high_stress_checks == 0, "genuine low-stress recovery should break the anxious high-stress streak")
	for ordinal in range(24, 29):
		_set_phase_slot(state, ordinal)
		system.evaluate_phase_entry(state)
	_expect(target.health_state.mental_stage == CharacterHealthState.MENTAL_STABLE, "a second low-stress recovery cycle should restore stability")
	_expect(target.health_state.is_well(), "a nourished, stable resident without injuries or illnesses should derive as well")

	var removal_state := DemoContent.create_new_game(9152)
	var departing := removal_state.npc_characters()[0]
	var departing_id := departing.id
	for resident in removal_state.all_characters():
		resident.satiety = 1.0
		resident.stress = 0.25
	departing.stress = 0.90
	departing.health_state.mental_stage = CharacterHealthState.MENTAL_ANXIOUS
	departing.health_state.consecutive_anxious_high_stress_checks = HealthSystemScript.ANXIOUS_REMOVAL_AFTER_CHECKS - 1
	var removal_result := system.evaluate_phase_entry(removal_state)
	_expect(removal_state.character(departing_id) == null, "continued high stress during anxiety should remove an NPC after the configured threshold")
	_expect(String(removal_state.departed_characters[0].get("reason", "")) == "chronic_anxiety", "anxiety departure should retain its distinct archive reason")
	_expect(not bool(removal_result.get("player_removed", true)), "an NPC anxiety departure must not remove player control")


func _test_npc_removal_and_state_round_trip() -> void:
	var state := DemoContent.create_new_game(9201)
	var target := state.npc_characters()[0]
	var target_id := target.id
	for resident in state.all_characters():
		resident.satiety = 1.0
		resident.stress = 0.25
	var system = HealthSystemScript.new()
	var final_result: Dictionary = {}
	for ordinal in range(35):
		_set_phase_slot(state, ordinal)
		if state.character(target_id):
			state.character(target_id).satiety = 0.05
		final_result = system.evaluate_phase_entry(state)
	_expect(state.character(target_id) == null, "thirty-five consecutive low checks should remove an NPC from the active roster")
	_expect(state.departed_characters.size() == 1, "formal removal should archive exactly one departed resident")
	_expect(String(state.departed_characters[0].get("reason", "")) == "starvation", "the departure archive should retain the starvation reason")
	_expect(not bool(state.departed_characters[0].get("was_player", true)), "NPC removal must not be mislabeled as player game over")
	_expect(not bool(final_result.get("player_removed", true)), "an NPC departure should not remove player control")
	for survivor in state.all_characters():
		_expect(not survivor.favor.has(target_id), "active relationship dictionaries should not retain a removed resident")
	var departure_count := state.departed_characters.size()
	var repeated := system.evaluate_phase_entry(state)
	_expect(bool(repeated.get("already_evaluated", false)) and state.departed_characters.size() == departure_count, "same-phase reevaluation must not duplicate a departure")
	var restored := ShelterState.from_dictionary(state.to_dictionary())
	_expect(restored.departed_characters.size() == 1, "departed-character archives should survive state serialization")
	_expect(restored.last_health_evaluation_key == state.last_health_evaluation_key, "the health idempotency stamp should survive state serialization")


func _test_health_serialization_and_legacy_field() -> void:
	var state := _simple_state(9301)
	var character := state.character(state.player_id)
	character.health_state.nutrition_stage = CharacterHealthState.NUTRITION_HUNGRY
	character.health_state.consecutive_low_satiety_checks = 7
	character.health_state.nutrition_last_check_day = 2
	character.health_state.nutrition_last_check_phase_id = "work"
	character.health_state.nutrition_last_check_was_low = true
	character.health_state.mental_stage = CharacterHealthState.MENTAL_ANXIOUS
	character.health_state.consecutive_high_stress_checks = 15
	character.health_state.consecutive_anxious_high_stress_checks = 4
	character.health_state.mental_last_check_day = 2
	character.health_state.mental_last_check_phase_id = "work"
	character.health_state.mental_last_check_band = "high"
	character.health_state.apply_exploration_injury(CharacterHealthState.SEVERITY_MINOR, 2, "work")
	var stored := character.to_dictionary()
	var condition: Dictionary = stored["condition"]
	_expect(
		condition.has("health_state") and not condition.has("health") and not condition.has("energy"),
		"new character saves should store neither an HP field nor an energy meter"
	)
	var restored := ShelterCharacter.from_dictionary(stored)
	_expect(restored.health_state.nutrition_stage == CharacterHealthState.NUTRITION_HUNGRY, "nutrition stage should survive character serialization")
	_expect(restored.health_state.consecutive_low_satiety_checks == 7, "nutrition counters should survive character serialization")
	_expect(restored.health_state.nutrition_last_check_was_low, "the most recent low-satiety verdict should survive character serialization")
	_expect(restored.health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS, "mental stage should survive character serialization")
	_expect(restored.health_state.consecutive_anxious_high_stress_checks == 4, "anxious high-stress progress should survive character serialization")
	_expect(restored.health_state.mental_last_check_band == "high", "the most recent stress verdict should survive character serialization")
	_expect(restored.health_state.injuries.size() == 1, "named injuries should survive character serialization")

	var legacy := stored.duplicate(true)
	var legacy_condition: Dictionary = legacy["condition"]
	legacy_condition.erase("health_state")
	legacy_condition["health"] = 0.12
	legacy_condition["energy"] = 0.12
	var migrated := ShelterCharacter.from_dictionary(legacy)
	_expect(migrated.health_state.is_well(), "legacy health percentages should be ignored instead of becoming hidden HP-derived conditions")


func _test_exploration_modifiers_blocks_and_injuries() -> void:
	var healthy_state := _simple_state(9401)
	var hungry_state := _simple_state(9401)
	healthy_state.rng.seed = 777
	hungry_state.rng.seed = 777
	hungry_state.character(hungry_state.player_id).health_state.nutrition_stage = CharacterHealthState.NUTRITION_HUNGRY
	var simulator = ExplorationSimulatorScript.new()
	var healthy_session = ExplorationSessionScript.new().configure({"leader_id": healthy_state.player_id}, healthy_state)
	var hungry_session = ExplorationSessionScript.new().configure({"leader_id": hungry_state.player_id}, hungry_state)
	simulator.begin_exploration(healthy_state, healthy_session)
	simulator.begin_exploration(hungry_state, hungry_session)
	simulator.resolve_event_choice(healthy_state, healthy_session, "shelf_skip")
	simulator.resolve_event_choice(hungry_state, hungry_session, "shelf_skip")
	var healthy_danger: Dictionary = simulator.resolve_event_choice(healthy_state, healthy_session, "danger_risk")["stage_result"]
	var hungry_danger: Dictionary = simulator.resolve_event_choice(hungry_state, hungry_session, "danger_risk")["stage_result"]
	_expect(int(hungry_danger.get("total", 0)) == int(healthy_danger.get("total", 0)) - 2, "hunger should apply the configured penalty to staged danger checks")

	var blocked_state := _simple_state(9402)
	blocked_state.character(blocked_state.player_id).health_state.nutrition_stage = CharacterHealthState.NUTRITION_MALNOURISHED
	var blocked := simulator.resolve_exploration(blocked_state, blocked_state.player_id)
	_expect(String(blocked.get("error", "")) == "action_blocked_by_health", "the bottom-level resolver should reject malnourished explorers")

	var found_minor := false
	var found_serious := false
	for roll_seed in range(1, 120):
		var attempt := _simple_state(9500 + roll_seed)
		attempt.rng.seed = roll_seed
		var session = ExplorationSessionScript.new().configure({"leader_id": attempt.player_id}, attempt)
		simulator.begin_exploration(attempt, session)
		simulator.resolve_event_choice(attempt, session, "shelf_skip")
		var result: Dictionary = simulator.resolve_event_choice(attempt, session, "danger_risk")["stage_result"]
		var leader := attempt.character(attempt.player_id)
		var severity := String(result.get("injury_event", {}).get("severity", ""))
		if severity == CharacterHealthState.SEVERITY_MINOR and not found_minor:
			found_minor = true
			_expect(leader.health_state.injuries.size() == 1, "failed danger crossing should create a named minor injury")
		if severity == CharacterHealthState.SEVERITY_SERIOUS and not found_serious:
			found_serious = true
			_expect(leader.health_state.injuries.size() == 1, "severe danger failure should create a named injury")
			_expect(not leader.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION), "a serious exploration injury should block another exploration")
			var blocked_repeat := simulator.resolve_exploration(attempt, leader.id)
			_expect(String(blocked_repeat.get("error", "")) == "action_blocked_by_health", "the resolver should enforce a serious injury on repeated calls")
			var recovery_events: Array[Dictionary] = []
			for phase_check in range(15):
				recovery_events = leader.health_state.advance_temporary_conditions(
					2 + floori(float(phase_check) / 5.0),
					String(ShelterState.PHASES[phase_check % 5]["id"])
				)
			_expect(leader.health_state.injuries.is_empty(), "a serious exploration injury should recover after fifteen phase checks")
			_expect(not recovery_events.is_empty() and recovery_events[0].get("kind", "") == "condition_recovered", "injury recovery should emit a semantic event")
		if found_minor and found_serious:
			break
	_expect(found_minor, "risky danger crossing should retain a reachable minor-injury path")
	_expect(found_serious, "risky danger crossing should retain a reachable serious-injury path")


func _test_phase_order_ui_and_player_game_over() -> void:
	var game = GameScene.instantiate()
	root.add_child(game)
	await process_frame
	var player: ShelterCharacter = game.state.character(game.state.player_id)
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "a new game should reach the action screen without forcing breakfast")
	_expect("scheduled_meal" in game.view.visible_choice_ids, "breakfast should be available as an explicit action-page event")
	_expect(game.state.last_health_evaluation_key == game.state.current_phase_key(), "phase entry should store the health idempotency key before presenting optional events")
	var food_before_breakfast: int = game.state.food
	player.satiety = 0.20
	game._on_choice_selected("scheduled_meal")
	_expect(game.flow_state == game.FlowState.MEAL_READY, "the breakfast scene should open only after the player chooses it")
	game._on_choice_selected("meal_cancel")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "leaving breakfast before distribution should return to the action screen")
	_expect(game.state.food == food_before_breakfast and is_equal_approx(player.satiety, 0.20), "leaving breakfast should not change food or satiety")
	_expect(not game.state.has_completed_scheduled_meal("breakfast"), "leaving breakfast should keep it pending")
	game._on_choice_selected("scheduled_meal")
	game._on_choice_selected("meal_resolve")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "resolved breakfast should return to the same player turn")
	_expect(player.satiety >= 0.34, "resolved breakfast should apply its satiety gain")
	_expect("scheduled_meal" not in game.view.visible_choice_ids, "completed breakfast should disappear from the action page")

	player.satiety = 0.05
	player.health_state.consecutive_low_satiety_checks = 4
	game.state.phase_index = 1
	game._enter_current_phase()
	_expect(game.flow_state == game.FlowState.HEALTH_REPORT, "a visible nutrition transition should interrupt phase entry with a report")
	_expect(player.health_state.nutrition_stage == CharacterHealthState.NUTRITION_HUNGRY, "the phase report should reflect the applied hunger state")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "health reports should continue to the normal phase action page")
	var details_layer = game.view.character_information_layer
	details_layer.show_details(player, game.state)
	_expect(details_layer.details_text.text.contains("连续低饱食判定"), "full character details should expose current nutrition counters")
	details_layer.close_details()

	player.health_state.nutrition_stage = CharacterHealthState.NUTRITION_MALNOURISHED
	game._present_player_turn()
	_expect("explore_start" not in game.view.visible_choice_ids, "the player menu should hide exploration when health prohibits it")
	var runtime_block: Dictionary = game.start_exploration({"leader_id": player.id, "presentation_mode": "background"})
	_expect(String(runtime_block.get("error", "")) == "action_blocked_by_health", "the production runtime entry should reject a stale blocked command")

	player.health_state.nutrition_stage = CharacterHealthState.NUTRITION_NORMAL
	var blocked_companion: ShelterCharacter = game.state.npc_characters()[0]
	blocked_companion.health_state.nutrition_stage = CharacterHealthState.NUTRITION_MALNOURISHED
	var started: Dictionary = game.start_exploration({
		"leader_id": player.id,
		"candidate_ids": [blocked_companion.id],
		"presentation_mode": "interactive",
	})
	_expect(bool(started.get("pending", false)), "a healthy leader should still be able to open exploration")
	_expect(blocked_companion.id not in game.active_exploration_session.candidate_ids, "health-blocked companions should be removed from the runtime candidate set")
	game._cancel_active_exploration()
	game.queue_free()
	await process_frame

	var game_over = GameScene.instantiate()
	root.add_child(game_over)
	await process_frame
	if game_over.flow_state == game_over.FlowState.MEAL_READY:
		game_over._on_choice_selected("meal_resolve")
		game_over._on_continue_selected()
	var doomed_id: String = game_over.state.player_id
	var doomed: ShelterCharacter = game_over.state.character(doomed_id)
	doomed.satiety = 0.0
	doomed.health_state.nutrition_stage = CharacterHealthState.NUTRITION_MALNOURISHED
	doomed.health_state.consecutive_low_satiety_checks = 34
	game_over.state.last_health_evaluation_key = ""
	game_over._complete_phase_entry()
	_expect(game_over.flow_state == game_over.FlowState.GAME_OVER, "removing the protagonist should enter a terminal game-over state")
	_expect(game_over.state.player_id.is_empty() and game_over.state.character(doomed_id) == null, "player removal should not silently transfer control")
	_expect(not game_over.view.continue_button.visible, "the game-over report should not expose an inert continue action")
	_expect(not game_over.state.departed_characters.is_empty() and bool(game_over.state.departed_characters[0].get("was_player", false)), "player departure should retain a formal archived snapshot")
	game_over.queue_free()
	await process_frame

	var anxiety_game_over = GameScene.instantiate()
	root.add_child(anxiety_game_over)
	await process_frame
	if anxiety_game_over.flow_state == anxiety_game_over.FlowState.MEAL_READY:
		anxiety_game_over._on_choice_selected("meal_resolve")
		anxiety_game_over._on_continue_selected()
	var anxious_player_id: String = anxiety_game_over.state.player_id
	var anxious_player: ShelterCharacter = anxiety_game_over.state.character(anxious_player_id)
	anxious_player.satiety = 1.0
	anxious_player.stress = 0.90
	anxious_player.health_state.mental_stage = CharacterHealthState.MENTAL_ANXIOUS
	anxious_player.health_state.consecutive_anxious_high_stress_checks = HealthSystemScript.ANXIOUS_REMOVAL_AFTER_CHECKS - 1
	anxiety_game_over.state.last_health_evaluation_key = ""
	anxiety_game_over._complete_phase_entry()
	_expect(anxiety_game_over.flow_state == anxiety_game_over.FlowState.GAME_OVER, "a player anxiety departure should enter the terminal game-over state")
	_expect(anxiety_game_over.state.player_id.is_empty() and anxiety_game_over.state.character(anxious_player_id) == null, "anxiety departure should remove the player without transferring control")
	_expect(String(anxiety_game_over.state.departed_characters[0].get("reason", "")) == "chronic_anxiety", "player anxiety departure should retain its distinct archive reason")
	_expect(anxiety_game_over.view.story_title.text.contains("离开了避难所"), "player anxiety departure should present its dedicated ending")
	anxiety_game_over.queue_free()
	await process_frame


func _simple_state(seed: int) -> ShelterState:
	var state := ShelterState.new()
	state.configure_seed(seed)
	var character := ShelterCharacter.new().configure("resident", "测试居民", Color.WHITE)
	character.satiety = 0.75
	character.stress = 0.25
	state.add_character(character)
	state.player_id = character.id
	return state


func _set_phase_slot(state: ShelterState, ordinal: int) -> void:
	state.day = 1 + floori(float(ordinal) / float(ShelterState.PHASES.size()))
	state.phase_index = ordinal % ShelterState.PHASES.size()


func _has_nutrition_transition(result: Dictionary, character_id: String, to_stage: String) -> bool:
	for event in result.get("events", []):
		if (
			String(event.get("kind", "")) == "nutrition_changed"
			and String(event.get("character_id", "")) == character_id
			and String(event.get("to", "")) == to_stage
		):
			return true
	return false


func _has_mental_transition(result: Dictionary, character_id: String, to_stage: String) -> bool:
	for event in result.get("events", []):
		if (
			String(event.get("kind", "")) == "mental_state_changed"
			and String(event.get("character_id", "")) == character_id
			and String(event.get("to", "")) == to_stage
		):
			return true
	return false


func _finish() -> void:
	if failures.is_empty():
		print("HEALTH, NUTRITION AND MENTAL STATE TEST PASSED")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
