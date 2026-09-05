extends Node

signal exploration_completed(result: Dictionary)
signal exploration_cancelled(session: Dictionary)
signal meal_completed(result: Dictionary)
signal return_to_title_requested

enum FlowState {
	PLAYER_TURN,
	PLAYER_CHOOSING_INTENT,
	PLAYER_EXCHANGE_RESULT,
	EXPLORATION_PARTNER_SELECTION,
	EXPLORATION_INVITATION_REFUSED,
	EXPLORATION_PLAYER_INVITATION,
	EXPLORATION_EVENT_CHOICE,
	EXPLORATION_EVENT_RESULT,
	EXPLORATION_RESULT,
	NPC_EXPLORATION_RESULT,
	MEAL_READY,
	MEAL_RESULT,
	HEALTH_REPORT,
	GAME_OVER,
	NPC_WAITING_RESPONSE,
	NPC_EXCHANGE_RESULT,
	PHASE_REPORT,
	PLAYER_CHOOSING_TALK_TARGET,
}

const ConversationSimulatorScript = preload("res://game/systems/conversation_simulator.gd")
const DialogueCatalogScript = preload("res://game/content/dialogue_catalog.gd")
const ExplorationSimulatorScript = preload("res://game/systems/exploration_simulator.gd")
const ExplorationSessionScript = preload("res://game/systems/exploration_session.gd")
const CharacterActionPlannerScript = preload("res://game/systems/character_action_planner.gd")
const MealSessionScript = preload("res://game/systems/meal_session.gd")
const MealResolverScript = preload("res://game/systems/meal_resolver.gd")
const MealContentScript = preload("res://game/content/meal_content.gd")
const CharacterHealthSystemScript = preload("res://game/systems/character_health_system.gd")
const SaveSlotsScene := preload("res://scenes/save_slots_panel.tscn")
const SCHEDULED_MEALS := {
	"breakfast": {
		"meal_id": "breakfast",
		"meal_label": "早餐",
	},
	"dinner": {
		"meal_id": "dinner",
		"meal_label": "晚餐",
	},
}

@onready var view: ShelterView = $ShelterView
@onready var exploration_view = $ExplorationView
@onready var meal_view: MealView = $MealView

var state: ShelterState
var simulator := ConversationSimulatorScript.new()
var exploration_simulator := ExplorationSimulatorScript.new()
var action_planner := CharacterActionPlannerScript.new()
var meal_resolver := MealResolverScript.new()
var health_system := CharacterHealthSystemScript.new()
var flow_state := FlowState.PLAYER_TURN
var player_acted := false
var player_action_text := ""
var auto_managed := false
var active_conversation: Dictionary = {}
var pending_player_conversation_target_id := ""
var active_exploration: Dictionary = {}
var active_exploration_session
var active_meal: Dictionary = {}
var active_meal_session
var npc_queue: Array[String] = []
var phase_records: Array[Dictionary] = []
var reroll_count := 0
var initial_player_profile: CharacterProfile
var save_slots_panel: SaveSlotsPanel
var _pending_save_data: Dictionary = {}


## Called by the app flow before this scene enters the tree. Directly running
## game.tscn keeps the original randomly generated protagonist.
func configure_new_game(profile: CharacterProfile = null) -> void:
	initial_player_profile = profile.duplicate_profile() if profile else null


## Called by the title flow before this scene enters the tree.
func configure_loaded_game(save_data: Dictionary) -> void:
	_pending_save_data = save_data.duplicate(true)


func _ready() -> void:
	if _pending_save_data.is_empty() or not _restore_saved_game(_pending_save_data):
		state = _create_state(_command_seed())
	view.choice_selected.connect(_on_choice_selected)
	view.continue_selected.connect(_on_continue_selected)
	view.save_requested.connect(_on_save_requested)
	view.return_to_title_requested.connect(_on_return_to_title_requested)
	exploration_view.choice_selected.connect(_on_choice_selected)
	exploration_view.continue_selected.connect(_on_continue_selected)
	meal_view.choice_selected.connect(_on_choice_selected)
	meal_view.continue_selected.connect(_on_continue_selected)
	_enter_current_phase()
	var arguments := OS.get_cmdline_user_args()
	if "--capture-player-talk" in arguments:
		call_deferred("_capture_first_player_talk")
	elif "--capture-auto-phase" in arguments:
		call_deferred("_capture_auto_phase")
	elif "--capture-incoming" in arguments:
		call_deferred("_present_debug_incoming")


func _capture_first_player_talk() -> void:
	_complete_pending_meal_for_debug_capture()
	var residents := state.npc_characters()
	if not residents.is_empty():
		_on_choice_selected("talk_start")
		_on_choice_selected("talk:%s" % residents[0].id)


func _capture_auto_phase() -> void:
	_complete_pending_meal_for_debug_capture()
	_on_choice_selected("auto_phase")


func _complete_pending_meal_for_debug_capture() -> void:
	if flow_state == FlowState.MEAL_READY and active_meal_session:
		_resolve_active_meal()
		_return_from_meal_session()


func _present_player_turn() -> void:
	_set_flow_state(FlowState.PLAYER_TURN)
	pending_player_conversation_target_id = ""
	_sync_player_action_state()
	exploration_view.leave_scene()
	meal_view.leave_scene()
	view.visible = true
	view.present_phase(
		DemoContent.player_turn_scene(
			state,
			player_acted,
			player_action_text,
			_current_scheduled_meal_definition()
		),
		state
	)


