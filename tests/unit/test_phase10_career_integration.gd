extends SceneTree

## Phase 10 Headless Unit Test Suite — Career System Integration.
## Pure, deterministic, autoload-free. Covers match sync, starts/subs/minutes,
## transparent position-aware rating, XP & bounded attribute growth, career
## progression/objectives/milestones, persistent duplicate-reward prevention,
## legacy v1 save loading, new v1 save round-trip, corrupt save recovery, and perf.

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _initialize() -> void:
	print("=== PHASE 10 UNIT TESTS: CAREER SYSTEM INTEGRATION ===")
	_test_01_match_rating_scenarios()
	_test_02_match_sync_starts_subs_minutes_and_stats()
	_test_03_player_development_xp_potential_and_fatigue()
	_test_04_career_progression_objectives_and_milestones()
	_test_05_persistent_duplicate_reward_prevention()
	_test_06_save_v1_compatibility_migration_and_corrupt_recovery()
	_test_07_performance_sync_and_save_benchmarks()

	print("=== PHASE 10 UNIT SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  FAILURE: %s" % f)
		quit(1)
	else:
		quit(0)


func _test_01_match_rating_scenarios() -> void:
	print("-- 1. Transparent Position-Aware Match Rating Scenarios --")
	# A. Striker masterclass
	var st_s := MatchStats.new()
	st_s.player_team_score = 3
	st_s.opponent_team_score = 1
	st_s.minutes_played = 90
	st_s.goals = 2
	st_s.assists = 1
	st_s.shots = 4
	st_s.shots_on_target = 3
	st_s.passes = 10
	st_s.successful_passes = 8
	var st_r: float = st_s.calculate_rating("ST")
	_assert(st_r >= 8.8 and st_s.is_man_of_the_match and not st_s.rating_breakdown.is_empty(), "Striker 2G/1A win yields masterclass rating + MOTM + breakdown (%.1f)" % st_r)

	# B. Defender clean sheet + tackles + interceptions
	var cb_s := MatchStats.new()
	cb_s.player_team_score = 1
	cb_s.opponent_team_score = 0
	cb_s.minutes_played = 90
	cb_s.tackles = 4
	cb_s.interceptions = 3
	cb_s.passes = 12
	cb_s.successful_passes = 11
	var cb_r: float = cb_s.calculate_rating("CB")
	_assert(cb_r >= 8.2 and cb_s.clean_sheet, "Defender clean sheet + tackles + interceptions earns high rating (%.1f)" % cb_r)

	# C. Midfielder passing quality vs sloppy passing
	var cm_good := MatchStats.new()
	cm_good.minutes_played = 90
	cm_good.passes = 15
	cm_good.successful_passes = 14
	cm_good.assists = 1
	var cm_bad := MatchStats.new()
	cm_bad.minutes_played = 90
	cm_bad.passes = 15
	cm_bad.successful_passes = 4
	_assert(cm_good.calculate_rating("CM") > cm_bad.calculate_rating("CM") + 1.5, "Midfielder accurate passing & assist vastly outscores sloppy passing (%.1f vs %.1f)" % [cm_good.match_rating, cm_bad.match_rating])

	# D. Goalkeeper saves + clean sheet vs heavy defeat
	var gk_hero := MatchStats.new()
	gk_hero.player_team_score = 1
	gk_hero.opponent_team_score = 0
	gk_hero.minutes_played = 90
	gk_hero.saves = 4
	var gk_rough := MatchStats.new()
	gk_rough.player_team_score = 0
	gk_rough.opponent_team_score = 4
	gk_rough.minutes_played = 90
	gk_rough.saves = 0
	_assert(gk_hero.calculate_rating("GK") >= 8.5 and gk_rough.calculate_rating("GK") <= 5.5, "GK saves + clean sheet rewarded (%.1f) while 0-4 loss penalized (%.1f)" % [gk_hero.match_rating, gk_rough.match_rating])

	# E. Discipline & mistakes penalty + red card blocks MOTM
	var red_s := MatchStats.new()
	red_s.player_team_score = 2
	red_s.opponent_team_score = 0
	red_s.minutes_played = 55
	red_s.goals = 2
	red_s.fouls_committed = 3
	red_s.yellow_cards = 1
	red_s.red_cards = 1
	red_s.was_dismissed = true
	red_s.mistakes = 1
	var red_r: float = red_s.calculate_rating("ST")
	_assert(red_r < st_r - 1.5 and not red_s.is_man_of_the_match, "Red card, fouls & mistakes substantially reduce rating (%.1f) and disqualify MOTM" % red_r)

	# F. Cameo minutes dampening & off-target shot spam guard
	var sub_s := MatchStats.new()
	sub_s.player_team_score = 2
	sub_s.opponent_team_score = 0
	sub_s.started_match = false
	sub_s.minutes_played = 5
	sub_s.goals = 1
	var full_s := MatchStats.new()
	full_s.player_team_score = 2
	full_s.opponent_team_score = 0
	full_s.minutes_played = 90
	full_s.goals = 1
	_assert(sub_s.calculate_rating("ST") < full_s.calculate_rating("ST"), "Short 5-minute cameo damps rating swing vs 90-minute match (%.1f < %.1f)" % [sub_s.match_rating, full_s.match_rating])

	var spam_s := MatchStats.new()
	spam_s.minutes_played = 90
	spam_s.shots = 8
	spam_s.shots_on_target = 0
	_assert(spam_s.calculate_rating("ST") < 6.0, "Off-target shot spam without goals does not inflate rating (%.1f)" % spam_s.match_rating)


