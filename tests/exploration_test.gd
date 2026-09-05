extends SceneTree

const ExplorationSimulatorScript = preload("res://game/systems/exploration_simulator.gd")
const ExplorationSessionScript = preload("res://game/systems/exploration_session.gd")
const CharacterActionPlannerScript = preload("res://game/systems/character_action_planner.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_phase_independent_availability()
	_test_npc_planner_is_phase_independent()
	_test_deterministic_staged_resolution()
	_test_choice_cost_and_availability()
	_test_companion_staged_resolution()
	await _test_generic_npc_runtime_entry()
	await _test_npc_can_invite_player()
	await _test_complete_ui_flow()
	await _test_refused_invitation_ui_flow()
	_finish()


func _test_phase_independent_availability() -> void:
	var state := DemoContent.create_new_game(6101)
	for phase_index in ShelterState.PHASES.size():
		state.phase_index = phase_index
		var choice_ids := _choice_ids(DemoContent.player_turn_scene(state, false))
		_expect("explore_start" in choice_ids, "exploration should be callable during %s" % state.current_phase_id())
	var party_ids := _choice_ids(DemoContent.exploration_party_scene(state))
	_expect(DemoContent.exploration_party_scene(state)["presentation"] == "exploration", "party selection should declare the dedicated exploration presentation")
	_expect("explore_solo" in party_ids, "party selection should allow solo exploration")
	_expect("explore_cancel" in party_ids, "party selection should allow returning without spending the action")
	for companion in state.npc_characters():
		_expect("explore_invite:%s" % companion.id in party_ids, "every resident should be available as an optional companion")
	var npc_leader := state.npc_characters()[0]
	var npc_candidates: Array[String] = [state.npc_characters()[1].id]
	var npc_party := DemoContent.exploration_party_scene(state, npc_leader.id, npc_candidates)
	_expect("explore_invite:%s" % npc_candidates[0] in _choice_ids(npc_party), "party content should accept a non-player leader and explicit candidates")


func _test_npc_planner_is_phase_independent() -> void:
	var first := DemoContent.create_new_game(6111)
	var repeated := DemoContent.create_new_game(6111)
	first.phase_index = 0
	repeated.phase_index = 4
	var first_actor := first.npc_characters()[0]
	var repeated_actor := repeated.character(first_actor.id)
	for actor in [first_actor, repeated_actor]:
		actor.rationality = 1.0
		actor.stress = 0.0
		actor.intelligence = 1.0
	first.food = 0
	repeated.food = 0
	var first_action := CharacterActionPlannerScript.new().plan_action(first, first_actor.id)
	var repeated_action := CharacterActionPlannerScript.new().plan_action(repeated, repeated_actor.id)
	_expect(first_action["kind"] == repeated_action["kind"], "NPC exploration choice should not change only because the phase ID changed")
	_expect(first_action.get("action_roll", {})["total"] == repeated_action.get("action_roll", {})["total"], "phase-independent NPC planning should preserve the same decision roll")


func _test_deterministic_staged_resolution() -> void:
	var first_state := DemoContent.create_new_game(6201)
	var repeated_state := DemoContent.create_new_game(6201)
	first_state.phase_index = 1
	repeated_state.phase_index = 1
	var original_day := first_state.day
	var original_phase := first_state.phase_index
	var first_session = ExplorationSessionScript.new().configure({"leader_id": first_state.player_id}, first_state)
	var repeated_session = ExplorationSessionScript.new().configure({"leader_id": repeated_state.player_id}, repeated_state)
	var simulator := ExplorationSimulatorScript.new()
	_expect(not simulator.begin_exploration(first_state, first_session).has("error"), "staged exploration should begin for a healthy leader")
	_expect(not simulator.begin_exploration(repeated_state, repeated_session).has("error"), "repeated staged exploration should begin")
	_expect(first_session.event_queue == ["shelf_search", "danger_crossing", "survivor_encounter"], "the demo should use the fixed three-event order")
	for choice_id in ["shelf_search", "danger_risk", "survivor_refuse"]:
		var first_stage := simulator.resolve_event_choice(first_state, first_session, choice_id)
		var repeated_stage := simulator.resolve_event_choice(repeated_state, repeated_session, choice_id)
		_expect(not first_stage.has("error") and not repeated_stage.has("error"), "each fixed event should accept its matching choice")
		_expect(first_stage["stage_result"] == repeated_stage["stage_result"], "same seed and choices should reproduce every event result")
	var first_result := simulator.finalize_exploration(first_state, first_session)
	var repeated_result := simulator.finalize_exploration(repeated_state, repeated_session)
	_expect(first_result == repeated_result, "same seed and choices should reproduce the final exploration summary")
	_expect(first_result["event_results"].size() == 3, "final exploration should retain all three event results")
	_expect(first_result["survivor"]["encountered"] and not first_result["survivor"]["accepted"], "refused generated survivor should be recorded without joining")
	_expect(not first_state.character(String(first_result["survivor"]["character_id"])), "a refused survivor must not enter shelter state")
	_expect(not first_result["participant_deltas"][0].has("energy"), "staged exploration should not reintroduce energy deltas")
	_expect(first_state.day == original_day and first_state.phase_index == original_phase, "staged exploration must not advance time")
	_expect(not first_state.shelter_memories.is_empty() and first_state.shelter_memories[0]["kind"] == "exploration", "the shelter should retain one semantic exploration result")


func _test_choice_cost_and_availability() -> void:
	var state := DemoContent.create_new_game(6251)
	var leader := state.character(state.player_id)
	leader.satiety = 0.03
	var session = ExplorationSessionScript.new().configure({"leader_id": leader.id}, state)
	var simulator := ExplorationSimulatorScript.new()
	simulator.begin_exploration(state, session)
	var choices := simulator.event_choices(state, session)
	_expect(not bool(choices[0]["enabled"]), "shelf search should be disabled when any participant cannot pay its satiety cost")
	_expect(simulator.resolve_event_choice(state, session, "shelf_search").get("error", "") == "exploration_choice_unavailable", "an unavailable paid choice should be rejected by rules, not only hidden in UI")
	_expect(not simulator.resolve_event_choice(state, session, "shelf_skip").has("error"), "the free shelf choice should remain available")
	var danger_choices := simulator.event_choices(state, session)
	_expect(not bool(danger_choices[0]["enabled"]), "safe danger route should also require sufficient team satiety")


func _test_companion_staged_resolution() -> void:
	var state := DemoContent.create_new_game(6301)
	state.phase_index = 1
	var leader := state.character(state.player_id)
	var companion := state.npc_characters()[0]
	companion.favor[leader.id] = 0.5
	companion.altruism = 1.0
	companion.rationality = 1.0
	companion.stress = 0.0
	var simulator := ExplorationSimulatorScript.new()
	var invitation := simulator.consider_invitation(state, leader.id, companion.id)
	_expect(bool(invitation.get("accepted", false)), "a healthy, altruistic and friendly resident should accept the invitation")
	var leader_satiety_before := leader.satiety
	var companion_satiety_before := companion.satiety
	var session = ExplorationSessionScript.new().configure({"leader_id": leader.id}, state)
	simulator.begin_exploration(state, session, companion.id)
	simulator.resolve_event_choice(state, session, "shelf_search")
	simulator.resolve_event_choice(state, session, "danger_safe")
	var encounter := simulator.current_event_data(state, session)
	var survivor_snapshot: Dictionary = encounter["pending_survivor"]
	_expect(not survivor_snapshot.is_empty() and not state.character(String(survivor_snapshot["id"])), "encountered survivor should remain detached before the leader decides")
	_expect(simulator.current_event_data(state, session)["pending_survivor"] == survivor_snapshot, "re-presenting the encounter must not reroll the survivor")
	simulator.resolve_event_choice(state, session, "survivor_accept")
	var result := simulator.finalize_exploration(state, session)
	_expect(result["participant_ids"] == [leader.id, companion.id], "accepted newcomer must not be rewritten as an original explorer")
	_expect(result["returning_ids"].size() == 3, "accepted newcomer should appear in the returning group")
	var newcomer := state.character(String(result["survivor"]["character_id"]))
	_expect(newcomer != null and state.has_acted(newcomer.id), "accepted survivor should join exactly once and be unavailable for another action this phase")
	var restored := ShelterState.from_dictionary(state.to_dictionary())
	_expect(restored.character(newcomer.id) != null and restored.has_acted(newcomer.id), "accepted survivor and arrival action state should survive a shelter save round trip")
	_expect(is_equal_approx(leader.satiety, leader_satiety_before - 0.09), "leader should pay both selected team satiety costs")
	_expect(is_equal_approx(companion.satiety, companion_satiety_before - 0.09), "companion should pay the same team costs")
	_expect(not companion.memories.is_empty() and String(companion.memories[0]["tag"]).begins_with("exploration_"), "companion should retain the shared final memory")


func _test_generic_npc_runtime_entry() -> void:
	var game = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	_complete_initial_meal(game)
	game.state.phase_index = 3
	game._present_player_turn()
	var leader: ShelterCharacter = game.state.npc_characters()[0]
	var companion: ShelterCharacter = game.state.npc_characters()[1]
	var original_phase: int = game.state.phase_index
	var result: Dictionary = game.start_exploration({
		"leader_id": leader.id,
		"companion_id": companion.id,
		"companion_confirmed": true,
		"presentation_mode": "background",
		"return_context": "external",
		"record_stage": "npc",
	})
	_expect(not result.has("error") and result["leader_id"] == leader.id, "runtime entry should finish all stages for an arbitrary NPC leader")
	_expect(result["event_results"].size() == 3, "background exploration should use the same three event rules")
	_expect(result["participant_ids"] == [leader.id, companion.id], "confirmed NPC party should retain its requested participants")
	_expect(game.state.has_acted(leader.id) and game.state.has_acted(companion.id), "departure should spend every explorer's shared phase action")
	_expect(not game.state.has_acted(game.state.player_id), "NPC exploration should not consume an uninvolved player's action")
	_expect(game.state.phase_index == original_phase, "generic exploration should not advance or require a particular phase")
	var repeated: Dictionary = game.start_exploration({"leader_id": leader.id, "presentation_mode": "background"})
	_expect(repeated.get("error", "") == "leader_already_acted", "an explorer should not take a second action in the same phase")
	game.queue_free()
	await process_frame


func _test_npc_can_invite_player() -> void:
	var game = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	_complete_initial_meal(game)
	game.state.phase_index = 2
	game._present_player_turn()
	var leader: ShelterCharacter = game.state.npc_characters()[0]
	var player: ShelterCharacter = game.state.character(game.state.player_id)
	var started: Dictionary = game.start_exploration({
		"leader_id": leader.id,
		"companion_id": player.id,
		"presentation_mode": "observe",
		"return_context": "player_turn",
		"record_stage": "npc",
	})
	_expect(bool(started.get("pending", false)), "NPC invitation to the player should wait for player input")
	_expect(game.flow_state == game.FlowState.EXPLORATION_PLAYER_INVITATION, "NPC-to-player exploration should enter the manual invitation scene")
	game._on_choice_selected("explore_accept_invitation")
	_expect(game.flow_state == game.FlowState.EXPLORATION_EVENT_RESULT, "after accepting, the NPC leader should resolve the first stage while the player observes")
	_expect(game.state.has_acted(leader.id) and game.state.has_acted(player.id), "accepting should consume both actions at departure")
	_complete_staged_ui_exploration(game)
	_expect(game.flow_state == game.FlowState.EXPLORATION_RESULT, "observed NPC exploration should end on the shared summary page")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "external NPC invitation should return to its requested context")
	game.queue_free()
	await process_frame


