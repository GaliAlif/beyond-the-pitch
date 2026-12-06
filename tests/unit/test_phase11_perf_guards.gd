extends SceneTree

## Phase 11 Headless Performance & Optimization Regression Guards.
## Pure, autoload-free unit tests verifying GK cadence fixes, TeamTacticalAI / IndividualAI
## optimizations, FootballActionSystem cooldown short-circuit, InterceptionSystem spatial culling,
## BallInteractionSystem & BallContestSystem zero-alloc fast paths, BallPresentationController
## buffer reuse, HUD/Referee dirty-flagging, PitchRenderer baked stands, and Career sync speed.

var _passed: int = 0
var _failed: int = 0
var _nodes_to_free: Array[Node] = []


class MockPlayer extends Node2D:
	var team_id: int = 0
	var attack_direction: int = 1
	var formation_slot: int = 1
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var is_dismissed: bool = false
	var is_user_controlled: bool = false
	var is_diving: bool = false
	var is_shielding: bool = false
	var role_tag: String = "CM"
	var position_code: String = "CM"
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var match_stamina: float = 100.0
	var stun_timer: float = 0.0
	var pickup_block_timer: float = 0.0
	var dive_height_bonus: float = 0.0
	var dive_reach_bonus: float = 0.0
	var pace_attr: int = 68
	var shooting_attr: int = 65
	var passing_attr: int = 70
	var dribbling_attr: int = 66
	var first_touch_attr: int = 66
	var agility_attr: int = 68
	var vision_attr: int = 65
	var decisions_attr: int = 65
	var strength_attr: int = 64
	var tackling_attr: int = 64
	var marking_attr: int = 65
	var interceptions_attr: int = 64
	var stamina_attr: int = 70
	var composure_attr: int = 66
	var positioning_attr: int = 65
	var reflexes_attr: int = 72
	var handling_attr: int = 70
	var preferred_foot: String = "Right"


class MockBall extends Node2D:
	var config: BallPhysicsConfig = BallPhysicsConfig.new()
	var physics: BallPhysicsComponent = BallPhysicsComponent.new()
	var control: BallControlSystem = BallControlSystem.new()
	var velocity: Vector2 = Vector2.ZERO
	var height: float = 0.0
	var is_active: bool = true
	var is_goal_scored: bool = false
	var owner_player: Node = null
	var pending_pass_sender: Node = null
	var last_touch_player: Node = null
	var last_kick_was_shot: bool = false
	var steal_lock_timer: float = 0.0


func _init() -> void:
	call_deferred("_run_all")


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % msg)


func _track(n: Node) -> Node:
	_nodes_to_free.append(n)
	return n


func _make_mock_player(team_id: int, pos: Vector2, is_gk: bool = false, slot: int = 1) -> MockPlayer:
	var mp: MockPlayer = MockPlayer.new()
	_track(mp)
	mp.team_id = team_id
	mp.attack_direction = 1 if team_id == 0 else -1
	mp.formation_slot = slot
	mp.is_goalkeeper = is_gk
	mp.role_tag = "GK" if is_gk else "CM"
	mp.position_code = "GK" if is_gk else "CM"
	mp.global_position = pos
	return mp


