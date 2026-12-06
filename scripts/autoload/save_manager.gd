extends Node

## Autoload SaveManager: Handles versioned JSON serialization in user://
## with backup recovery, schema validation, and graceful error handling.

signal save_completed(success: bool, message: String)
signal load_completed(success: bool, message: String)

const SAVE_VERSION: int = 1
const SAVE_PATH: String = "user://career_save.json"
const BACKUP_PATH: String = "user://career_save.bak"


func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path) or (path == SAVE_PATH and FileAccess.file_exists(BACKUP_PATH))


func save_career(player: PlayerData, path: String = SAVE_PATH, club_management: Dictionary = {}) -> Dictionary:
	if player == null:
		var err_msg: String = "Cannot save: no active player data."
		save_completed.emit(false, err_msg)
		return {"ok": false, "error": err_msg}

	var payload: Dictionary = {
		"save_version": SAVE_VERSION,
		"game": "Beyond the Pitch",
		"saved_at_unix": Time.get_unix_time_from_system(),
		"player": player.to_dict()
	}
	if not club_management.is_empty():
		payload["club_management"] = club_management

	var json_text: String = JSON.stringify(payload, "\t")
	if json_text.is_empty():
		var err_msg: String = "Failed to serialize career data to JSON."
		save_completed.emit(false, err_msg)
		return {"ok": false, "error": err_msg}

	# Keep previous valid save as backup when saving to primary path
	if path == SAVE_PATH and FileAccess.file_exists(SAVE_PATH):
		var old_content: String = FileAccess.get_file_as_string(SAVE_PATH)
		if not old_content.is_empty():
			var bak_file: FileAccess = FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
			if bak_file != null:
				bak_file.store_string(old_content)
				bak_file.close()

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var open_err: int = FileAccess.get_open_error()
		var err_msg: String = "Unable to open save file for writing (error %d)." % open_err
		save_completed.emit(false, err_msg)
		return {"ok": false, "error": err_msg}

	file.store_string(json_text)
	file.flush()
	file.close()

	var ok_msg: String = "Career saved successfully."
	save_completed.emit(true, ok_msg)
	return {"ok": true, "message": ok_msg, "path": path}


func load_career(path: String = SAVE_PATH) -> Dictionary:
	var primary_result: Dictionary = _read_and_parse_save(path)
	if bool(primary_result.get("ok", false)):
		load_completed.emit(true, "Career loaded successfully.")
		return primary_result

	# Attempt backup recovery if primary save is missing or corrupted
	if path == SAVE_PATH and FileAccess.file_exists(BACKUP_PATH):
		var backup_result: Dictionary = _read_and_parse_save(BACKUP_PATH)
		if bool(backup_result.get("ok", false)):
			backup_result["recovered_from_backup"] = true
			load_completed.emit(true, "Recovered career from backup save.")
			return backup_result

	var err_msg: String = str(primary_result.get("error", "Failed to load career save."))
	load_completed.emit(false, err_msg)
	return primary_result


func _read_and_parse_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Save file not found."}

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Unable to open save file for reading."}

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges().is_empty():
		return {"ok": false, "error": "Save file is empty."}

	var json := JSON.new()
	var parse_err: int = json.parse(raw_text)
	if parse_err != OK:
		return {
			"ok": false,
			"error": "Corrupted save JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		}

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Invalid save structure: root must be an object."}

	var root: Dictionary = parsed
	var version: int = int(root.get("save_version", 0))
	var migrated: bool = false

	# Support backward-compatible loading if save_version is missing or older
	if version <= 0:
		migrated = true
	elif version > SAVE_VERSION:
		return {
			"ok": false,
			"error": "Save file version (%d) is newer than supported version (%d)." % [version, SAVE_VERSION]
		}

	var player_dict: Variant = root.get("player", null)
	if player_dict == null and root.has("identity"):
		# Legacy un-wrapped player dict support
		player_dict = root
		migrated = true

	if not (player_dict is Dictionary):
		return {"ok": false, "error": "Save file is missing valid player data."}

	var player: PlayerData = PlayerData.from_dict(player_dict as Dictionary)
	var club_mgmt_raw: Variant = root.get("club_management", {})
	var club_mgmt: Dictionary = (club_mgmt_raw as Dictionary) if (club_mgmt_raw is Dictionary) else {}
	return {
		"ok": true,
		"player": player,
		"club_management": club_mgmt,
		"save_version": version,
		"migrated": migrated
	}


func get_save_summary(path: String = SAVE_PATH) -> Dictionary:
	var result: Dictionary = _read_and_parse_save(path)
	if not bool(result.get("ok", false)):
		return {"exists": false}
	var p: PlayerData = result["player"] as PlayerData
	return {
		"exists": true,
		"player_name": p.player_name,
		"position": p.position,
		"overall": p.calculate_overall(),
		"level": p.level,
		"season": p.season,
		"week": p.week,
		"club_id": p.current_club_id
	}


func delete_save(path: String = SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if path == SAVE_PATH and FileAccess.file_exists(BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_PATH))
