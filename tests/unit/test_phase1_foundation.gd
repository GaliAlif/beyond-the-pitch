extends SceneTree

## Phase 1 Unit Test Suite: PitchGeometry, FormationData, and TeamRoster.
## Run via: godot --headless --path . --script res://tests/unit/test_phase1_foundation.gd

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	print("=== PHASE 1 UNIT TESTS: 11v11 MATCH FOUNDATION ===")
	_test_pitch_geometry()
	_test_formations()
	_test_roster()
	print("=== PHASE 1 UNIT RESULTS: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


func _test_pitch_geometry() -> void:
	_check(is_equal_approx(PitchGeometry.PITCH_WIDTH, 2200.0), "PitchGeometry width is 2200.0")
	_check(is_equal_approx(PitchGeometry.PITCH_HEIGHT, 1360.0), "PitchGeometry height is 1360.0")
	var ar: float = PitchGeometry.get_aspect_ratio()
	_check(absf(ar - 1.618) < 0.01, "PitchGeometry aspect ratio is ~1.618 (%.4f)" % ar)
	_check(PitchGeometry.WORLD_RECT.encloses(PitchGeometry.PITCH_RECT), "WORLD_RECT encloses PITCH_RECT")
	_check(PitchGeometry.PITCH_RECT.encloses(PitchGeometry.LEFT_PENALTY_RECT), "PITCH_RECT encloses LEFT_PENALTY_RECT")
	_check(PitchGeometry.PITCH_RECT.encloses(PitchGeometry.RIGHT_PENALTY_RECT), "PITCH_RECT encloses RIGHT_PENALTY_RECT")
	_check(PitchGeometry.LEFT_PENALTY_RECT.encloses(PitchGeometry.LEFT_GOAL_AREA_RECT), "LEFT_PENALTY_RECT encloses LEFT_GOAL_AREA_RECT")
	_check(PitchGeometry.RIGHT_PENALTY_RECT.encloses(PitchGeometry.RIGHT_GOAL_AREA_RECT), "RIGHT_PENALTY_RECT encloses RIGHT_GOAL_AREA_RECT")
	_check(PitchGeometry.is_in_goal_mouth_y(PitchGeometry.CENTER_SPOT.y), "Center Y lies inside goal mouth")
	_check(not PitchGeometry.is_in_goal_mouth_y(PitchGeometry.PITCH_RECT.position.y), "Top touchline lies outside goal mouth")
	_check(PitchGeometry.get_corners().size() == 4, "PitchGeometry exposes 4 corners")

	# Normalized -> World mapping for attack right (+1) and attack left (-1)
	var home_center: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.5, 0.5), 1)
	var away_center: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.5, 0.5), -1)
	_check(home_center.distance_to(PitchGeometry.CENTER_SPOT) < 0.01, "Normalized (0.5, 0.5) maps to CENTER_SPOT for +1")
	_check(away_center.distance_to(PitchGeometry.CENTER_SPOT) < 0.01, "Normalized (0.5, 0.5) maps to CENTER_SPOT for -1")

	var home_gk: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.05, 0.5), 1)
	var away_gk: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.05, 0.5), -1)
	_check(home_gk.x < PitchGeometry.CENTER_SPOT.x and away_gk.x > PitchGeometry.CENTER_SPOT.x, "Attacking directions mirror X cleanly")
	_check(PitchGeometry.world_to_normalized(home_gk).distance_to(Vector2(0.05, 0.5)) < 0.001, "world_to_normalized round-trips cleanly")


