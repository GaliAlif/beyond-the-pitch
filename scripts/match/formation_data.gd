class_name FormationData
extends RefCounted

## Data-driven formation loader & validator backed by res://data/formations.json.
## Maps normalized formation slots [0..1, 0..1] into world coordinates via PitchGeometry.

const FORMATIONS_PATH: String = "res://data/formations.json"
const REQUIRED_SLOTS: int = 11
const MIN_SLOT_SEPARATION_NORM: float = 0.04

static var _cache: Dictionary = {}
static var _loaded: bool = false

var id: String = "4-3-3"
var display_name: String = "4-3-3 Wing Attack"
var description: String = ""
var slots: Array[Dictionary] = []


static func reload_all(path: String = FORMATIONS_PATH) -> Dictionary:
	_cache.clear()
	_loaded = false
	var errors: Array[String] = []

	if not FileAccess.file_exists(path):
		var msg: String = "FormationData: Missing formations file at %s" % path
		push_error(msg)
		return {"ok": false, "errors": [msg]}

	var raw_text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var parse_err: int = json.parse(raw_text)
	if parse_err != OK:
		var msg: String = "FormationData: Invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		push_error(msg)
		return {"ok": false, "errors": [msg]}

	if not (json.data is Dictionary):
		var msg: String = "FormationData: Root JSON value must be a Dictionary."
		push_error(msg)
		return {"ok": false, "errors": [msg]}

	var root: Dictionary = json.data as Dictionary
	var raw_list: Variant = root.get("formations", [])
	if not (raw_list is Array) or (raw_list as Array).is_empty():
		var msg: String = "FormationData: 'formations' array is missing or empty."
		push_error(msg)
		return {"ok": false, "errors": [msg]}

	for item in (raw_list as Array):
		if not (item is Dictionary):
			errors.append("FormationData: Formation entry is not a Dictionary.")
			continue
		var f_dict: Dictionary = item as Dictionary
		var check: Dictionary = validate_formation_dict(f_dict)
		if not bool(check.get("ok", false)):
			var err_text: String = str(check.get("error", "Unknown validation error."))
			errors.append(err_text)
			push_error(err_text)
			continue
		var formation := _from_dict(f_dict)
		_cache[formation.id] = formation

	_loaded = true
	return {"ok": errors.is_empty() and not _cache.is_empty(), "errors": errors, "count": _cache.size()}


static func validate_formation_dict(f_dict: Dictionary) -> Dictionary:
	var f_id: String = str(f_dict.get("id", "")).strip_edges()
	if f_id.is_empty():
		return {"ok": false, "error": "FormationData: Formation missing non-empty 'id'."}
	var f_name: String = str(f_dict.get("name", "")).strip_edges()
	if f_name.is_empty():
		return {"ok": false, "error": "FormationData[%s]: Missing non-empty 'name'." % f_id}

	var raw_slots: Variant = f_dict.get("slots", [])
	if not (raw_slots is Array):
		return {"ok": false, "error": "FormationData[%s]: 'slots' must be an Array." % f_id}
	var slot_arr: Array = raw_slots as Array
	if slot_arr.size() != REQUIRED_SLOTS:
		return {
			"ok": false,
			"error": "FormationData[%s]: Expected exactly %d slots, got %d." % [f_id, REQUIRED_SLOTS, slot_arr.size()]
		}

	var gk_count: int = 0
	var seen_ids: Dictionary = {}
	var positions: Array[Vector2] = []

	for i in range(slot_arr.size()):
		if not (slot_arr[i] is Dictionary):
			return {"ok": false, "error": "FormationData[%s]: Slot %d is not a Dictionary." % [f_id, i]}
		var s: Dictionary = slot_arr[i] as Dictionary
		var slot_id: String = str(s.get("slot_id", "")).strip_edges()
		if slot_id.is_empty():
			return {"ok": false, "error": "FormationData[%s]: Slot %d missing 'slot_id'." % [f_id, i]}
		if seen_ids.has(slot_id):
			return {"ok": false, "error": "FormationData[%s]: Duplicate slot_id '%s'." % [f_id, slot_id]}
		seen_ids[slot_id] = true

		var pos_code: String = str(s.get("position", ""))
		if not PlayerData.POSITIONS.has(pos_code):
			return {"ok": false, "error": "FormationData[%s]: Slot '%s' has invalid position '%s'." % [f_id, slot_id, pos_code]}

		if not s.has("x") or not s.has("y"):
			return {"ok": false, "error": "FormationData[%s]: Slot '%s' missing normalized x/y." % [f_id, slot_id]}
		var nx: float = float(s["x"])
		var ny: float = float(s["y"])
		if nx < 0.0 or nx > 1.0 or ny < 0.0 or ny > 1.0:
			return {
				"ok": false,
				"error": "FormationData[%s]: Slot '%s' normalized coords (%.3f, %.3f) out of [0..1]." % [f_id, slot_id, nx, ny]
			}

		var pt := Vector2(nx, ny)
		for prev_pt in positions:
			if pt.distance_to(prev_pt) < MIN_SLOT_SEPARATION_NORM:
				return {
					"ok": false,
					"error": "FormationData[%s]: Slot '%s' overlaps another slot too closely." % [f_id, slot_id]
				}
		positions.append(pt)

		if bool(s.get("is_goalkeeper", false)):
			gk_count += 1

	if gk_count != 1:
		return {
			"ok": false,
			"error": "FormationData[%s]: Expected exactly 1 goalkeeper slot, found %d." % [f_id, gk_count]
		}

	return {"ok": true, "error": ""}


