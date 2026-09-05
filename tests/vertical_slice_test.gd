extends SceneTree

const ConversationSimulatorScript = preload("res://game/systems/conversation_simulator.gd")
const RESULT_GRADES := ["critical_failure", "failure", "partial", "success", "strong_success", "critical_success"]
const RESPONSE_IDS := ["respond_openly", "listen_carefully", "keep_distance"]
const INTENT_IDS := ["share_feeling", "seek_support", "practical_talk", "confront_issue"]

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_random_cast_generation()
	_test_minimal_character_model()
	_test_personality_impressions()
	_test_player_selects_target()
	_test_uncontrolled_player_uses_ai_intent_logic()
	_test_ai_action_is_probabilistic()
	_test_npc_can_choose_player_or_npc()
	_test_unattended_phase()
	_test_time_only_advances_at_boundary()
	await _test_full_ui_flow()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("RANDOM CAST CONVERSATION TEST PASSED")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)


func _test_random_cast_generation() -> void:
	var first := DemoContent.create_new_game(4101)
	var repeated := DemoContent.create_new_game(4101)
	var other := DemoContent.create_new_game(4102)
	_expect(first.all_characters().size() == DemoContent.DEFAULT_CAST_SIZE, "the demo should generate the configured random cast")
	_expect(first.player_id == first.all_characters()[0].id, "the first generated resident should be player-controlled")
	_expect(_cast_signature(first) == _cast_signature(repeated), "the same run seed should reproduce the complete cast")
	_expect(_cast_signature(first) != _cast_signature(other), "a different run seed should change the generated cast")
	var names: Dictionary[String, bool] = {}
	for resident in first.all_characters():
		_expect(resident.appearance != null, "every demo resident should carry generated appearance data")
		if resident.appearance:
			_expect(not resident.appearance.parts.is_empty(), "every demo resident should persist final part IDs")
			_expect(resident.appearance.transform_overrides.is_empty(), "demo generation should retain calibrated transforms")
		_expect(not names.has(resident.display_name), "generated display names should be unique within one cast")
		names[resident.display_name] = true


func _test_minimal_character_model() -> void:
	var state := DemoContent.create_new_game(4101)
	for character in state.all_characters():
		_expect(character.extroversion >= -1.0 and character.extroversion <= 1.0, "extroversion must stay on the minimal axis")
		_expect(character.altruism >= -1.0 and character.altruism <= 1.0, "altruism must stay on the minimal axis")
		_expect(character.rationality >= -1.0 and character.rationality <= 1.0, "rationality must stay on the minimal axis")
		_expect(character.strength >= 0.0 and character.strength <= 1.0, "strength must be normalized")
		_expect(character.intelligence >= 0.0 and character.intelligence <= 1.0, "intelligence must be normalized")
		_expect(character.social >= 0.0 and character.social <= 1.0, "social must be normalized")


func _test_personality_impressions() -> void:
	var expected := {
		"111": "可靠的奉献者",
		"110": "乐观的老好人",
		"101": "精明的狐狸",
		"100": "任性的要求者",
		"011": "沉默的实干家",
		"010": "心软的倾听者",
		"001": "冷静的独狼",
		"000": "敏感的刺猬",
	}
	for key in expected:
		var character := ShelterCharacter.new().configure("test", "测试角色", Color.WHITE)
		character.extroversion = 0.8 if String(key).substr(0, 1) == "1" else -0.8
		character.altruism = 0.8 if String(key).substr(1, 1) == "1" else -0.8
		character.rationality = 0.8 if String(key).substr(2, 1) == "1" else -0.8
		_expect(character.personality_impression(1001) == expected[key], "personality impression %s must use its canonical name" % key)