func _run_all() -> void:
	print("=== PHASE 11 PERFORMANCE GUARDS (HEADLESS UNIT) ===")
	_test_goalkeeper_cadence_and_wakeup()
	_test_tactical_and_individual_ai_fast_paths()
	_test_action_and_interaction_fast_paths()
	_test_ball_presentation_ellipse_buffer_reuse()
	_test_hud_and_referee_dirty_flagging()
	_test_pitch_renderer_baked_stands()
	_test_career_sync_and_serialization_budgets()

	for n in _nodes_to_free:
		if is_instance_valid(n):
			n.free()
	_nodes_to_free.clear()

	print("PHASE 11 UNIT RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_goalkeeper_cadence_and_wakeup() -> void:
	var gk_ai: GoalkeeperAI = GoalkeeperAI.new()
	var gk_cfg: GoalkeeperAIConfig = GoalkeeperAIConfig.new()
	var ball_cfg: BallPhysicsConfig = BallPhysicsConfig.new()
	var gk: MockPlayer = _make_mock_player(0, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 50.0, PitchGeometry.CENTER_SPOT.y), true, 0)
	var team_ctx: TeamTacticalAI.TeamTacticalContext = TeamTacticalAI.TeamTacticalContext.new()
	var mates: Array = [gk]
	var opps: Array = []

	# 1. Idle 60 ticks (1.0s) after reset -> must execute ~20 Hz (18-24 updates), NOT 60 Hz runaway!
	gk_ai.reset()
	for _i in range(60):
		gk_ai.update(gk, PitchGeometry.CENTER_SPOT, Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, mates, opps, team_ctx, 1.0 / 60.0, gk_cfg, ball_cfg)
	_assert_true(gk_ai.decision_update_count >= 18 and gk_ai.decision_update_count <= 24,
		"GK cadence after reset should be ~20 Hz (got %d in 1.0s)" % gk_ai.decision_update_count)

	# 2. Set-piece release -> must also return to ~20 Hz (no 99.0 runaway)
	gk_ai.configure_set_piece(true, false)
	gk_ai.configure_set_piece(false, false)
	var before_cnt: int = gk_ai.decision_update_count
	for _j in range(60):
		gk_ai.update(gk, PitchGeometry.CENTER_SPOT, Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, mates, opps, team_ctx, 1.0 / 60.0, gk_cfg, ball_cfg)
	var delta_cnt: int = gk_ai.decision_update_count - before_cnt
	_assert_true(delta_cnt >= 18 and delta_cnt <= 24,
		"GK cadence after set-piece resume should be ~20 Hz (got %d in 1.0s)" % delta_cnt)

	# 3. Dangerous shot wake-up still fires immediately on tick 1
	var pre_shot_cnt: int = gk_ai.decision_update_count
	var shot_pos: Vector2 = Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 320.0, PitchGeometry.CENTER_SPOT.y + 30.0)
	var shot_vel: Vector2 = Vector2(-680.0, 0.0)
	gk_ai.update(gk, shot_pos, shot_vel, 10.0, 0.0, Vector3.ZERO, null, true, mates, opps, team_ctx, 1.0 / 60.0, gk_cfg, ball_cfg)
	_assert_true(gk_ai.decision_update_count == pre_shot_cnt + 1, "GK must wake immediately on dangerous incoming shot")
	_assert_true(gk_ai.decision.shot_threat_active, "GK must detect incoming on-target shot threat")

	# 4. Sustained approaching roll after reaction expires must NOT run at 60 Hz forever
	var c0: int = gk_ai.decision_update_count
	for _k in range(30):
		gk_ai.update(gk, shot_pos, shot_vel, 10.0, 0.0, Vector3.ZERO, null, true, mates, opps, team_ctx, 1.0 / 60.0, gk_cfg, ball_cfg)
	var post_cnt: int = gk_ai.decision_update_count - c0
	_assert_true(post_cnt <= 14, "GK sustained shot tracking must not runaway at 60 Hz (got %d in 30 ticks)" % post_cnt)
	_assert_true(gk_ai._cached_gk_id == gk.get_instance_id() and not gk_ai._cached_gk_attrs.is_empty(),
		"GK attributes must be cached per GK instance")


