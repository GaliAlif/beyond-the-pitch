extends SceneTree

## Phase 7 Headless Unit Test Suite — Modular Referee & Match Rules System
## Covers all 25 required categories deterministically, autoload-free, with zero leaks.

var _passed: int = 0
var _failed: int = 0


class MockPlayer extends Node2D:
	var player_id: String = ""
	var display_name: String = "Player"
	var team_id: int = 0
	var attack_direction: int = 1
	var formation_slot: int = 0
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var is_dismissed: bool = false
	var is_user_controlled: bool = false
	var position_code: String = "CM"
	var role_tag: String = "CM"
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var match_stamina: float = 100.0
	var pace_attr: int = 64
	var stamina_attr: int = 72
	var shooting_attr: int = 62
	var passing_attr: int = 62
	var dribbling_attr: int = 60
	var first_touch_attr: int = 60
	var vision_attr: int = 60
	var strength_attr: int = 64
	var tackling_attr: int = 62
	var interceptions_attr: int = 60
	var agility_attr: int = 65
	var reflexes_attr: int = 72
	var handling_attr: int = 70
	var positioning_attr: int = 70
	var composure_attr: int = 66
	var decisions_attr: int = 66
	var preferred_foot: String = "Right"
	var yellow_cards_received: int = 0
	var has_red_card: bool = false
	var player_data: PlayerData = null
	var movement: PlayerMovementComponent = PlayerMovementComponent.new()

	func mark_dismissed() -> void:
		is_dismissed = true
		has_red_card = true
		velocity = Vector2.ZERO
		visible = false


class MockBall extends Node2D:
	var physics: BallPhysicsComponent = BallPhysicsComponent.new()
	var owner_player: Node = null
	var is_active: bool = false
	var is_goal_scored: bool = false
	var last_kick_was_shot: bool = false
	var pending_pass_sender: Node = null
	var last_kicker: Node = null
	var last_kick_dir: Vector2 = Vector2.ZERO

	func release_owner() -> void:
		owner_player = null

	func set_owner_player(p: Node, _force: bool = true) -> void:
		owner_player = p

	func kick(dir: Vector2, power: float, kicker: Node, is_shot: bool = false, is_pass: bool = false, vz: float = 0.0) -> void:
		owner_player = null
		last_kicker = kicker
		last_kick_dir = dir.normalized()
		last_kick_was_shot = is_shot
		pending_pass_sender = kicker if is_pass else null
		physics.apply_impulse(dir.normalized() * power, vz, Vector3.ZERO, 0.0, BallPhysicsConfig.new())