func _test_complete_ui_flow() -> void:
	var game = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	_complete_initial_meal(game)
	game.state.phase_index = 0
	game._present_player_turn()
	var original_phase: int = game.state.phase_index
	var original_food: int = game.state.food
	var leader: ShelterCharacter = game.state.character(game.state.player_id)
	var original_satiety: float = leader.satiety
	var companion: ShelterCharacter = game.state.npc_characters()[0]
	companion.favor[leader.id] = 0.5
	companion.altruism = 1.0
	companion.rationality = 1.0
	companion.stress = 0.0
	var companion_satiety_before := companion.satiety
	game._on_choice_selected("explore_start")
	_expect(game.flow_state == game.FlowState.EXPLORATION_PARTNER_SELECTION, "exploration should enter partner selection before departure")
	_expect(game.exploration_view.participant_ids == [leader.id], "party selection should show only the leader")
	game._on_choice_selected("explore_invite:%s" % companion.id)
	_expect(game.flow_state == game.FlowState.EXPLORATION_EVENT_CHOICE, "accepted invitation should enter the first event instead of resolving immediately")
	_expect(game.state.has_acted(leader.id) and game.state.has_acted(companion.id), "both actions should be committed as soon as the party departs")
	_expect("shelf_search" in game.exploration_view.visible_choice_ids and "shelf_skip" in game.exploration_view.visible_choice_ids, "shelf stage should expose search and skip branches")
	game._on_choice_selected("shelf_search")
	_expect(game.flow_state == game.FlowState.EXPLORATION_EVENT_RESULT, "a stage choice should first show its own outcome")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.EXPLORATION_EVENT_CHOICE and "danger_safe" in game.exploration_view.visible_choice_ids, "continuing should enter the fixed danger stage")
	game._on_choice_selected("danger_safe")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.EXPLORATION_EVENT_CHOICE and "survivor_accept" in game.exploration_view.visible_choice_ids, "third stage should present the generated survivor decision")
	var pending_id := String(game.active_exploration_session.pending_survivor["id"])
	_expect(not game.state.character(pending_id), "survivor portrait should be inspectable without prematurely joining shelter state")
	_expect(game.exploration_view.participant_ids == [leader.id, companion.id, pending_id], "encounter scene should show only the party and pending survivor")
	game.exploration_view._on_character_card_pressed(pending_id)
	_expect(game.exploration_view.character_information_layer.is_details_open(), "pending survivor card should support the debug detail inspector")
	game.exploration_view.character_information_layer.close_details()
	game._on_choice_selected("survivor_accept")
	_expect(game.state.character(pending_id) != null and game.state.has_acted(pending_id), "accept choice should add the stable generated survivor once")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.EXPLORATION_RESULT, "all three event outcomes should lead to one final summary")
	_expect(game.active_exploration["event_results"].size() == 3, "summary should retain each branch result")
	_expect(game.exploration_view.participant_ids == [leader.id, companion.id, pending_id], "return summary should show the accepted newcomer with the expedition")
	_expect(game.state.food >= original_food, "exploration should not silently remove public food")
	_expect(is_equal_approx(leader.satiety, original_satiety - 0.09), "selected shelf and safe-route branches should cost the leader 9 satiety points")
	_expect(is_equal_approx(companion.satiety, companion_satiety_before - 0.09), "selected team costs should also apply to the companion")
	_expect(game.state.phase_index == original_phase, "exploration summary must remain in the originating phase")
	game._on_continue_selected()
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "returning from exploration should restore player turn")
	_expect(game.view.visible_choice_ids == ["end_player_turn"], "completed explorer should only be able to end the phase")
	game.queue_free()
	await process_frame


