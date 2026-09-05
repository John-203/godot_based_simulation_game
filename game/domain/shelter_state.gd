extends RefCounted
class_name ShelterState

const PHASES: Array[Dictionary] = [
	{"id": "breakfast", "label": "早餐", "time": "07:10"},
	{"id": "work", "label": "工作轮班", "time": "09:40"},
	{"id": "free_time", "label": "自由活动", "time": "16:20"},
	{"id": "dinner", "label": "晚餐", "time": "19:05"},
	{"id": "night", "label": "熄灯", "time": "23:30"}
]

var day: int = 1
var phase_index: int = 0
var food: int = 9
var medicine: int = 3
var facility: float = 0.46
var hope: float = 0.18
var player_id: String = ""
var characters: Dictionary[String, ShelterCharacter] = {}
var shelter_memories: Array[Dictionary] = []
var departed_characters: Array[Dictionary] = []
var acted_character_ids: Dictionary[String, bool] = {}
var exploration_invitation_attempts: Dictionary[String, bool] = {}
var completed_scheduled_meals: Dictionary[String, bool] = {}
var last_health_evaluation_key: String = ""
var seed_value: int = 0
var rng := RandomNumberGenerator.new()


func configure_seed(value: int) -> void:
	seed_value = value if value != 0 else int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_msec()
	rng.seed = seed_value


func roll_d20() -> int:
	return rng.randi_range(1, 20)


func current_phase() -> Dictionary:
	return PHASES[phase_index]


func current_phase_id() -> String:
	return String(current_phase()["id"])


func current_phase_key() -> String:
	return "%d:%s" % [day, current_phase_id()]


func add_character(character: ShelterCharacter) -> void:
	characters[character.id] = character


func remove_character(character_id: String, reason: String, details: Dictionary = {}) -> Dictionary:
	var resident := character(character_id)
	if not resident:
		return {}
	var was_player := character_id == player_id
	var archive := {
		"character_id": resident.id,
		"display_name": resident.display_name,
		"reason": reason,
		"day": day,
		"phase_id": current_phase_id(),
		"was_player": was_player,
		"details": details.duplicate(true),
		"character": resident.to_dictionary(),
	}
	characters.erase(character_id)
	acted_character_ids.erase(character_id)
	for invitation_key in exploration_invitation_attempts.keys():
		if _invitation_key_contains_character(String(invitation_key), character_id):
			exploration_invitation_attempts.erase(invitation_key)
	for survivor in all_characters():
		survivor.favor.erase(character_id)
	if was_player:
		player_id = ""
	departed_characters.push_front(archive)
	remember_event({
		"day": day,
		"phase": current_phase_id(),
		"kind": "character_departed",
		"character_id": character_id,
		"display_name": resident.display_name,
		"reason": reason,
		"was_player": was_player,
	})
	return archive


func character(character_id: String) -> ShelterCharacter:
	return characters.get(character_id)


func all_characters() -> Array[ShelterCharacter]:
	var result: Array[ShelterCharacter] = []
	for value in characters.values():
		result.append(value)
	result.sort_custom(func(a: ShelterCharacter, b: ShelterCharacter): return a.id < b.id)
	return result


func npc_characters() -> Array[ShelterCharacter]:
	var result: Array[ShelterCharacter] = []
	for resident in all_characters():
		if resident.id != player_id:
			result.append(resident)
	return result


func has_acted(character_id: String) -> bool:
	return bool(acted_character_ids.get(character_id, false))


func mark_action_spent(character_id: String) -> void:
	if character(character_id):
		acted_character_ids[character_id] = true


func has_attempted_exploration_invitation(
	leader_id: String,
	companion_id: String,
	location_id: String = "abandoned_store"
) -> bool:
	return bool(exploration_invitation_attempts.get(
		_exploration_invitation_key(leader_id, companion_id, location_id),
		false
	))


func mark_exploration_invitation_attempt(
	leader_id: String,
	companion_id: String,
	location_id: String = "abandoned_store"
) -> void:
	if leader_id.is_empty() or companion_id.is_empty() or leader_id == companion_id:
		return
	exploration_invitation_attempts[_exploration_invitation_key(leader_id, companion_id, location_id)] = true


func attempted_exploration_invitee_ids(
	leader_id: String,
	location_id: String = "abandoned_store"
) -> Array[String]:
	var result: Array[String] = []
	for resident in all_characters():
		if has_attempted_exploration_invitation(leader_id, resident.id, location_id):
			result.append(resident.id)
	return result


func has_completed_scheduled_meal(meal_id: String) -> bool:
	return bool(completed_scheduled_meals.get(meal_id, false))


func mark_scheduled_meal_completed(meal_id: String) -> void:
	if not meal_id.is_empty():
		completed_scheduled_meals[meal_id] = true


func available_character_ids(excluding_id: String = "") -> Array[String]:
	var result: Array[String] = []
	for resident in all_characters():
		if resident.id != excluding_id and not has_acted(resident.id):
			result.append(resident.id)
	return result


func clear_phase_actions() -> void:
	acted_character_ids.clear()
	exploration_invitation_attempts.clear()


func advance_phase() -> void:
	_apply_time_passage()
	clear_phase_actions()
	phase_index += 1
	if phase_index >= PHASES.size():
		phase_index = 0
		day += 1
		_apply_new_day_pressure()


