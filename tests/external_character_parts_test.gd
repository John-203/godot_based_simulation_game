extends SceneTree

const ExternalStorageScript = preload("res://game/systems/character_part_external_storage.gd")
const AppearanceCatalogScript = preload("res://game/characters/character_appearance_catalog.gd")
const AppearanceSpecScript = preload("res://game/characters/character_appearance_spec.gd")

const TEST_ROOT := "res://tests/.runtime_external_character_parts/assets"
const TEST_PARTS_DIR := TEST_ROOT + "/character_parts/extra_layers"
const TEST_IMAGE_PATH := TEST_PARTS_DIR + "/canonical/external_test.png"
const TEST_CATALOG_PATH := TEST_PARTS_DIR + "/catalog.json"
const TEST_PROFILE_PATH := TEST_PARTS_DIR + "/fit_profiles.json"

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_cleanup()
	ExternalStorageScript.set_storage_root_for_tests(TEST_ROOT)
	_test_portable_paths()
	if _write_fixture():
		_test_external_catalog_and_texture()
	ExternalStorageScript.reset_storage_root()
	_cleanup()
	if _failed:
		quit(1)
		return
	print("external character parts test passed")
	quit(0)


func _test_portable_paths() -> void:
	var bundled := "res://assets/character_parts/extra_layers/catalog.json"
	var external := ExternalStorageScript.writable_path(bundled)
	_expect(external.ends_with("tests/.runtime_external_character_parts/assets/character_parts/extra_layers/catalog.json"), "catalog should map below the external assets root")
	var uri := ExternalStorageScript.writable_asset_uri("res://assets/character_parts/extra_layers/canonical/test.png")
	_expect(uri == "external://assets/character_parts/extra_layers/canonical/test.png", "external asset URI should stay installation-relative")
	_expect(ExternalStorageScript.resolve_asset_path(uri).ends_with("tests/.runtime_external_character_parts/assets/character_parts/extra_layers/canonical/test.png"), "external URI should resolve below the active assets directory")


func _write_fixture() -> bool:
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_PARTS_DIR + "/canonical"))
	_expect(directory_error == OK or directory_error == ERR_ALREADY_EXISTS, "external fixture directory should be created")
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return false
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color("66ccffff"))
	_expect(image.save_png(ProjectSettings.globalize_path(TEST_IMAGE_PATH)) == OK, "external PNG fixture should be saved")
	var catalog := {
		"schema_version": 1,
		"items": [{
			"id": "external_test",
			"display_name": "External Test",
			"canonical": "external://assets/character_parts/extra_layers/canonical/external_test.png",
			"default_offset": [0.0, 0.0],
			"default_scale": [1.0, 1.0],
		}],
	}
	var profiles := {
		"schema_version": 1,
		"profiles": {},
	}
	return _write_json(TEST_CATALOG_PATH, catalog) and _write_json(TEST_PROFILE_PATH, profiles)


func _test_external_catalog_and_texture() -> void:
	var catalog := AppearanceCatalogScript.new()
	_expect(catalog.load_sources(), "production catalog should accept an external extra-layer catalog")
	_expect(catalog.extra_layer_asset_ids().has("external_test"), "external extra layer should enter production choices")
	var spec := catalog.new_default_spec(90210)
	var layer := catalog.new_extra_layer_instance("external_test", spec.body_family, spec.extra_layers, 7000)
	spec.extra_layers.append(layer)
	var render_data := catalog.resolve_render_data(spec)
	var states: Dictionary = render_data.get("extra_layer_states", {})
	_expect(states.has(layer["instance_id"]), "external layer should produce runtime render state")
	if states.has(layer["instance_id"]):
		_expect(states[layer["instance_id"]].get("texture") is Texture2D, "external PNG should load without editor import metadata")


func _write_json(path: String, payload: Dictionary) -> bool:
	var file := FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	_expect(file != null, "external JSON fixture should open for writing: %s" % path)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t", false) + "\n")
	file.close()
	return true


func _cleanup() -> void:
	for path in [TEST_IMAGE_PATH, TEST_CATALOG_PATH, TEST_PROFILE_PATH]:
		var absolute := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(absolute):
			DirAccess.remove_absolute(absolute)
	for path in [
		TEST_PARTS_DIR + "/canonical",
		TEST_PARTS_DIR,
		TEST_ROOT + "/character_parts",
		TEST_ROOT,
		"res://tests/.runtime_external_character_parts",
	]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error("ASSERTION FAILED: %s" % message)
