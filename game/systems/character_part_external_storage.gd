extends RefCounted
class_name CharacterPartExternalStorage

## Keeps bundled character assets read-only while giving exported builds a
## portable, executable-relative place for workbench imports and metadata.

const RESOURCE_ASSETS_PREFIX := "res://assets/"
const EXTERNAL_ASSETS_PREFIX := "external://assets/"

static var storage_root_override := ""


static func uses_external_storage() -> bool:
	return not storage_root_override.is_empty() or not OS.has_feature("editor")


static func assets_directory() -> String:
	if not storage_root_override.is_empty():
		return ProjectSettings.globalize_path(storage_root_override).simplify_path()
	return OS.get_executable_path().get_base_dir().path_join("assets").simplify_path()


static func writable_path(resource_path: String) -> String:
	if not uses_external_storage():
		return resource_path
	if not resource_path.begins_with(RESOURCE_ASSETS_PREFIX):
		return resource_path
	return assets_directory().path_join(resource_path.trim_prefix(RESOURCE_ASSETS_PREFIX))


static func writable_asset_uri(resource_path: String) -> String:
	if not uses_external_storage():
		return resource_path
	if not resource_path.begins_with(RESOURCE_ASSETS_PREFIX):
		return resource_path
	return EXTERNAL_ASSETS_PREFIX + resource_path.trim_prefix(RESOURCE_ASSETS_PREFIX)


static func resolve_asset_path(path: String) -> String:
	if path.begins_with(EXTERNAL_ASSETS_PREFIX):
		return assets_directory().path_join(path.trim_prefix(EXTERNAL_ASSETS_PREFIX))
	if path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://" + path.trim_prefix("/"))


static func catalog_asset_path(runtime_path: String) -> String:
	if runtime_path.begins_with(EXTERNAL_ASSETS_PREFIX):
		return runtime_path
	if runtime_path.begins_with("res://"):
		return runtime_path.trim_prefix("res://")
	return runtime_path


static func writable_definition(base_definition: Dictionary) -> Dictionary:
	var result := base_definition.duplicate(true)
	for key in ["catalog_path", "profile_path"]:
		var bundled_path := String(result.get(key, ""))
		result[key] = writable_path(bundled_path)
	var canonical_root := String(result.get("canonical_root", ""))
	result["canonical_root"] = writable_asset_uri(canonical_root)
	return result


static func readable_definition(base_definition: Dictionary) -> Dictionary:
	if not uses_external_storage():
		return base_definition
	var result := base_definition.duplicate(true)
	for key in ["catalog_path", "profile_path"]:
		var bundled_path := String(result.get(key, ""))
		var external_path := writable_path(bundled_path)
		if FileAccess.file_exists(external_path):
			result[key] = external_path
	return result


static func ensure_parent_directory(path: String) -> Error:
	var absolute_path := resolve_asset_path(path)
	return DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())


static func set_storage_root_for_tests(path: String) -> void:
	storage_root_override = path.strip_edges()


static func reset_storage_root() -> void:
	storage_root_override = ""