func _initialize() -> void:
	print("=== BEYOND THE PITCH: Phase 7 Modular Referee & Match Rules Unit Tests ===")

	_test_01_match_state_initialization()
	_test_02_legal_and_illegal_transitions()
	_test_03_whistle_and_stoppage()
	_test_04_tackle_foul_detection()
	_test_05_dangerous_tackle()
	_test_06_advantage_rule()
	_test_07_yellow_card()
	_test_08_second_yellow_card()
	_test_09_direct_red_card()
	_test_10_player_dismissal()
	_test_11_offside_position()
	_test_12_offside_active_involvement()
	_test_13_offside_level_defender_edge_case()
	_test_14_offside_halfway_line_edge_case()
	_test_15_kickoff_restart()
	_test_16_throw_in_restart()
	_test_17_corner_restart()
	_test_18_goal_kick_restart()
	_test_19_direct_free_kick()
	_test_20_indirect_free_kick()
	_test_21_penalty_restart()
	_test_22_set_piece_formation()
	_test_23_goalkeeper_set_piece_integration()
	_test_24_return_to_live_state()
	_test_25_full_11v11_regression()

	print("=== Phase 7 Unit Test Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		printerr("  [FAIL] " + msg)


func _make_player(id_str: String, pos: Vector2, team: int, atk: int, is_gk: bool = false, code: String = "CM") -> MockPlayer:
	var p := MockPlayer.new()
	p.player_id = id_str
	p.display_name = id_str
	p.global_position = pos
	p.team_id = team
	p.attack_direction = atk
	p.is_goalkeeper = is_gk
	p.position_code = code
	p.role_tag = code
	p.facing_dir = Vector2(float(atk), 0.0)
	return p


func _build_11v11_teams(home_form_id: String = "4-3-3", away_form_id: String = "4-4-2") -> Dictionary:
	var hf: FormationData = FormationData.get_formation(home_form_id)
	var af: FormationData = FormationData.get_formation(away_form_id)
	var hr: TeamRoster = TeamRoster.build_for_club(0, {"name": "Home FC", "rating": 72}, hf.id, 1, null)
	var ar: TeamRoster = TeamRoster.build_for_club(1, {"name": "Away FC", "rating": 72}, af.id, -1, null)
	var home: Array = []
	var away: Array = []
	var all_p: Array = []
	for e in hr.starters:
		var p: MockPlayer = _make_player(e.player_id, hf.get_slot_world_position(e.formation_slot, 1), 0, 1, e.is_goalkeeper, e.position)
		p.formation_slot = e.formation_slot
		p.player_data = e.player_data
		p.shooting_attr = e.player_data.shooting
		home.append(p)
		all_p.append(p)
	for e in ar.starters:
		var p: MockPlayer = _make_player(e.player_id, af.get_slot_world_position(e.formation_slot, -1), 1, -1, e.is_goalkeeper, e.position)
		p.formation_slot = e.formation_slot
		p.player_data = e.player_data
		p.shooting_attr = e.player_data.shooting
		away.append(p)
		all_p.append(p)
	return {"home": home, "away": away, "all": all_p}


func _free_list(arr: Array) -> void:
	for item in arr:
		if item is Node and is_instance_valid(item):
			(item as Node).free()


func _test_01_match_state_initialization() -> void:
	var rules := MatchRulesSystem.new()
	_check(rules.state == MatchRulesSystem.FlowState.KICKOFF and not rules.is_live_action_allowed(), "1: MatchRulesSystem initializes in KICKOFF with live actions disabled")
	_check(rules.current_half == 1 and not rules.half_time_completed, "1: MatchRulesSystem starts in First Half")


func _test_02_legal_and_illegal_transitions() -> void:
	var rules := MatchRulesSystem.new()
	var illegal_kickoff_to_pen: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.PENALTY, "bad")
	_check(not bool(illegal_kickoff_to_pen["ok"]) and rules.state == MatchRulesSystem.FlowState.KICKOFF, "2: Illegal KICKOFF -> PENALTY transition blocked cleanly")

	var ok_live: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.LIVE, "start")
	var ok_ht: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.HALF_TIME, "ht")
	var ok_ko2: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.KICKOFF, "2nd_half")
	var ok_live2: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.LIVE, "live_2")
	var ok_ft: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.FULL_TIME, "end")
	var illegal_after_ft: Dictionary = rules.transition_to(MatchRulesSystem.FlowState.LIVE, "reopen")
	_check(
		bool(ok_live["ok"]) and bool(ok_ht["ok"]) and bool(ok_ko2["ok"]) and bool(ok_live2["ok"]) and bool(ok_ft["ok"])
		and rules.current_half == 2 and not bool(illegal_after_ft["ok"]),
		"2: Full legal match lifecycle KICKOFF -> LIVE -> HALF_TIME -> KICKOFF(H2) -> LIVE -> FULL_TIME enforced and terminal FULL_TIME sealed"
	)


func _test_03_whistle_and_stoppage() -> void:
	var cfg := RefereeConfig.new()
	var rules := MatchRulesSystem.new()
	var ref := RefereeSystem.new()
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "start")
	var ch: MockPlayer = _make_player("def_1", Vector2(1100, 700), 1, -1, false, "CB")
	var vi: MockPlayer = _make_player("att_1", Vector2(1118, 700), 0, 1, false, "ST")
	ch.velocity = Vector2(240, 0)
	vi.facing_dir = Vector2.RIGHT

	var t_res := {"outcome": "resisted", "slide_dir": Vector2.RIGHT, "slide_speed": 320.0, "foul_risk": 0.65}
	var sub: Dictionary = ref.submit_tackle_challenge(ch, vi, t_res, Vector2(1124, 700), null, true, cfg)
	_check(str(sub["event"]) == "foul_queued" and ref.decision_delay_timer > 0.0, "3: Foul queues bounded referee decision delay before whistle")

	# Before delay expires, no whistle yet
	var mid_ev: Dictionary = ref.step(cfg.decision_delay_seconds * 0.4, Vector2(1124, 700), null, {0: 1, 1: -1}, cfg)
	_check(str(mid_ev["event"]) == "none", "3: Whistle waits until bounded referee decision delay elapses")

	# After delay expires, whistle fires -> stoppage blocks live actions
	var final_ev: Dictionary = ref.step(cfg.decision_delay_seconds, Vector2(1124, 700), null, {0: 1, 1: -1}, cfg)
	rules.transition_to(MatchRulesSystem.FlowState.FOUL, "whistle")
	_check(str(final_ev["event"]) == "whistle_foul" and ref.total_whistles == 1 and not rules.is_live_action_allowed(), "3: Whistle fires after delay and stoppage prevents live actions")
	ch.free()
	vi.free()


