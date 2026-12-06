extends SceneTree

## Headless unit & integration test suite for Beyond the Pitch.
## Run via: godot --headless --path . --script res://tests/test_runner.gd

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	print("=== BEYOND THE PITCH: AUTOMATED TEST SUITE ===")
	_test_player_data_positions_and_overall()
	_test_attribute_clamping_and_xp()
	_test_match_stats_and_rating()
	_test_save_roundtrip_and_error_handling()
	_test_match_input_abstraction()
	print("=== RESULTS: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


func _test_player_data_positions_and_overall() -> void:
	for pos in PlayerData.POSITIONS:
		var p: PlayerData = PlayerData.create_new("Test %s" % pos, 16, "Indonesia", pos, "Right")
		var ovr: int = p.calculate_overall()
		_assert_true(ovr >= 45 and ovr <= 75, "Position %s generates valid starting OVR (%d)" % [pos, ovr])

	var st: PlayerData = PlayerData.create_new("Striker", 16, "Indonesia", "ST", "Right")
	var gk: PlayerData = PlayerData.create_new("Keeper", 16, "Indonesia", "GK", "Left")
	_assert_true(st.shooting > gk.shooting, "ST starts with higher shooting than GK")
	_assert_true(gk.reflexes > st.reflexes, "GK starts with higher reflexes than ST")


func _test_attribute_clamping_and_xp() -> void:
	var p: PlayerData = PlayerData.create_new("Clamp Test", 16, "Indonesia", "CM", "Both")
	p.modify_attribute("passing", 500)
	_assert_true(p.passing == 100, "Attribute never exceeds 100")
	p.modify_attribute("passing", -500)
	_assert_true(p.passing == 1, "Attribute never drops below 1")

	var start_level: int = p.level
	var gained: Array[int] = p.add_xp(260)
	_assert_true(p.level > start_level and not gained.is_empty(), "Adding XP triggers level up")


func _test_match_stats_and_rating() -> void:
	var stats := MatchStats.new()
	stats.match_id = "unit_test_match_1"
	stats.player_team_score = 3
	stats.opponent_team_score = 1
	stats.goals = 2
	stats.assists = 1
	stats.passes = 10
	stats.successful_passes = 8
	stats.shots = 4
	stats.shots_on_target = 3
	stats.tackles = 2

	var rating: float = stats.calculate_rating("ST")
	stats.calculate_rewards(150)
	_assert_true(rating >= 8.0 and rating <= 10.0, "High-impact match yields strong rating (%.1f)" % rating)
	_assert_true(stats.is_man_of_the_match, "Rating >= 8.2 in a win awards Man of the Match")
	_assert_true(stats.xp_earned > 0 and stats.money_earned > 0, "Match rewards calculate positive XP and money")


func _test_save_roundtrip_and_error_handling() -> void:
	var save_mgr_script: Script = load("res://scripts/autoload/save_manager.gd")
	var save_mgr: Node = save_mgr_script.new()
	var test_path: String = "user://unit_test_career_save.json"

	var original: PlayerData = PlayerData.create_new("Save Hero", 17, "Indonesia", "CAM", "Left")
	original.goals = 12
	original.assists = 7
	original.money = 990
	original.passing = 82

	var save_res: Dictionary = save_mgr.call("save_career", original, test_path)
	_assert_true(bool(save_res.get("ok", false)), "SaveManager writes JSON save cleanly")

	var load_res: Dictionary = save_mgr.call("load_career", test_path)
	_assert_true(bool(load_res.get("ok", false)), "SaveManager loads JSON save cleanly")
	var loaded: PlayerData = load_res.get("player") as PlayerData
	_assert_true(loaded != null and loaded.player_name == "Save Hero" and loaded.goals == 12 and loaded.passing == 82, "Loaded PlayerData matches saved data")

	# Corrupt JSON handling
	var f: FileAccess = FileAccess.open(test_path, FileAccess.WRITE)
	if f != null:
		f.store_string("{invalid json!!!")
		f.close()
	var corrupt_res: Dictionary = save_mgr.call("load_career", test_path)
	_assert_true(not bool(corrupt_res.get("ok", true)), "SaveManager rejects invalid JSON gracefully")

	# Missing properties backward compatibility
	var partial_player: PlayerData = PlayerData.from_dict({"identity": {"player_name": "Legacy"}})
	_assert_true(partial_player.player_name == "Legacy" and partial_player.energy == 100, "PlayerData.from_dict fills defaults for missing properties")

	save_mgr.call("delete_save", test_path)
	save_mgr.free()


func _test_match_input_abstraction() -> void:
	var mi := MatchInput.new()
	mi.set_virtual_move(Vector2(2.0, 0.0))
	_assert_true(is_equal_approx(mi.get_move_vector().length(), 1.0), "MatchInput clamps virtual movement vector to length 1")
	mi.trigger_virtual_shoot()
	_assert_true(mi.consume_shoot(), "MatchInput consumes buffered shoot action")
	_assert_true(not mi.consume_shoot(), "MatchInput clears shoot buffer after consumption")
	mi.free()