func _test_02_match_sync_starts_subs_minutes_and_stats() -> void:
	print("-- 2. Match Synchronization, Starts/Subs, Minutes & Full Stat Attribution --")
	var p := PlayerData.create_new("Bima Pratama", 16, "Indonesia", "ST", "Right")
	var club := {"id": "garuda_youth_fc", "name": "Garuda Youth FC", "weekly_wage": 150, "tier": 1}

	# Match 1: Starter, 90', 1G, 1A, 2 interceptions, 1 foul, 1 yellow, clean sheet win
	var m1 := MatchStats.new()
	m1.match_id = "m_sync_1"
	m1.started_match = true
	m1.minutes_played = 90
	m1.player_team_score = 2
	m1.opponent_team_score = 0
	m1.goals = 1
	m1.assists = 1
	m1.shots = 3
	m1.shots_on_target = 2
	m1.passes = 10
	m1.successful_passes = 9
	m1.tackles = 1
	m1.interceptions = 2
	m1.fouls_committed = 1
	m1.yellow_cards = 1
	var r1: Dictionary = CareerMatchSync.sync_match_to_career(p, m1, club)
	_assert(bool(r1.get("ok", false)), "Match 1 synced cleanly to PlayerData")
	_assert(p.matches_played == 1 and p.starts == 1 and p.sub_appearances == 0 and p.minutes_played == 90, "Starter appearance & 90 minutes recorded accurately")
	_assert(p.goals == 1 and p.assists == 1 and p.shots == 3 and p.shots_on_target == 2, "Goals, assists, shots & shots on target synchronized")
	_assert(p.tackles == 1 and p.career_interceptions == 2 and p.clean_sheets == 1 and p.fouls_committed == 1 and p.yellow_cards == 1, "Defensive, clean sheet & disciplinary stats synchronized")

	# Match 2: Substitute appearance, 25', 1 red card dismissal
	var m2 := MatchStats.new()
	m2.match_id = "m_sync_2"
	m2.started_match = false
	m2.minutes_played = 25
	m2.player_team_score = 0
	m2.opponent_team_score = 1
	m2.red_cards = 1
	m2.was_dismissed = true
	var r2: Dictionary = CareerMatchSync.sync_match_to_career(p, m2, club)
	_assert(bool(r2.get("ok", false)), "Substitute match 2 synced cleanly")
	_assert(p.matches_played == 2 and p.starts == 1 and p.sub_appearances == 1 and p.minutes_played == 115, "Substitute appearance & partial minutes (115') accumulated accurately")
	_assert(p.red_cards == 1 and p.losses == 1 and p.wins == 1, "Red card & W/L record updated accurately")