func _present_debug_incoming() -> void:
	_complete_pending_meal_for_debug_capture()
	var residents := state.npc_characters()
	if residents.is_empty():
		return
	active_conversation = simulator.plan_forced_conversation(state, residents[0].id, state.player_id)
	active_conversation["action_roll"] = {"die": 14, "modifier": 2, "total": 16, "difficulty": 10}
	active_conversation["target_roll"] = {"id": state.player_id, "die": 12, "modifier": 3, "total": 15}
	_set_flow_state(FlowState.NPC_WAITING_RESPONSE)
	view.present_conversation(DemoContent.incoming_conversation_scene(active_conversation, state), state)


func _on_choice_selected(choice_id: String) -> void:
	match flow_state:
		FlowState.PLAYER_TURN:
			_handle_player_turn_choice(choice_id)
		FlowState.PLAYER_CHOOSING_TALK_TARGET:
			_handle_player_talk_target_choice(choice_id)
		FlowState.PLAYER_CHOOSING_INTENT:
			_handle_player_intent_choice(choice_id)
		FlowState.EXPLORATION_PARTNER_SELECTION:
			_handle_exploration_partner_choice(choice_id)
		FlowState.EXPLORATION_PLAYER_INVITATION:
			_handle_player_exploration_invitation(choice_id)
		FlowState.EXPLORATION_EVENT_CHOICE:
			_handle_exploration_event_choice(choice_id)
		FlowState.MEAL_READY:
			_handle_meal_choice(choice_id)
		FlowState.NPC_WAITING_RESPONSE:
			_resolve_player_response(choice_id)


func _handle_player_turn_choice(choice_id: String) -> void:
	if choice_id == "talk_start" and not state.has_acted(state.player_id):
		_present_player_talk_target_selection()
		return
	# Compatibility path for scripts that already provide an explicit target.
	if choice_id.begins_with("talk:") and not state.has_acted(state.player_id):
		_begin_player_conversation_with(choice_id.trim_prefix("talk:"))
		return

	match choice_id:
		"scheduled_meal":
			_start_current_scheduled_meal()
		"explore_start":
			if not state.has_acted(state.player_id):
				start_exploration({
					"leader_id": state.player_id,
					"location_id": ExplorationSimulator.LOCATION_ID,
					"presentation_mode": "interactive",
					"return_context": "player_turn",
					"record_stage": "player",
				})
		"stay_alone":
			if state.has_acted(state.player_id):
				return
			player_action_text = simulator.resolve_idle(state, state.player_id)
			phase_records.append({
				"action": {
					"kind": "idle",
					"initiator_id": state.player_id,
					"action_roll": {"die": 0, "modifier": 0, "total": 0, "difficulty": 0},
					"player_selected": true
				},
				"stage": "player"
			})
			_mark_action_spent(state.player_id)
			_present_player_turn()
		"auto_phase":
			if state.has_acted(state.player_id):
				return
			auto_managed = true
			_simulate_player_as_ai()
			_begin_npc_turns()
		"end_player_turn":
			if state.has_acted(state.player_id):
				_begin_npc_turns()
		"reroll_cast":
			if not state.has_acted(state.player_id):
				_reroll_cast()


func _present_player_talk_target_selection() -> void:
	if state.has_acted(state.player_id) or state.npc_characters().is_empty():
		return
	pending_player_conversation_target_id = ""
	active_conversation.clear()
	_set_flow_state(FlowState.PLAYER_CHOOSING_TALK_TARGET)
	view.present_phase(DemoContent.player_talk_target_scene(state), state)


func _handle_player_talk_target_choice(choice_id: String) -> void:
	if choice_id == "cancel_talk_target":
		_present_player_turn()
		return
	if not choice_id.begins_with("talk:") or state.has_acted(state.player_id):
		return
	_begin_player_conversation_with(choice_id.trim_prefix("talk:"))


func _begin_player_conversation_with(target_id: String) -> void:
	if not state.character(target_id) or target_id == state.player_id:
		return
	pending_player_conversation_target_id = target_id
	active_conversation.clear()
	_set_flow_state(FlowState.PLAYER_CHOOSING_INTENT)
	view.present_conversation(DemoContent.player_intent_scene(state, target_id), state)


func _handle_player_intent_choice(choice_id: String) -> void:
	if choice_id == "cancel_player_conversation":
		active_conversation.clear()
		_present_player_turn()
		return
	if not choice_id.begins_with("intent:") or state.has_acted(state.player_id):
		return
	var target := state.character(pending_player_conversation_target_id)
	if not target:
		active_conversation.clear()
		_present_player_turn()
		return
	var intent_id := choice_id.trim_prefix("intent:")
	active_conversation = simulator.plan_player_conversation(state, target.id, intent_id)
	if active_conversation.has("error"):
		return
	var resolution := simulator.simulate_ai_conversation(state, active_conversation)
	phase_records.append({"action": active_conversation, "resolution": resolution, "stage": "player"})
	player_action_text = "你选择向%s%s；%s按照自己的判断作出了回应。" % [
		target.display_name,
		DialogueCatalogScript.intent_label(intent_id),
		target.display_name,
	]
	pending_player_conversation_target_id = ""
	_mark_action_spent(state.player_id)
	_set_flow_state(FlowState.PLAYER_EXCHANGE_RESULT)
	view.present_conversation_outcome(
		DemoContent.exchange_outcome(active_conversation, resolution, state, true, "返回本时段  →"),
		state
	)


