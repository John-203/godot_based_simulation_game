extends RefCounted
class_name CharacterGenerator

const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const CharacterProfileScript = preload("res://game/characters/character_profile.gd")
const ShelterCharacterScript = preload("res://game/domain/shelter_character.gd")

## Production runtime generator. Every public generation call creates private
## RNG streams, so character creation never consumes the simulation's rolls.
## Appearance, identity and traits also use separate streams to keep unrelated
## catalog changes from silently changing an existing seed's attributes.

const FAMILY_NAMES := {
	"female": {
		"surnames": ["林", "苏", "沈", "叶", "顾", "唐", "陆", "乔", "夏", "许", "程", "温"],
		"given": ["安", "岚", "宁", "遥", "晴", "月", "霜", "禾", "清", "瑶", "若", "音", "星", "澄"],
	},
	"male": {
		"surnames": ["林", "周", "沈", "叶", "顾", "唐", "陆", "江", "许", "程", "韩", "秦"],
		"given": ["川", "野", "辰", "远", "朔", "言", "舟", "衡", "景", "修", "岩", "黎", "澈", "岳"],
	},
}
const SKIN_COLORS := [
	Color("f0c6a8"), Color("dfac89"), Color("cf9271"), Color("b8785b"), Color("8f5845"), Color("684139")
]
const HAIR_COLORS := [
	Color("241b1d"), Color("43272a"), Color("65412e"), Color("826347"), Color("b18b63"),
	Color("503950"), Color("29394b"), Color("6f3138"), Color("d4c3a4")
]
const EYE_COLORS := [
	Color("4b3028"), Color("6e5633"), Color("334e57"), Color("3c5e47"), Color("54456a"), Color("77706a")
]
const EYE_WHITE_COLORS := [Color("f7f2e8"), Color("efe9df"), Color("e8e4dd")]
const EYE_LINE_COLORS := [Color("261d22"), Color("38242a"), Color("3a2b27"), Color("202931")]
const NOSE_LINE_COLORS := [Color("a9675c"), Color("92564f"), Color("78483f")]
const MOUTH_LINE_COLORS := [Color("9c4557"), Color("7f3949"), Color("a95f64"), Color("6f303c")]
const MALE_RANDOM_HAIR_FRONT_ID := "spiky_short"

var catalog: CharacterAppearanceCatalog

## Future body-part variation extension. It is never called unless the caller
## explicitly enables randomize_transforms. The built-in generator therefore
## produces no uncalibrated move/scale/rotation values today.
var transform_randomizer: Callable


func _init(custom_catalog = null) -> void:
	catalog = custom_catalog if custom_catalog else AppearanceCatalogScript.new()


static func random_profile(seed: int = 0, requested_id: String = "") -> CharacterProfile:
	return CharacterGenerator.new().generate_random_profile(seed, requested_id)


static func random_character(seed: int = 0, requested_id: String = "") -> ShelterCharacter:
	return CharacterGenerator.new().generate_random_character(seed, requested_id)


func set_transform_randomizer(callback: Callable) -> CharacterGenerator:
	transform_randomizer = callback
	return self


func generate_random_profile(
		seed: int = 0,
		requested_id: String = "",
		options: Dictionary = {}
	) -> CharacterProfile:
	var effective_seed := _effective_seed(seed)
	var appearance_rng := _seeded_rng(effective_seed)
	var identity_rng := _seeded_rng(_derived_seed(effective_seed, 101))
	var trait_rng := _seeded_rng(_derived_seed(effective_seed, 211))
	var appearance := _generate_appearance(appearance_rng, effective_seed, options)
	var name := _random_name(identity_rng, appearance.body_family)
	var character_id := requested_id.strip_edges()
	if character_id.is_empty():
		character_id = "character_%08x" % identity_rng.randi()
	var accent: Color = appearance.palette.get("eye_color", Color("d9b26f"))
	var profile := CharacterProfileScript.new().configure(character_id, name, appearance, accent)
	return profile.configure_traits(
		trait_rng.randf_range(-1.0, 1.0),
		trait_rng.randf_range(-1.0, 1.0),
		trait_rng.randf_range(-1.0, 1.0),
		trait_rng.randf_range(0.25, 0.90),
		trait_rng.randf_range(0.25, 0.90),
		trait_rng.randf_range(0.25, 0.90)
	)