func _test_refused_invitation_ui_flow() -> void:
	var game = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	_complete_initial_meal(game)
	game.state.phase_index = 4
	game._present_player_turn()
	var leader: ShelterCharacter = game.state.character(game.state.player_id)
	var companion: ShelterCharacter = game.state.npc_characters()[0]
	var other_companion: ShelterCharacter = game.state.npc_characters()[1]
	companion.favor[leader.id] = -1.0
	companion.altruism = -1.0
	companion.rationality = -1.0
	companion.stress = 1.0
	game._on_choice_selected("explore_start")
	game._on_choice_selected("explore_invite:%s" % companion.id)
	_expect(game.flow_state == game.FlowState.EXPLORATION_INVITATION_REFUSED, "unwilling companion should reach refusal outcome")
	_expect(not game.state.has_acted(leader.id), "refused invitation should not consume the leader action before departure")
	game._on_continue_selected()
	_expect("explore_invite:%s" % companion.id not in game.exploration_view.visible_choice_ids, "refused resident should not be inviteable twice this phase")
	_expect("explore_invite:%s" % other_companion.id in game.exploration_view.visible_choice_ids, "other residents should remain available")
	game._on_choice_selected("explore_cancel")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and not game.player_acted, "party selection remains the only cancellable exploration boundary")
	game._on_choice_selected("explore_start")
	_expect("explore_invite:%s" % companion.id not in game.exploration_view.visible_choice_ids, "cancel and reopen should preserve refused invitation")
	game._on_choice_selected("explore_cancel")
	game.queue_free()
	await process_frame


func _complete_staged_ui_exploration(game) -> void:
	var guard := 0
	while game.active_exploration_session and game.flow_state != game.FlowState.EXPLORATION_RESULT and guard < 12:
		guard += 1
		if game.flow_state == game.FlowState.EXPLORATION_EVENT_RESULT:
			game._on_continue_selected()
		elif game.flow_state == game.FlowState.EXPLORATION_EVENT_CHOICE:
			var choice_id: String = game.exploration_view.visible_choice_ids[0]
			game._on_choice_selected(choice_id)
		else:
			break


func _choice_ids(scene: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for choice in scene.get("choices", []):
		result.append(String(choice.get("id", "")))
	return result


func _complete_initial_meal(game) -> void:
	if game.flow_state == game.FlowState.PLAYER_TURN and "scheduled_meal" in game.view.visible_choice_ids:
		game._on_choice_selected("scheduled_meal")
	if game.flow_state == game.FlowState.MEAL_READY:
		game._on_choice_selected("meal_resolve")
		game._on_continue_selected()


func _finish() -> void:
	if failures.is_empty():
		print("STAGED EXPLORATION TEST PASSED")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