func _test_player_selects_target() -> void:
	var state := DemoContent.create_new_game(7291)
	var target := state.npc_characters()[0]
	var simulator := ConversationSimulatorScript.new()
	var conversation: Dictionary = simulator.plan_player_conversation(state, target.id, "seek_support")
	_expect(conversation["initiator_id"] == state.player_id, "player conversation must use the generated protagonist as initiator")
	_expect(conversation["target_id"] == target.id, "the player's selected target must not be replaced by an event roll")
	_expect(bool(conversation["player_selected_target"]), "the conversation should remember that the target was player-selected")
	_expect(bool(conversation["player_selected_intent"]), "a directly controlled protagonist should retain player intent authority")
	_expect(String(conversation["intent"]) == "seek_support", "the player-selected intent must not be replaced by an AI roll")
	_expect(bool(conversation["intent_roll"].get("player_selected", false)) and int(conversation["intent_roll"]["die"]) == 0, "player intent selection should bypass the AI intent roll")
	for intent_id in INTENT_IDS:
		var selected: Dictionary = simulator.plan_player_conversation(state, target.id, intent_id)
		_expect(String(selected.get("intent", "")) == intent_id, "every offered player intent should remain selectable")
	var response_roll: Dictionary = simulator.pick_ai_response(state, conversation)
	_expect(String(response_roll["id"]) in RESPONSE_IDS, "the target should choose a valid response")
	var resolution: Dictionary = simulator.resolve_conversation(state, conversation, String(response_roll["id"]), response_roll)
	_expect(String(resolution["grade"]) in RESULT_GRADES, "a conversation should produce a graded result")
	_expect(state.character(state.player_id).memories.size() == 1, "the generated protagonist should remember a resolved conversation")
	_expect(target.memories.size() == 1, "the generated responder should remember a resolved conversation")


func _test_uncontrolled_player_uses_ai_intent_logic() -> void:
	var state := DemoContent.create_new_game(7292)
	var player := state.character(state.player_id)
	player.extroversion = 1.0
	player.stress = 1.0
	var simulator := ConversationSimulatorScript.new()
	var autonomous_conversation: Dictionary = {}
	for _attempt in range(40):
		var action: Dictionary = simulator.plan_ai_action(state, player.id)
		if String(action.get("kind", "")) == "conversation":
			autonomous_conversation = action
			break
	_expect(not autonomous_conversation.is_empty(), "an uncontrolled player character should still reach the shared AI conversation path")
	if autonomous_conversation.is_empty():
		return
	_expect(not bool(autonomous_conversation.get("player_selected_target", true)), "AI fallback should choose the player character's target autonomously")
	_expect(not bool(autonomous_conversation.get("player_selected_intent", true)), "AI fallback should choose the player character's intent autonomously")
	_expect(int(autonomous_conversation["intent_roll"].get("die", 0)) in range(1, 21), "AI fallback should retain the normal d20 intent competition")


func _test_ai_action_is_probabilistic() -> void:
	var state := DemoContent.create_new_game(8123)
	var simulator := ConversationSimulatorScript.new()
	var actor := state.npc_characters()[0]
	actor.extroversion = -1.0
	actor.stress = 0.2
	var saw_talk := false
	var saw_idle := false
	for _attempt in 80:
		var action: Dictionary = simulator.plan_ai_action(state, actor.id)
		if String(action["kind"]) == "conversation":
			saw_talk = true
		else:
			saw_idle = true
	_expect(saw_talk, "a strongly introverted generated resident must still sometimes initiate conversation")
	_expect(saw_idle, "personality should change probability, not guarantee an action")


func _test_npc_can_choose_player_or_npc() -> void:
	var saw_player_target := false
	var saw_npc_target := false
	for seed in range(1, 161):
		var state := DemoContent.create_new_game(seed)
		var actor := state.npc_characters()[0]
		actor.extroversion = 1.0
		var action: Dictionary = ConversationSimulatorScript.new().plan_ai_action(state, actor.id)
		if String(action["kind"]) != "conversation":
			continue
		var target_id := String(action["target_id"])
		if target_id == state.player_id:
			saw_player_target = true
		elif target_id != actor.id:
			saw_npc_target = true
	_expect(saw_player_target, "a generated NPC must be able to select the generated protagonist")
	_expect(saw_npc_target, "a generated NPC must also be able to select another generated NPC")


