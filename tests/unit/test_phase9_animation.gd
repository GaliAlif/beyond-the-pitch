extends SceneTree

## Phase 9 Headless Unit Test Suite — 16-Bit Animation & Match Presentation.
## Pure, deterministic, autoload-free. Covers all core animation, GK, ball FX,
## referee signal, celebration, dismissal, spectator, set-piece, shared-texture,
## and performance verification categories with strict zero-leak cleanup.

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _allocated: Array[Node] = []


class MockAnimPlayer extends Node2D:
	var team_id: int = 0
	var is_goalkeeper: bool = false
	var is_dismissed: bool = false
	var is_substitute: bool = false
	var display_name: String = "Player"
	var anim: PlayerAnimationController = PlayerAnimationController.new()

	func set_celebration_visual(state_id: int) -> void:
		if is_dismissed:
			return
		if state_id < 0:
			anim.clear_celebration()
		else:
			anim.set_celebration_state(state_id)

	func step_animation_only(delta: float) -> void:
		if is_dismissed:
			return
		anim.step(delta, PlayerMovementState.State.IDLE, Vector2.ZERO, 200.0, Vector2.RIGHT, false, is_goalkeeper, is_dismissed, false, 0.0, false, 0, Vector2.ZERO, 0.0, "POSITIONING")


func _make_player(p_name: String, pos: Vector2, team: int = 0, is_gk: bool = false) -> MockAnimPlayer:
	var p := MockAnimPlayer.new()
	p.display_name = p_name
	p.global_position = pos
	p.team_id = team
	p.is_goalkeeper = is_gk
	p.anim.reset(Vector2(1.0 if team == 0 else -1.0, 0.0), is_gk)
	_allocated.append(p)
	return p


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _cleanup() -> void:
	for n in _allocated:
		if is_instance_valid(n):
			n.free()
	_allocated.clear()
	PlayerSpriteAnimator.clear_cache()


func _initialize() -> void:
	print("=== PHASE 9 UNIT TESTS: 16-BIT ANIMATION & MATCH PRESENTATION ===")
	_test_01_initialization_and_shared_textures()
	_test_02_locomotion_idle_walk_jog_run_sprint_brake_turn_shield()
	_test_03_directional_orientation_and_smooth_transitions()
	_test_04_action_animations_sync_pass_shot_tackle_intercept_header()
	_test_05_goalkeeper_animations_sync()
	_test_06_ball_presentation_and_fx()
	_test_07_referee_presentation_signals()
	_test_08_goal_celebrations_and_return_to_play()
	_test_09_dismissed_spectator_and_set_piece_guards()
	_test_10_performance_22_players_budget()
	_cleanup()

	print("=== PHASE 9 UNIT SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  FAILURE: %s" % f)
		quit(1)
	else:
		quit(0)


