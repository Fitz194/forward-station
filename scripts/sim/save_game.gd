extends RefCounted
## Reads and writes the save file. The save is the sim's to_dict() plus the time it
## was written, so the next launch can catch up on the time the app was closed.

const PATH := "user://dawnward_save.json"


static func save(sim, path: String = PATH) -> bool:
	var data: Dictionary = sim.to_dict()
	data["saved_unix"] = Time.get_unix_time_from_system()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SaveGame: could not write %s" % tmp)
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		# Fall back to writing in place.
		var g := FileAccess.open(path, FileAccess.WRITE)
		if g == null:
			return false
		g.store_string(JSON.stringify(data))
		g.close()
	return true


## Loads into sim. Returns {"ok": bool, "saved_unix": float}.
static func load_into(sim, path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "saved_unix": 0.0}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "saved_unix": 0.0}
	var data := parsed as Dictionary
	var ok: bool = sim.from_dict(data)
	return {"ok": ok, "saved_unix": float(data.get("saved_unix", 0.0))}


static func delete(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