## Public entry point for scheduled meals, scripted events, and future needs or
## allocation systems. Phase scheduling is intentionally handled by the caller.
func start_meal(request: Dictionary) -> Dictionary:
	if active_meal_session:
		return {"error": "meal_already_active"}
	if active_exploration_session:
		return {"error": "another_scene_active", "scene": "exploration"}
	var session = MealSessionScript.new().configure(request, state)
	if session.meal_id.is_empty():
		return {"error": "invalid_meal_id"}
	if session.participant_ids.is_empty():
		return {"error": "missing_meal_participants"}
	if session.presentation_mode not in ["observe", "background"]:
		return {"error": "invalid_presentation_mode", "presentation_mode": session.presentation_mode}
	if session.scheduled and state.has_completed_scheduled_meal(session.meal_id):
		return {"error": "scheduled_meal_already_completed", "meal_id": session.meal_id}
	active_meal_session = session
	active_meal = {"session": session.to_dictionary()}
	if session.presentation_mode == "background":
		return _resolve_active_meal()
	_present_active_meal()
	return {"started": true, "pending": true, "session": session.to_dictionary()}


func _present_active_meal() -> void:
	if not active_meal_session:
		return
	active_meal_session.status = "awaiting_resolution"
	_set_flow_state(FlowState.MEAL_READY)
	view.character_information_layer.close_all()
	view.visible = false
	exploration_view.leave_scene()
	meal_view.present_scene(
		MealContentScript.meal_intro(active_meal_session, state),
		state,
		active_meal_session.participant_ids,
		false,
		state.player_id
	)


func _handle_meal_choice(choice_id: String) -> void:
	match choice_id:
		"meal_resolve":
			_resolve_active_meal()
		"meal_cancel":
			_cancel_active_meal()


func _cancel_active_meal() -> Dictionary:
	if not active_meal_session:
		return {"error": "missing_meal_session"}
	if active_meal_session.status == "completed":
		return {"error": "meal_already_completed"}
	var cancelled_session: Dictionary = active_meal_session.to_dictionary()
	active_meal_session = null
	active_meal.clear()
	meal_view.leave_scene()
	view.visible = true
	_present_player_turn()
	return {"cancelled": true, "session": cancelled_session}


func _resolve_active_meal() -> Dictionary:
	if not active_meal_session:
		return {"error": "missing_meal_session"}
	var session = active_meal_session
	var resolution := meal_resolver.resolve_all(state, session)
	if resolution.has("error"):
		return resolution
	active_meal = resolution.duplicate(true)
	if session.scheduled:
		state.mark_scheduled_meal_completed(session.meal_id)
	meal_completed.emit(resolution.duplicate(true))
	if session.presentation_mode == "background":
		active_meal_session = null
		return resolution
	_set_flow_state(FlowState.MEAL_RESULT)
	view.visible = false
	meal_view.present_scene(
		MealContentScript.meal_outcome(resolution, state, "返回当前时段  →"),
		state,
		session.participant_ids,
		true,
		state.player_id
	)
	return resolution


func _return_from_meal_session() -> void:
	var return_context := "phase_entry"
	if active_meal_session:
		return_context = String(active_meal_session.return_context)
	active_meal_session = null
	meal_view.leave_scene()
	view.visible = true
	match return_context:
		"npc_queue": _process_next_npc()
		"phase_entry": _complete_phase_entry()
		_: _present_player_turn()


func _enter_current_phase() -> void:
	_complete_phase_entry()


func _complete_phase_entry() -> void:
	var evaluation := health_system.evaluate_phase_entry(state)
	var events: Array = evaluation.get("events", [])
	var departures: Array = evaluation.get("departures", [])
	if bool(evaluation.get("player_removed", false)) or state.player_id.is_empty():
		_set_flow_state(FlowState.GAME_OVER)
		exploration_view.leave_scene()
		meal_view.leave_scene()
		view.visible = true
		view.present_outcome(DemoContent.character_departure_game_over(evaluation, state), state)
		return
	if not events.is_empty() or not departures.is_empty():
		_set_flow_state(FlowState.HEALTH_REPORT)
		exploration_view.leave_scene()
		meal_view.leave_scene()
		view.visible = true
		view.present_outcome(DemoContent.health_phase_outcome(evaluation, state), state)
		return
	_present_player_turn()


func _current_scheduled_meal_definition() -> Dictionary:
	var definition = SCHEDULED_MEALS.get(state.current_phase_id(), null)
	if definition is not Dictionary:
		return {}
	var meal_id := String(definition.get("meal_id", ""))
	if state.has_completed_scheduled_meal(meal_id):
		return {}
	return definition.duplicate(true)


func _start_current_scheduled_meal() -> Dictionary:
	if active_meal_session:
		return {"error": "meal_already_active"}
	var definition := _current_scheduled_meal_definition()
	if definition.is_empty():
		return {"error": "scheduled_meal_unavailable"}
	var meal_id := String(definition.get("meal_id", ""))
	var result := start_meal({
		"meal_id": meal_id,
		"meal_label": String(definition.get("meal_label", "进食")),
		"scheduled": true,
		"presentation_mode": "observe",
		"return_context": "player_turn",
		"food_cost_per_person": 1,
		"satiety_gain": 0.14,
	})
	return result


