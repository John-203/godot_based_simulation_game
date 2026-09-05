extends RefCounted
class_name CharacterPartCatalogOps


static func remove_part(
	catalog_document: Dictionary,
	profile_document: Dictionary,
	families: Array,
	catalog_key: String,
	part_id: String
) -> Dictionary:
	var items = catalog_document.get(catalog_key, [])
	if items is not Array:
		return {"ok": false, "message": "目录槽位不是数组：%s" % catalog_key}

	var removed_catalog_entries := 0
	for index in range(items.size() - 1, -1, -1):
		var item = items[index]
		if item is Dictionary and String(item.get("id", "")) == part_id:
			items.remove_at(index)
			removed_catalog_entries += 1
	if removed_catalog_entries == 0:
		return {"ok": false, "message": "目录中找不到配件：%s" % part_id}

	var removed_profiles := 0
	var root = profile_document.get("profiles", {})
	if root is Dictionary:
		for family in families:
			var family_profiles = root.get(String(family), {})
			if family_profiles is not Dictionary:
				continue
			var slot_profiles = family_profiles.get(catalog_key, {})
			if slot_profiles is Dictionary and slot_profiles.erase(part_id):
				removed_profiles += 1

	return {
		"ok": true,
		"removed_catalog_entries": removed_catalog_entries,
		"removed_profiles": removed_profiles,
	}