func _test_04_tackle_foul_detection() -> void:
	var cfg := RefereeConfig.new()
	var ch: MockPlayer = _make_player("def_1", Vector2(1200, 700), 1, -1, false, "CB")
	var vi: MockPlayer = _make_player("att_1", Vector2(1180, 700), 0, 1, false, "ST")
	vi.facing_dir = Vector2.RIGHT

	# Clean front-on ball-first standing tackle -> NOT a foul
	var clean_res := {"outcome": "won_clean", "lunge_dir": Vector2.LEFT, "lunge_speed": 220.0, "foul_risk": 0.08}
	var clean_eval: Dictionary = FoulDetectionSystem.evaluate_tackle_challenge(ch, vi, clean_res, Vector2(1190, 700), false, cfg)
	_check(not bool(clean_eval["is_foul"]) and bool(clean_eval["ball_first"]), "4: Clean ball-first front tackle is legal (no false foul)")

	# Late missed sliding tackle contacting player from behind -> FOUL
	ch.global_position = Vector2(1160, 700)
	ch.velocity = Vector2(260, 0)
	var foul_res := {"outcome": "resisted", "slide_dir": Vector2.RIGHT, "slide_speed": 310.0, "foul_risk": 0.58}
	var foul_eval: Dictionary = FoulDetectionSystem.evaluate_tackle_challenge(ch, vi, foul_res, Vector2(1195, 700), true, cfg)
	_check(bool(foul_eval["is_foul"]) and not bool(foul_eval["ball_first"]), "4: Late player-first sliding tackle detected as foul")

	# Illegal contact on ball-holding goalkeeper -> FOUL
	var gk: MockPlayer = _make_player("home_gk", Vector2(200, 800), 0, 1, true, "GK")
	ch.global_position = Vector2(218, 800)
	var gk_eval: Dictionary = FoulDetectionSystem.evaluate_tackle_challenge(ch, gk, {"reason": "goalkeeper_protected"}, Vector2(205, 800), false, cfg)
	_check(bool(gk_eval["is_foul"]) and str(gk_eval["foul_type"]) == "gk_illegal_contact", "4: Illegal challenge on ball-holding goalkeeper detected as foul")

	# Handball explicitly reports unsupported (never pretends to detect nonexistent hand collider)
	var hb: Dictionary = FoulDetectionSystem.evaluate_handball(vi, Vector2(1180, 700), 22.0)
	_check(not bool(hb["supported"]) and not bool(hb["is_foul"]), "4: Handball honestly reports unsupported without fabricated collider data")

	ch.free()
	vi.free()
	gk.free()


func _test_05_dangerous_tackle() -> void:
	var cfg := RefereeConfig.new()
	var ch: MockPlayer = _make_player("def_reckless", Vector2(1080, 700), 1, -1, false, "CB")
	var vi: MockPlayer = _make_player("att_1", Vector2(1108, 700), 0, 1, false, "ST")
	ch.velocity = Vector2(345, 0)
	vi.facing_dir = Vector2.RIGHT
	var t_res := {"outcome": "resisted", "slide_dir": Vector2.RIGHT, "slide_speed": 360.0, "foul_risk": 0.78}
	var eval: Dictionary = FoulDetectionSystem.evaluate_tackle_challenge(ch, vi, t_res, Vector2(1122, 700), true, cfg)
	_check(
		bool(eval["is_foul"]) and bool(eval["is_dangerous"]) and str(eval["foul_type"]) == "dangerous_tackle" and float(eval["severity"]) >= cfg.direct_red_severity_threshold,
		"5: High-speed missed slide from behind classified as dangerous tackle (sev=%.2f)" % float(eval["severity"])
	)
	ch.free()
	vi.free()