## Convenience bridge for the current shelter domain. Identity, appearance,
## personality and baseline abilities are copied as one immutable creation
## result; only dynamic state and relationships keep domain defaults.
func generate_random_character(
		seed: int = 0,
		requested_id: String = "",
		options: Dictionary = {}
	) -> ShelterCharacter:
	var profile := generate_random_profile(seed, requested_id, options)
	return ShelterCharacterScript.new().configure_profile(profile)


func generate_random_appearance(seed: int = 0, options: Dictionary = {}) -> CharacterAppearanceSpec:
	var effective_seed := _effective_seed(seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = effective_seed
	return _generate_appearance(rng, effective_seed, options)


func _generate_appearance(
		rng: RandomNumberGenerator,
		effective_seed: int,
		options: Dictionary
	) -> CharacterAppearanceSpec:
	if not catalog.load_sources():
		return catalog.new_default_spec(effective_seed)
	var spec := catalog.new_default_spec(effective_seed)
	spec.body_family = _pick(rng, AppearanceCatalogScript.BODY_FAMILIES)
	for slot_id in catalog.enabled_slot_ids():
		if AppearanceCatalogScript.EYE_SHAPE_SLOTS.has(slot_id):
			continue
		var ids := catalog.part_ids(slot_id)
		if not ids.is_empty():
			spec.parts[slot_id] = _pick(rng, ids)
	if spec.body_family.begins_with("male_"):
		var male_hair_ids := catalog.part_ids("hair_front")
		spec.parts["hair_front"] = (
			MALE_RANDOM_HAIR_FRONT_ID
			if male_hair_ids.has(MALE_RANDOM_HAIR_FRONT_ID)
			else male_hair_ids[0] if not male_hair_ids.is_empty() else ""
		)
	var eye_shapes := catalog.eye_shape_set_ids()
	if not eye_shapes.is_empty():
		var set_id: String = _pick(rng, eye_shapes)
		for slot_id in AppearanceCatalogScript.EYE_SHAPE_SLOTS:
			spec.parts[slot_id] = catalog.part_id_for_set(slot_id, set_id)
	spec.palette = {
		"skin": _pick(rng, SKIN_COLORS),
		"hair": _pick(rng, HAIR_COLORS),
		"eye_white": _pick(rng, EYE_WHITE_COLORS),
		"eye_color": _pick(rng, EYE_COLORS),
		"eye_line": _pick(rng, EYE_LINE_COLORS),
		"nose_line": _pick(rng, NOSE_LINE_COLORS),
		"mouth_line": _pick(rng, MOUTH_LINE_COLORS),
	}
	if (
		bool(options.get("randomize_transforms", false))
		and transform_randomizer.is_valid()
	):
		var generated = transform_randomizer.call(spec.duplicate_spec(), rng, options)
		if generated is Dictionary:
			spec.transform_overrides = generated.duplicate(true)
	return catalog.normalize(spec)


func _random_name(rng: RandomNumberGenerator, body_family: String) -> String:
	var group_id := "male" if body_family.begins_with("male_") else "female"
	var group: Dictionary = FAMILY_NAMES[group_id]
	return "%s%s" % [_pick(rng, group["surnames"]), _pick(rng, group["given"])]


func _effective_seed(seed: int) -> int:
	if seed != 0:
		return seed
	return int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_usec()


func _seeded_rng(seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng


func _derived_seed(seed: int, salt: int) -> int:
	var mixed := posmod(seed, 2147483647)
	mixed = posmod(mixed * 48271 + salt * 104729, 2147483647)
	return maxi(1, mixed)


func _pick(rng: RandomNumberGenerator, values: Array):
	if values.is_empty():
		return null
	return values[rng.randi_range(0, values.size() - 1)]