func _test_unattended_phase() -> void:
	var state := DemoContent.create_new_game(9927)
	var records: Array[Dictionary] = ConversationSimulatorScript.new().simulate_unattended_phase(state)
	_expect(records.size() == state.all_characters().size(), "unattended simulation should give every generated resident one action")
	var initiators: Dictionary[String, bool] = {}
	for record in records:
		var action: Dictionary = record["action"]
		initiators[String(action["initiator_id"])] = true
		if String(action["kind"]) == "conversation":
			_expect(record.has("resolution"), "AI-to-AI conversation must resolve without player input")
			_expect(String(record["resolution"]["response_id"]) in RESPONSE_IDS, "AI responders must use the same response set as the player")
	for resident in state.all_characters():
		_expect(initiators.has(resident.id), "every generated resident should share the autonomous action pipeline")


func _test_time_only_advances_at_boundary() -> void:
	var state := DemoContent.create_new_game(3321)
	var original_day := state.day
	var original_phase := state.phase_index
	ConversationSimulatorScript.new().simulate_unattended_phase(state)
	_expect(state.day == original_day and state.phase_index == original_phase, "character actions must not advance time by themselves")
	state.advance_phase()
	_expect(state.phase_index == original_phase + 1, "the phase should advance exactly once at the explicit boundary")


func _test_full_ui_flow() -> void:
	var packed_scene: PackedScene = load("res://scenes/game.tscn")
	var game = packed_scene.instantiate()
	get_root().add_child(game)
	await process_frame
	_expect(game.flow_state == game.FlowState.PLAYER_TURN, "a new game should show the action screen before optional breakfast")
	_expect("scheduled_meal" in game.view.visible_choice_ids, "breakfast should be offered as a zero-action player choice")
	_complete_initial_meal(game)
	_expect(game.state.all_characters().size() == DemoContent.DEFAULT_CAST_SIZE, "main scene should initialize the random cast")
	_expect(game.view.character_cards.size() == DemoContent.DEFAULT_CAST_SIZE, "main scene should render every generated resident card")
	_test_character_information_layer(game)
	var initial_signature := _cast_signature(game.state)
	var initial_seed: int = game.state.seed_value
	game._on_choice_selected("reroll_cast")
	_expect(game.state.seed_value != initial_seed, "reroll should replace the cast with a new deterministic seed")
	_expect(_cast_signature(game.state) != initial_signature, "reroll should replace names or appearances")
	_complete_initial_meal(game)
	var original_phase: int = game.state.phase_index
	var target: ShelterCharacter = game.state.npc_characters()[0]
	_expect("talk_start" in game.view.visible_choice_ids, "main action screen should expose one consolidated conversation action")
	for choice_id in game.view.visible_choice_ids:
		_expect(not String(choice_id).begins_with("talk:"), "main action screen should not list one conversation button per resident")
	game._on_choice_selected("talk_start")
	_expect(game.flow_state == game.FlowState.PLAYER_CHOOSING_TALK_TARGET, "conversation action should open target selection")
	_expect(("talk:%s" % target.id) in game.view.visible_choice_ids, "target selection should list each available resident")
	_expect("cancel_talk_target" in game.view.visible_choice_ids, "target selection should provide a return action")
	_expect(game.view.save_button.disabled, "temporary target selection should not be treated as a stable save boundary")
	game._on_choice_selected("cancel_talk_target")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and not game.player_acted, "leaving target selection should not consume the action")
	game._on_choice_selected("talk_start")
	game._on_choice_selected("talk:%s" % target.id)
	_expect(game.flow_state == game.FlowState.PLAYER_CHOOSING_INTENT, "choosing a resident should enter the independent intent-selection scene")
	_expect(not game.player_acted, "opening intent selection should not consume the protagonist's action")
	_expect(game.view.conversation_name.text == target.display_name.to_upper(), "intent selection should show the chosen conversation target")
	for intent_id in INTENT_IDS:
		_expect(("intent:%s" % intent_id) in game.view.visible_choice_ids, "intent selection should expose %s to the player" % intent_id)
	game._on_choice_selected("cancel_player_conversation")
	_expect(game.flow_state == game.FlowState.PLAYER_TURN and not game.player_acted, "leaving intent selection should return without consuming the action")
	game._on_choice_selected("talk_start")
	game._on_choice_selected("talk:%s" % target.id)
	game._on_choice_selected("intent:confront_issue")
	_expect(game.player_acted, "confirming an intent should consume the protagonist's action")
	_expect(game.flow_state == game.FlowState.PLAYER_EXCHANGE_RESULT, "the NPC response should resolve after the player confirms an intent")
	_expect(String(game.active_conversation.get("intent", "")) == "confront_issue", "the resolved conversation should preserve the exact player-selected intent")
	_expect(game.state.phase_index == original_phase, "a completed player conversation must not advance time")
	_expect(not game.view.conversation_portrait.part_states.is_empty(), "conversation layer should render the generated composite portrait")
	game._on_continue_selected()
	game._on_choice_selected("end_player_turn")
	var safety := 0
	while game.flow_state != game.FlowState.PHASE_REPORT and safety < 16:
		if game.flow_state == game.FlowState.NPC_WAITING_RESPONSE:
			game._on_choice_selected("listen_carefully")
		elif game.flow_state in [
			game.FlowState.NPC_EXCHANGE_RESULT,
			game.FlowState.EXPLORATION_EVENT_RESULT,
			game.FlowState.NPC_EXPLORATION_RESULT,
		]:
			game._on_continue_selected()
		else:
			break
		safety += 1
	_expect(game.flow_state == game.FlowState.PHASE_REPORT, "all generated NPC decisions should end at the explicit phase report")
	_expect(game.state.phase_index == original_phase, "even the completed NPC phase must wait at the boundary before advancing time")
	game._on_continue_selected()
	_expect(game.state.phase_index == original_phase + 1, "only leaving the phase report should enter the next time segment")
	game.queue_free()
	await process_frame