func _test_formations() -> void:
	var load_res: Dictionary = FormationData.reload_all()
	_check(bool(load_res.get("ok", false)), "FormationData loads data/formations.json cleanly")

	var expected_ids: Array[String] = ["4-3-3", "4-4-2", "4-2-3-1"]
	for fid in expected_ids:
		var form: FormationData = FormationData.get_formation(fid)
		_check(form != null and form.id == fid, "Formation '%s' loaded" % fid)
		_check(form.slots.size() == 11, "Formation '%s' has exactly 11 slots" % fid)
		var gk_count: int = 0
		var all_valid_pos: bool = true
		for i in range(form.slots.size()):
			var s: Dictionary = form.slots[i]
			if bool(s.get("is_goalkeeper", false)):
				gk_count += 1
			var wpos: Vector2 = form.get_slot_world_position(i, 1)
			if not PitchGeometry.is_within_pitch(wpos):
				all_valid_pos = false
		_check(gk_count == 1, "Formation '%s' has exactly 1 goalkeeper slot" % fid)
		_check(all_valid_pos, "Formation '%s' maps all 11 slots inside PITCH_RECT" % fid)

	# Validation failure checks
	var bad_count: Dictionary = FormationData.validate_formation_dict({"id": "bad", "name": "Bad", "slots": []})
	_check(not bool(bad_count.get("ok", true)) and not str(bad_count.get("error", "")).is_empty(), "FormationData rejects non-11 slot formations with error message")

	var bad_gk_slots: Array = []
	for i in range(11):
		bad_gk_slots.append({"slot_id": "S%d" % i, "position": "CM", "is_goalkeeper": false, "x": 0.08 + float(i % 4) * 0.1, "y": 0.15 + float(i / 4) * 0.3})
	var bad_gk: Dictionary = FormationData.validate_formation_dict({"id": "nogk", "name": "No GK", "slots": bad_gk_slots})
	_check(not bool(bad_gk.get("ok", true)), "FormationData rejects formation with 0 goalkeepers")


func _test_roster() -> void:
	var pro: PlayerData = PlayerData.create_new("Bima Pro", 16, "Indonesia", "ST", "Right")
	var home_club: Dictionary = {"id": "gyf", "name": "Garuda Youth FC", "short_name": "GYF", "rating": 60}
	var away_club: Dictionary = {"id": "pbu", "name": "Persibaya United", "short_name": "PBU", "rating": 62}

	for fid in ["4-3-3", "4-4-2", "4-2-3-1"]:
		var home: TeamRoster = TeamRoster.build_for_club(0, home_club, fid, 1, pro, 5)
		var away: TeamRoster = TeamRoster.build_for_club(1, away_club, fid, -1, null, 5)

		_check(bool(home.validate().get("ok", false)), "Home TeamRoster (%s) passes validation" % fid)
		_check(bool(away.validate().get("ok", false)), "Away TeamRoster (%s) passes validation" % fid)
		_check(home.starters.size() == 11 and away.starters.size() == 11, "Teams (%s) have 11 starters each (22 active)" % fid)
		_check(home.substitutes.size() == 5 and away.substitutes.size() == 5, "Teams (%s) have 5 configured substitutes" % fid)

		# Global unique player_id check across both teams
		var all_ids: Dictionary = {}
		var dup_found: bool = false
		for r in [home, away]:
			for e in r.starters:
				if all_ids.has(e.player_id):
					dup_found = true
				all_ids[e.player_id] = true
			for s in r.substitutes:
				if all_ids.has(s.player_id):
					dup_found = true
				all_ids[s.player_id] = true
		_check(not dup_found and all_ids.size() == 32, "All 32 starter+sub IDs across both teams (%s) are globally unique" % fid)

		var pro_entry: TeamRoster.RosterEntry = home.get_career_pro_entry()
		_check(pro_entry != null and pro_entry.player_data == pro, "Career pro (%s) references original PlayerData instance" % fid)

	# Substitution architecture test
	var test_roster: TeamRoster = TeamRoster.build_for_club(0, home_club, "4-3-3", 1, pro, 5)
	var out_outfielder: TeamRoster.RosterEntry = test_roster.starters[1]
	var in_outfielder: TeamRoster.RosterEntry = test_roster.substitutes[1]
	var in_gk: TeamRoster.RosterEntry = test_roster.substitutes[0]
	var bad_sub: Dictionary = test_roster.substitute_player(out_outfielder.player_id, in_gk.player_id)
	_check(not bool(bad_sub.get("ok", true)), "TeamRoster rejects GK-for-outfielder substitution")
	var ok_sub: Dictionary = test_roster.substitute_player(out_outfielder.player_id, in_outfielder.player_id)
	_check(bool(ok_sub.get("ok", false)) and bool(test_roster.validate().get("ok", false)), "TeamRoster performs outfield substitution cleanly while keeping 11 valid starters")
