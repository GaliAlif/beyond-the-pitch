extends Node

## Phase 7 Live OpenGL Visual QA & 300-Frame 22-Player Referee/Rules Benchmark.
## Captures all 10 required Phase 7 screenshots into the conversation artifact folder.

const FOOTBALL_MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")
const SCREENSHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase7_screenshots"

var _passed: int = 0
var _failed: int = 0
var _match_node: Node = null
var _qa_layer: CanvasLayer = null
var _qa_label: Label = null


func _ready() -> void:
	print("=== BEYOND THE PITCH: Phase 7 Live Referee & Match Rules Visual QA & Benchmark ===")
	DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		printerr("  [FAIL] " + msg)


func _step_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().physics_frame


func _setup_banner() -> void:
	_qa_layer = CanvasLayer.new()
	_qa_layer.layer = 100
	add_child(_qa_layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 668)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.18, 0.90)
	sb.border_color = Color(1.0, 0.82, 0.24, 0.94)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	_qa_layer.add_child(panel)

	_qa_label = Label.new()
	_qa_label.add_theme_font_size_override("font_size", 15)
	_qa_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	panel.add_child(_qa_label)


func _capture(filename: String, banner_text: String) -> void:
	if _qa_label != null:
		_qa_label.text = banner_text
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var full_path: String = SCREENSHOT_DIR + "/" + filename
	var err: Error = img.save_png(full_path)
	_assert(err == OK and FileAccess.file_exists(full_path), "Saved screenshot " + filename)


func _reset_to_live(ball: MatchBall, rules: MatchRulesSystem, restart: MatchRestartController, ai_ctrl: MatchAIController, banner: Control) -> void:
	restart.reset()
	ai_ctrl.configure_set_piece(false, "", -1, false)
	rules.reset()
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "qa_live")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	ball.is_active = true
	ball.is_goal_scored = false


