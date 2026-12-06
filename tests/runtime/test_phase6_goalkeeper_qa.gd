extends Node

## Phase 6 Live OpenGL Visual QA & 300-Frame 22-Player Goalkeeper AI Benchmark.
## Captures all 10 required Phase 6 screenshots into the conversation artifact folder.

const FOOTBALL_MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")
const SCREENSHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase6_screenshots"

var _passed: int = 0
var _failed: int = 0
var _match_node: Node = null
var _qa_layer: CanvasLayer = null
var _qa_panel: PanelContainer = null
var _qa_label: Label = null


func _ready() -> void:
	print("=== BEYOND THE PITCH: Phase 6 Live Goalkeeper Visual QA & 22-Player Benchmark ===")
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
	_qa_panel = PanelContainer.new()
	_qa_panel.position = Vector2(18, 668)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.18, 0.88)
	sb.border_color = Color(0.32, 0.88, 1.0, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_qa_panel.add_theme_stylebox_override("panel", sb)
	_qa_layer.add_child(_qa_panel)

	_qa_label = Label.new()
	_qa_label.add_theme_font_size_override("font_size", 15)
	_qa_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	_qa_panel.add_child(_qa_label)


func _capture(filename: String, banner_text: String) -> void:
	if _qa_label != null:
		_qa_label.text = banner_text
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var full_path: String = SCREENSHOT_DIR + "/" + filename
	var err: Error = img.save_png(full_path)
	_assert(err == OK and FileAccess.file_exists(full_path), "Saved screenshot " + filename)


func _find_team_gk(players: Array, team_id: int) -> MatchFootballer:
	for item in players:
		var p: MatchFootballer = item as MatchFootballer
		if p != null and p.team_id == team_id and p.is_goalkeeper:
			return p
	return null


func _find_role(players: Array, team_id: int, codes: Array[String]) -> MatchFootballer:
	for item in players:
		var p: MatchFootballer = item as MatchFootballer
		if p != null and p.team_id == team_id and not p.is_goalkeeper and p.position_code in codes:
			return p
	return null


func _stage_clear_box(all_players: Array, keep: Array, far_x: float = 1750.0) -> void:
	var idx: int = 0
	for item in all_players:
		var p: MatchFootballer = item as MatchFootballer
		if p == null or keep.has(p):
			continue
		p.global_position = Vector2(far_x + float(idx % 4) * 55.0, 260.0 + float(idx / 4) * 140.0)
		p.velocity = Vector2.ZERO
		p.movement.reset(Vector2(float(p.attack_direction), 0.0), 100.0)
		idx += 1


func _reset_actor(p: MatchFootballer, pos: Vector2, face: Vector2) -> void:
	p.global_position = pos
	p.velocity = Vector2.ZERO
	p.movement.reset(face.normalized(), 100.0)
	p.pickup_block_timer = 0.0
	p.stun_timer = 0.0
	p.is_diving = false
	p.dive_timer = 0.0
	p.dive_recovery_timer = 0.0
	p.dive_reach_bonus = 0.0
	p.dive_height_bonus = 0.0
	p.action_feedback_timer = 0.0
	p.queue_redraw()


func _ensure_playing(ball: MatchBall, ai_ctrl: MatchAIController, banner: Control) -> void:
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	ball.is_active = true
	ball.is_goal_scored = false
	ball.release_owner()
	ball.last_kick_was_shot = false
	ball.pending_pass_sender = null
	ball.physics.height = 0.0
	ball.physics.vertical_velocity = 0.0
	ball.physics.spin = Vector3.ZERO
	ai_ctrl.reset_tactics()


func _run_all() -> void:
	CareerManager.start_new_career("Phase6 Pro", 18, "Indonesia", "ST", "Right")

	_match_node = FOOTBALL_MATCH_SCENE.instantiate()
	add_child(_match_node)
	_setup_banner()
	await _step_frames(4)

	var ai_ctrl: MatchAIController = _match_node.call("get_ai_controller") as MatchAIController
	var ball: MatchBall = _match_node.call("get_ball") as MatchBall
	var cam: MatchCamera = _match_node.call("get_camera") as MatchCamera
	var all_players: Array = _match_node.get("_all_players") as Array
	var banner: Control = _match_node.get("_banner_panel") as Control

	var home_gk: MatchFootballer = _find_team_gk(all_players, 0)
	var away_gk: MatchFootballer = _find_team_gk(all_players, 1)
	var home_cb: MatchFootballer = _find_role(all_players, 0, ["LCB", "RCB", "CB"])
	var home_st: MatchFootballer = _find_role(all_players, 0, ["ST", "LW", "RW"])
	var away_st: MatchFootballer = _find_role(all_players, 1, ["ST", "LST", "RST", "LW", "RW"])

	_assert(all_players.size() == 22 and home_gk != null and away_gk != null and ai_ctrl.get_gk_ai(0) != null, "11v11 match & specialized GoalkeeperAIs initialized")

	# Boost Home GK ratings slightly for clean deterministic visual demonstration
	home_gk.reflexes_attr = 90
	home_gk.handling_attr = 86
	home_gk.positioning_attr = 88
	home_gk.agility_attr = 86
	home_gk.composure_attr = 85
	home_gk.decisions_attr = 86

	# ==========================================================================
	# 1. Goalkeeper Default Positioning (Central Threat Angle Bisection)
	# ==========================================================================
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st, home_cb])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 28.0, PitchGeometry.CENTER_SPOT.y + 45.0), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 360.0, PitchGeometry.CENTER_SPOT.y), Vector2.LEFT)
	_reset_actor(home_cb, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 250.0, PitchGeometry.CENTER_SPOT.y - 110.0), Vector2.RIGHT)
	ball.global_position = away_st.global_position + Vector2(-18.0, 0.0)
	ball.set_owner_player(away_st, true)
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(home_gk, ball)
	await _step_frames(30)
	cam.snap_to_focus()
	var gk_def_ok: bool = PitchGeometry.LEFT_PENALTY_RECT.has_point(home_gk.global_position) and absf(home_gk.global_position.y - PitchGeometry.CENTER_SPOT.y) < 35.0
	_assert(gk_def_ok, "1. Goalkeeper holds centered angle-bisection stance in goal (pos=(%.1f, %.1f))" % [home_gk.global_position.x, home_gk.global_position.y])
	await _capture("01_gk_default_positioning.png", "1/10 Default Positioning | Angle Bisection Stance (State: %s)" % home_gk.gk_state_tag)

	# ==========================================================================
	# 2. Lateral Repositioning (Wide Flank Threat -> Near-Post Bisection Shift)
	# ==========================================================================
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 56.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y - 290.0), Vector2(-0.7, 0.7))
	ball.global_position = away_st.global_position
	ball.set_owner_player(away_st, true)
	cam.set_targets(home_gk, ball)
	await _step_frames(38)
	cam.snap_to_focus()
	_assert(home_gk.global_position.y < PitchGeometry.CENTER_SPOT.y - 24.0, "2. Lateral ball shift repositions GK toward near-post bisector (y=%.1f)" % home_gk.global_position.y)
	await _capture("02_gk_lateral_repositioning.png", "2/10 Lateral Repositioning | Tracking Wide Flank Angle (y=%.0f)" % home_gk.global_position.y)

	# ==========================================================================
	# 3. Low Diving Save (Corner Ground Strike -> Committed DIVE_LOW)
	# ==========================================================================
	seed(202606)
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 48.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 380.0, PitchGeometry.CENTER_SPOT.y + 15.0), Vector2.LEFT)
	ball.global_position = away_st.global_position + Vector2(-18.0, 0.0)
	ball.physics.position = ball.global_position
	ball.apply_kick_result({
		"velocity": Vector2(-650.0, 118.0),
		"vz": 0.0,
		"spin": Vector3(0.15, 0.0, 0.0),
		"is_shot": true,
		"is_pass": false,
		"kick_type": BallTrajectory.KickType.NORMAL_SHOT
	}, away_st)
	cam.set_targets(home_gk, ball)
	var saw_low_dive: bool = false
	for _f in range(30):
		await _step_frames(1)
		if home_gk.is_diving:
			saw_low_dive = true
			break
	cam.snap_to_focus()
	_assert(saw_low_dive and home_gk.dive_dir.y > 0.4, "3. Low corner shot triggers committed low dive toward corner (tag=%s)" % home_gk.gk_state_tag)
	await _capture("03_gk_low_diving_save.png", "3/10 Low Diving Save | Committed Dive (%s)" % home_gk.gk_state_tag)

	# ==========================================================================
	# 4. High Diving Save (Elevated Top-Corner Strike -> DIVE_HIGH)
	# ==========================================================================
	seed(202607)
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 48.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 365.0, PitchGeometry.CENTER_SPOT.y - 12.0), Vector2.LEFT)
	ball.global_position = away_st.global_position + Vector2(-18.0, 0.0)
	ball.physics.position = ball.global_position
	ball.apply_kick_result({
		"velocity": Vector2(-630.0, -108.0),
		"vz": 362.0,
		"spin": Vector3(0.05, 0.0, 0.0),
		"is_shot": true,
		"is_pass": false,
		"kick_type": BallTrajectory.KickType.POWER_SHOT
	}, away_st)
	cam.set_targets(home_gk, ball)
	var saw_high_dive: bool = false
	for _f in range(32):
		await _step_frames(1)
		if home_gk.is_diving and home_gk.dive_type == GoalkeeperAI.SaveAction.DIVE_HIGH:
			saw_high_dive = true
			break
	cam.snap_to_focus()
	_assert(saw_high_dive and home_gk.dive_height_bonus > 0.0, "4. Elevated top-corner shot triggers DIVE_HIGH with aerial reach boost (h=%.1f)" % ball.height)
	await _capture("04_gk_high_diving_save.png", "4/10 High Diving Save | Elevated Corner Reach (%s, h=%.0f)" % [home_gk.gk_state_tag, ball.height])

	# ==========================================================================
	# 5. Aerial Catch (Lofted Cross / High Shot -> Clean GK_AERIAL Claim)
	# ==========================================================================
	seed(202608)
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 62.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 320.0, PitchGeometry.CENTER_SPOT.y), Vector2.LEFT)
	ball.global_position = Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 250.0, PitchGeometry.CENTER_SPOT.y)
	ball.physics.position = ball.global_position
	ball.physics.apply_impulse(Vector2(-355.0, 0.0), 285.0, Vector3(-0.2, 0.0, 0.0), 18.0, ball.config)
	ball.last_touch_player = away_st
	ball.last_kick_was_shot = false
	cam.set_targets(home_gk, ball)
	var caught_aerial: bool = false
	for _f in range(42):
		await _step_frames(1)
		if ball.owner_player == home_gk and home_gk.last_action_tag == "GK_AERIAL":
			caught_aerial = true
			break
	cam.snap_to_focus()
	_assert(caught_aerial, "5. Goalkeeper claims lofted aerial ball cleanly with GK_AERIAL catch")
	await _capture("05_gk_aerial_catch.png", "5/10 Aerial Catch | Clean High Claim (Tag: %s)" % home_gk.last_action_tag)

	# ==========================================================================
	# 6. Controlled Safe-Zone Parry (High-Speed Power Shot -> Wide Flank Parry)
	# ==========================================================================
	seed(202609)
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 48.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	home_gk.handling_attr = 42  # Force controlled parry on blistering full-power strike
	home_gk.reflexes_attr = 96
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y), Vector2.LEFT)
	ball.global_position = Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 140.0, PitchGeometry.CENTER_SPOT.y + 16.0)
	ball.physics.position = ball.global_position
	ball.apply_kick_result({
		"velocity": Vector2(-840.0, -15.0),
		"vz": 72.0,
		"spin": Vector3(0.25, 0.0, 0.0),
		"is_shot": true,
		"is_pass": false,
		"kick_type": BallTrajectory.KickType.POWER_SHOT
	}, away_st)
	ball.global_position = Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 150.0, PitchGeometry.CENTER_SPOT.y + 18.0)
	ball.physics.position = ball.global_position
	cam.set_targets(home_gk, ball)
	var parried_safe: bool = false
	for _f in range(24):
		await _step_frames(1)
		if home_gk.last_action_tag == "GK_PARRY":
			parried_safe = (ball.velocity.x > 0.0 and absf(ball.velocity.y) > absf(ball.velocity.x) * 0.65)
			await _step_frames(4)
			break
	cam.snap_to_focus()
	home_gk.handling_attr = 86
	_assert(parried_safe, "6. High-velocity shot triggers controlled safe-zone parry away from center (v=(%.0f, %.0f))" % [ball.velocity.x, ball.velocity.y])
	await _capture("06_gk_controlled_parry.png", "6/10 Controlled Parry | Safe-Zone Wide Deflection (v=(%.0f, %.0f))" % [ball.velocity.x, ball.velocity.y])

	# ==========================================================================
	# 7. Rebound Recovery (Post-Parry Loose Ball Tracking & Recovery)
	# ==========================================================================
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 50.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 340.0, PitchGeometry.CENTER_SPOT.y + 60.0), Vector2.LEFT)
	ai_ctrl.notify_gk_parry(home_gk)
	ball.global_position = Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 112.0, PitchGeometry.CENTER_SPOT.y - 72.0)
	ball.physics.position = ball.global_position
	ball.physics.apply_impulse(Vector2(28.0, -18.0), 0.0, Vector3.ZERO, 0.0, ball.config)
	cam.set_targets(home_gk, ball)
	await _step_frames(14)
	cam.snap_to_focus()
	var gk_ai_0: GoalkeeperAI = ai_ctrl.get_gk_ai(0)
	_assert(
		gk_ai_0.decision.state == GoalkeeperAI.GKState.REBOUND_RECOVERY or ball.owner_player == home_gk,
		"7. Post-parry rebound recovery actively tracks and claims loose ball in box (tag=%s)" % home_gk.gk_state_tag
	)
	await _capture("07_gk_rebound_recovery.png", "7/10 Rebound Recovery | Tracking Parried Ball (State: %s)" % home_gk.gk_state_tag)

	# ==========================================================================
	# 8. Short Distribution (BUILD_UP -> Clean Ground Pass to Open CB)
	# ==========================================================================
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, home_cb, home_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 68.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(home_cb, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y - 125.0), Vector2.RIGHT)
	_reset_actor(home_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 920.0, PitchGeometry.CENTER_SPOT.y + 40.0), Vector2.RIGHT)
	ball.global_position = home_gk.global_position + Vector2(12.0, 0.0)
	ball.set_owner_player(home_gk, true)
	ai_ctrl.get_team_context(0).state = TeamTacticalAI.TacticalState.BUILD_UP
	cam.set_targets(home_gk, home_cb)
	var distributed_short: bool = false
	for _f in range(50):
		await _step_frames(1)
		if ball.pending_pass_sender == home_gk and ball.last_kick_type == int(BallTrajectory.KickType.GROUND_PASS):
			distributed_short = true
			await _step_frames(6)
			break
	cam.snap_to_focus()
	_assert(distributed_short, "8. GK executes SHORT GROUND_PASS distribution to open defender during BUILD_UP")
	await _capture("08_gk_short_distribution.png", "8/10 Short Distribution | BUILD_UP Ground Pass to Open Defender")

	# ==========================================================================
	# 9. Long Distribution (Genuine Turnover -> COUNTER_ATTACK -> Lofted Kick Upfield)
	# ==========================================================================
	_ensure_playing(ball, ai_ctrl, banner)
	_stage_clear_box(all_players, [home_gk, home_cb, home_st, away_st])
	_reset_actor(home_gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 68.0, PitchGeometry.CENTER_SPOT.y), Vector2.RIGHT)
	_reset_actor(home_cb, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 250.0, PitchGeometry.CENTER_SPOT.y - 80.0), Vector2.RIGHT)
	_reset_actor(away_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 235.0, PitchGeometry.CENTER_SPOT.y - 72.0), Vector2.LEFT) # Pressing CB tightly
	_reset_actor(home_st, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 860.0, PitchGeometry.CENTER_SPOT.y + 30.0), Vector2.RIGHT)
	# Establish opponent possession for 2 ticks, then turnover to Home GK -> authentic Phase 5 COUNTER_ATTACK!
	ball.global_position = away_st.global_position
	ball.set_owner_player(away_st, true)
	await _step_frames(2)
	ball.global_position = home_gk.global_position + Vector2(12.0, 0.0)
	ball.set_owner_player(home_gk, true)
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(home_gk, ball)
	var distributed_long: bool = false
	for _f in range(50):
		await _step_frames(1)
		if ball.pending_pass_sender == home_gk and ball.last_kick_type == int(BallTrajectory.KickType.LOFTED_PASS):
			distributed_long = true
			await _step_frames(12)
			break
	cam.snap_to_focus()
	_assert(distributed_long and ball.height > 20.0, "9. GK executes LONG LOFTED_PASS distribution upfield in authentic COUNTER_ATTACK (h=%.1f)" % ball.height)
	await _capture("09_gk_long_distribution.png", "9/10 Long Distribution | COUNTER_ATTACK Lofted Kick Upfield (h=%.0f)" % ball.height)

	# ==========================================================================
	# 10. Full 11v11 Gameplay & 300-Frame 22-Player Benchmark
	# ==========================================================================
	_match_node.call("_reset_positions_for_kickoff")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	ball.is_active = true
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(ball, home_st)

	var bench_frames: int = 300
	var gk_usec_total: int = 0
	var gk_usec_max: int = 0
	var team_usec_total: int = 0
	var indiv_usec_total: int = 0
	var ai_usec_total: int = 0
	var ai_usec_max: int = 0
	var move_usec_total: int = 0
	var act_usec_total: int = 0
	var ball_usec_total: int = 0
	var t_start_msec: int = Time.get_ticks_msec()

	for _f in range(bench_frames):
		await _step_frames(1)
		var g_us: int = int(_match_node.call("get_last_gk_ai_usec"))
		var t_us: int = int(_match_node.call("get_last_team_ai_usec"))
		var i_us: int = int(_match_node.call("get_last_individual_ai_usec"))
		var a_us: int = int(_match_node.call("get_last_ai_usec"))
		var m_us: int = int(_match_node.call("get_last_movement_total_usec"))
		var ac_us: int = int(_match_node.call("get_last_action_step_usec"))
		var b_us: int = ball.get_last_physics_usec()
		gk_usec_total += g_us
		if g_us > gk_usec_max:
			gk_usec_max = g_us
		team_usec_total += t_us
		indiv_usec_total += i_us
		ai_usec_total += a_us
		if a_us > ai_usec_max:
			ai_usec_max = a_us
		move_usec_total += m_us
		act_usec_total += ac_us
		ball_usec_total += b_us

	var elapsed_sec: float = maxf(0.001, float(Time.get_ticks_msec() - t_start_msec) / 1000.0)
	var physics_hz: float = float(bench_frames) / elapsed_sec
	var avg_gk_us: float = float(gk_usec_total) / float(bench_frames)
	var avg_team_us: float = float(team_usec_total) / float(bench_frames)
	var avg_indiv_us: float = float(indiv_usec_total) / float(bench_frames)
	var avg_ai_us: float = float(ai_usec_total) / float(bench_frames)
	var avg_move_us: float = float(move_usec_total) / float(bench_frames)
	var avg_act_us: float = float(act_usec_total) / float(bench_frames)
	var avg_ball_us: float = float(ball_usec_total) / float(bench_frames)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var mem_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)

	cam.snap_to_focus()
	await _capture("10_full_11v11_gameplay.png", "10/10 Full 11v11 Simulation | HomeGK: %s | AwayGK: %s" % [home_gk.gk_state_tag, away_gk.gk_state_tag])

	_assert(avg_gk_us < 600.0, "10. GoalkeeperAI stays well under 0.6ms budget (avg=%.1f us, max=%d us)" % [avg_gk_us, gk_usec_max])
	_assert(avg_ai_us < 4000.0, "10. Combined 22-player AI budget stays well within 60 Hz frame budget (avg=%.1f us)" % avg_ai_us)
	_assert(orphans == 0, "10. Zero orphan nodes after 300-frame 11v11 simulation (orphans=%d)" % orphans)

	print("--- Phase 6 22-Player Goalkeeper AI Benchmark Summary ---")
	print("  Frames: %d | Physics Rate: %.1f Hz" % [bench_frames, physics_hz])
	print("  GoalkeeperAI (2 GKs):    avg %.1f us (%.3f ms), max %d us (updates=%d)" % [avg_gk_us, avg_gk_us / 1000.0, gk_usec_max, ai_ctrl.gk_update_count])
	print("  Layer A TeamTacticalAI:  avg %.1f us (%.3f ms)" % [avg_team_us, avg_team_us / 1000.0])
	print("  Layer B IndividualAI:    avg %.1f us (%.3f ms)" % [avg_indiv_us, avg_indiv_us / 1000.0])
	print("  Total MatchAIController: avg %.1f us (%.3f ms), max %d us" % [avg_ai_us, avg_ai_us / 1000.0, ai_usec_max])
	print("  22-Player Movement Step: avg %.1f us (%.3f ms)" % [avg_move_us, avg_move_us / 1000.0])
	print("  FootballActionSystem:    avg %.1f us (%.3f ms)" % [avg_act_us, avg_act_us / 1000.0])
	print("  BallPhysicsComponent:    avg %.1f us (%.3f ms)" % [avg_ball_us, avg_ball_us / 1000.0])
	print("  Static Memory: %.2f MB | Nodes: %d | Orphans: %d" % [mem_mb, nodes, orphans])
	print("=== Phase 6 Live QA Results: %d passed, %d failed ===" % [_passed, _failed])

	get_tree().quit(0 if _failed == 0 else 1)