func to_dictionary() -> Dictionary:
	var stored_characters: Array[Dictionary] = []
	for resident in all_characters():
		stored_characters.append(resident.to_dictionary())
	var acted_ids: Array[String] = []
	for character_id in acted_character_ids:
		if bool(acted_character_ids[character_id]):
			acted_ids.append(String(character_id))
	var invitation_keys: Array[String] = []
	for invitation_key in exploration_invitation_attempts:
		if bool(exploration_invitation_attempts[invitation_key]):
			invitation_keys.append(String(invitation_key))
	var completed_meal_ids: Array[String] = []
	for meal_id in completed_scheduled_meals:
		if bool(completed_scheduled_meals[meal_id]):
			completed_meal_ids.append(String(meal_id))
	return {
		"day": day,
		"phase_index": phase_index,
		"food": food,
		"medicine": medicine,
		"facility": facility,
		"hope": hope,
		"player_id": player_id,
		"characters": stored_characters,
		"shelter_memories": shelter_memories.duplicate(true),
		"departed_characters": departed_characters.duplicate(true),
		"acted_character_ids": acted_ids,
		"exploration_invitation_attempts": invitation_keys,
		"completed_scheduled_meals": completed_meal_ids,
		"last_health_evaluation_key": last_health_evaluation_key,
		"seed_value": seed_value,
		"rng_state": rng.state,
	}


static func from_dictionary(data: Dictionary) -> ShelterState:
	var result := ShelterState.new()
	result.day = maxi(1, int(data.get("day", 1)))
	result.phase_index = clampi(int(data.get("phase_index", 0)), 0, PHASES.size() - 1)
	result.food = maxi(0, int(data.get("food", 9)))
	result.medicine = maxi(0, int(data.get("medicine", 3)))
	result.facility = clampf(float(data.get("facility", 0.46)), 0.0, 1.0)
	result.hope = clampf(float(data.get("hope", 0.18)), -1.0, 1.0)
	result.player_id = String(data.get("player_id", ""))
	result.shelter_memories.clear()
	var stored_memories = data.get("shelter_memories", [])
	if stored_memories is Array:
		for memory in stored_memories:
			if memory is Dictionary:
				result.shelter_memories.append(memory.duplicate(true))
	var stored_departures = data.get("departed_characters", [])
	if stored_departures is Array:
		for departure in stored_departures:
			if departure is Dictionary:
				result.departed_characters.append(departure.duplicate(true))
	result.last_health_evaluation_key = String(data.get("last_health_evaluation_key", ""))
	var stored_characters = data.get("characters", [])
	if stored_characters is Array:
		for character_data in stored_characters:
			if character_data is Dictionary:
				var resident := ShelterCharacter.from_dictionary(character_data)
				if not resident.id.is_empty():
					result.add_character(resident)
	var stored_acted_ids = data.get("acted_character_ids", [])
	if stored_acted_ids is Array:
		for character_id in stored_acted_ids:
			var resolved_id := String(character_id)
			if result.character(resolved_id):
				result.acted_character_ids[resolved_id] = true
	var stored_invitation_keys = data.get("exploration_invitation_attempts", [])
	if stored_invitation_keys is Array:
		for invitation_key in stored_invitation_keys:
			result.exploration_invitation_attempts[String(invitation_key)] = true
	var stored_meal_ids = data.get("completed_scheduled_meals", [])
	if stored_meal_ids is Array:
		for meal_id in stored_meal_ids:
			result.completed_scheduled_meals[String(meal_id)] = true
	result.configure_seed(int(data.get("seed_value", 0)))
	result.rng.state = int(data.get("rng_state", result.rng.state))
	var player_was_removed := false
	for departure in result.departed_characters:
		if bool(departure.get("was_player", false)):
			player_was_removed = true
			break
	if not result.character(result.player_id) and not player_was_removed:
		var residents := result.all_characters()
		result.player_id = residents[0].id if not residents.is_empty() else ""
	return result


func _exploration_invitation_key(leader_id: String, companion_id: String, location_id: String) -> String:
	return "%s::%s::%s" % [location_id, leader_id, companion_id]


func _invitation_key_contains_character(invitation_key: String, character_id: String) -> bool:
	var fields := invitation_key.split("::", false)
	return fields.size() == 3 and (fields[1] == character_id or fields[2] == character_id)


func remember_event(event: Dictionary) -> void:
	shelter_memories.push_front(event.duplicate(true))
	if shelter_memories.size() > 10:
		shelter_memories.resize(10)


func facility_label() -> String:
	if facility < 0.25:
		return "濒临失效"
	if facility < 0.50:
		return "勉强修补"
	if facility < 0.75:
		return "基本稳定"
	return "安全可靠"


func hope_label() -> String:
	if hope < -0.45:
		return "绝望"
	if hope < 0.0:
		return "低落"
	if hope < 0.40:
		return "脆弱"
	return "稳定"


func _apply_time_passage() -> void:
	for resident in all_characters():
		resident.satiety -= 0.045
		if resident.satiety < 0.28:
			resident.stress += 0.04
		resident.clamp_values()


func _apply_new_day_pressure() -> void:
	completed_scheduled_meals.clear()
	for resident in all_characters():
		resident.stress -= 0.08
		resident.decay_memories()
		resident.clamp_values()

	facility = clampf(facility - 0.025, 0.0, 1.0)
	if food <= 3:
		hope = clampf(hope - 0.08, -1.0, 1.0)