func _test_06_advantage_rule() -> void:
	var cfg := RefereeConfig.new()
	var ref := RefereeSystem.new()
	var ch: MockPlayer = _make_player("def_1", Vector2(1100, 700), 1, -1, false, "CB")
	var vi: MockPlayer = _make_player("att_1", Vector2(1120, 700), 0, 1, false, "ST")
	var mate: MockPlayer = _make_player("att_2", Vector2(1160, 700), 0, 1, false, "RW")
	ch.velocity = Vector2(220, 0)
	vi.facing_dir = Vector2.RIGHT

	# Moderate sliding foul while fouled team keeps possession -> Advantage played!
	var t_res := {"outcome": "resisted", "slide_dir": Vector2(0.7, 0.7).normalized(), "slide_speed": 265.0, "foul_risk": 0.50}
	var sub: Dictionary = ref.submit_tackle_challenge(ch, vi, t_res, Vector2(1130, 700), mate, true, cfg)
	_check(str(sub["event"]) == "advantage_played" and ref.advantage_active, "6: Non-red foul with retained possession triggers Advantage rule")

	# Case 6a: Possession lost immediately -> Referee recalls original foul!
	var recall: Dictionary = ref.step(0.20, Vector2(1140, 700), ch, {0: 1, 1: -1}, cfg)
	_check(str(recall["event"]) == "whistle_foul" and bool(recall.get("recalled_advantage", false)), "6: Losing possession during advantage window recalls original foul cleanly")

	# Case 6b: Fouled team advances >= advantage_min_gain_distance -> Advantage completes without stopping play!
	ref.reset()
	ref.submit_tackle_challenge(ch, vi, t_res, Vector2(1130, 700), mate, true, cfg)
	var adv_done: Dictionary = ref.step(0.25, Vector2(1130.0 + cfg.advantage_min_gain_distance + 20.0, 700), mate, {0: 1, 1: -1}, cfg)
	_check(str(adv_done["event"]) == "advantage_completed" and not ref.advantage_active and ref.total_whistles == 0, "6: Clear forward gain completes advantage without interrupting play")

	ch.free()
	vi.free()
	mate.free()


func _test_07_yellow_card() -> void:
	var ref := RefereeSystem.new()
	var p: MockPlayer = _make_player("away_04_cb", Vector2(1100, 700), 1, -1, false, "CB")
	var ev: Dictionary = ref.issue_card(p, "yellow", "reckless_challenge")
	_check(str(ev["card"]) == "yellow" and not bool(ev["dismissed"]) and ref.get_yellow_count(p.player_id) == 1 and p.yellow_cards_received == 1, "7: Yellow card booked cleanly without dismissing player")
	p.free()


func _test_08_second_yellow_card() -> void:
	var ref := RefereeSystem.new()
	var p: MockPlayer = _make_player("away_04_cb", Vector2(1100, 700), 1, -1, false, "CB")
	ref.issue_card(p, "yellow", "first_foul")
	var ev2: Dictionary = ref.issue_card(p, "yellow", "second_foul")
	_check(
		str(ev2["card"]) == "second_yellow_red" and bool(ev2["dismissed"]) and ref.get_yellow_count(p.player_id) == 2 and ref.is_player_dismissed(p.player_id),
		"8: Second yellow card automatically escalates to red card and dismissal"
	)
	p.free()


func _test_09_direct_red_card() -> void:
	var ref := RefereeSystem.new()
	var p: MockPlayer = _make_player("away_05_cb", Vector2(1100, 700), 1, -1, false, "CB")
	var ev: Dictionary = ref.issue_card(p, "direct_red", "dangerous_slide_from_behind")
	_check(str(ev["card"]) == "direct_red" and bool(ev["dismissed"]) and ref.is_player_dismissed(p.player_id) and p.has_red_card, "9: Direct red card dismisses player immediately")
	p.free()


func _test_10_player_dismissal() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var home: Array = teams["home"]
	var away: Array = teams["away"]
	var all_p: Array = teams["all"]
	var ref := RefereeSystem.new()

	var target: MockPlayer = away[4] as MockPlayer
	var orig_career_data: PlayerData = target.player_data
	var orig_ovr: int = orig_career_data.calculate_overall()

	ref.issue_card(target, "direct_red", "violent_tackle")
	var res: Dictionary = ref.apply_player_dismissal(target, all_p, home, away)
	_check(
		bool(res["ok"]) and target.is_dismissed and not target.visible
		and away.size() == 10 and home.size() == 11 and all_p.size() == 21
		and orig_career_data.calculate_overall() == orig_ovr,
		"10: Dismissed player leaves active match roster (11v10, 21 active) while preserving career PlayerData intact"
	)

	# Verify TeamTacticalAI adapts shape for 10-man defending roster
	var tactical := TeamTacticalAI.new()
	tactical.configure(1, -1, "4-4-2")
	var t_cfg := TacticalAIConfig.new()
	tactical.update(away, home, PitchGeometry.CENTER_SPOT, Vector2.ZERO, home[9], 0.2, t_cfg, null)
	_check(tactical.context.active_player_count == 10, "10: TeamTacticalAI recognizes 10-man active count and adapts formation shape")

	target.free()
	_free_list(all_p)