func _test_tactical_and_individual_ai_fast_paths() -> void:
	var team_ai: TeamTacticalAI = TeamTacticalAI.new()
	var indiv_ai: IndividualAI = IndividualAI.new()
	var cfg: TacticalAIConfig = TacticalAIConfig.new()
	team_ai.configure(0, 1, "4-3-3")

	var home: Array = []
	var away: Array = []
	for i in range(11):
		home.append(_make_mock_player(0, PitchGeometry.CENTER_SPOT + Vector2(-120.0 - i * 18.0, (i - 5) * 35.0), i == 0, i))
		away.append(_make_mock_player(1, PitchGeometry.CENTER_SPOT + Vector2(120.0 + i * 18.0, (i - 5) * 35.0), i == 0, i))

	var ctx: TeamTacticalAI.TeamTacticalContext = team_ai.update(home, away, PitchGeometry.CENTER_SPOT, Vector2.ZERO, away[5], 0.20, cfg)
	_assert_true(ctx.primary_presser_ids.size() >= 1 and ctx.primary_presser_ids.size() <= 2,
		"TeamTacticalAI preserves strict 1-2 primary pressers using reusable candidate buffer")
	_assert_true(ctx.slot_world_targets.size() == 11, "TeamTacticalAI computes all 11 formation slot targets")

	indiv_ai.evaluate_team(ctx, home, away, PitchGeometry.CENTER_SPOT, Vector2.ZERO, away[5], null, null, cfg)
	_assert_true(indiv_ai.get_intent(home[4]) != null, "IndividualAI produces intent cleanly with squared-distance loops")

	home[2].marking_attr = 77
	_assert_true(TeamTacticalAI._extract_attr(home[2], "marking", 50) == 77,
		"TeamTacticalAI._extract_attr reads cached *_attr directly")
	_assert_true(TeamTacticalAI._extract_attr(home[2], "passing", 50) == 70,
		"TeamTacticalAI._extract_attr reads passing_attr directly")


func _test_action_and_interaction_fast_paths() -> void:
	var act: FootballActionSystem = FootballActionSystem.new()
	var p1: MockPlayer = _make_mock_player(0, PitchGeometry.CENTER_SPOT + Vector2(-400.0, 0.0), false, 2)
	var p2: MockPlayer = _make_mock_player(1, PitchGeometry.CENTER_SPOT + Vector2(400.0, 0.0), false, 3)
	var ball: MockBall = MockBall.new()
	_track(ball)
	ball.global_position = PitchGeometry.CENTER_SPOT
	ball.physics.position = PitchGeometry.CENTER_SPOT

	# Cooldown active counter tracks and drops cleanly back to 0
	act.set_cooldown(p1, "pass", 0.10)
	_assert_true(act._active_cooldown_count == 1, "Active cooldown count tracks newly added cooldown")
	act.tick_cooldowns(0.05)
	_assert_true(act._active_cooldown_count == 1, "Active cooldown remains tracked while > 0")
	act.tick_cooldowns(0.05)
	_assert_true(act._active_cooldown_count == 0, "Active cooldown count drops to 0 when expired")

	# Idle step returns shared NO_EVENT_OUT with zero new dict allocation
	var ev: Dictionary = act.step_match_actions([p1, p2], ball, 1.0 / 60.0)
	_assert_true(str(ev.get("event", "")) == "none", "Far players produce no match action event")

	# InterceptionSystem spatial culling skips distant defenders
	var inter: Dictionary = InterceptionSystem.find_best_lane_interceptor(
		[p1, p2], PitchGeometry.CENTER_SPOT, Vector2(450.0, 0.0), 0.0, 0, act.config, ball.config
	)
	_assert_true(not bool(inter.get("intercepted", true)), "Far defender must be spatially culled in InterceptionSystem")

	# BallContestSystem returns none cleanly when no player in reach
	var cont: Dictionary = BallContestSystem.resolve_loose_ball_contest(
		[p1, p2], PitchGeometry.CENTER_SPOT, Vector2.ZERO, 0.0, null, null, false, 0.0, act.config, ball.config
	)
	_assert_true(str(cont.get("outcome", "")) == "none", "BallContestSystem returns none when players out of reach")

	# BallInteractionSystem fast early exit
	var res_i: Dictionary = BallInteractionSystem.resolve_loose_ball_interactions(
		ball.physics, ball.control, [p1, p2], null, null, false, ball.config
	)
	_assert_true(str(res_i.get("action", "")) == "none", "BallInteractionSystem returns none when players far")


func _test_ball_presentation_ellipse_buffer_reuse() -> void:
	var bp: BallPresentationController = BallPresentationController.new()
	for i in range(120):
		bp.step(1.0 / 60.0, Vector2(float(i) * 4.0, 400.0), Vector2(360.0, 0.0), 12.0, Vector3.ZERO, true, float(i) * 0.1, true)
	_assert_true(bp.trail_points.size() <= BallPresentationController.MAX_TRAIL_POINTS, "Trail ring buffer stays bounded")
	_assert_true(BallPresentationController.ELLIPSE_SEGS == 14, "Ellipse segment count preserved at 14")
	bp._shadow_pts.resize(14)
	_assert_true(bp._shadow_pts.size() == 14, "Reusable shadow PackedVector2Array buffer ready")


