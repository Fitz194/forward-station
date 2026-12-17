extends RefCounted
## Module definitions, loaded from data/modules.json.
## Pure data: no nodes, no drawing.

const DATA_PATH := "res://data/modules.json"

var modules: Dictionary = {}  # id (String) -> definition (Dictionary)
var order: Array[String] = []


func _init(path: String = DATA_PATH) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("ModuleCatalog: could not read %s" % path)
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("modules"):
		push_error("ModuleCatalog: bad JSON in %s" % path)
		return
	for entry: Variant in (parsed as Dictionary)["modules"]:
		var def := entry as Dictionary
		var id := str(def.get("id", ""))
		if id.is_empty():
			continue
		modules[id] = def
		order.append(id)


func has_module(id: String) -> bool:
	return modules.has(id)


func get_def(id: String) -> Dictionary:
	return modules.get(id, {})


func display_name(id: String) -> String:
	return str(get_def(id).get("name", id))


func color_of(id: String) -> Color:
	return Color.html(str(get_def(id).get("color", "#88a0b0")))


func buildable_ids() -> Array[String]:
	var out: Array[String] = []
	for id in order:
		if bool(get_def(id).get("buildable", true)):
			out.append(id)
	return out