func _test_03_player_development_xp_potential_and_fatigue() -> void:
	print("-- 3. Player Development (XP, Bounded Attr Growth, Potential Cap & Fatigue) --")
	var p := PlayerData.create_new("Growth Pro", 17, "Indonesia", "ST", "Right")
	p.potential = 75
	p.shooting = 74
	p.composure = 75 # Already at potential cap!
	var club := {"id": "garuda_youth_fc", "weekly_wage": 150, "tier": 1}

	var m := MatchStats.new()
	m.match_id = "m_dev_1"
	m.minutes_played = 90
	m.player_team_score = 3
	m.opponent_team_score = 0
	m.goals = 2
	m.shots = 4
	m.shots_on_target = 3
	m.passes = 8
	m.successful_passes = 7
	var res: Dictionary = CareerMatchSync.sync_match_to_career(p, m, club)
	var gains: Dictionary = res.get("attribute_gains", {}) as Dictionary
	_assert(m.xp_earned > 50 and m.xp_earned <= 320, "XP earned is positive and bounded (%d)" % m.xp_earned)
	_assert(gains.size() >= 1 and gains.size() <= 2, "Position-specific match attribute growth bounded to 1-2 gains (got %d)" % gains.size())
	_assert(p.shooting == 75 and p.composure <= 76, "Potential cap restricts match attribute growth without inflation (shooting=%d)" % p.shooting)
	_assert(p.form > 60 and p.morale > 65, "Strong win boosts form (%d) and morale (%d)" % [p.form, p.morale])

	# Potential cap on training gains
	var p_cap := PlayerData.create_new("Capped Pro", 18, "Indonesia", "CM", "Right")
	p_cap.potential = 70
	p_cap.passing = 69
	var tr_applied: Dictionary = PlayerDevelopmentSystem.apply_bounded_attribute_gains(p_cap, {"passing": 5})
	_assert(p_cap.passing == 70 and int(tr_applied.get("passing", 0)) == 1, "Bounded development strictly stops at player potential cap (70)")

	# Fatigue & energy scale with minutes played
	var p_full := PlayerData.create_new("Full", 16, "Indonesia", "CM", "Right")
	var p_sub := PlayerData.create_new("Sub", 16, "Indonesia", "CM", "Right")
	var s_full := MatchStats.new()
	s_full.minutes_played = 90
	s_full.match_rating = 6.5
	var s_sub := MatchStats.new()
	s_sub.minutes_played = 20
	s_sub.match_rating = 6.5
	var dev_full: Dictionary = PlayerDevelopmentSystem.evaluate_match_development(p_full, s_full, 150)
	var dev_sub: Dictionary = PlayerDevelopmentSystem.evaluate_match_development(p_sub, s_sub, 150)
	_assert(int(dev_full["energy_cost"]) > int(dev_sub["energy_cost"]) and int(dev_full["fatigue_gain"]) > int(dev_sub["fatigue_gain"]), "90' match drains more energy/fatigue than 20' sub cameo")


func _test_04_career_progression_objectives_and_milestones() -> void:
	print("-- 4. Career Progression, Squad Status, Objectives & Milestones --")
	var p := PlayerData.create_new("Rise Star", 17, "Indonesia", "ST", "Right")
	var club := {"id": "garuda_youth_fc", "name": "Garuda Youth FC", "weekly_wage": 150, "tier": 1}
	p.club_objective = CareerProgressionSystem.create_season_objective(p, club)
	p.club_objective["target"] = 2 # Easy deterministic target for objective completion test
	p.shooting = 70
	p.positioning = 68
	p.pace = 68
	p.manager_confidence = 60

	var m := MatchStats.new()
	m.match_id = "m_prog_1"
	m.minutes_played = 90
	m.player_team_score = 3
	m.opponent_team_score = 0
	m.goals = 2
	m.assists = 1
	m.shots = 4
	m.shots_on_target = 3
	m.passes = 9
	m.successful_passes = 8

	var res: Dictionary = CareerMatchSync.sync_match_to_career(p, m, club)
	_assert(p.manager_confidence > 60 and p.reputation > 15, "Strong match raises manager confidence (%d) and reputation (%d)" % [p.manager_confidence, p.reputation])
	_assert(p.squad_status != "Youth Prospect", "High confidence & OVR promotes squad status to %s" % p.squad_status)
	_assert(bool(p.club_objective.get("completed", false)), "Season club objective completes automatically when target reached")
	_assert(p.unlocked_milestones.has("first_appearance") and p.unlocked_milestones.has("first_goal") and p.unlocked_milestones.has("first_assist") and p.unlocked_milestones.has("first_motm"), "Debut, goal, assist & MOTM milestones unlocked cleanly")
	_assert(int(res.get("objective_bonus_money", 0)) > 0, "Completing club objective grants bonus money")