## Public entry point for player choices, NPC AI, scripted events, and future map
## systems. It remains phase-independent, while enforcing universal action,
## participant, and physical-health eligibility rules.
func start_exploration(request: Dictionary) -> Dictionary:
	if active_exploration_session:
		return {"error": "exploration_already_active"}
	if active_meal_session:
		return {"error": "another_scene_active", "scene": "meal"}
	var session = ExplorationSessionScript.new().configure(request, state)
	var leader := state.character(session.leader_id)
	if not leader:
		return {"error": "invalid_leader", "leader_id": session.leader_id}
	if session.location_id != ExplorationSimulator.LOCATION_ID:
		return {"error": "unknown_location", "location_id": session.location_id}
	if session.presentation_mode not in ["interactive", "observe", "background"]:
		return {"error": "invalid_presentation_mode", "presentation_mode": session.presentation_mode}
	if session.consume_actions and state.has_acted(session.leader_id):
		return {"error": "leader_already_acted", "leader_id": session.leader_id}
	if not leader.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
		return {
			"error": "action_blocked_by_health",
			"action_id": CharacterHealthState.ACTION_EXPLORATION,
			"character_id": leader.id,
			"role": "leader",
			"reason": leader.health_state.action_block_reason(CharacterHealthState.ACTION_EXPLORATION),
		}
	if not session.suggested_companion_id.is_empty():
		var suggested_companion := state.character(session.suggested_companion_id)
		if not suggested_companion or session.suggested_companion_id == session.leader_id:
			return {"error": "invalid_companion", "companion_id": session.suggested_companion_id}
		if session.consume_actions and state.has_acted(session.suggested_companion_id):
			return {"error": "companion_already_acted", "companion_id": session.suggested_companion_id}
		if not suggested_companion.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
			return {
				"error": "action_blocked_by_health",
				"action_id": CharacterHealthState.ACTION_EXPLORATION,
				"character_id": suggested_companion.id,
				"role": "companion",
				"reason": suggested_companion.health_state.action_block_reason(CharacterHealthState.ACTION_EXPLORATION),
			}
	if not request.has("candidate_ids"):
		if session.consume_actions:
			session.candidate_ids = state.available_character_ids(session.leader_id)
		else:
			for resident in state.all_characters():
				if resident.id != session.leader_id:
					session.candidate_ids.append(resident.id)
	else:
		var filtered_candidates: Array[String] = []
		for candidate_id in session.candidate_ids:
			var candidate := state.character(candidate_id)
			if (
				candidate
				and candidate.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION)
				and (not session.consume_actions or not state.has_acted(candidate_id))
			):
				filtered_candidates.append(candidate_id)
		session.candidate_ids = filtered_candidates
	var health_filtered_candidates: Array[String] = []
	for candidate_id in session.candidate_ids:
		var candidate := state.character(candidate_id)
		if candidate and candidate.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
			health_filtered_candidates.append(candidate_id)
	session.candidate_ids = health_filtered_candidates
	if (
		not session.suggested_companion_id.is_empty()
		and session.suggested_companion_id not in session.candidate_ids
		and session.consume_actions
	):
		session.suggested_companion_id = ""
	session.attempted_invitee_ids = state.attempted_exploration_invitee_ids(
		session.leader_id,
		session.location_id
	)
	if (
		not session.confirmed_companion
		and session.suggested_companion_id in session.attempted_invitee_ids
	):
		if session.fallback_to_solo:
			session.suggested_companion_id = ""
		else:
			return {
				"error": "invitation_already_attempted",
				"leader_id": session.leader_id,
				"companion_id": session.suggested_companion_id,
				"location_id": session.location_id,
			}
	active_exploration_session = session
	active_exploration = {"session": session.to_dictionary()}
	if session.presentation_mode == "interactive":
		_present_exploration_partner_selection()
		return {"started": true, "pending": true, "session": session.to_dictionary()}
	return _begin_predetermined_exploration()


func _present_exploration_partner_selection() -> void:
	if not active_exploration_session:
		return
	var session = active_exploration_session
	session.status = "selecting_party"
	_set_flow_state(FlowState.EXPLORATION_PARTNER_SELECTION)
	view.character_information_layer.close_all()
	view.visible = false
	var participants: Array[String] = [session.leader_id]
	var available_candidates: Array[String] = []
	for candidate_id in session.candidate_ids:
		var candidate := state.character(candidate_id)
		if (
			candidate
			and candidate.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION)
			and candidate_id not in session.attempted_invitee_ids
		):
			available_candidates.append(candidate_id)
	exploration_view.present_scene(
		DemoContent.exploration_party_scene(state, session.leader_id, available_candidates, session.allow_cancel),
		state,
		participants,
		false,
		session.leader_id
	)