func _test_character_information_layer(game) -> void:
	var resident: ShelterCharacter = game.state.npc_characters()[0]
	var card: Dictionary = game.view.character_cards[resident.id]
	var interaction: Button = card["interaction"]
	var layer = game.view.character_information_layer
	interaction.mouse_entered.emit()
	_expect(layer.hover_popup.visible, "hovering a resident card should show the temporary information popup")
	_expect(layer.hover_name.text == resident.display_name, "hover popup should read the current resident")
	_expect(layer.hover_state.text.contains("身心状态"), "hover popup should expose current state values")
	var day_before: int = game.state.day
	var phase_before: int = game.state.phase_index
	interaction.pressed.emit()
	_expect(layer.is_details_open(), "clicking a resident card should open complete character details")
	_expect(not layer.hover_popup.visible, "opening details should dismiss the temporary popup")
	_expect(layer.return_button.text == "返回对话 Demo", "character details should provide an explicit return button")
	_expect(layer.details_text.text.contains(resident.id), "character details should include hidden character IDs")
	_expect(layer.details_text.text.contains("raw"), "character details should include exact debug parameters")
	_expect(layer.details_text.text.contains("当前单向关系"), "character details should include all current relationships")
	layer.return_button.pressed.emit()
	_expect(not layer.is_details_open(), "the return button should close character details")
	_expect(game.state.day == day_before and game.state.phase_index == phase_before, "viewing character information must not advance time")
	_expect(game.view.story_panel.visible, "returning from details should restore the same demo screen")


func _complete_initial_meal(game) -> void:
	if game.flow_state == game.FlowState.PLAYER_TURN and "scheduled_meal" in game.view.visible_choice_ids:
		game._on_choice_selected("scheduled_meal")
	if game.flow_state == game.FlowState.MEAL_READY:
		game._on_choice_selected("meal_resolve")
		game._on_continue_selected()


func _cast_signature(state: ShelterState) -> String:
	var entries: Array[String] = []
	for resident in state.all_characters():
		entries.append("%s|%s|%s|%.4f|%.4f|%.4f|%.4f|%.4f|%.4f" % [
			resident.id,
			resident.display_name,
			JSON.stringify(resident.appearance.to_dictionary()) if resident.appearance else "",
			resident.extroversion,
			resident.altruism,
			resident.rationality,
			resident.strength,
			resident.intelligence,
			resident.social,
		])
	return "\n".join(entries)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