func _test_11_offside_position() -> void:
	var cfg := RefereeConfig.new()
	var off := OffsideSystem.new()
	var passer: MockPlayer = _make_player("h_cm", Vector2(1400, 700), 0, 1, false, "CM")
	var striker_off: MockPlayer = _make_player("h_st", Vector2(1980, 700), 0, 1, false, "ST")
	var opp_gk: MockPlayer = _make_player("a_gk", Vector2(2290, 800), 1, -1, true, "GK")
	var opp_cb: MockPlayer = _make_player("a_cb", Vector2(1900, 720), 1, -1, false, "CB")

	var snap: Dictionary = off.record_pass_snapshot(passer, passer.global_position, [passer, striker_off], [opp_gk, opp_cb], 1, cfg)
	_check(bool(snap["snapshot_active"]) and off.is_player_flagged(striker_off), "11: Pass snapshot flags attacker ahead of ball & second-last opponent in opponent half")

	# Standing in offside position alone (ball far away, untouched) MUST NOT call offside!
	var passive_ev: Dictionary = off.evaluate_active_involvement(Vector2(1550, 700), null, passer, [opp_gk, opp_cb], cfg)
	_check(not bool(passive_ev["is_offside"]), "11: Standing in offside position alone does NOT trigger offside call")

	for n in [passer, striker_off, opp_gk, opp_cb]:
		n.free()


func _test_12_offside_active_involvement() -> void:
	var cfg := RefereeConfig.new()
	var off := OffsideSystem.new()
	var passer: MockPlayer = _make_player("h_cm", Vector2(1400, 700), 0, 1, false, "CM")
	var striker_off: MockPlayer = _make_player("h_st", Vector2(1980, 700), 0, 1, false, "ST")
	var opp_gk: MockPlayer = _make_player("a_gk", Vector2(2290, 800), 1, -1, true, "GK")
	var opp_cb: MockPlayer = _make_player("a_cb", Vector2(1900, 720), 1, -1, false, "CB")

	off.record_pass_snapshot(passer, passer.global_position, [passer, striker_off], [opp_gk, opp_cb], 1, cfg)
	# Flagged striker receives/touches the pass -> OFFSIDE called with indirect free kick at snapshot spot!
	var act_ev: Dictionary = off.evaluate_active_involvement(striker_off.global_position, striker_off, striker_off, [opp_gk, opp_cb], cfg)
	_check(
		bool(act_ev["is_offside"]) and act_ev["offender"] == striker_off
		and str(act_ev["restart_type"]) == "indirect_free_kick" and int(act_ev["awarded_team_id"]) == 1,
		"12: Flagged attacker touching pass triggers OFFSIDE with indirect free kick to defending team"
	)

	# Opponent deliberate control clears offside snapshot cleanly
	off.record_pass_snapshot(passer, passer.global_position, [passer, striker_off], [opp_gk, opp_cb], 1, cfg)
	var opp_ev: Dictionary = off.evaluate_active_involvement(opp_cb.global_position, opp_cb, opp_cb, [opp_gk, opp_cb], cfg)
	_check(not bool(opp_ev["is_offside"]) and not off.snapshot_active, "12: Opponent deliberate ball control resets offside snapshot cleanly")

	for n in [passer, striker_off, opp_gk, opp_cb]:
		n.free()


func _test_13_offside_level_defender_edge_case() -> void:
	var cfg := RefereeConfig.new()
	var level_ok: bool = not OffsideSystem.is_in_offside_position(Vector2(1900.0, 700.0), Vector2(1500.0, 700.0), 1900.0, 1, cfg)
	var within_tol_ok: bool = not OffsideSystem.is_in_offside_position(Vector2(1903.0, 700.0), Vector2(1500.0, 700.0), 1900.0, 1, cfg)
	var clearly_ahead: bool = OffsideSystem.is_in_offside_position(Vector2(1912.0, 700.0), Vector2(1500.0, 700.0), 1900.0, 1, cfg)
	_check(level_ok and within_tol_ok and clearly_ahead, "13: Attacker level with second-last defender (within tolerance) is ONSIDE; clearly ahead is OFFSIDE")


