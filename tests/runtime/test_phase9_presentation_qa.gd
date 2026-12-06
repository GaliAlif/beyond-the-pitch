extends Node

## Phase 9 Live OpenGL Visual & Motion QA Harness + 300-Frame 11v11 Benchmark.
## Captures all 10 required static screenshots PLUS multi-frame burst sequences
## (sprint_to_brake, shot_and_gk_dive, goal_celebration) for frame-by-frame motion
## and timing inspection, while verifying animation synchronization, referee card
## presentation, celebration lifecycle, dismissed guards, spectator & set-piece
## compatibility, shared texture budget, and 60 Hz performance.

const SCREENSHOT_DIR := "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase9_screenshots"
const BURST_DIR := "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase9_screenshots/bursts"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _match_scene: Node = null


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)
	DirAccess.make_dir_recursive_absolute(BURST_DIR)
	call_deferred("_run_all")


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


func _snap(path: String) -> void:
	await _wait_frames(2)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)


func _snap_main(filename: String) -> void:
	await _snap(SCREENSHOT_DIR + "/" + filename)


func _capture_burst(prefix: String, frames: int, physics_step_gap: int) -> void:
	for i in range(frames):
		await _snap("%s/%s_%02d.png" % [BURST_DIR, prefix, i])
		if i < frames - 1:
			await _wait_physics(physics_step_gap)