static func _from_dict(f_dict: Dictionary) -> FormationData:
	var f := FormationData.new()
	f.id = str(f_dict.get("id", "4-3-3"))
	f.display_name = str(f_dict.get("name", f.id))
	f.description = str(f_dict.get("description", ""))
	f.slots.clear()
	var raw_slots: Array = f_dict.get("slots", []) as Array
	for i in range(raw_slots.size()):
		var s: Dictionary = raw_slots[i] as Dictionary
		f.slots.append({
			"slot_index": i,
			"slot_id": str(s.get("slot_id", "P%d" % i)),
			"role": str(s.get("role", "CM")),
			"position": str(s.get("position", "CM")),
			"line": str(s.get("line", "MID")),
			"is_goalkeeper": bool(s.get("is_goalkeeper", false)),
			"normalized_pos": Vector2(float(s.get("x", 0.25)), float(s.get("y", 0.5)))
		})
	return f


static func _ensure_loaded() -> void:
	if not _loaded:
		reload_all()


static func get_formation(formation_id: String) -> FormationData:
	_ensure_loaded()
	if _cache.has(formation_id):
		return _cache[formation_id] as FormationData
	if _cache.has("4-3-3"):
		push_warning("FormationData: Unknown formation '%s'; falling back to '4-3-3'." % formation_id)
		return _cache["4-3-3"] as FormationData
	return null


static func get_formation_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for key in _cache.keys():
		ids.append(String(key))
	return ids


func get_slot_world_position(slot_index: int, attack_dir: int = 1) -> Vector2:
	if slot_index < 0 or slot_index >= slots.size():
		return PitchGeometry.CENTER_SPOT
	var norm_pos: Vector2 = slots[slot_index]["normalized_pos"] as Vector2
	return PitchGeometry.normalized_to_world(norm_pos, attack_dir)


func find_best_slot_for_position(player_position: String) -> int:
	# 1. Exact position match
	for i in range(slots.size()):
		if str(slots[i].get("position", "")) == player_position:
			return i
	# 2. Same tactical line fallback
	var target_line: String = _position_to_line(player_position)
	for i in range(slots.size()):
		if str(slots[i].get("line", "")) == target_line:
			return i
	# 3. Last outfield slot fallback
	return slots.size() - 1 if not slots.is_empty() else 0


static func _position_to_line(pos: String) -> String:
	match pos:
		"GK":
			return "GK"
		"CB", "LB", "RB":
			return "DEF"
		"CDM", "CM", "CAM":
			return "MID"
		_:
			return "FWD"