func _handle_exploration_partner_choice(choice_id: String) -> void:
	if not active_exploration_session:
		return
	var session = active_exploration_session
	if choice_id == "explore_cancel" and session.allow_cancel:
		_cancel_active_exploration()
		return
	if choice_id == "explore_solo":
		_depart_active_exploration()
		return
	if not choice_id.begins_with("explore_invite:"):
		return
	var companion_id := choice_id.trim_prefix("explore_invite:")
	if (
		companion_id not in session.candidate_ids
		or companion_id in session.attempted_invitee_ids
		or state.has_attempted_exploration_invitation(session.leader_id, companion_id, session.location_id)
	):
		return
	session.suggested_companion_id = companion_id
	var invitation := exploration_simulator.consider_invitation(state, session.leader_id, companion_id)
	if invitation.has("error"):
		return
	_record_exploration_invitation_attempt(session, companion_id)
	session.invitation = invitation
	if bool(invitation["accepted"]):
		_depart_active_exploration(companion_id)
		return
	session.status = "invitation_refused"
	active_exploration = {"session": session.to_dictionary(), "invitation": invitation}
	_set_flow_state(FlowState.EXPLORATION_INVITATION_REFUSED)
	var invitation_participants: Array[String] = [session.leader_id, companion_id]
	exploration_view.present_scene(
		DemoContent.exploration_invitation_outcome(invitation, state),
		state,
		invitation_participants,
		true,
		session.leader_id
	)


func _begin_predetermined_exploration() -> Dictionary:
	var session = active_exploration_session
	var companion_id: String = String(session.suggested_companion_id)
	if companion_id.is_empty():
		return _depart_active_exploration()
	if session.confirmed_companion:
		return _depart_active_exploration(companion_id)
	if companion_id == state.player_id and session.leader_id != state.player_id and not auto_managed:
		_record_exploration_invitation_attempt(session, companion_id)
		session.status = "awaiting_player_invitation"
		_set_flow_state(FlowState.EXPLORATION_PLAYER_INVITATION)
		view.character_information_layer.close_all()
		view.visible = false
		var participants: Array[String] = [session.leader_id, state.player_id]
		exploration_view.present_scene(
			DemoContent.exploration_player_invitation_scene(state, session.leader_id, state.player_id),
			state,
			participants,
			false,
			session.leader_id
		)
		return {"started": true, "pending": true, "session": session.to_dictionary()}
	var invitation := exploration_simulator.consider_invitation(state, session.leader_id, companion_id)
	session.invitation = invitation
	if not invitation.has("error"):
		_record_exploration_invitation_attempt(session, companion_id)
	if not invitation.has("error") and bool(invitation.get("accepted", false)):
		return _depart_active_exploration(companion_id)
	if session.fallback_to_solo:
		return _depart_active_exploration()
	return _cancel_active_exploration()


func _record_exploration_invitation_attempt(session: ExplorationSession, companion_id: String) -> void:
	state.mark_exploration_invitation_attempt(session.leader_id, companion_id, session.location_id)
	if companion_id not in session.attempted_invitee_ids:
		session.attempted_invitee_ids.append(companion_id)


func _handle_player_exploration_invitation(choice_id: String) -> void:
	if not active_exploration_session:
		return
	var session = active_exploration_session
	if choice_id == "explore_accept_invitation":
		var player := state.character(state.player_id)
		if not player or not player.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
			return
		session.invitation = {
			"kind": "exploration_invitation",
			"leader_id": session.leader_id,
			"companion_id": state.player_id,
			"location_id": session.location_id,
			"accepted": true,
			"manual": true,
		}
		_depart_active_exploration(state.player_id)
	elif choice_id == "explore_decline_invitation":
		session.invitation = {
			"kind": "exploration_invitation",
			"leader_id": session.leader_id,
			"companion_id": state.player_id,
			"location_id": session.location_id,
			"accepted": false,
			"manual": true,
		}
		if session.fallback_to_solo:
			_depart_active_exploration()
		else:
			_cancel_active_exploration()


func _depart_active_exploration(companion_id: String = "") -> Dictionary:
	if not active_exploration_session:
		return {"error": "missing_exploration_session"}
	var session = active_exploration_session
	var started := exploration_simulator.begin_exploration(state, session, companion_id)
	if started.has("error"):
		return started
	if session.consume_actions:
		for participant_id in session.participant_ids:
			_mark_action_spent(String(participant_id))
	active_exploration = {"session": session.to_dictionary()}
	if session.presentation_mode == "background":
		return _run_background_exploration()
	_present_or_resolve_current_exploration_event()
	return {"started": true, "pending": true, "session": session.to_dictionary()}


func _run_background_exploration() -> Dictionary:
	if not active_exploration_session:
		return {"error": "missing_exploration_session"}
	var session = active_exploration_session
	while session.has_pending_event():
		var choice_id := exploration_simulator.choose_for_leader(state, session)
		var stage_resolution := exploration_simulator.resolve_event_choice(state, session, choice_id)
		if stage_resolution.has("error"):
			return stage_resolution
	return _finalize_active_exploration()


func _present_or_resolve_current_exploration_event() -> void:
	if not active_exploration_session:
		return
	var session = active_exploration_session
	if not session.has_pending_event():
		_finalize_active_exploration()
		return
	if session.presentation_mode == "observe" or session.leader_id != state.player_id:
		var choice_id := exploration_simulator.choose_for_leader(state, session)
		_resolve_active_exploration_event(choice_id)
		return
	_present_active_exploration_event()


