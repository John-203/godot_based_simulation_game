extends RefCounted
class_name CharacterHealthSystem

## Evaluates durable physical and mental health exactly once when a phase
## becomes actionable. Scheduled meals are resolved before this system is called.

const LOW_SATIETY_THRESHOLD := 0.28
const HUNGRY_AFTER_CHECKS := 5
const MALNOURISHED_AFTER_CHECKS := 15
const REMOVAL_AFTER_CHECKS := 35
const RECOVERY_AFTER_CHECKS := 5

const HIGH_STRESS_THRESHOLD := 0.70
const STRESS_RECOVERY_THRESHOLD := 0.45
const UNEASY_AFTER_CHECKS := 5
const ANXIOUS_AFTER_CHECKS := 15
const ANXIOUS_REMOVAL_AFTER_CHECKS := 15
const MENTAL_RECOVERY_AFTER_CHECKS := 5


func evaluate_phase_entry(state: ShelterState) -> Dictionary:
	var phase_key := state.current_phase_key()
	var result := {
		"already_evaluated": false,
		"phase_key": phase_key,
		"day": state.day,
		"phase_id": state.current_phase_id(),
		"low_satiety_threshold": LOW_SATIETY_THRESHOLD,
		"high_stress_threshold": HIGH_STRESS_THRESHOLD,
		"stress_recovery_threshold": STRESS_RECOVERY_THRESHOLD,
		"events": [],
		"departures": [],
		"checked_characters": [],
		"player_removed": false,
	}
	if state.last_health_evaluation_key == phase_key:
		result["already_evaluated"] = true
		return result

	# Write the idempotency stamp before mutating residents. Re-entering the same
	# phase after save/load or UI navigation can never add another check.
	state.last_health_evaluation_key = phase_key
	var events: Array[Dictionary] = []
	var removal_reasons: Dictionary[String, String] = {}
	for resident in state.all_characters():
		for condition_event in resident.health_state.advance_temporary_conditions(
			state.day,
			state.current_phase_id()
		):
			_enrich_event(condition_event, resident)
			events.append(condition_event)
		var is_low := resident.satiety < LOW_SATIETY_THRESHOLD
		var nutrition_event := resident.health_state.evaluate_nutrition_check(
			is_low,
			state.day,
			state.current_phase_id(),
			HUNGRY_AFTER_CHECKS,
			MALNOURISHED_AFTER_CHECKS,
			RECOVERY_AFTER_CHECKS
		)
		if not nutrition_event.is_empty():
			_enrich_event(nutrition_event, resident)
			events.append(nutrition_event)
		var mental_event := resident.health_state.evaluate_stress_check(
			resident.stress,
			state.day,
			state.current_phase_id(),
			HIGH_STRESS_THRESHOLD,
			STRESS_RECOVERY_THRESHOLD,
			UNEASY_AFTER_CHECKS,
			ANXIOUS_AFTER_CHECKS,
			MENTAL_RECOVERY_AFTER_CHECKS
		)
		if not mental_event.is_empty():
			_enrich_event(mental_event, resident)
			events.append(mental_event)
		result["checked_characters"].append({
			"character_id": resident.id,
			"display_name": resident.display_name,
			"satiety": resident.satiety,
			"low_satiety": is_low,
			"nutrition_stage": resident.health_state.nutrition_stage,
			"low_checks": resident.health_state.consecutive_low_satiety_checks,
			"recovery_checks": resident.health_state.consecutive_sufficient_satiety_checks,
			"stress": resident.stress,
			"mental_stage": resident.health_state.mental_stage,
			"high_stress_checks": resident.health_state.consecutive_high_stress_checks,
			"mental_recovery_checks": resident.health_state.consecutive_mental_recovery_checks,
			"anxious_high_stress_checks": resident.health_state.consecutive_anxious_high_stress_checks,
		})
		if is_low and resident.health_state.consecutive_low_satiety_checks >= REMOVAL_AFTER_CHECKS:
			removal_reasons[resident.id] = "starvation"
		elif (
			resident.health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS
			and resident.health_state.consecutive_anxious_high_stress_checks >= ANXIOUS_REMOVAL_AFTER_CHECKS
		):
			removal_reasons[resident.id] = "chronic_anxiety"

	for event in events:
		state.remember_event({
			"day": state.day,
			"phase": state.current_phase_id(),
			"kind": String(event.get("kind", "health_changed")),
			"character_id": String(event.get("character_id", "")),
			"display_name": String(event.get("display_name", "")),
			"from": String(event.get("from", "")),
			"to": String(event.get("to", "")),
			"condition_id": String(event.get("condition_id", "")),
		})

	var departures: Array[Dictionary] = []
	for character_id in removal_reasons:
		var resident := state.character(character_id)
		if not resident:
			continue
		var reason: String = removal_reasons[character_id]
		var departure_details := {
			"satiety": resident.satiety,
			"nutrition_stage": resident.health_state.nutrition_stage,
			"consecutive_low_satiety_checks": resident.health_state.consecutive_low_satiety_checks,
			"stress": resident.stress,
			"mental_stage": resident.health_state.mental_stage,
			"consecutive_high_stress_checks": resident.health_state.consecutive_high_stress_checks,
			"consecutive_anxious_high_stress_checks": resident.health_state.consecutive_anxious_high_stress_checks,
			"health_summary": resident.health_state.summary(),
		}
		var archive := state.remove_character(character_id, reason, departure_details)
		if archive.is_empty():
			continue
		departures.append(archive)
		if bool(archive.get("was_player", false)):
			result["player_removed"] = true
			result["player_removal_reason"] = reason

	result["events"] = events
	result["departures"] = departures
	return result


static func _enrich_event(event: Dictionary, resident: ShelterCharacter) -> void:
	event["character_id"] = resident.id
	event["display_name"] = resident.display_name