func _test_14_offside_halfway_line_edge_case() -> void:
	var cfg := RefereeConfig.new()
	var half_x: float = PitchGeometry.CENTER_SPOT.x
	# Attacker in own half or on halfway line even ahead of all opponents -> ONSIDE!
	var own_half_onside: bool = not OffsideSystem.is_in_offside_position(Vector2(half_x - 30.0, 700.0), Vector2(half_x - 120.0, 700.0), half_x - 50.0, 1, cfg)
	var on_line_onside: bool = not OffsideSystem.is_in_offside_position(Vector2(half_x, 700.0), Vector2(half_x - 100.0, 700.0), half_x - 40.0, 1, cfg)
	_check(own_half_onside and on_line_onside, "14: Attacker in own half or directly on halfway line is always ONSIDE")


func _test_15_kickoff_restart() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var setup: Dictionary = SetPieceSystem.build_setup("kickoff", 0, PitchGeometry.CENTER_SPOT, teams["home"], teams["away"], cfg)
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var all_def_clear: bool = true
	for p in teams["away"]:
		var pos: Vector2 = pos_map[p.get_instance_id()] as Vector2
		if pos.x < PitchGeometry.CENTER_SPOT.x or pos.distance_to(PitchGeometry.CENTER_SPOT) < cfg.kickoff_opponent_radius - 1.0:
			all_def_clear = false
	_check(
		(setup["ball_spot"] as Vector2).is_equal_approx(PitchGeometry.CENTER_SPOT) and all_def_clear and setup["taker"] != null,
		"15: Kickoff positions ball at center spot and keeps all defenders in own half outside center circle"
	)
	_free_list(teams["all"])


func _test_16_throw_in_restart() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var spot := Vector2(1320.0, PitchGeometry.PITCH_RECT.position.y)
	var setup: Dictionary = SetPieceSystem.build_setup("throw_in", 0, spot, teams["home"], teams["away"], cfg)
	var ball_spot: Vector2 = setup["ball_spot"] as Vector2
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var opp_clear: bool = true
	for p in teams["away"]:
		if not p.is_goalkeeper and (pos_map[p.get_instance_id()] as Vector2).distance_to(ball_spot) < cfg.throw_in_opponent_min_dist - 1.0:
			opp_clear = false
	_check(
		absf(ball_spot.y - (PitchGeometry.PITCH_RECT.position.y + 4.0)) < 1.0 and opp_clear and setup["taker"] != null,
		"16: Throw-in places ball on touchline with legal opponent stand-off distance"
	)
	_free_list(teams["all"])


func _test_17_corner_restart() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var setup: Dictionary = SetPieceSystem.build_setup("corner", 0, PitchGeometry.CORNER_TOP_RIGHT, teams["home"], teams["away"], cfg)
	var ball_spot: Vector2 = setup["ball_spot"] as Vector2
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var opp_clear: bool = true
	for p in teams["away"]:
		if (pos_map[p.get_instance_id()] as Vector2).distance_to(ball_spot) < cfg.corner_opponent_min_dist - 1.0:
			opp_clear = false
	_check(
		ball_spot.is_equal_approx(PitchGeometry.CORNER_TOP_RIGHT) and opp_clear and int(setup["kick_type"]) == int(BallTrajectory.KickType.LOFTED_PASS),
		"17: Corner kick positions ball on exact corner flag with box shape & legal opponent stand-off"
	)
	_free_list(teams["all"])


func _test_18_goal_kick_restart() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var setup: Dictionary = SetPieceSystem.build_setup("goal_kick", 0, PitchGeometry.LEFT_GOAL_CENTER, teams["home"], teams["away"], cfg)
	var ball_spot: Vector2 = setup["ball_spot"] as Vector2
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var all_opp_outside: bool = true
	for p in teams["away"]:
		if PitchGeometry.LEFT_PENALTY_RECT.has_point(pos_map[p.get_instance_id()] as Vector2):
			all_opp_outside = false
	_check(
		PitchGeometry.LEFT_GOAL_AREA_RECT.has_point(ball_spot) and (setup["taker"] as MockPlayer).is_goalkeeper and all_opp_outside,
		"18: Goal kick places ball in 6-yard box with GK taker and all opponents strictly outside penalty area"
	)
	_free_list(teams["all"])


func _test_19_direct_free_kick() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var spot := Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 110.0, PitchGeometry.CENTER_SPOT.y - 60.0)
	var setup: Dictionary = SetPieceSystem.build_setup("direct_free_kick", 0, spot, teams["home"], teams["away"], cfg)
	var wall: Array = setup["wall_players"] as Array
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var wall_legal: bool = wall.size() >= 2
	for wp in wall:
		if (pos_map[wp.get_instance_id()] as Vector2).distance_to(spot) < cfg.free_kick_wall_distance - 2.0:
			wall_legal = false
	_check(bool(setup["is_direct"]) and wall_legal, "19: Direct free kick builds legal defensive wall (%d players) at >= %.0f distance" % [wall.size(), cfg.free_kick_wall_distance])
	_free_list(teams["all"])