func _present_active_exploration_event() -> void:
	if not active_exploration_session:
		return
	var session = active_exploration_session
	var event_data := exploration_simulator.current_event_data(state, session)
	if event_data.is_empty():
		_finalize_active_exploration()
		return
	session.status = "awaiting_event_choice"
	_set_flow_state(FlowState.EXPLORATION_EVENT_CHOICE)
	view.character_information_layer.close_all()
	view.visible = false
	var display_ids: Array[String] = []
	display_ids.assign(session.participant_ids)
	var temporary_characters := _exploration_temporary_characters(session)
	if String(event_data.get("id", "")) == ExplorationSimulator.EVENT_SURVIVOR:
		var survivor_id := String(session.pending_survivor.get("id", ""))
		if not survivor_id.is_empty():
			display_ids.append(survivor_id)
	exploration_view.present_scene(
		DemoContent.exploration_event_scene(event_data, session, state),
		state,
		display_ids,
		false,
		session.leader_id,
		temporary_characters
	)


func _handle_exploration_event_choice(choice_id: String) -> void:
	_resolve_active_exploration_event(choice_id)


func _resolve_active_exploration_event(choice_id: String) -> Dictionary:
	if not active_exploration_session:
		return {"error": "missing_exploration_session"}
	var session = active_exploration_session
	var resolution := exploration_simulator.resolve_event_choice(state, session, choice_id)
	if resolution.has("error"):
		return resolution
	active_exploration = {"session": session.to_dictionary(), "last_stage": resolution.duplicate(true)}
	_set_flow_state(FlowState.EXPLORATION_EVENT_RESULT)
	view.visible = false
	var display_ids: Array[String] = []
	display_ids.assign(session.participant_ids)
	var stage_result: Dictionary = resolution["stage_result"]
	var temporary_characters := _exploration_temporary_characters(session)
	if String(stage_result.get("event_id", "")) == ExplorationSimulator.EVENT_SURVIVOR:
		var survivor_id := String(session.pending_survivor.get("id", ""))
		if not survivor_id.is_empty():
			display_ids.append(survivor_id)
	var continue_text := "查看探索总结  →" if bool(resolution["completed"]) else "继续前进  →"
	exploration_view.present_scene(
		DemoContent.exploration_event_outcome(stage_result, session, state, continue_text),
		state,
		display_ids,
		true,
		session.leader_id,
		temporary_characters
	)
	return resolution


func _exploration_temporary_characters(session: ExplorationSession) -> Dictionary:
	var result := {}
	if session.pending_survivor.is_empty():
		return result
	var survivor := session.pending_survivor_character()
	if survivor and not state.character(survivor.id):
		result[survivor.id] = survivor
	return result


func _finalize_active_exploration() -> Dictionary:
	if not active_exploration_session:
		return {"error": "missing_exploration_session"}
	var session = active_exploration_session
	var resolution := exploration_simulator.finalize_exploration(state, session)
	if resolution.has("error"):
		return resolution
	active_exploration = resolution.duplicate(true)
	var action: Dictionary = session.source_action.duplicate(true)
	if action.is_empty():
		action = {"kind": "exploration", "initiator_id": session.leader_id, "action_roll": {}}
	action["kind"] = "exploration"
	action["initiator_id"] = session.leader_id
	action["target_id"] = String(resolution.get("companion_id", ""))
	action["invited_companion_id"] = session.suggested_companion_id
	action["location_id"] = session.location_id
	phase_records.append({"action": action, "resolution": resolution, "stage": session.record_stage})
	_update_player_exploration_text(resolution)
	exploration_completed.emit(resolution.duplicate(true))
	if session.presentation_mode == "background":
		active_exploration_session = null
		return resolution
	var participants: Array[String] = []
	participants.assign(resolution.get("returning_ids", resolution["participant_ids"]))
	_set_flow_state(
		FlowState.NPC_EXPLORATION_RESULT
		if session.return_context == "npc_queue"
		else FlowState.EXPLORATION_RESULT
	)
	view.visible = false
	var continue_text := "继续居民行动  →" if session.return_context == "npc_queue" else "返回聚居地  →"
	exploration_view.present_scene(
		DemoContent.exploration_outcome(resolution, state, continue_text),
		state,
		participants,
		true,
		session.leader_id
	)
	return resolution


func _cancel_active_exploration() -> Dictionary:
	if not active_exploration_session:
		return {"error": "missing_exploration_session"}
	if active_exploration_session.departure_committed:
		return {"error": "exploration_already_departed"}
	active_exploration_session.status = "cancelled"
	var snapshot: Dictionary = active_exploration_session.to_dictionary()
	var was_background := String(active_exploration_session.presentation_mode) == "background"
	exploration_cancelled.emit(snapshot.duplicate(true))
	if was_background:
		active_exploration_session = null
	else:
		_return_from_exploration_session()
	return {"cancelled": true, "session": snapshot}


func _return_from_exploration_session() -> void:
	var return_context := "player_turn"
	if active_exploration_session:
		return_context = String(active_exploration_session.return_context)
	active_exploration_session = null
	exploration_view.leave_scene()
	view.visible = true
	match return_context:
		"npc_queue": _process_next_npc()
		_: _present_player_turn()


