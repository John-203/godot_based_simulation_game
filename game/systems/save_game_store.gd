extends RefCounted
class_name SaveGameStore

const FORMAT_VERSION := 1
const SLOT_COUNT := 6
const PROJECT_STORAGE_ROOT := "res://saves"
const SAVE_FOLDER_NAME := "saves"

static var storage_root_override := ""


static func save_slot(slot_id: int, game_data: Dictionary) -> Dictionary:
	if not _valid_slot(slot_id):
		return {"ok": false, "error": "无效的存档栏位"}
	if game_data.is_empty():
		return {"ok": false, "error": "没有可保存的游戏数据"}
	var directory_error := DirAccess.make_dir_recursive_absolute(storage_directory())
	if directory_error != OK:
		return {"ok": false, "error": "无法创建存档目录：%s" % error_string(directory_error)}
	var summary_data = game_data.get("summary", {})
	var metadata: Dictionary = {}
	if summary_data is Dictionary:
		metadata = summary_data.duplicate(true)
	metadata["slot_id"] = slot_id
	metadata["saved_at_unix"] = int(Time.get_unix_time_from_system())
	metadata["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var document := {
		"format_version": FORMAT_VERSION,
		"metadata": metadata,
		"game": game_data.duplicate(true),
	}
	var file := FileAccess.open(_slot_path(slot_id), FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "无法写入存档：%s" % error_string(FileAccess.get_open_error())}
	file.store_string(JSON.stringify(document, "\t", false) + "\n")
	file.close()
	return {"ok": true, "metadata": metadata}


static func load_slot(slot_id: int) -> Dictionary:
	if not _valid_slot(slot_id):
		return {"ok": false, "error": "无效的存档栏位"}
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "该栏位没有存档"}
	var parser := JSON.new()
	var parse_error := parser.parse(FileAccess.get_file_as_string(path))
	if parse_error != OK:
		return {"ok": false, "error": "存档文件损坏"}
	var parsed = parser.data
	if parsed is not Dictionary:
		return {"ok": false, "error": "存档文件损坏"}
	if int(parsed.get("format_version", 0)) != FORMAT_VERSION:
		return {"ok": false, "error": "存档版本不受支持"}
	var game_data = parsed.get("game", {})
	if game_data is not Dictionary or game_data.is_empty():
		return {"ok": false, "error": "存档缺少游戏数据"}
	var state_data = game_data.get("state", {})
	if state_data is not Dictionary or state_data.is_empty():
		return {"ok": false, "error": "存档缺少避难所状态"}
	var stored_characters = state_data.get("characters", [])
	if stored_characters is not Array or stored_characters.is_empty():
		return {"ok": false, "error": "存档缺少角色数据"}
	var metadata = parsed.get("metadata", {})
	return {
		"ok": true,
		"game": game_data.duplicate(true),
		"metadata": metadata.duplicate(true) if metadata is Dictionary else {},
	}


static func slot_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for slot_id in range(1, SLOT_COUNT + 1):
		var path := _slot_path(slot_id)
		if not FileAccess.file_exists(path):
			summaries.append({"slot_id": slot_id, "exists": false, "corrupt": false})
			continue
		var loaded := load_slot(slot_id)
		if not bool(loaded.get("ok", false)):
			summaries.append({
				"slot_id": slot_id,
				"exists": true,
				"corrupt": true,
				"error": String(loaded.get("error", "存档损坏")),
			})
			continue
		var metadata: Dictionary = loaded.get("metadata", {})
		metadata["slot_id"] = slot_id
		metadata["exists"] = true
		metadata["corrupt"] = false
		summaries.append(metadata)
	return summaries


static func delete_slot(slot_id: int) -> bool:
	if not _valid_slot(slot_id):
		return false
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(path) == OK


static func clear_all_slots() -> void:
	for slot_id in range(1, SLOT_COUNT + 1):
		delete_slot(slot_id)


static func set_storage_root_for_tests(path: String) -> void:
	storage_root_override = path.strip_edges()


static func reset_storage_root() -> void:
	storage_root_override = ""


static func storage_directory() -> String:
	if not storage_root_override.is_empty():
		return ProjectSettings.globalize_path(storage_root_override)
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path(PROJECT_STORAGE_ROOT)
	return OS.get_executable_path().get_base_dir().path_join(SAVE_FOLDER_NAME)


static func _slot_path(slot_id: int) -> String:
	return storage_directory().path_join("slot_%02d.json" % slot_id)


static func _valid_slot(slot_id: int) -> bool:
	return slot_id >= 1 and slot_id <= SLOT_COUNT