func _test_20_indirect_free_kick() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var rules := MatchRulesSystem.new()
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "live")
	var ball := MockBall.new()
	var ctrl := MatchRestartController.new()
	var spot := Vector2(1720.0, 680.0)
	var setup: Dictionary = ctrl.begin_restart("indirect_free_kick", 0, spot, teams["home"], teams["away"], ball, rules, null, cfg)
	var res: Dictionary = ctrl.step_restart(cfg.restart_setup_duration + 0.1, teams["home"], teams["away"], ball, rules, null, true)
	_check(
		not bool(setup["is_direct"]) and bool(res["executed"]) and ctrl.indirect_touch_required,
		"20: Indirect free kick executes pass and enforces second-touch requirement until another player touches ball"
	)
	ctrl.notify_ball_touch(teams["home"][1])
	_check(not ctrl.indirect_touch_required, "20: Second player touch clears indirect free-kick restriction cleanly")
	ball.free()
	_free_list(teams["all"])


func _test_21_penalty_restart() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var setup: Dictionary = SetPieceSystem.build_setup("penalty", 0, PitchGeometry.RIGHT_PENALTY_SPOT, teams["home"], teams["away"], cfg)
	var ball_spot: Vector2 = setup["ball_spot"] as Vector2
	var taker: MockPlayer = setup["taker"] as MockPlayer
	var def_gk: MockPlayer = setup["defending_gk"] as MockPlayer
	var pos_map: Dictionary = setup["positions"] as Dictionary
	var gk_pos: Vector2 = pos_map[def_gk.get_instance_id()] as Vector2
	var others_outside: bool = true
	for p in teams["all"]:
		if p == taker or p == def_gk:
			continue
		if PitchGeometry.RIGHT_PENALTY_RECT.has_point(pos_map[p.get_instance_id()] as Vector2):
			others_outside = false
	_check(
		ball_spot.is_equal_approx(PitchGeometry.RIGHT_PENALTY_SPOT)
		and absf(gk_pos.x - (PitchGeometry.RIGHT_GOAL_CENTER.x - 10.0)) < 2.0
		and bool(setup["gk_penalty_line"]) and others_outside,
		"21: Penalty kick places ball on penalty spot, defending GK on goal line, and all other outfielders outside box"
	)
	_free_list(teams["all"])


func _test_22_set_piece_formation() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var corner_setup: Dictionary = SetPieceSystem.build_setup("corner", 0, PitchGeometry.CORNER_BOTTOM_RIGHT, teams["home"], teams["away"], cfg)
	var pos_map: Dictionary = corner_setup["positions"] as Dictionary
	var attackers_in_box: int = 0
	var defenders_in_box: int = 0
	for p in teams["home"]:
		if PitchGeometry.RIGHT_PENALTY_RECT.has_point(pos_map[p.get_instance_id()] as Vector2):
			attackers_in_box += 1
	for p in teams["away"]:
		if PitchGeometry.RIGHT_PENALTY_RECT.has_point(pos_map[p.get_instance_id()] as Vector2):
			defenders_in_box += 1
	_check(attackers_in_box >= 4 and defenders_in_box >= 5, "22: Corner set-piece coordinates attacking box targets (%d) and defensive zonal/marking block (%d)" % [attackers_in_box, defenders_in_box])
	_free_list(teams["all"])


func _test_23_goalkeeper_set_piece_integration() -> void:
	var gk_cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockPlayer = _make_player("away_gk", Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 10.0, PitchGeometry.CENTER_SPOT.y), 1, -1, true, "GK")
	var ctx := TeamTacticalAI.TeamTacticalContext.new()

	# Pause sweeping/rebounds and lock to goal line during penalty stoppage
	gk_ai.notify_parry(gk_cfg)
	gk_ai.configure_set_piece(true, true)
	var dec_pen: GoalkeeperAI.GKDecision = gk_ai.update(gk, PitchGeometry.RIGHT_PENALTY_SPOT, Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, gk_cfg, b_cfg)
	_check(
		gk_ai.set_piece_paused and gk_ai.penalty_line_lock and not dec_pen.claiming_rebound
		and dec_pen.state_tag == "PENALTY_SET" and absf(dec_pen.target_pos.x - (PitchGeometry.RIGHT_GOAL_CENTER.x - 10.0)) < 1.0,
		"23: GoalkeeperAI pauses sweeping/rebounds and locks goal-line stance during PENALTY stoppage"
	)

	# Restore normal behavior after restart
	gk_ai.configure_set_piece(false, false)
	var dec_live: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 360.0, PitchGeometry.CENTER_SPOT.y - 240.0), Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, gk_cfg, b_cfg)
	_check(not gk_ai.set_piece_paused and dec_live.state_tag == "POSITIONING", "23: GoalkeeperAI restores normal positioning immediately after restart")
	gk.free()