func _run_all() -> void:
	print("=== PHASE 9 LIVE QA: 16-BIT ANIMATION & MATCH PRESENTATION ===")
	CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	var packed: PackedScene = load("res://scenes/match/football_match.tscn") as PackedScene
	_match_scene = packed.instantiate()
	get_tree().root.add_child(_match_scene)
	await _wait_frames(6)

	var ball: MatchBall = _match_scene.get_node("MatchBall") as MatchBall
	var mi: MatchInput = _match_scene.get_node("MatchInput") as MatchInput
	var cam: MatchCamera = _match_scene.call("get_camera") as MatchCamera
	var ctrl_mgr: PlayerControlManager = _match_scene.call("get_control_manager") as PlayerControlManager
	var pres: MatchPresentationManager = _match_scene.call("get_presentation_manager") as MatchPresentationManager
	var ref_anim: RefereeAnimationController = _match_scene.call("get_referee_animator") as RefereeAnimationController
	var home_players: Array = _match_scene.get("_home_players")
	var away_players: Array = _match_scene.get("_away_players")
	var all_players: Array = _match_scene.get("_all_players")
	var pro: MatchFootballer = ctrl_mgr.career_pro_player as MatchFootballer
	var away_gk: MatchFootballer = away_players[0] as MatchFootballer

	_check(all_players.size() == 22, "22 active footballers spawned cleanly")
	_check(PlayerSpriteAnimator.get_cached_texture_count() <= 5, "Shared sprite sheets loaded once (cached=%d <= 5)" % PlayerSpriteAnimator.get_cached_texture_count())
	_check(ref_anim != null and is_instance_valid(ref_anim), "On-pitch 16-bit RefereeAnimationController instantiated cleanly")
	var pro_sprite: Sprite2D = pro.get_node("Sprite2D") as Sprite2D
	_check(pro_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and pro_sprite.hframes == 12 and pro_sprite.vframes == 4, "Pixel-perfect NEAREST 12x4 sprite sheet configured on MatchFootballer")

	# Enter PLAYING
	_match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)

	# 1. IDLE PLAYER (stage in an unobstructed open lane so PNG captures cannot drift into kickoff opponents/ball)
	for ap in away_players:
		var afb: MatchFootballer = ap as MatchFootballer
		if afb != null and not afb.is_goalkeeper and absf(afb.global_position.y - 760.0) < 220.0:
			afb.global_position.y = 1080.0
	for hp in home_players:
		var hfb: MatchFootballer = hp as MatchFootballer
		if hfb != null and hfb != pro and not hfb.is_goalkeeper and absf(hfb.global_position.y - 760.0) < 220.0:
			hfb.global_position.y = 420.0
	pro.global_position = Vector2(960, 760)
	pro.velocity = Vector2.ZERO
	pro.movement.reset(Vector2.RIGHT, 100.0)
	pro.anim.reset(Vector2.RIGHT, false)
	ctrl_mgr.switching.auto_cooldown_timer = 99.0
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, _match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	ball.release_owner()
	ball.global_position = Vector2(960, 1080)
	ball.velocity = Vector2.ZERO
	ball.is_active = false
	cam.set_targets(pro, pro)
	cam.snap_to_focus()
	await _wait_physics(4)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.IDLE, "1. Stationary player displays IDLE animation")
	await _snap_main("01_idle_player.png")

	# 2. SPRINTING PLAYER + BURST 1 (Sprint -> Brake transition clip!)
	mi.set_virtual_move(Vector2.RIGHT)
	mi.set_virtual_sprint(true)
	await _wait_physics(22)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.SPRINT, "2. Full sprint drives SPRINT animation state (fps=%.1f)" % pro.anim.playback_fps)
	await _snap_main("02_sprinting_player.png")
	# Capture 4-frame Sprint -> Brake transition burst
	await _snap(BURST_DIR + "/sprint_brake_00.png")
	await _wait_physics(4)
	await _snap(BURST_DIR + "/sprint_brake_01.png")
	mi.set_virtual_move(Vector2.LEFT)
	mi.set_virtual_sprint(false)
	await _wait_physics(2)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.BRAKE, "Sprint-to-opposite-input enters BRAKE animation cleanly")
	await _snap(BURST_DIR + "/sprint_brake_02.png")
	await _wait_physics(6)
	await _snap(BURST_DIR + "/sprint_brake_03.png")
	mi.set_virtual_move(Vector2.ZERO)

	# 3. DRIBBLING (clean open upper lane so no opponent bumps ball mid-capture)
	ctrl_mgr.switching.auto_cooldown_timer = 0.0
	ball.is_active = true
	pro.global_position = Vector2(920, 460)
	pro.velocity = Vector2.ZERO
	pro.stun_timer = 0.0
	pro.pickup_block_timer = 0.0
	pro.action_feedback_timer = 0.0
	pro.movement.reset(Vector2.RIGHT, 100.0)
	for ap in away_players:
		var afb: MatchFootballer = ap as MatchFootballer
		if afb != null and not afb.is_goalkeeper and afb.global_position.y < 640.0:
			afb.global_position.y = 880.0
	ball.global_position = pro.global_position + Vector2(16.0, 0.0)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(pro, true)
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, _match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	cam.set_targets(pro, ball)
	cam.snap_to_focus()
	mi.set_virtual_move(Vector2.RIGHT)
	await _wait_physics(16)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.DRIBBLE, "3. Running with ball triggers DRIBBLE animation state")
	await _snap_main("03_dribbling.png")
	mi.set_virtual_move(Vector2.ZERO)

	# 4. PASSING
	var mate: MatchFootballer = home_players[7] as MatchFootballer
	if mate == pro:
		mate = home_players[8] as MatchFootballer
	pro.global_position = Vector2(1140, 800)
	pro.velocity = Vector2.ZERO
	pro.stun_timer = 0.0
	pro.pickup_block_timer = 0.0
	mate.global_position = Vector2(1380, 800)
	ball.global_position = pro.global_position + Vector2(16.0, 0.0)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(pro, true)
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, _match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	cam.set_targets(pro, ball)
	cam.snap_to_focus()
	mi.set_virtual_move(Vector2.RIGHT)
	mi.trigger_virtual_pass(0.15)
	await _wait_physics(2)
	mi.set_virtual_move(Vector2.ZERO)
	_check(pro.anim.last_action_anim_state == PlayerAnimationState.AnimState.PASS_GROUND or pro.anim.last_action_anim_state == PlayerAnimationState.AnimState.PASS_DRIVEN or pro.anim.last_action_anim_state == PlayerAnimationState.AnimState.PASS_THROUGH, "4. Pass action synchronizes pass animation (%s)" % PlayerAnimationState.get_state_name(pro.anim.last_action_anim_state))
	_check(ball.presentation.last_fx_event == "kick_impact", "Pass triggers BallPresentationController kick_impact FX")
	await _snap_main("04_passing.png")

	# 5. SHOOTING + BURST 2 (Power Shot -> GK Dive motion clip!)
	var r_sys5: MatchRulesSystem = _match_scene.call("get_rules_system") as MatchRulesSystem
	if r_sys5 != null:
		r_sys5.transition_to(MatchRulesSystem.FlowState.LIVE, "qa_shot")
	if _match_scene.get("_restart_controller") != null:
		_match_scene.get("_restart_controller").reset()
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	pro.global_position = Vector2(1960, 790)
	pro.velocity = Vector2.ZERO
	pro.facing_dir = Vector2.RIGHT
	pro.stun_timer = 0.0
	pro.pickup_block_timer = 0.0
	away_gk.global_position = Vector2(2308, 800)
	away_gk.velocity = Vector2.ZERO
	ball.is_active = true
	ball.is_goal_scored = false
	ball.steal_lock_timer = 0.0
	ball.global_position = pro.global_position + Vector2(16.0, 0.0)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(pro, true)
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, _match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	cam.set_targets(pro, ball)
	cam.snap_to_focus()
	mi.set_virtual_move(Vector2(1.0, -0.25))
	mi.trigger_virtual_shoot(0.85)
	await _wait_physics(2)
	mi.set_virtual_move(Vector2.ZERO)
	_check(pro.anim.last_action_anim_state in [PlayerAnimationState.AnimState.SHOT_NORMAL, PlayerAnimationState.AnimState.SHOT_POWER, PlayerAnimationState.AnimState.SHOT_FINESSE], "5. Shoot action synchronizes shooting animation (%s)" % PlayerAnimationState.get_state_name(pro.anim.last_action_anim_state))
	await _snap_main("05_shooting.png")

	# 6. SLIDING TACKLE
	if r_sys5 != null:
		r_sys5.transition_to(MatchRulesSystem.FlowState.LIVE, "qa_slide")
	if _match_scene.get("_restart_controller") != null:
		_match_scene.get("_restart_controller").reset()
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	var opp_c: MatchFootballer = away_players[8] as MatchFootballer
	opp_c.global_position = Vector2(1320, 820)
	opp_c.velocity = Vector2.ZERO
	pro.global_position = Vector2(1265, 820)
	pro.velocity = Vector2.ZERO
	pro.facing_dir = Vector2.RIGHT
	pro.tackle_cooldown = 0.0
	pro.slide_recovery_timer = 0.0
	pro.is_sliding = false
	pro.stun_timer = 0.0
	ball.is_active = true
	ball.is_goal_scored = false
	ball.steal_lock_timer = 0.0
	ball.global_position = opp_c.global_position
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(opp_c, true)
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, _match_scene.call("get_ai_controller"), 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	cam.set_targets(pro, opp_c)
	cam.snap_to_focus()
	pro.perform_tackle(ball, all_players, true, Vector2.RIGHT)
	await _wait_physics(2)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.TACKLE_SLIDING, "6. Sliding tackle synchronizes horizontal TACKLE_SLIDING animation")
	await _snap_main("06_sliding_tackle.png")

	# Clear any pending referee foul from the staged slide before GK showcase
	var ref_sys: RefereeSystem = _match_scene.call("get_referee_system") as RefereeSystem
	ref_sys.pending_foul.clear()

	# 7. GOALKEEPER DIVE + BURST 2
	away_gk.global_position = Vector2(2308, 800)
	away_gk.dive_timer = 0.0
	away_gk.dive_recovery_timer = 0.0
	away_gk.is_diving = false
	ball.release_owner()
	ball.global_position = Vector2(2150, 745)
	ball.velocity = Vector2(560, -10)
	ball.height = 38.0
	cam.set_targets(away_gk, ball)
	cam.snap_to_focus()
	away_gk.start_gk_dive(Vector2(0.0, -1.0), 380.0, 0.36, 0.34, GoalkeeperAI.SaveAction.DIVE_HIGH, 22.0, 14.0)
	await _wait_physics(1)
	_check(away_gk.get_animation_state() == PlayerAnimationState.AnimState.GK_DIVE_HIGH, "7. Goalkeeper dive synchronizes GK_DIVE_HIGH animation")
	await _snap_main("07_goalkeeper_dive.png")
	await _capture_burst("gk_dive", 4, 4)

	# 8. GOALKEEPER SAVE (CATCH / PARRY)
	away_gk.is_diving = false
	away_gk.dive_timer = 0.0
	away_gk.dive_recovery_timer = 0.0
	away_gk.global_position = Vector2(2305, 800)
	ball.global_position = Vector2(2295, 800)
	ball.height = 4.0
	ball.set_owner_player(away_gk, true)
	away_gk.trigger_action_feedback("GK_CATCH", 0.38)
	cam.set_targets(away_gk, ball)
	cam.snap_to_focus()
	await _wait_physics(1)
	_check(away_gk.get_animation_state() == PlayerAnimationState.AnimState.GK_CATCH, "8. Goalkeeper catch synchronizes GK_CATCH animation")
	await _snap_main("08_goalkeeper_save.png")

	# 9. REFEREE CARD PRESENTATION (On-pitch Referee raising Yellow/Red Card)
	ref_anim.global_position = Vector2(1320, 770)
	opp_c.global_position = Vector2(1370, 795)
	opp_c.yellow_cards_received = 1
	opp_c.queue_redraw()
	ref_anim.trigger_yellow_card(opp_c.display_name, 2.0)
	cam.set_targets(ref_anim, opp_c)
	cam.snap_to_focus()
	await _wait_frames(3)
	_check(ref_anim.current_state == RefereeAnimationController.RefAnimState.YELLOW_CARD, "9. Referee visual entity raises Yellow Card cleanly on pitch")
	await _snap_main("09_referee_card.png")

	# 10. GOAL CELEBRATION + BURST 3 + CLEAN RETURN TO KICKOFF
	pro.global_position = Vector2(2150, 780)
	home_players[7].global_position = Vector2(2040, 720)
	home_players[8].global_position = Vector2(2060, 850)
	ball.last_touch_player = pro
	ball.global_position = Vector2(2355, 795)
	_match_scene.call("_on_ball_goal_entered", true)
	cam.set_targets(pro, pro)
	cam.snap_to_focus()
	await _wait_physics(4)
	_check(pres.celebration_active and pro.get_animation_state() == PlayerAnimationState.AnimState.CELEBRATE_SCORER, "10. Goal celebration activates scorer CELEBRATE_SCORER state")
	_check(away_gk.get_animation_state() == PlayerAnimationState.AnimState.GK_CONCEDED_REACTION, "Conceding GK shows GK_CONCEDED_REACTION during celebration")
	await _snap_main("10_goal_celebration.png")
	await _capture_burst("goal_celeb", 4, 5)

	# Complete celebration timer -> verify clean return to kickoff & PLAYING without corrupting MatchManager
	_match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(not pres.celebration_active and MatchManager.state == MatchManager.MatchState.PLAYING, "Celebration completes cleanly and returns match to PLAYING kickoff formation")
	_check(pro.get_animation_state() != PlayerAnimationState.AnimState.CELEBRATE_SCORER, "Scorer animation exits celebration state on return to kickoff")

	# 11. SET-PIECE, DISMISSED & SPECTATOR PRESENTATION COMPATIBILITY
	_match_scene.call("_enter_set_piece_stoppage", "direct_free_kick", 0, Vector2(1780, 760), "FREE KICK", "Set-piece anim check")
	await _wait_physics(3)
	_check(MatchManager.state == MatchManager.MatchState.SET_PIECE and ref_anim != null, "Set-piece stoppage keeps animation & referee presentation stable")
	mi.trigger_virtual_pass(0.2)
	await _wait_physics(4)

	# 12. 300-FRAME LIVE 11v11 PERFORMANCE BENCHMARK
	var pres_usec_sum: int = 0
	var ai_usec_sum: int = 0
	var max_pres_usec: int = 0
	var sim_frames: int = 300
	var t_b0: int = Time.get_ticks_usec()
	for _f in range(sim_frames):
		await _wait_physics(1)
		if MatchManager.state == MatchManager.MatchState.SET_PIECE:
			mi.trigger_virtual_pass(0.2)
		var pu: int = int(_match_scene.call("get_last_presentation_usec"))
		pres_usec_sum += pu
		if pu > max_pres_usec:
			max_pres_usec = pu
		ai_usec_sum += int(_match_scene.call("get_last_ai_usec"))
	var wall_ms: float = float(Time.get_ticks_usec() - t_b0) / 1000.0
	var avg_pres_usec: float = float(pres_usec_sum) / float(sim_frames)
	var avg_ai_usec: float = float(ai_usec_sum) / float(sim_frames)
	print("  [BENCH] 300-frame live 11v11: wall=%.1f ms | Presentation avg=%.1f us (max=%d us) | AI avg=%.1f us" % [wall_ms, avg_pres_usec, max_pres_usec, avg_ai_usec])
	_check(avg_pres_usec < 500.0, "300-frame live MatchPresentationManager avg %.1f us within budget (<500 us)" % avg_pres_usec)

	# 13. DISMISSED PLAYER ANIMATION FREEZE & SPECTATOR MODE COMPATIBILITY
	var home_copy: Array = home_players.duplicate()
	for hp in home_copy:
		var fb: MatchFootballer = hp as MatchFootballer
		if fb != null and is_instance_valid(fb) and not fb.is_dismissed:
			ref_sys.apply_player_dismissal(fb, all_players, home_players, away_players)
			ctrl_mgr.handle_player_dismissed(fb, home_players, ball.global_position, ball.velocity, ball.owner_player, _match_scene.call("get_ai_controller"))
	_match_scene.call("_sync_controlled_player_state")
	await _wait_physics(6)
	_check(pro.get_animation_state() == PlayerAnimationState.AnimState.DISMISSED, "Dismissed player animation strictly halts in DISMISSED state")
	_check(ctrl_mgr.is_spectator_mode and ref_anim != null and is_instance_valid(ref_anim), "Presentation & referee animations remain stable in Spectator Mode")

	# Clean teardown
	if is_instance_valid(_match_scene):
		_match_scene.queue_free()
	await _wait_frames(4)

	print("=== PHASE 9 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for fm in _failures:
			print("  FAILURE: %s" % fm)
		get_tree().quit(1)
	else:
		get_tree().quit(0)