func _simulate_player_as_ai() -> void:
	var action := action_planner.plan_action(state, state.player_id, _spent_character_ids())
	match String(action.get("kind", "idle")):
		"exploration":
			var result := start_exploration({
				"leader_id": state.player_id,
				"location_id": String(action.get("location_id", ExplorationSimulator.LOCATION_ID)),
				"companion_id": String(action.get("companion_id", "")),
				"presentation_mode": "background",
				"return_context": "player_turn",
				"record_stage": "player",
				"source_action": action,
			})
			if result.has("error"):
				_mark_action_spent(state.player_id)
		"idle":
			player_action_text = simulator.resolve_idle(state, state.player_id)
			phase_records.append({"action": action, "stage": "player"})
			_mark_action_spent(state.player_id)
		_:
			var resolution := simulator.simulate_ai_conversation(state, action)
			phase_records.append({"action": action, "resolution": resolution, "stage": "player"})
			var target: ShelterCharacter = state.character(String(action["target_id"]))
			var player := state.character(state.player_id)
			player_action_text = "托管中的%s选择与%s交谈。" % [player.display_name, target.display_name]
			_mark_action_spent(state.player_id)
	_sync_player_action_state()


func _reroll_cast() -> void:
	reroll_count += 1
	var base_seed := posmod(state.seed_value, 2147483647)
	var next_seed := posmod(base_seed * 48271 + reroll_count * 104729, 2147483647)
	state = _create_state(maxi(1, next_seed))
	_set_flow_state(FlowState.PLAYER_TURN)
	player_acted = false
	player_action_text = ""
	auto_managed = false
	active_conversation.clear()
	pending_player_conversation_target_id = ""
	active_exploration.clear()
	active_exploration_session = null
	active_meal.clear()
	active_meal_session = null
	npc_queue.clear()
	phase_records.clear()
	_enter_current_phase()


func _create_state(seed_value: int) -> ShelterState:
	var next_state := DemoContent.create_new_game(seed_value)
	if not initial_player_profile:
		return next_state
	var player := next_state.character(next_state.player_id)
	if not player:
		return next_state
	var runtime_profile := initial_player_profile.duplicate_profile()
	# Keep the existing dictionary/relationship identity while replacing every
	# player-authored identity, appearance, personality, and ability field.
	runtime_profile.character_id = next_state.player_id
	player.configure_profile(runtime_profile)
	return next_state


func build_save_data() -> Dictionary:
	if not state or not state.character(state.player_id):
		return {}
	var player := state.character(state.player_id)
	var phase := state.current_phase()
	return {
		"summary": {
			"player_name": player.display_name,
			"day": state.day,
			"phase_id": state.current_phase_id(),
			"phase_label": String(phase.get("label", "未知时段")),
			"phase_time": String(phase.get("time", "")),
			"player_acted": state.has_acted(state.player_id),
		},
		"state": state.to_dictionary(),
		"game": {
			"player_action_text": player_action_text,
			"auto_managed": auto_managed,
			"phase_records": phase_records.duplicate(true),
			"reroll_count": reroll_count,
			"player_profile": player.to_profile().to_dictionary(),
		},
	}


func _restore_saved_game(save_data: Dictionary) -> bool:
	var state_data = save_data.get("state", {})
	if state_data is not Dictionary or state_data.is_empty():
		return false
	var restored_state := ShelterState.from_dictionary(state_data)
	if restored_state.player_id.is_empty() or not restored_state.character(restored_state.player_id):
		return false
	state = restored_state
	var game_data = save_data.get("game", {})
	if game_data is Dictionary:
		player_action_text = String(game_data.get("player_action_text", ""))
		auto_managed = bool(game_data.get("auto_managed", false))
		reroll_count = maxi(0, int(game_data.get("reroll_count", 0)))
		phase_records.clear()
		var stored_records = game_data.get("phase_records", [])
		if stored_records is Array:
			for record in stored_records:
				if record is Dictionary:
					phase_records.append(record.duplicate(true))
		var profile_data = game_data.get("player_profile", {})
		if profile_data is Dictionary and not profile_data.is_empty():
			initial_player_profile = CharacterProfile.from_dictionary(profile_data)
	if not initial_player_profile:
		initial_player_profile = state.character(state.player_id).to_profile()
	player_acted = state.has_acted(state.player_id)
	active_conversation.clear()
	pending_player_conversation_target_id = ""
	active_exploration.clear()
	active_exploration_session = null
	active_meal.clear()
	active_meal_session = null
	npc_queue.clear()
	_pending_save_data.clear()
	return true


func _on_save_requested() -> void:
	if flow_state != FlowState.PLAYER_TURN or active_exploration_session:
		return
	if save_slots_panel and is_instance_valid(save_slots_panel):
		return
	save_slots_panel = SaveSlotsScene.instantiate()
	save_slots_panel.save_slot_requested.connect(_on_save_slot_selected)
	save_slots_panel.closed.connect(_on_save_panel_closed)
	add_child(save_slots_panel)
	save_slots_panel.open_for_save()


func _on_return_to_title_requested() -> void:
	return_to_title_requested.emit()


func _on_save_slot_selected(slot_id: int) -> void:
	if not save_slots_panel or not is_instance_valid(save_slots_panel):
		return
	var result := SaveGameStore.save_slot(slot_id, build_save_data())
	if not bool(result.get("ok", false)):
		save_slots_panel.set_status(String(result.get("error", "保存失败")), true)
		return
	save_slots_panel.refresh()
	save_slots_panel.set_status("已保存到栏位 %02d。" % slot_id)