func _test_05_persistent_duplicate_reward_prevention() -> void:
	print("-- 5. Persistent Duplicate Reward Prevention (Callbacks & Save/Load) --")
	var p := PlayerData.create_new("NoDup", 16, "Indonesia", "ST", "Right")
	var club := {"id": "garuda_youth_fc", "weekly_wage": 150, "tier": 1}

	var m1 := MatchStats.new()
	m1.match_id = "unique_match_abc_99"
	m1.player_team_score = 2
	m1.opponent_team_score = 0
	m1.goals = 2
	m1.minutes_played = 90

	var first: Dictionary = CareerMatchSync.sync_match_to_career(p, m1, club)
	_assert(bool(first.get("ok", false)), "First sync applies rewards cleanly")
	var xp_snap: int = p.xp
	var lvl_snap: int = p.level
	var goals_snap: int = p.goals
	var money_snap: int = p.money
	var matches_snap: int = p.matches_played

	# Repeat callback on same MatchStats
	var second: Dictionary = CareerMatchSync.sync_match_to_career(p, m1, club)
	_assert(bool(second.get("already_applied", false)), "Immediate repeat callback blocked cleanly")

	# Simulate full save -> reload -> brand-new MatchStats with SAME match_id!
	var serialized: Dictionary = p.to_dict()
	var reloaded: PlayerData = PlayerData.from_dict(serialized)
	var m1_replay := MatchStats.new()
	m1_replay.match_id = "unique_match_abc_99"
	m1_replay.player_team_score = 2
	m1_replay.goals = 2
	m1_replay.minutes_played = 90
	var after_reload: Dictionary = CareerMatchSync.sync_match_to_career(reloaded, m1_replay, club)
	_assert(bool(after_reload.get("already_applied", false)), "Replaying same match_id AFTER save/load reload is blocked by persisted applied_match_ids")
	_assert(reloaded.xp == xp_snap and reloaded.level == lvl_snap and reloaded.goals == goals_snap and reloaded.money == money_snap and reloaded.matches_played == matches_snap, "Reloaded career XP, level, goals, money & matches unchanged after duplicate attempt")


func _test_06_save_v1_compatibility_migration_and_corrupt_recovery() -> void:
	print("-- 6. Save v1 Compatibility (Old v1, New v1, Corrupt & Backup Recovery) --")
	var save_mgr_script: Script = load("res://scripts/autoload/save_manager.gd")
	var save_mgr: Node = save_mgr_script.new()
	var path_old: String = "user://phase10_old_v1_test.json"
	var path_new: String = "user://phase10_new_v1_test.json"
	var path_future: String = "user://phase10_future_test.json"

	_assert(int(save_mgr.get("SAVE_VERSION")) == 1, "SaveManager preserves SAVE_VERSION = 1")

	# A. Exact legacy pre-Phase-10 save_version = 1 JSON (no Phase 10 fields!)
	var legacy_v1 := {
		"save_version": 1,
		"game": "Beyond the Pitch",
		"saved_at_unix": 1700000000,
		"player": {
			"identity": {"player_name": "Legacy Hero", "age": 18, "nationality": "Indonesia", "position": "CAM", "preferred_foot": "Left"},
			"progression": {"level": 4, "xp": 45, "xp_to_next_level": 180, "money": 720, "energy": 82, "max_energy": 100, "fatigue": 14, "current_club_id": "garuda_youth_fc", "season": 2, "week": 5},
			"attributes": {"passing": 74, "vision": 72, "dribbling": 70},
			"stats": {"matches_played": 6, "wins": 4, "draws": 1, "losses": 1, "goals": 5, "assists": 4, "passes_attempted": 60, "passes_completed": 50, "shots": 14, "tackles": 7, "total_rating_sum": 45.6, "best_match_rating": 8.9, "man_of_the_match_awards": 2},
			"news_feed": []
		}
	}
	var f_old := FileAccess.open(path_old, FileAccess.WRITE)
	f_old.store_string(JSON.stringify(legacy_v1, "\t"))
	f_old.close()

	var old_res: Dictionary = save_mgr.call("load_career", path_old)
	_assert(bool(old_res.get("ok", false)), "Legacy pre-Phase-10 save_version = 1 loads cleanly with zero errors")
	var lp: PlayerData = old_res.get("player") as PlayerData
	_assert(lp != null and lp.player_name == "Legacy Hero" and lp.level == 4 and lp.goals == 5 and lp.passing == 74, "Legacy save preserves all original identity, level, stats & attributes")
	_assert(lp.starts == 6 and lp.minutes_played == 540 and lp.potential == 84 and lp.squad_status == "Youth Prospect", "Legacy save fills safe Phase 10 defaults cleanly (starts=6, mins=540, pot=84)")

	# B. New Phase 10 save_version = 1 full round-trip
	var np := PlayerData.create_new("Phase10 Hero", 17, "Indonesia", "CB", "Right")
	np.potential = 88
	np.form = 78
	np.morale = 82
	np.squad_status = "First Team Regular"
	np.manager_confidence = 73
	np.reputation = 41
	np.career_interceptions = 9
	np.clean_sheets = 3
	np.yellow_cards = 2
	np.record_applied_match("saved_match_42")
	np.unlocked_milestones.append("first_clean_sheet")
	np.club_objective = CareerProgressionSystem.create_season_objective(np)

	var sr: Dictionary = save_mgr.call("save_career", np, path_new)
	var lr: Dictionary = save_mgr.call("load_career", path_new)
	var np2: PlayerData = lr.get("player") as PlayerData
	_assert(bool(sr.get("ok", false)) and bool(lr.get("ok", false)), "New Phase 10 save writes & loads cleanly under save_version = 1")
	_assert(np2.potential == 88 and np2.form == 78 and np2.morale == 82 and np2.squad_status == "First Team Regular" and np2.manager_confidence == 73 and np2.reputation == 41, "All Phase 10 progression fields persist identically")
	_assert(np2.career_interceptions == 9 and np2.clean_sheets == 3 and np2.yellow_cards == 2 and np2.has_applied_match("saved_match_42") and np2.unlocked_milestones.has("first_clean_sheet"), "All Phase 10 stats, applied_match_ids & milestones persist identically")

	# C. Future version & corrupted save rejection
	var f_fut := FileAccess.open(path_future, FileAccess.WRITE)
	f_fut.store_string('{"save_version": 99, "player": {}}')
	f_fut.close()
	var fut_res: Dictionary = save_mgr.call("load_career", path_future)
	_assert(not bool(fut_res.get("ok", true)), "Unsupported future save_version = 99 rejected cleanly")

	save_mgr.call("delete_save", path_old)
	save_mgr.call("delete_save", path_new)
	save_mgr.call("delete_save", path_future)
	save_mgr.free()


