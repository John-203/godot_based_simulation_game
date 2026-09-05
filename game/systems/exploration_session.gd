extends RefCounted
class_name ExplorationSession

## Runtime state for one exploration flow. Party selection is transient, but
## departure and every event choice are durable inside this object so UI,
## observed NPC actions, and background simulation use the same rules.

const DEFAULT_EVENT_QUEUE: Array[String] = [
	"shelf_search",
	"danger_crossing",
	"survivor_encounter",
]

var leader_id := ""
var location_id := "abandoned_store"
var candidate_ids: Array[String] = []
var attempted_invitee_ids: Array[String] = []
var suggested_companion_id := ""
var confirmed_companion := false
var presentation_mode := "interactive"
var return_context := "player_turn"
var record_stage := "external"
var consume_actions := true
var allow_cancel := true
var fallback_to_solo := true

var participant_ids: Array[String] = []
var event_queue: Array[String] = DEFAULT_EVENT_QUEUE.duplicate()
var current_event_index := 0
var resolved_event_ids: Array[String] = []
var event_results: Array[Dictionary] = []
var participant_deltas: Dictionary = {}
var pending_survivor: Dictionary = {}
var survivor_seed := 0
var accepted_survivor_id := ""
var food_at_departure := 0
var departure_committed := false
var finalized := false

var status := "preparing"
var invitation: Dictionary = {}
var resolution: Dictionary = {}
var source_action: Dictionary = {}


func configure(request: Dictionary, state: ShelterState) -> ExplorationSession:
	leader_id = String(request.get("leader_id", state.player_id))
	location_id = String(request.get("location_id", "abandoned_store"))
	suggested_companion_id = String(request.get("companion_id", ""))
	confirmed_companion = bool(request.get("companion_confirmed", false))
	presentation_mode = String(request.get("presentation_mode", "interactive"))
	return_context = String(request.get("return_context", "player_turn"))
	record_stage = String(request.get("record_stage", "external"))
	consume_actions = bool(request.get("consume_actions", true))
	allow_cancel = bool(request.get("allow_cancel", true))
	fallback_to_solo = bool(request.get("fallback_to_solo", true))
	source_action = (request.get("source_action", {}) as Dictionary).duplicate(true)
	candidate_ids.clear()
	attempted_invitee_ids.clear()
	participant_ids.clear()
	resolved_event_ids.clear()
	event_results.clear()
	participant_deltas.clear()
	pending_survivor.clear()
	survivor_seed = 0
	accepted_survivor_id = ""
	food_at_departure = state.food
	current_event_index = 0
	departure_committed = false
	finalized = false
	event_queue = DEFAULT_EVENT_QUEUE.duplicate()
	var requested_events = request.get("event_queue", [])
	if requested_events is Array and not requested_events.is_empty():
		event_queue.clear()
		for value in requested_events:
			var event_id := String(value)
			if not event_id.is_empty():
				event_queue.append(event_id)
	for value in request.get("candidate_ids", []):
		var candidate_id := String(value)
		if candidate_id != leader_id and state.character(candidate_id) and candidate_id not in candidate_ids:
			candidate_ids.append(candidate_id)
	status = "preparing"
	invitation.clear()
	resolution.clear()
	return self


func current_event_id() -> String:
	if current_event_index < 0 or current_event_index >= event_queue.size():
		return ""
	return event_queue[current_event_index]


func has_pending_event() -> bool:
	return not current_event_id().is_empty()


func pending_survivor_character() -> ShelterCharacter:
	if pending_survivor.is_empty():
		return null
	return ShelterCharacter.from_dictionary(pending_survivor)


func to_dictionary() -> Dictionary:
	return {
		"leader_id": leader_id,
		"location_id": location_id,
		"candidate_ids": candidate_ids.duplicate(),
		"attempted_invitee_ids": attempted_invitee_ids.duplicate(),
		"suggested_companion_id": suggested_companion_id,
		"confirmed_companion": confirmed_companion,
		"presentation_mode": presentation_mode,
		"return_context": return_context,
		"record_stage": record_stage,
		"consume_actions": consume_actions,
		"allow_cancel": allow_cancel,
		"fallback_to_solo": fallback_to_solo,
		"participant_ids": participant_ids.duplicate(),
		"event_queue": event_queue.duplicate(),
		"current_event_index": current_event_index,
		"resolved_event_ids": resolved_event_ids.duplicate(),
		"event_results": event_results.duplicate(true),
		"participant_deltas": participant_deltas.duplicate(true),
		"pending_survivor": pending_survivor.duplicate(true),
		"survivor_seed": survivor_seed,
		"accepted_survivor_id": accepted_survivor_id,
		"food_at_departure": food_at_departure,
		"departure_committed": departure_committed,
		"finalized": finalized,
		"status": status,
		"invitation": invitation.duplicate(true),
		"resolution": resolution.duplicate(true),
		"source_action": source_action.duplicate(true),
	}
