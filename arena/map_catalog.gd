class_name MapCatalog
extends RefCounted

const PATH := "res://arena/profiles.json"
static var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func index_of(value: Variant) -> int:
	if value is String:
		for index in entries.size():
			if entries[index]["id"] == value: return index
	return 0

static func valid_id(value: Variant) -> String:
	return entries[index_of(value)]["id"]