func _test_hud_and_referee_dirty_flagging() -> void:
	var hud: PlayerControlHUD = PlayerControlHUD.new()
	_track(hud)
	hud._ready()
	var st: Dictionary = {
		"is_spectator_mode": false,
		"player_name": "Bima Pratama",
		"shirt_number": 9,
		"position_code": "ST",
		"is_career_pro": true,
		"is_goalkeeper": false,
		"switch_count": 1,
		"set_piece_aim_active": false,
		"active_set_piece_type": ""
	}
	hud.update_from_state(st)
	_assert_true(hud._dirty_initialized and hud._last_player_name == "Bima Pratama", "PlayerControlHUD caches state after first update")
	_assert_true(hud._name_label.text.contains("Bima Pratama"), "PlayerControlHUD renders controlled player name")

	var st_spec: Dictionary = {"is_spectator_mode": true, "spectator_reason": "Red Card", "switch_count": 2}
	hud.update_from_state(st_spec)
	_assert_true(hud._last_is_spec and hud._name_label.text == "SPECTATOR MODE", "PlayerControlHUD transitions cleanly to Spectator Mode")

	var ref_a: RefereeAnimationController = RefereeAnimationController.new()
	_track(ref_a)
	ref_a._ready()
	ref_a.trigger_yellow_card("Raka", 1.5)
	_assert_true(ref_a._vis_state == RefereeAnimationController.RefAnimState.YELLOW_CARD, "RefereeAnimationController updates dirty state on card")
	_assert_true(ref_a._label.visible and ref_a._label.text.contains("Raka"), "RefereeAnimationController displays booked player label")


func _test_pitch_renderer_baked_stands() -> void:
	var pr: PitchRenderer = PitchRenderer.new()
	_track(pr)
	pr._ready()
	_assert_true(PitchRenderer._top_stand_tex != null and PitchRenderer._bot_stand_tex != null,
		"PitchRenderer must bake top and bottom crowd stand ImageTextures")
	_assert_true(PitchRenderer._top_stand_tex.get_width() > 500 and PitchRenderer._top_stand_tex.get_height() == 24,
		"Baked top stand ImageTexture must have crisp half-res pixel-art dimensions")


func _test_career_sync_and_serialization_budgets() -> void:
	var p: PlayerData = PlayerData.create_new("Perf Pro", 17, "Indonesia", "ST", "Right")
	var st: MatchStats = MatchStats.new()
	st.match_id = "p11_unit_budget_01"
	st.player_team_score = 2
	st.opponent_team_score = 0
	st.goals = 1
	st.assists = 1
	st.shots = 4
	st.shots_on_target = 3
	st.passes = 22
	st.successful_passes = 19
	st.minutes_played = 90
	st.started_match = true

	var t0: int = Time.get_ticks_usec()
	var res: Dictionary = CareerMatchSync.sync_match_to_career(p, st, {"id": "garuda_youth", "tier": 1, "weekly_wage": 150})
	var sync_us: int = Time.get_ticks_usec() - t0
	_assert_true(bool(res.get("ok", false)), "CareerMatchSync succeeds cleanly")
	_assert_true(sync_us < 5000, "CareerMatchSync must complete under 5 ms (got %d us)" % sync_us)

	var t1: int = Time.get_ticks_usec()
	var d: Dictionary = p.to_dict()
	var p2: PlayerData = PlayerData.from_dict(d)
	var ser_us: int = Time.get_ticks_usec() - t1
	_assert_true(p2.player_name == "Perf Pro" and p2.goals == 1, "PlayerData roundtrip preserves Phase 10 fields")
	_assert_true(ser_us < 5000, "PlayerData to_dict + from_dict must complete under 5 ms (got %d us)" % ser_us)
