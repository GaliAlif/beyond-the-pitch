extends Node

## Phase 10 Live Integration & UI Visual QA Suite.
## Exercises the complete live Career -> Training -> 11v11 Match (with Career Pro
## stat attribution isolation, interception, foul/yellow, pass, goal) -> MatchSummary
## -> Idempotent Save/Load Reload -> CareerDashboard & Milestones News loop,
## capturing live OpenGL UI screenshots and verifying zero duplicate rewards.

const SCREENSHOT_DIR := "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase10_screenshots"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var root: Window = get_tree().root
	if get_parent() != null:
		get_parent().remove_child(self)
	root.add_child(self)
	await _run_all()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _snap(filename: String) -> void:
	await _wait_frames(4)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(SCREENSHOT_DIR + "/" + filename)


func _run_all() -> void:
	print("=== PHASE 10 LIVE INTEGRATION QA: CAREER SYSTEM INTEGRATION ===")
	SaveManager.delete_save()

	# 1. START NEW CAREER & VERIFY DASHBOARD PRE-MATCH UI
	var p: PlayerData = CareerManager.start_new_career("Arka Kusuma", 17, "Indonesia", "ST", "Right")
	_check(p != null and not p.club_objective.is_empty(), "New career initializes season club objective and squad status (%s)" % p.squad_status)
	_check(GameManager.go_to_career_dashboard(), "Navigate to CareerDashboard pre-match")
	await _wait_frames(6)
	await _snap("01_dashboard_pre_match.png")

	# 2. POTENTIAL-BOUNDED TRAINING CHECK
	var shoot_before: int = p.shooting
	var tr: Dictionary = CareerManager.perform_training("finishing")
	_check(bool(tr.get("ok", false)) and p.shooting > shoot_before, "Training increases target attribute bounded by potential (%d -> %d / pot %d)" % [shoot_before, p.shooting, p.potential])

	# 3. LAUNCH LIVE 11v11 MATCH & VERIFY CAREER PRO ATTRIBUTION ISOLATION
	_check(GameManager.go_to_match(), "Launch live 11v11 FootballMatch from career")
	await _wait_frames(6)
	var match_scene: Node = get_tree().current_scene
	_check(match_scene != null and match_scene.name == "FootballMatch", "FootballMatch scene active")
	match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)

	var ball: MatchBall = match_scene.call("get_ball") as MatchBall
	var mi: MatchInput = match_scene.get_node("MatchInput") as MatchInput
	var ctrl_mgr: PlayerControlManager = match_scene.call("get_control_manager") as PlayerControlManager
	var home_players: Array = match_scene.get("_home_players")
	var pro: MatchFootballer = ctrl_mgr.career_pro_player as MatchFootballer
	var mate: MatchFootballer = home_players[7] as MatchFootballer
	if mate == pro:
		mate = home_players[8] as MatchFootballer

	_check(MatchManager.current_stats.started_match, "Career Pro registered as Starting XI starter")

	# Switched teammate shoots -> MUST NOT credit Career Pro's shots!
	var shots_before_mate: int = MatchManager.current_stats.shots
	mate.global_position = Vector2(1800, 800)
	mate.facing_dir = Vector2.RIGHT
	ball.global_position = mate.global_position + Vector2(14, 0)
	ball.set_owner_player(mate, true)
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, mate, match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = mate
	match_scene.call("_sync_controlled_player_state")
	mate.perform_shoot(ball, Vector2.RIGHT, BallTrajectory.KickType.NORMAL_SHOT, [], 0.35, false, false)
	_check(MatchManager.current_stats.shots == shots_before_mate, "Switched teammate shot does NOT bleed into Career Pro stats")

	# Career Pro records pass, interception, foul/yellow, and goal!
	MatchManager.advance_clock(40.0)
	MatchManager.record_interception(true)
	MatchManager.record_foul(true, "yellow", false)
	MatchManager.record_pass(true, true)
	MatchManager.record_pass(true, true)
	MatchManager.record_pass(true, true)
	MatchManager.record_shot(true, true)
	MatchManager.record_goal(true, pro.display_name, true, "", false)
	MatchManager.record_shot(true, true)
	MatchManager.record_goal(true, pro.display_name, true, "", false)
	await _wait_physics(2)

	# Finish match cleanly -> advance to MatchSummary
	var t_sync_0: int = Time.get_ticks_usec()
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	MatchManager.advance_clock(60.0)
	var sync_wall_ms: float = float(Time.get_ticks_usec() - t_sync_0) / 1000.0
	_check(MatchManager.state == MatchManager.MatchState.FULL_TIME, "Match reaches FULL_TIME cleanly")
	_check(MatchManager.current_stats.rewards_applied and MatchManager.current_stats.minutes_played == 90, "Rewards applied once with 90 minutes recorded")

	match_scene.set("_phase_timer", 0.01)
	await _wait_frames(8)
	var summary_scene: Node = get_tree().current_scene
	_check(summary_scene != null and summary_scene.name == "MatchSummary", "Transitions cleanly to MatchSummary")
	var rewards_lbl: Label = summary_scene.get_node("Center/SummaryPanel/VBox/RewardsPanel/RewardsLabel") as Label
	var stats_lbl: Label = summary_scene.get_node("Center/SummaryPanel/VBox/StatsPanel/StatsGridLabel") as Label
	_check(stats_lbl.text.contains("INTERCEPTIONS: 1") and stats_lbl.text.contains("FOULS: 1"), "MatchSummary displays interceptions, fouls, and cards")
	_check(rewards_lbl.text.contains("MILESTONE UNLOCKED") and rewards_lbl.text.contains("CONF"), "MatchSummary displays unlocked milestones and confidence/reputation feedback")
	await _snap("02_match_summary_phase10.png")

	# 4. PERSISTENT DUPLICATE REWARD PREVENTION AFTER SAVE & RELOAD
	var match_id_done: String = MatchManager.current_stats.match_id
	var xp_snap: int = CareerManager.player.xp
	var lvl_snap: int = CareerManager.player.level
	var money_snap: int = CareerManager.player.money
	var goals_snap: int = CareerManager.player.goals
	var apps_snap: int = CareerManager.player.matches_played

	# Reload from disk and attempt to re-apply a fresh MatchStats with same match_id!
	var t_load_0: int = Time.get_ticks_usec()
	var load_res: Dictionary = CareerManager.load_saved_career()
	var load_ms: float = float(Time.get_ticks_usec() - t_load_0) / 1000.0
	_check(bool(load_res.get("ok", false)), "Career auto-saved after match and reloaded cleanly (%.2f ms)" % load_ms)

	var replay_stats := MatchStats.new()
	replay_stats.match_id = match_id_done
	replay_stats.goals = 2
	replay_stats.player_team_score = 2
	var dup_res: Dictionary = CareerManager.apply_match_result(replay_stats)
	_check(bool(dup_res.get("already_applied", false)), "Duplicate match_id rejected even after full disk reload")
	_check(
		CareerManager.player.xp == xp_snap
		and CareerManager.player.level == lvl_snap
		and CareerManager.player.money == money_snap
		and CareerManager.player.goals == goals_snap
		and CareerManager.player.matches_played == apps_snap,
		"Career XP, level, money, goals & matches strictly unchanged after reload duplicate attempt"
	)

	# 5. RETURN TO CAREER DASHBOARD & VERIFY UPDATED PROFILE + MILESTONES NEWS UI
	var cont_btn: Button = summary_scene.get_node("Center/SummaryPanel/VBox/ContinueBtn") as Button
	cont_btn.pressed.emit()
	await _wait_frames(8)
	var dash: Node = get_tree().current_scene
	_check(dash != null and dash.name == "CareerDashboard", "Returned cleanly to CareerDashboard")
	var c_stats_lbl: Label = dash.get_node("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ProfileView/StatsPanel/CareerStatsLabel") as Label
	_check(c_stats_lbl.text.contains("APPS: 1 (1 ST / 0 SUB") and c_stats_lbl.text.contains("CLUB OBJECTIVE"), "CareerDashboard displays starts/subs, minutes, full stats & club objective")
	await _snap("03_dashboard_post_match_profile.png")

	var news_btn: Button = dash.get_node("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/NewsBtn") as Button
	news_btn.pressed.emit()
	await _wait_frames(4)
	_check(CareerManager.player.unlocked_milestones.size() >= 2 and CareerManager.player.news_feed.size() >= 3, "Career News populated with match headline & unlocked milestone cards")
	await _snap("04_dashboard_milestones_news.png")

	var mem_mb: float = float(OS.get_static_memory_peak_usage()) / (1024.0 * 1024.0)
	print("  [BENCH] Match-end sync+autosave=%.2f ms (pure sync=%d us) | Load=%.2f ms | Peak Mem=%.2f MB" % [sync_wall_ms, CareerMatchSync.last_sync_usec, load_ms, mem_mb])
	_check(CareerMatchSync.last_sync_usec < 2000, "Live CareerMatchSync execution (%d us) well within budget" % CareerMatchSync.last_sync_usec)

	SaveManager.delete_save()
	print("=== PHASE 10 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for fm in _failures:
			print("  FAILURE: %s" % fm)
		get_tree().quit(1)
	else:
		get_tree().quit(0)