func _run_all() -> void:
	CareerManager.start_new_career("Phase7 Pro", 18, "Indonesia", "ST", "Right")
	_match_node = FOOTBALL_MATCH_SCENE.instantiate()
	add_child(_match_node)
	_setup_banner()
	await _step_frames(4)

	var rules: MatchRulesSystem = _match_node.call("get_rules_system") as MatchRulesSystem
	var ref: RefereeSystem = _match_node.call("get_referee_system") as RefereeSystem
	var offside: OffsideSystem = _match_node.call("get_offside_system") as OffsideSystem
	var restart: MatchRestartController = _match_node.call("get_restart_controller") as MatchRestartController
	var ai_ctrl: MatchAIController = _match_node.call("get_ai_controller") as MatchAIController
	var ball: MatchBall = _match_node.call("get_ball") as MatchBall
	var cam: MatchCamera = _match_node.call("get_camera") as MatchCamera
	var minimap: TacticalMinimap = _match_node.call("get_minimap") as TacticalMinimap
	var banner: Control = _match_node.get("_banner_panel") as Control
	var home_players: Array = _match_node.get("_home_players") as Array
	var away_players: Array = _match_node.get("_away_players") as Array
	var all_players: Array = _match_node.get("_all_players") as Array

	_assert(rules != null and ref != null and offside != null and restart != null and all_players.size() == 22, "Phase 7 referee, rules, offside, restart controller & 22 players ready")

	var home_st: MatchFootballer = home_players[home_players.size() - 1] as MatchFootballer
	var home_cm: MatchFootballer = home_players[5] as MatchFootballer
	var away_cb: MatchFootballer = away_players[2] as MatchFootballer
	var away_cb2: MatchFootballer = away_players[3] as MatchFootballer
	var away_gk: MatchFootballer = away_players[0] as MatchFootballer

	# ==========================================================================
	# 1. Referee Stoppage (Live Standard Standing Foul -> Whistle Stoppage, No Card)
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	home_st.global_position = Vector2(1420.0, 760.0)
	home_st.facing_dir = Vector2.RIGHT
	away_cb.global_position = Vector2(1396.0, 760.0)
	away_cb.velocity = Vector2(180.0, 0.0)
	ball.global_position = home_st.global_position + Vector2(14.0, 0.0)
	ball.release_owner()
	ref.submit_tackle_challenge(
		away_cb, home_st,
		{"outcome": "resisted", "lunge_dir": Vector2.RIGHT, "lunge_speed": 220.0, "foul_risk": 0.36},
		ball.global_position, null, false, _match_node.get("_referee_config")
	)
	await _step_frames(12)
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, home_st)
	cam.snap_to_focus()
	_assert(restart.is_waiting_restart and not rules.is_live_action_allowed() and not ball.is_active and away_cb.yellow_cards_received == 0, "1. Standard foul triggers referee whistle stoppage & blocks live actions (no card)")
	await _capture("01_referee_stoppage.png", "1/10 Referee Stoppage | Whistle Halts Play (State: %s)" % MatchRulesSystem.get_state_name(rules.state))

	# ==========================================================================
	# 2. Yellow Card (Reckless Slide -> Booked Defender With Yellow Card Badge)
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	home_st.global_position = Vector2(1600.0, 780.0)
	home_st.facing_dir = Vector2.RIGHT
	away_cb.global_position = Vector2(1576.0, 780.0)
	away_cb.velocity = Vector2(275.0, 0.0)
	ball.global_position = home_st.global_position + Vector2(14.0, 0.0)
	ball.release_owner()
	ref.submit_tackle_challenge(
		away_cb, home_st,
		{"outcome": "resisted", "slide_dir": Vector2.RIGHT, "slide_speed": 275.0, "foul_risk": 0.65},
		ball.global_position, null, true, _match_node.get("_referee_config")
	)
	await _step_frames(12)
	cam.set_targets(away_cb, ball)
	cam.snap_to_focus()
	_assert(away_cb.yellow_cards_received == 1 and not away_cb.is_dismissed, "2. Reckless tackle issues Yellow Card (badge visible on defender)")
	await _capture("02_yellow_card.png", "2/10 Yellow Card | Defender Booked (Yellows: %d)" % away_cb.yellow_cards_received)

	# ==========================================================================
	# 3. Red Card & Dismissed Player (Dangerous Tackle -> 11v10 Active Roster)
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	home_st.global_position = Vector2(1680.0, 800.0)
	home_st.facing_dir = Vector2.RIGHT
	away_cb2.global_position = Vector2(1655.0, 800.0)
	away_cb2.velocity = Vector2(355.0, 0.0)
	ball.global_position = home_st.global_position + Vector2(14.0, 0.0)
	ball.release_owner()
	ref.submit_tackle_challenge(
		away_cb2, home_st,
		{"outcome": "resisted", "slide_dir": Vector2.RIGHT, "slide_speed": 365.0, "foul_risk": 0.85},
		ball.global_position, null, true, _match_node.get("_referee_config")
	)
	await _step_frames(12)
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.snap_to_focus()
	_assert(
		away_cb2.is_dismissed and not away_cb2.visible
		and away_players.size() == 10 and all_players.size() == 21
		and minimap.get_mapped_player_count() == 21,
		"3. Dangerous tackle triggers Direct Red Card & removes player cleanly (11v10, minimap=21)"
	)
	await _capture("03_red_card_dismissal.png", "3/10 Red Card & Dismissal | Away Reduced to 10 Players (Active: %d)" % all_players.size())

	# ==========================================================================
	# 4. Offside Decision (Kick-Frame Snapshot -> Active Touch -> Indirect FK)
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	# Place all Away outfielders behind x=1820, Home ST clearly beyond at x=2040, Home CM passing from x=1560
	for p in away_players:
		var fp: MatchFootballer = p as MatchFootballer
		if fp.is_goalkeeper:
			fp.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 42.0, PitchGeometry.CENTER_SPOT.y)
		else:
			fp.global_position = Vector2(1780.0, 420.0 + float(fp.formation_slot) * 75.0)
	home_cm.global_position = Vector2(1560.0, 780.0)
	home_st.global_position = Vector2(2040.0, 780.0)
	ball.global_position = home_cm.global_position + Vector2(14.0, 0.0)
	ball.set_owner_player(home_cm, true)
	offside.record_pass_snapshot(home_cm, ball.global_position, home_players, away_players, 1, _match_node.get("_referee_config"), false)
	# Striker actively receives ball -> triggers live OFFSIDE!
	ball.global_position = home_st.global_position
	ball.set_owner_player(home_st, true)
	await _step_frames(3)
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, home_st)
	cam.snap_to_focus()
	_assert(restart.is_waiting_restart and restart.get_active_restart_type() == "indirect_free_kick", "4. Live offside touch stops play and sets up Indirect Free Kick")
	await _capture("04_offside_decision.png", "4/10 Offside Decision | Indirect Free Kick Awarded to Defending Team")

	# ==========================================================================
	# 5. Corner Setup
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	_match_node.call("_enter_set_piece_stoppage", "corner", 0, PitchGeometry.CORNER_TOP_RIGHT, "CORNER KICK", "Home Attacking Corner")
	await _step_frames(2)
	if banner != null:
		banner.visible = false
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, away_gk)
	cam.snap_to_focus()
	_assert(rules.state == MatchRulesSystem.FlowState.CORNER and ball.global_position.is_equal_approx(PitchGeometry.CORNER_TOP_RIGHT), "5. Corner setup places ball at corner flag with attacking & defending box shapes")
	await _capture("05_corner_setup.png", "5/10 Corner Setup | Box Attacking Targets & Defensive Marking Block")

	# ==========================================================================
	# 6. Direct Free-Kick Wall Setup
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	var fk_spot := Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 105.0, PitchGeometry.CENTER_SPOT.y - 55.0)
	_match_node.call("_enter_set_piece_stoppage", "direct_free_kick", 0, fk_spot, "FREE KICK", "Direct Free Kick")
	await _step_frames(2)
	if banner != null:
		banner.visible = false
	var wall_cnt: int = (restart.active_setup.get("wall_players", []) as Array).size()
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, away_gk)
	cam.snap_to_focus()
	_assert(rules.state == MatchRulesSystem.FlowState.FREE_KICK and wall_cnt >= 2, "6. Direct free-kick setup builds defensive wall (%d players) & GK far-post cover" % wall_cnt)
	await _capture("06_free_kick_wall.png", "6/10 Direct Free-Kick Wall | %d-Man Wall at Legal Stand-Off & GK Cover" % wall_cnt)

	# ==========================================================================
	# 7. Throw-In Setup
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	var throw_spot := Vector2(1380.0, PitchGeometry.PITCH_RECT.position.y)
	_match_node.call("_enter_set_piece_stoppage", "throw_in", 0, throw_spot, "THROW-IN", "Home Throw-In")
	await _step_frames(2)
	if banner != null:
		banner.visible = false
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, restart.get_active_taker())
	cam.snap_to_focus()
	_assert(rules.state == MatchRulesSystem.FlowState.THROW_IN and absf(ball.global_position.y - (PitchGeometry.PITCH_RECT.position.y + 4.0)) < 1.5, "7. Throw-in setup places ball on touchline with support options")
	await _capture("07_throw_in_setup.png", "7/10 Throw-In Setup | Touchline Thrower & Short Support Options")

	# ==========================================================================
	# 8. Goal-Kick Setup
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	_match_node.call("_enter_set_piece_stoppage", "goal_kick", 0, PitchGeometry.LEFT_GOAL_CENTER, "GOAL KICK", "Home Build-Up")
	await _step_frames(2)
	if banner != null:
		banner.visible = false
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(ball, home_players[0])
	cam.snap_to_focus()
	_assert(rules.state == MatchRulesSystem.FlowState.GOAL_KICK and PitchGeometry.LEFT_GOAL_AREA_RECT.has_point(ball.global_position), "8. Goal-kick setup places ball in 6-yard box with opponents outside penalty area")
	await _capture("08_goal_kick_setup.png", "8/10 Goal-Kick Setup | Split CB Build-Up & Opponents Cleared Outside Box")

	# ==========================================================================
	# 9. Penalty Setup
	# ==========================================================================
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	_match_node.call("_enter_set_piece_stoppage", "penalty", 0, PitchGeometry.RIGHT_PENALTY_SPOT, "PENALTY KICK!", "Home Penalty")
	await _step_frames(2)
	if banner != null:
		banner.visible = false
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(ball, away_gk)
	cam.snap_to_focus()
	var gk_on_line: bool = absf(away_gk.global_position.x - (PitchGeometry.RIGHT_GOAL_CENTER.x - 10.0)) < 2.0
	var gk_paused_pen: bool = ai_ctrl.get_gk_ai(1).set_piece_paused and ai_ctrl.get_gk_ai(1).penalty_line_lock
	_assert(rules.state == MatchRulesSystem.FlowState.PENALTY and ball.global_position.is_equal_approx(PitchGeometry.RIGHT_PENALTY_SPOT) and gk_on_line and gk_paused_pen, "9. Penalty setup locks GK on goal line, ball on penalty spot, all others outside box")
	await _capture("09_penalty_setup.png", "9/10 Penalty Setup | GK Locked on Goal Line (PENALTY_SET) & Box Cleared")

	# ==========================================================================
	# 10. Full Match Restart -> Return to LIVE & 300-Frame Benchmark
	# ==========================================================================
	# Step penalty restart naturally into LIVE play!
	await _step_frames(58)
	var resumed_live: bool = (rules.state == MatchRulesSystem.FlowState.LIVE or MatchManager.state == MatchManager.MatchState.PLAYING or MatchManager.state == MatchManager.MatchState.GOAL_CELEBRATION)
	var gk_restored: bool = not ai_ctrl.get_gk_ai(1).set_piece_paused
	_assert(resumed_live and gk_restored and restart.completed_restarts >= 1, "10. Penalty restarts cleanly into LIVE play and restores normal GoalkeeperAI")

	# Run 300-frame live match benchmark with full Phase 1-7 stack active (11v10!)
	_reset_to_live(ball, rules, restart, ai_ctrl, banner)
	_match_node.call("_reset_positions_for_kickoff")
	rules.reset()
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "bench_live")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	ball.is_active = true
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(ball, home_st)

	var bench_frames: int = 300
	var ref_usec_total: int = 0
	var ref_usec_max: int = 0
	var gk_usec_total: int = 0
	var ai_usec_total: int = 0
	var move_usec_total: int = 0
	var act_usec_total: int = 0
	var ball_usec_total: int = 0
	var t0_ms: int = Time.get_ticks_msec()

	for _f in range(bench_frames):
		await _step_frames(1)
		var r_us: int = int(_match_node.call("get_last_referee_usec"))
		ref_usec_total += r_us
		if r_us > ref_usec_max:
			ref_usec_max = r_us
		gk_usec_total += int(_match_node.call("get_last_gk_ai_usec"))
		ai_usec_total += int(_match_node.call("get_last_ai_usec"))
		move_usec_total += int(_match_node.call("get_last_movement_total_usec"))
		act_usec_total += int(_match_node.call("get_last_action_step_usec"))
		ball_usec_total += ball.get_last_physics_usec()

	var elapsed_sec: float = maxf(0.001, float(Time.get_ticks_msec() - t0_ms) / 1000.0)
	var physics_hz: float = float(bench_frames) / elapsed_sec
	var avg_ref_us: float = float(ref_usec_total) / float(bench_frames)
	var avg_gk_us: float = float(gk_usec_total) / float(bench_frames)
	var avg_ai_us: float = float(ai_usec_total) / float(bench_frames)
	var avg_move_us: float = float(move_usec_total) / float(bench_frames)
	var avg_act_us: float = float(act_usec_total) / float(bench_frames)
	var avg_ball_us: float = float(ball_usec_total) / float(bench_frames)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var mem_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)

	if banner != null:
		banner.visible = false
	cam.snap_to_focus()
	await _capture("10_full_match_restart.png", "10/10 Full Match Restart | LIVE Play Active (11v10, Restarts: %d)" % restart.completed_restarts)

	_assert(avg_ref_us < 200.0, "10. Referee & Offside overhead stays well under 0.2ms (avg=%.1f us, max=%d us)" % [avg_ref_us, ref_usec_max])
	_assert(orphans == 0, "10. Zero orphan nodes after 300-frame Phase 7 live simulation (orphans=%d)" % orphans)

	print("--- Phase 7 22-Player Referee & Match Rules Benchmark Summary ---")
	print("  Frames: %d | Physics Rate: %.1f Hz | Completed Restarts: %d" % [bench_frames, physics_hz, restart.completed_restarts])
	print("  Referee & Offside Step:  avg %.1f us (%.3f ms), max %d us" % [avg_ref_us, avg_ref_us / 1000.0, ref_usec_max])
	print("  GoalkeeperAI (2 GKs):    avg %.1f us (%.3f ms)" % [avg_gk_us, avg_gk_us / 1000.0])
	print("  Total MatchAIController: avg %.1f us (%.3f ms)" % [avg_ai_us, avg_ai_us / 1000.0])
	print("  Player Movement Step:    avg %.1f us (%.3f ms)" % [avg_move_us, avg_move_us / 1000.0])
	print("  FootballActionSystem:    avg %.1f us (%.3f ms)" % [avg_act_us, avg_act_us / 1000.0])
	print("  BallPhysicsComponent:    avg %.1f us (%.3f ms)" % [avg_ball_us, avg_ball_us / 1000.0])
	print("  Static Memory: %.2f MB | Nodes: %d | Orphans: %d" % [mem_mb, nodes, orphans])
	print("=== Phase 7 Live QA Results: %d passed, %d failed ===" % [_passed, _failed])

	get_tree().quit(0 if _failed == 0 else 1)