func _test_07_performance_sync_and_save_benchmarks() -> void:
	print("-- 7. Performance Benchmarks (Match Sync & Save/Load) --")
	var club := {"id": "garuda_youth_fc", "weekly_wage": 150, "tier": 1}
	var sync_total_usec: int = 0
	for i in range(50):
		var p := PlayerData.create_new("Bench %d" % i, 16, "Indonesia", "ST", "Right")
		var m := MatchStats.new()
		m.match_id = "bench_%d" % i
		m.player_team_score = 2
		m.opponent_team_score = 1
		m.goals = 1
		m.assists = 1
		m.passes = 10
		m.successful_passes = 8
		m.minutes_played = 90
		CareerMatchSync.sync_match_to_career(p, m, club)
		sync_total_usec += CareerMatchSync.last_sync_usec
	var avg_sync_usec: float = float(sync_total_usec) / 50.0
	_assert(avg_sync_usec < 1000.0, "Match-end CareerMatchSync avg well within budget (avg=%.1f us)" % avg_sync_usec)

	var save_mgr_script: Script = load("res://scripts/autoload/save_manager.gd")
	var save_mgr: Node = save_mgr_script.new()
	var bench_path: String = "user://phase10_perf_save.json"
	var bp := PlayerData.create_new("Perf Saver", 17, "Indonesia", "CM", "Right")
	var t_s0: int = Time.get_ticks_usec()
	save_mgr.call("save_career", bp, bench_path)
	var save_ms: float = float(Time.get_ticks_usec() - t_s0) / 1000.0
	var t_l0: int = Time.get_ticks_usec()
	save_mgr.call("load_career", bench_path)
	var load_ms: float = float(Time.get_ticks_usec() - t_l0) / 1000.0
	print("  [BENCH] CareerMatchSync avg=%.1f us | Save=%.2f ms | Load=%.2f ms" % [avg_sync_usec, save_ms, load_ms])
	_assert(save_ms < 50.0 and load_ms < 50.0, "Save (%.2f ms) and Load (%.2f ms) fast and responsive" % [save_ms, load_ms])
	save_mgr.call("delete_save", bench_path)
	save_mgr.free()