func _on_save_panel_closed() -> void:
	save_slots_panel = null


func _set_flow_state(next_state: int) -> void:
	flow_state = next_state
	if is_node_ready() and view:
		view.set_save_enabled(
			flow_state == FlowState.PLAYER_TURN,
			"请在聚居地的玩家行动界面存档"
		)


func _begin_npc_turns() -> void:
	npc_queue.clear()
	for npc in state.npc_characters():
		npc_queue.append(npc.id)
	_process_next_npc()


func _process_next_npc() -> void:
	while not npc_queue.is_empty():
		var initiator_id: String = npc_queue.pop_front()
		if not state.character(initiator_id) or state.has_acted(initiator_id):
			continue
		var action := action_planner.plan_action(state, initiator_id, _spent_character_ids())
		match String(action.get("kind", "idle")):
			"exploration":
				var mode := "background" if auto_managed else "observe"
				var result := start_exploration({
					"leader_id": initiator_id,
					"location_id": String(action.get("location_id", ExplorationSimulator.LOCATION_ID)),
					"companion_id": String(action.get("companion_id", "")),
					"presentation_mode": mode,
					"return_context": "npc_queue",
					"record_stage": "npc",
					"source_action": action,
				})
				if result.has("error"):
					_mark_action_spent(initiator_id)
					continue
				if bool(result.get("pending", false)) or flow_state == FlowState.NPC_EXPLORATION_RESULT:
					return
			"idle":
				simulator.resolve_idle(state, initiator_id)
				phase_records.append({"action": action, "stage": "npc"})
				_mark_action_spent(initiator_id)
			_:
				active_conversation = action
				_mark_action_spent(initiator_id)
				if String(action["target_id"]) == state.player_id and not auto_managed:
					_set_flow_state(FlowState.NPC_WAITING_RESPONSE)
					view.present_conversation(DemoContent.incoming_conversation_scene(action, state), state)
					return
				var resolution := simulator.simulate_ai_conversation(state, action)
				phase_records.append({"action": action, "resolution": resolution, "stage": "npc"})
	_finish_npc_turns()


func _resolve_player_response(response_id: String) -> void:
	var resolution := simulator.resolve_conversation(state, active_conversation, response_id)
	if resolution.has("error"):
		return
	phase_records.append({"action": active_conversation, "resolution": resolution, "stage": "npc"})
	_set_flow_state(FlowState.NPC_EXCHANGE_RESULT)
	view.present_conversation_outcome(
		DemoContent.exchange_outcome(active_conversation, resolution, state, false, "继续 NPC 行动  →"),
		state
	)


func _finish_npc_turns() -> void:
	_set_flow_state(FlowState.PHASE_REPORT)
	exploration_view.leave_scene()
	meal_view.leave_scene()
	view.visible = true
	var report_records: Array[Dictionary] = []
	for record in phase_records:
		if auto_managed or String(record.get("stage", "")) == "npc":
			report_records.append(record)
	view.present_outcome(DemoContent.npc_phase_report(report_records, state, auto_managed), state)


func _on_continue_selected() -> void:
	match flow_state:
		FlowState.PLAYER_EXCHANGE_RESULT: _present_player_turn()
		FlowState.EXPLORATION_INVITATION_REFUSED: _present_exploration_partner_selection()
		FlowState.EXPLORATION_EVENT_RESULT: _present_or_resolve_current_exploration_event()
		FlowState.EXPLORATION_RESULT, FlowState.NPC_EXPLORATION_RESULT: _return_from_exploration_session()
		FlowState.MEAL_RESULT: _return_from_meal_session()
		FlowState.HEALTH_REPORT: _present_player_turn()
		FlowState.NPC_EXCHANGE_RESULT: _process_next_npc()
		FlowState.PHASE_REPORT:
			state.advance_phase()
			player_acted = false
			player_action_text = ""
			auto_managed = false
			active_conversation.clear()
			pending_player_conversation_target_id = ""
			active_exploration.clear()
			active_exploration_session = null
			active_meal.clear()
			active_meal_session = null
			npc_queue.clear()
			phase_records.clear()
			_enter_current_phase()


func _mark_action_spent(character_id: String) -> void:
	state.mark_action_spent(character_id)
	_sync_player_action_state()


func _sync_player_action_state() -> void:
	player_acted = state.has_acted(state.player_id)


func _spent_character_ids() -> Array[String]:
	var result: Array[String] = []
	for character_id in state.acted_character_ids:
		if bool(state.acted_character_ids[character_id]):
			result.append(String(character_id))
	return result


func _update_player_exploration_text(result: Dictionary) -> void:
	var participant_ids: Array = result.get("participant_ids", [])
	if state.player_id not in participant_ids:
		return
	var leader := state.character(String(result["leader_id"]))
	var companion_id := String(result.get("companion_id", ""))
	var companion := state.character(companion_id) if not companion_id.is_empty() else null
	player_action_text = (
		"%s与%s完成了废弃商店探索，带回 %d 份食物。" % [leader.display_name, companion.display_name, int(result["food_gained"])]
		if companion
		else "%s独自完成了废弃商店探索，带回 %d 份食物。" % [leader.display_name, int(result["food_gained"])]
	)


func _command_seed() -> int:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			return int(argument.trim_prefix("--seed="))
	return 0