func _test_24_return_to_live_state() -> void:
	var teams: Dictionary = _build_11v11_teams()
	var cfg := RefereeConfig.new()
	var rules := MatchRulesSystem.new()
	var ball := MockBall.new()
	var ctrl := MatchRestartController.new()

	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "start")
	ctrl.begin_restart("corner", 0, PitchGeometry.CORNER_TOP_RIGHT, teams["home"], teams["away"], ball, rules, null, cfg)
	_check(rules.state == MatchRulesSystem.FlowState.CORNER and not rules.is_live_action_allowed() and not ball.is_active, "24: Restart stoppage pauses ball and prevents live actions")

	var res: Dictionary = ctrl.step_restart(cfg.restart_setup_duration + 0.05, teams["home"], teams["away"], ball, rules, null, false)
	_check(
		bool(res["resumed"]) and rules.state == MatchRulesSystem.FlowState.LIVE
		and rules.is_live_action_allowed() and ball.is_active and ctrl.completed_restarts == 1,
		"24: Controlled restart resumes LIVE state, re-activates ball, and clears stoppage cleanly"
	)
	ball.free()
	_free_list(teams["all"])


func _test_25_full_11v11_regression() -> void:
	var teams: Dictionary = _build_11v11_teams("4-3-3", "4-2-3-1")
	var cfg := RefereeConfig.new()
	var rules := MatchRulesSystem.new()
	var ref := RefereeSystem.new()
	var off := OffsideSystem.new()
	var ctrl := MatchRestartController.new()
	var ball := MockBall.new()
	var home_ai := TeamTacticalAI.new()
	var away_ai := TeamTacticalAI.new()
	home_ai.configure(0, 1, "4-3-3")
	away_ai.configure(1, -1, "4-2-3-1")
	var t_cfg := TacticalAIConfig.new()

	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "kickoff")
	# Boundary out-of-play -> Throw-In -> Resume LIVE -> Dismissal -> Free Kick -> Resume LIVE
	var b_info: Dictionary = MatchRulesSystem.classify_boundary_out_of_play("top", Vector2(1180.0, PitchGeometry.PITCH_RECT.position.y), 1)
	ctrl.begin_restart(str(b_info["restart_type"]), int(b_info["awarded_team_id"]), b_info["spot"] as Vector2, teams["home"], teams["away"], ball, rules, null, cfg)
	ctrl.step_restart(cfg.restart_setup_duration + 0.05, teams["home"], teams["away"], ball, rules, null, false)

	var dismissed_p: MockPlayer = teams["away"][3] as MockPlayer
	ref.issue_card(dismissed_p, "direct_red", "dangerous_slide")
	ref.apply_player_dismissal(dismissed_p, teams["all"], teams["home"], teams["away"])
	ctrl.begin_restart("direct_free_kick", 0, Vector2(1780.0, 740.0), teams["home"], teams["away"], ball, rules, null, cfg)
	ctrl.step_restart(cfg.restart_setup_duration + 0.05, teams["home"], teams["away"], ball, rules, null, false)

	home_ai.update(teams["home"], teams["away"], ball.global_position, Vector2.ZERO, null, 0.2, t_cfg, null)
	away_ai.update(teams["away"], teams["home"], ball.global_position, Vector2.ZERO, null, 0.2, t_cfg, null)

	_check(
		rules.state == MatchRulesSystem.FlowState.LIVE and ctrl.completed_restarts == 2
		and teams["home"].size() == 11 and teams["away"].size() == 10
		and home_ai.context.active_player_count == 11 and away_ai.context.active_player_count == 10
		and not off.has_flagged_players(),
		"25: Full 11v11 simulation handles out-of-play restarts, red-card dismissal (11v10), and tactical adaptation cleanly"
	)

	dismissed_p.free()
	ball.free()
	_free_list(teams["all"])
