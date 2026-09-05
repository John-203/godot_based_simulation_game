extends Resource
class_name CharacterProfile

const AppearanceSpecScript = preload("res://game/characters/character_appearance_spec.gd")

## The identity payload produced by the creation screen and runtime generator.
## Personality and baseline abilities are decided with identity and appearance;
## dynamic needs, relationships and memories remain gameplay-state concerns.

@export var character_id: String = ""
@export var display_name: String = ""
@export var accent_color: Color = Color("d9b26f")
@export var appearance: CharacterAppearanceSpec
@export_range(-1.0, 1.0, 0.01) var extroversion: float = 0.0
@export_range(-1.0, 1.0, 0.01) var altruism: float = 0.0
@export_range(-1.0, 1.0, 0.01) var rationality: float = 0.0
@export_range(0.0, 1.0, 0.01) var strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var intelligence: float = 0.5
@export_range(0.0, 1.0, 0.01) var social: float = 0.5


func configure(
		id_value: String,
		name_value: String,
		appearance_value: CharacterAppearanceSpec,
		accent_value: Color = Color("d9b26f")
	) -> CharacterProfile:
	character_id = id_value
	display_name = name_value.strip_edges()
	appearance = appearance_value
	accent_color = accent_value
	return self


func configure_traits(
		extroversion_value: float,
		altruism_value: float,
		rationality_value: float,
		strength_value: float,
		intelligence_value: float,
		social_value: float
	) -> CharacterProfile:
	extroversion = clampf(extroversion_value, -1.0, 1.0)
	altruism = clampf(altruism_value, -1.0, 1.0)
	rationality = clampf(rationality_value, -1.0, 1.0)
	strength = clampf(strength_value, 0.0, 1.0)
	intelligence = clampf(intelligence_value, 0.0, 1.0)
	social = clampf(social_value, 0.0, 1.0)
	return self


func stat_value(stat_id: String) -> float:
	match stat_id:
		"extroversion": return extroversion
		"altruism": return altruism
		"rationality": return rationality
		"strength": return strength
		"intelligence": return intelligence
		"social": return social
	return 0.0


func set_stat_value(stat_id: String, value: float) -> void:
	match stat_id:
		"extroversion": extroversion = clampf(value, -1.0, 1.0)
		"altruism": altruism = clampf(value, -1.0, 1.0)
		"rationality": rationality = clampf(value, -1.0, 1.0)
		"strength": strength = clampf(value, 0.0, 1.0)
		"intelligence": intelligence = clampf(value, 0.0, 1.0)
		"social": social = clampf(value, 0.0, 1.0)


func duplicate_profile() -> CharacterProfile:
	var copy := CharacterProfile.new().configure(
		character_id,
		display_name,
		appearance.duplicate_spec() if appearance else AppearanceSpecScript.new(),
		accent_color
	)
	return copy.configure_traits(
		extroversion,
		altruism,
		rationality,
		strength,
		intelligence,
		social
	)


func to_dictionary() -> Dictionary:
	return {
		"character_id": character_id,
		"display_name": display_name,
		"accent_color": accent_color.to_html(true),
		"appearance": appearance.to_dictionary() if appearance else {},
		"personality": {
			"extroversion": extroversion,
			"altruism": altruism,
			"rationality": rationality,
		},
		"abilities": {
			"strength": strength,
			"intelligence": intelligence,
			"social": social,
		},
	}


static func from_dictionary(data: Dictionary) -> CharacterProfile:
	var appearance_data = data.get("appearance", {})
	var spec := AppearanceSpecScript.from_dictionary(
		appearance_data if appearance_data is Dictionary else {}
	)
	var profile := CharacterProfile.new().configure(
		String(data.get("character_id", "")),
		String(data.get("display_name", "")),
		spec,
		Color(String(data.get("accent_color", "d9b26fff")))
	)
	var personality = data.get("personality", {})
	var abilities = data.get("abilities", {})
	return profile.configure_traits(
		float(personality.get("extroversion", 0.0)) if personality is Dictionary else 0.0,
		float(personality.get("altruism", 0.0)) if personality is Dictionary else 0.0,
		float(personality.get("rationality", 0.0)) if personality is Dictionary else 0.0,
		float(abilities.get("strength", 0.5)) if abilities is Dictionary else 0.5,
		float(abilities.get("intelligence", 0.5)) if abilities is Dictionary else 0.5,
		float(abilities.get("social", 0.5)) if abilities is Dictionary else 0.5
	)