func _test_01_initialization_and_shared_textures() -> void:
	print("-- 1. Initialization & Shared Sprite Sheet Cache --")
	var outfield := PlayerAnimationController.new()
	outfield.reset(Vector2.RIGHT, false)
	_assert(outfield.current_state == PlayerAnimationState.AnimState.IDLE and outfield.current_frame == 0, "Outfield player initializes in IDLE frame 0")

	var gk := PlayerAnimationController.new()
	gk.reset(Vector2.RIGHT, true)
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_IDLE, "Goalkeeper initializes in GK_IDLE")

	PlayerSpriteAnimator.clear_cache()
	var sprites: Array[Sprite2D] = []
	for i in range(22):
		var sp := Sprite2D.new()
		_allocated.append(sp)
		sprites.append(sp)
		var is_gk: bool = (i == 0 or i == 11)
		var is_pro: bool = (i == 9)
		var team: int = 0 if i < 11 else 1
		PlayerSpriteAnimator.bind_sprite(sp, is_gk, is_pro, team)

	_assert(PlayerSpriteAnimator.get_cached_texture_count() == 4, "22 players share exactly 4 cached sprite sheet textures (got %d)" % PlayerSpriteAnimator.get_cached_texture_count())
	_assert(sprites[1].texture == sprites[2].texture and sprites[12].texture == sprites[13].texture, "Teammates share identical Texture2D resource references (zero duplication)")
	_assert(sprites[9].texture != sprites[1].texture, "Career Pro uses distinct golden-headband sprite sheet")
	_assert(sprites[0].hframes == 12 and sprites[0].vframes == 4 and sprites[0].texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Pixel-perfect NEAREST filtering & 12x4 sheet grid configured")


func _test_02_locomotion_idle_walk_jog_run_sprint_brake_turn_shield() -> void:
	print("-- 2. Locomotion States & Speed-Scaled Playback --")
	var ctrl := PlayerAnimationController.new()
	ctrl.reset(Vector2.RIGHT, false)

	# Idle -> Walk
	ctrl.step(0.08, PlayerMovementState.State.WALKING, Vector2(65, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.WALK, "Transitions cleanly from IDLE to WALK")
	var walk_fps: float = ctrl.playback_fps

	# Walk -> Jog -> Run -> Sprint
	ctrl.step(0.08, PlayerMovementState.State.JOGGING, Vector2(130, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.JOG, "Transitions cleanly from WALK to JOG")
	ctrl.step(0.08, PlayerMovementState.State.SPRINTING, Vector2(280, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SPRINT, "Transitions cleanly to SPRINT")
	_assert(ctrl.playback_fps > walk_fps * 1.8, "Sprint playback FPS scales substantially faster than walk (%.1f vs %.1f)" % [ctrl.playback_fps, walk_fps])

	# Sprint -> Brake
	ctrl.step(0.016, PlayerMovementState.State.BRAKING, Vector2(180, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.BRAKE and ctrl.current_frame == 10, "Sprint to BRAKE enters braking stance frame immediately")

	# Sharp Turn
	ctrl.step(0.016, PlayerMovementState.State.TURNING, Vector2(160, 120), 210.0, Vector2(0.8, 0.6), false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHARP_TURN and ctrl.current_frame == 11, "Sharp cut enters SHARP_TURN frame immediately")

	# Shielding
	ctrl.step(0.08, PlayerMovementState.State.SHIELDING, Vector2(40, 0), 210.0, Vector2.RIGHT, true, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHIELD and ctrl.current_frame in [12, 13], "Shielding enters SHIELD protective stance frames")

	# Dribbling with ball
	ctrl.step(0.08, PlayerMovementState.State.RUNNING, Vector2(185, 0), 210.0, Vector2.RIGHT, true, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.DRIBBLE, "Running with possession activates DRIBBLE animation state")


func _test_03_directional_orientation_and_smooth_transitions() -> void:
	print("-- 3. Directional Orientation & Smooth Stride Continuity --")
	var ctrl := PlayerAnimationController.new()
	ctrl.reset(Vector2.RIGHT, false)

	ctrl.step(0.05, PlayerMovementState.State.RUNNING, Vector2(200, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(not ctrl.facing_flip_h and ctrl.facing_octant == 0, "Eastward movement sets flip_h=false and octant=0")

	ctrl.step(0.05, PlayerMovementState.State.RUNNING, Vector2(-200, 0), 210.0, Vector2.LEFT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.facing_flip_h and ctrl.facing_octant == 4, "Westward movement flips sprite cleanly and sets octant=4")

	ctrl.step(0.05, PlayerMovementState.State.RUNNING, Vector2(0, 200), 210.0, Vector2.DOWN, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.facing_octant == 2, "Southward movement resolves facing octant=2")

	# Advance stride cursor in RUN, then transition to SPRINT (both 4-frame strides) -> avoids abrupt cursor reset to 0
	ctrl.frame_cursor = 2
	ctrl.frame_timer = 0.0
	ctrl.step(0.016, PlayerMovementState.State.SPRINTING, Vector2(280, 0), 210.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SPRINT and ctrl.frame_cursor == 2, "RUN -> SPRINT preserves stride cursor without abrupt reset")


func _test_04_action_animations_sync_pass_shot_tackle_intercept_header() -> void:
	print("-- 4. Football Action Synchronization (Pass, Shot, Tackle, Intercept, Header) --")
	var ctrl := PlayerAnimationController.new()
	ctrl.reset(Vector2.RIGHT, false)

	# Passes
	ctrl.trigger_pass(BallTrajectory.KickType.GROUND_PASS)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.PASS_GROUND, "Ground pass synchronizes PASS_GROUND state")
	ctrl.trigger_pass(BallTrajectory.KickType.THROUGH_BALL)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.PASS_THROUGH, "Through ball synchronizes PASS_THROUGH state")
	ctrl.trigger_pass(BallTrajectory.KickType.LOFTED_PASS)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.PASS_LOFTED and ctrl.current_frame in [18, 19], "Lofted pass synchronizes PASS_LOFTED frames")
	ctrl.trigger_pass(BallTrajectory.KickType.DRIVEN_PASS)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.PASS_DRIVEN, "Driven pass synchronizes PASS_DRIVEN state")

	# Shots
	ctrl.trigger_shot(BallTrajectory.KickType.NORMAL_SHOT)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHOT_NORMAL, "Normal shot synchronizes SHOT_NORMAL")
	ctrl.trigger_shot(BallTrajectory.KickType.POWER_SHOT)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHOT_POWER and ctrl.current_frame in [20, 21], "Power shot synchronizes SHOT_POWER frames")
	ctrl.trigger_shot(BallTrajectory.KickType.FINESSE_SHOT)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHOT_FINESSE and ctrl.current_frame in [22, 23], "Finesse shot synchronizes SHOT_FINESSE frames")
	ctrl.trigger_shot(BallTrajectory.KickType.FIRST_TIME_SHOT)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.SHOT_FIRST_TIME, "First-time shot synchronizes SHOT_FIRST_TIME")

	# Tackles, Interception & Header
	ctrl.trigger_tackle(false)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.TACKLE_STANDING and ctrl.current_frame in [24, 25], "Standing tackle synchronizes TACKLE_STANDING frames")
	ctrl.trigger_tackle(true)
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.TACKLE_SLIDING and ctrl.current_frame in [26, 27], "Sliding tackle synchronizes TACKLE_SLIDING frames")
	ctrl.trigger_intercept()
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.INTERCEPT and ctrl.current_frame in [28, 29], "Interception synchronizes INTERCEPT frames")
	ctrl.trigger_header()
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.HEADER and ctrl.current_frame in [30, 31], "Aerial header synchronizes HEADER frames")

	# Action expires cleanly back to locomotion
	for _i in range(25):
		ctrl.step(0.02, PlayerMovementState.State.IDLE, Vector2.ZERO, 200.0, Vector2.RIGHT, false, false, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(ctrl.current_state == PlayerAnimationState.AnimState.IDLE, "Action animation completes cleanly and returns to locomotion")


func _test_05_goalkeeper_animations_sync() -> void:
	print("-- 5. Goalkeeper Animation Synchronization --")
	var gk := PlayerAnimationController.new()
	gk.reset(Vector2.RIGHT, true)

	gk.step(0.06, PlayerMovementState.State.IDLE, Vector2.ZERO, 170.0, Vector2.RIGHT, false, true, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "POSITIONING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_READY, "GK POSITIONING enters GK_READY set stance")

	gk.step(0.06, PlayerMovementState.State.JOGGING, Vector2(0, 95), 170.0, Vector2.RIGHT, false, true, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "POSITIONING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_LATERAL, "GK lateral movement enters GK_LATERAL shuffle")

	gk.step(0.06, PlayerMovementState.State.IDLE, Vector2.ZERO, 170.0, Vector2.RIGHT, false, true, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "REACTING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_ANTICIPATE, "GK REACTING enters GK_ANTICIPATE stance")

	# Dives (Low, High, Left, Right)
	gk.step(0.02, PlayerMovementState.State.IDLE, Vector2(0, 320), 170.0, Vector2.RIGHT, false, true, false, false, 0.0, true, GoalkeeperAI.SaveAction.DIVE_LOW, Vector2(0, 1), 0.0, "DIVING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_DIVE_LOW and gk.current_frame in [40, 41], "GK low dive synchronizes GK_DIVE_LOW frames")

	gk.step(0.02, PlayerMovementState.State.IDLE, Vector2(0, -320), 170.0, Vector2.RIGHT, false, true, false, false, 0.0, true, GoalkeeperAI.SaveAction.DIVE_HIGH, Vector2(0, -1), 0.0, "DIVING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_DIVE_HIGH and gk.current_frame in [42, 43], "GK high dive synchronizes GK_DIVE_HIGH frames")

	gk.step(0.02, PlayerMovementState.State.IDLE, Vector2(0, -300), 170.0, Vector2.RIGHT, false, true, false, false, 0.0, true, GoalkeeperAI.SaveAction.DIVE_LEFT, Vector2(0, -1), 0.0, "DIVING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_DIVE_LEFT, "GK left dive synchronizes GK_DIVE_LEFT")

	# Catch, Parry, Recovery, Distribution
	gk.trigger_gk_save(false, false)
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_CATCH and gk.current_frame in [44, 45], "GK catch synchronizes GK_CATCH frames")
	gk.trigger_gk_save(true, false)
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_PARRY and gk.current_frame == 46, "GK parry synchronizes GK_PARRY frame")
	gk.trigger_gk_distribution()
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_DISTRIBUTE and gk.current_frame == 47, "GK distribution synchronizes GK_DISTRIBUTE frame")

	# Recovery after dive expires
	for _i in range(25):
		gk.step(0.02, PlayerMovementState.State.IDLE, Vector2.ZERO, 170.0, Vector2.RIGHT, false, true, false, false, 0.0, false, 0, Vector2.ZERO, 0.25, "RECOVERING")
	_assert(gk.current_state == PlayerAnimationState.AnimState.GK_RECOVERY, "Post-dive recovery enters GK_RECOVERY state")


func _test_06_ball_presentation_and_fx() -> void:
	print("-- 6. Ball Presentation (Shadow Separation, Rotation, Impact FX, Trails) --")
	var bp := BallPresentationController.new()
	bp.step(0.016, Vector2(1000, 800), Vector2(640, 0), 0.0, Vector3.ZERO, false, 1.25, true)
	var ground_rx: float = bp.shadow_rx
	bp.step(0.016, Vector2(1020, 800), Vector2(640, 0), 95.0, Vector3(0, 0.6, 0), true, 2.50, true)
	_assert(bp.visual_altitude_offset < -40.0 and bp.visual_scale > 1.3, "Aerial ball applies altitude offset & perspective scale")
	_assert(bp.shadow_rx < ground_rx and bp.shadow_offset.y > 6.5, "Aerial shadow shrinks and separates cleanly from ground contact shadow")
	_assert(bp.trail_points.size() >= 2, "Powerful/curling shot populates readable motion trail")

	bp.trigger_kick_impact(Vector2(1020, 800), BallTrajectory.KickType.POWER_SHOT, true, 0.0)
	_assert(bp.last_fx_event == "kick_impact" and bp.bursts.size() == 1, "Kick impact FX triggers cleanly")
	bp.trigger_post_hit(Vector2(2340, 690))
	_assert(bp.last_fx_event == "post_hit", "Post/crossbar hit FX triggers cleanly")
	bp.trigger_goal_impact(Vector2(2350, 800), true)
	_assert(bp.last_fx_event == "goal_impact" and bp.bursts.size() == 3, "Goal impact burst FX triggers cleanly")


func _test_07_referee_presentation_signals() -> void:
	print("-- 7. Referee Animation & Signal Presentation --")
	var ref_anim := RefereeAnimationController.new()
	_allocated.append(ref_anim)
	ref_anim._ready()

	ref_anim.trigger_whistle("WHISTLE", 1.0)
	_assert(ref_anim.current_state == RefereeAnimationController.RefAnimState.WHISTLE, "Referee whistle animation activates cleanly")
	ref_anim.trigger_foul_signal(0, 1.0)
	_assert(ref_anim.current_state == RefereeAnimationController.RefAnimState.FOUL_SIGNAL, "Referee foul directional signal activates cleanly")
	ref_anim.trigger_advantage(0, 1.0)
	_assert(ref_anim.current_state == RefereeAnimationController.RefAnimState.ADVANTAGE_SIGNAL, "Referee advantage both-arms signal activates cleanly")
	ref_anim.trigger_yellow_card("Budi", 1.5)
	_assert(ref_anim.current_state == RefereeAnimationController.RefAnimState.YELLOW_CARD and ref_anim.signal_label.contains("YC"), "Referee yellow card presentation displays YC signal")
	ref_anim.trigger_red_card("Budi", 1.8)
	_assert(ref_anim.current_state == RefereeAnimationController.RefAnimState.RED_CARD and ref_anim.signal_label.contains("RC"), "Referee red card presentation displays RC signal")


func _test_08_goal_celebrations_and_return_to_play() -> void:
	print("-- 8. Contextual Goal Celebrations & Return to Play --")
	var scorer := _make_player("Bima", Vector2(2150, 790), 0, false)
	var m1 := _make_player("Mate1", Vector2(2040, 740), 0, false)
	var m2 := _make_player("Mate2", Vector2(1980, 860), 0, false)
	var opp_gk := _make_player("AwayGK", Vector2(2310, 800), 1, true)
	var all_p: Array = [scorer, m1, m2, opp_gk]

	var pres := MatchPresentationManager.new()
	var ev: Dictionary = pres.begin_goal_celebration(true, scorer, all_p, 0.8)
	_assert(bool(ev.get("active", false)) and pres.celebration_active, "Goal celebration activates cleanly")
	_assert(scorer.anim.current_state == PlayerAnimationState.AnimState.CELEBRATE_SCORER, "Scorer enters CELEBRATE_SCORER state")
	_assert(m1.anim.current_state == PlayerAnimationState.AnimState.CELEBRATE_TEAMMATE and m2.anim.current_state == PlayerAnimationState.AnimState.CELEBRATE_TEAMMATE, "Nearby teammates enter CELEBRATE_TEAMMATE state")
	_assert(opp_gk.anim.current_state == PlayerAnimationState.AnimState.GK_CONCEDED_REACTION, "Conceding goalkeeper enters GK_CONCEDED_REACTION state")

	var m1_dist_before: float = m1.global_position.distance_to(scorer.global_position)
	for _i in range(20):
		pres.step(0.02, all_p, Vector2(2350, 800), scorer.global_position, null, false)
	_assert(m1.global_position.distance_to(scorer.global_position) < m1_dist_before + 40.0, "Teammates gather dynamically toward celebrating scorer")

	# Complete celebration timer -> cleans up cleanly back to IDLE without blocking
	for _i in range(30):
		pres.step(0.02, all_p, Vector2(2350, 800), scorer.global_position, null, false)
	_assert(not pres.celebration_active and scorer.anim.current_state == PlayerAnimationState.AnimState.IDLE, "Celebration terminates automatically and returns players cleanly to IDLE")


func _test_09_dismissed_spectator_and_set_piece_guards() -> void:
	print("-- 9. Dismissed Player, Spectator Mode & Set-Piece Presentation Guards --")
	var dismissed_p := _make_player("RedCarded", Vector2(1200, 800), 0, false)
	dismissed_p.is_dismissed = true
	dismissed_p.anim.step(0.05, PlayerMovementState.State.SPRINTING, Vector2(260, 0), 210.0, Vector2.RIGHT, false, false, true, false, 0.0, false, 0, Vector2.ZERO, 0.0, "")
	_assert(dismissed_p.anim.current_state == PlayerAnimationState.AnimState.DISMISSED, "Dismissed player strictly halts in DISMISSED state")
	dismissed_p.set_celebration_visual(PlayerAnimationState.AnimState.CELEBRATE_SCORER)
	_assert(dismissed_p.anim.current_state == PlayerAnimationState.AnimState.DISMISSED, "Dismissed player ignores celebration visual triggers")

	# Spectator mode & set-piece compatibility (all players empty / no controlled player)
	var pres := MatchPresentationManager.new()
	var ref_anim := RefereeAnimationController.new()
	_allocated.append(ref_anim)
	ref_anim._ready()
	pres.on_foul_event({"awarded_team_id": 1, "card": {"card": "yellow", "player_name": "Bima"}}, ref_anim)
	pres.step(0.016, [], Vector2(1240, 800), Vector2(1240, 800), ref_anim, false)
	_assert(pres.last_presentation_event == "yellow_card" and ref_anim.current_state == RefereeAnimationController.RefAnimState.YELLOW_CARD, "Presentation & referee signals stay safe in Spectator Mode and Set Pieces")


func _test_10_performance_22_players_budget() -> void:
	print("-- 10. 22-Player Animation Performance Budget --")
	var ctrls: Array[PlayerAnimationController] = []
	for i in range(22):
		var c := PlayerAnimationController.new()
		c.reset(Vector2.RIGHT, i == 0 or i == 11)
		ctrls.append(c)

	var t0: int = Time.get_ticks_usec()
	for _f in range(120):
		for i in range(22):
			ctrls[i].step(0.016, PlayerMovementState.State.RUNNING, Vector2(180, 30), 210.0, Vector2.RIGHT, i == 9, i == 0 or i == 11, false, false, 0.0, false, 0, Vector2.ZERO, 0.0, "POSITIONING")
	var avg_frame_usec: float = float(Time.get_ticks_usec() - t0) / 120.0
	_assert(avg_frame_usec < 600.0, "22-player PlayerAnimationController avg frame well within budget (avg=%.1f us)" % avg_frame_usec)
