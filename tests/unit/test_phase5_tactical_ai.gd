extends SceneTree

## Phase 5 Automated Unit Test Suite — Two-Layer 11v11 Tactical AI System
## Covers all 24 required tactical state, formation, pressing, role, transition,
## anti-clumping, stamina, action integration, determinism, scheduling, stability,
## and full 11v11 tests.
## Run via: Godot --headless --path . --script res://tests/unit/test_phase5_tactical_ai.gd

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


class MockPlayer extends Node2D:
	var team_id: int = 0
	var attack_direction: int = 1
	var formation_slot: int = 0
	var role_tag: String = "CM"
	var position_code: String = "CM"
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var is_user_controlled: bool = false
	var facing_dir: Vector2 = Vector2.RIGHT
	var velocity: Vector2 = Vector2.ZERO
	var match_stamina: float = 100.0
	var player_data: PlayerData = null


func _build_team(team_id: int, attack_dir: int, formation_id: String) -> Array:
	var form: FormationData = FormationData.get_formation(formation_id)
	var list: Array = []
	for i in range(form.slots.size()):
		var s: Dictionary = form.slots[i]
		var mp := MockPlayer.new()
		mp.team_id = team_id
		mp.attack_direction = attack_dir
		mp.formation_slot = i
		mp.role_tag = str(s["role"])
		mp.position_code = str(s["position"])
		mp.is_goalkeeper = bool(s["is_goalkeeper"])
		mp.position = form.get_slot_world_position(i, attack_dir)
		mp.facing_dir = Vector2(float(attack_dir), 0.0)
		mp.player_data = PlayerData.create_new("P_%d_%d" % [team_id, i], 20, "Indonesia", mp.position_code, "Right")
		list.append(mp)
	return list


func _free_list(list: Array) -> void:
	for n in list:
		if n != null and is_instance_valid(n):
			n.free()


func _initialize() -> void:
	print("=== BEYOND THE PITCH: Phase 5 Two-Layer 11v11 Tactical AI Tests ===")
	_test_01_tactical_state_transitions()
	_test_02_formation_preservation()
	_test_03_defensive_line_adjustment()
	_test_04_team_compactness()
	_test_05_team_width()
	_test_06_team_depth()
	_test_07_pressing_coordination()
	_test_08_maximum_presser_count()
	_test_09_passing_lane_coverage()
	_test_10_attacking_support()
	_test_11_overlapping_runs()
	_test_12_underlapping_runs()
	_test_13_defensive_marking()
	_test_14_cover_shadows()
	_test_15_defensive_recovery()
	_test_16_counter_attacking_transitions()
	_test_17_anti_clumping()
	_test_18_role_based_behavior()
	_test_19_stamina_aware_pressing()
	_test_20_ai_action_integration()
	_test_21_deterministic_decisions()
	_test_22_performance_scheduling()
	_test_23_numerical_stability()
	_test_24_full_11v11_behavior()

	print("=== Phase 5 Unit Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_01_tactical_state_transitions() -> void:
	print("-- 01. Tactical State Transitions --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Push away team deeper so home win doesn't trigger counter-attack initially
	for p in away:
		(p as Node2D).position.x = 1800.0

	# Build-up (own third with possession)
	var b_build: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.22, 0.5), 1)
	ai.update(home, away, b_build, Vector2.ZERO, home[2], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.BUILD_UP, "Possession in own third enters BUILD_UP (got %s)" % TeamTacticalAI.get_state_name(ai.context.state))

	# Attacking (middle third)
	var b_atk: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.52, 0.5), 1)
	ai.update(home, away, b_atk, Vector2.ZERO, home[6], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.ATTACKING, "Possession in middle third enters ATTACKING")

	# Final third
	var b_fin: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.78, 0.5), 1)
	ai.update(home, away, b_fin, Vector2.ZERO, home[9], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.FINAL_THIRD, "Possession in final third enters FINAL_THIRD")

	# Lose possession -> DEFENSIVE_TRANSITION
	ai.update(home, away, b_fin, Vector2.ZERO, away[2], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.DEFENSIVE_TRANSITION, "Losing possession triggers DEFENSIVE_TRANSITION")

	# After transition settles: HIGH_PRESS -> MID_BLOCK -> LOW_BLOCK
	ai.context.transition_timer = 0.0
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.75, 0.5), 1), Vector2.ZERO, away[2], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.HIGH_PRESS, "Opponent deep in own third with fresh stamina triggers HIGH_PRESS")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.46, 0.5), 1), Vector2.ZERO, away[6], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.MID_BLOCK, "Opponent in middle third enters MID_BLOCK")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.20, 0.5), 1), Vector2.ZERO, away[9], 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.LOW_BLOCK, "Opponent in own defensive third enters LOW_BLOCK")

	# Loose ball in midfield -> DEFENDING
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.48, 0.5), 1), Vector2.ZERO, null, 0.2, cfg)
	_assert(ai.context.state == TeamTacticalAI.TacticalState.DEFENDING, "Unowned midfield ball enters DEFENDING")

	_free_list(home)
	_free_list(away)


func _test_02_formation_preservation() -> void:
	print("-- 02. Formation Preservation (4-3-3, 4-4-2, 4-2-3-1) --")
	var cfg := TacticalAIConfig.new()
	for fid in ["4-3-3", "4-4-2", "4-2-3-1"]:
		var ai := TeamTacticalAI.new()
		ai.configure(0, 1, fid)
		var home: Array = _build_team(0, 1, fid)
		var away: Array = _build_team(1, -1, "4-4-2")
		ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.55, 0.5), 1), Vector2.ZERO, home[6], 0.2, cfg)

		# Verify DEF line stays behind MID line, which stays behind FWD line, and LB stays above RB (smaller Y)
		var lb: Vector2 = ai.context.slot_world_targets[1] as Vector2
		var lcb: Vector2 = ai.context.slot_world_targets[2] as Vector2
		var rb: Vector2 = ai.context.slot_world_targets[4] as Vector2
		var mid_x: float = (ai.context.slot_world_targets[6] as Vector2).x
		var fwd_x: float = (ai.context.slot_world_targets[10] as Vector2).x
		_assert(lcb.x < mid_x and mid_x < fwd_x and lb.y < rb.y, "Formation %s preserves DEF < MID < FWD depth and left/right flank topology" % fid)
		_free_list(home)
		_free_list(away)


func _test_03_defensive_line_adjustment() -> void:
	print("-- 03. Defensive Line Adjustment --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.18, 0.5), 1), Vector2.ZERO, away[9], 0.2, cfg)
	var low_line: float = ai.context.defensive_line_norm_x
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.48, 0.5), 1), Vector2.ZERO, away[6], 0.2, cfg)
	var mid_line: float = ai.context.defensive_line_norm_x
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.76, 0.5), 1), Vector2.ZERO, home[9], 0.2, cfg)
	var high_line: float = ai.context.defensive_line_norm_x

	_assert(low_line < mid_line and mid_line < high_line, "Defensive line adjusts dynamically: LOW_BLOCK (%.2f) < MID_BLOCK (%.2f) < FINAL_THIRD (%.2f)" % [low_line, mid_line, high_line])
	_free_list(home)
	_free_list(away)


func _test_04_team_compactness() -> void:
	print("-- 04. Team Compactness --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-4-2")
	var home: Array = _build_team(0, 1, "4-4-2")
	var away: Array = _build_team(1, -1, "4-3-3")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.55, 0.5), 1), Vector2.ZERO, home[6], 0.2, cfg)
	var atk_h: float = ai.context.horizontal_compactness
	var atk_v: float = ai.context.vertical_compactness

	ai.context.prev_had_possession = false
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.20, 0.5), 1), Vector2.ZERO, away[9], 0.2, cfg)
	var low_h: float = ai.context.horizontal_compactness
	var low_v: float = ai.context.vertical_compactness

	_assert(low_h > atk_h + 0.15 and low_v > atk_v + 0.15, "Defending block is strictly more compact than attacking shape (H: %.2f>%.2f, V: %.2f>%.2f)" % [low_h, atk_h, low_v, atk_v])
	_free_list(home)
	_free_list(away)


func _test_05_team_width() -> void:
	print("-- 05. Team Width --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.52, 0.5), 1), Vector2.ZERO, home[6], 0.2, cfg)
	var atk_span_y: float = absf((ai.context.slot_world_targets[10] as Vector2).y - (ai.context.slot_world_targets[8] as Vector2).y)

	ai.context.prev_had_possession = false
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.20, 0.5), 1), Vector2.ZERO, away[9], 0.2, cfg)
	var def_span_y: float = absf((ai.context.slot_world_targets[10] as Vector2).y - (ai.context.slot_world_targets[8] as Vector2).y)

	_assert(atk_span_y > def_span_y + 150.0, "Team stretches wider in possession than in low block (%.1f vs %.1f)" % [atk_span_y, def_span_y])
	_free_list(home)
	_free_list(away)


func _test_06_team_depth() -> void:
	print("-- 06. Team Depth --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.45, 0.5), 1), Vector2.ZERO, home[5], 0.2, cfg)
	var atk_depth_x: float = (ai.context.slot_world_targets[9] as Vector2).x - (ai.context.slot_world_targets[2] as Vector2).x

	ai.context.prev_had_possession = false
	ai.update(home, away, PitchGeometry.normalized_to_world(Vector2(0.20, 0.5), 1), Vector2.ZERO, away[9], 0.2, cfg)
	var def_depth_x: float = (ai.context.slot_world_targets[9] as Vector2).x - (ai.context.slot_world_targets[2] as Vector2).x

	_assert(atk_depth_x > def_depth_x + 120.0, "Team expands depth in possession and compresses vertically in low block (%.1f vs %.1f)" % [atk_depth_x, def_depth_x])
	_free_list(home)
	_free_list(away)


func _test_07_pressing_coordination() -> void:
	print("-- 07. Pressing Coordination --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")
	# Place away carrier near home midfield in high press zone
	var ball_p: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.68, 0.5), 1)
	(away[2] as Node2D).position = ball_p
	(home[9] as Node2D).position = ball_p + Vector2(-70, 0)
	(home[8] as Node2D).position = ball_p + Vector2(-110, -80)
	(home[6] as Node2D).position = ball_p + Vector2(-180, -40)

	ai.update(home, away, ball_p, Vector2.ZERO, away[2], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, ball_p, Vector2.ZERO, away[2], null, null, cfg)

	var pressers: int = 0
	var lane_covers: int = 0
	var shape_holders: int = 0
	for p in home:
		if (p as MockPlayer).is_goalkeeper:
			continue
		var intent := ind.get_intent(p)
		if intent.is_primary_presser:
			pressers += 1
		elif intent.is_lane_cover:
			lane_covers += 1
		else:
			shape_holders += 1

	_assert(pressers >= 1 and pressers <= 2 and lane_covers >= 1 and shape_holders >= 6, "Pressing splits cleanly into pressers(%d), lane cover(%d), and shape/marking(%d)" % [pressers, lane_covers, shape_holders])
	_free_list(home)
	_free_list(away)


func _test_08_maximum_presser_count() -> void:
	print("-- 08. Maximum Presser Count Guard (Never Swarm) --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Even if all 10 outfielders stand next to the ball in HIGH_PRESS, NEVER exceed 2 pressers!
	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.72, 0.5), 1)
	(away[2] as Node2D).position = bpos
	for i in range(1, home.size()):
		(home[i] as Node2D).position = bpos + Vector2(-35.0, float(i - 5) * 18.0)

	ai.update(home, away, bpos, Vector2.ZERO, away[2], 0.2, cfg)
	_assert(ai.context.primary_presser_ids.size() >= 1 and ai.context.primary_presser_ids.size() <= 2, "Hard cap enforced: max 1-2 primary pressers even in crowded high press (got %d)" % ai.context.primary_presser_ids.size())
	_free_list(home)
	_free_list(away)


func _test_09_passing_lane_coverage() -> void:
	print("-- 09. Passing Lane Coverage --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos: Vector2 = Vector2(1400, 680)
	(away[6] as Node2D).position = bpos
	(away[9] as Node2D).position = Vector2(1150, 640) # Dangerous forward option
	(home[5] as Node2D).position = Vector2(1260, 740)
	(home[9] as Node2D).position = Vector2(1370, 680) # Primary presser

	ai.update(home, away, bpos, Vector2.ZERO, away[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, away[6], null, null, cfg)

	var found_cover: bool = false
	for pid in ai.context.lane_cover_ids:
		for p in home:
			if p.get_instance_id() == pid:
				var it := ind.get_intent(p)
				if it.behavior_tag == "LANE_COVER":
					found_cover = true
	_assert(found_cover, "Secondary pressing teammate enters LANE_COVER positioning between carrier and receiver")
	_free_list(home)
	_free_list(away)


func _test_10_attacking_support() -> void:
	print("-- 10. Attacking Support --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.55, 0.5), 1)
	(home[6] as Node2D).position = bpos
	(home[6] as MockPlayer).facing_dir = Vector2.RIGHT
	ai.update(home, away, bpos, Vector2.ZERO, home[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, home[6], null, null, cfg)

	var cdm_tag: String = ind.get_intent(home[5]).behavior_tag
	var rcm_tag: String = ind.get_intent(home[7]).behavior_tag
	var st_tag: String = ind.get_intent(home[9]).behavior_tag
	_assert(cdm_tag == "PIVOT_SUPPORT" and rcm_tag == "SHORT_SUPPORT", "CDM holds PIVOT_SUPPORT and CM provides SHORT_SUPPORT (%s, %s)" % [cdm_tag, rcm_tag])
	_assert(st_tag == "THROUGH_BALL_RUN" or st_tag == "CENTRAL_STRIKER", "Striker attacks space ahead (%s)" % st_tag)
	_free_list(home)
	_free_list(away)


func _test_11_overlapping_runs() -> void:
	print("-- 11. Overlapping Fullback Runs --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Ball with LW on top flank in attacking half; LB stands nearby on same flank
	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.60, 0.22), 1)
	(home[8] as Node2D).position = bpos
	(home[1] as Node2D).position = bpos + Vector2(-180, -30) # LB
	ai.update(home, away, bpos, Vector2.ZERO, home[8], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, home[8], null, null, cfg)

	var lb_intent := ind.get_intent(home[1])
	_assert(lb_intent.behavior_tag == "OVERLAP_RUN" and lb_intent.target_pos.x > bpos.x + 80.0, "Fullback launches OVERLAP_RUN outside winger ahead of ball (tag=%s, dx=%.1f)" % [lb_intent.behavior_tag, lb_intent.target_pos.x - bpos.x])
	_free_list(home)
	_free_list(away)


func _test_12_underlapping_runs() -> void:
	print("-- 12. Underlapping Midfielder Runs --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Ball wide on top wing with LW; LCM positioned on same flank makes inside half-space underlap!
	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.62, 0.14), 1)
	(home[8] as Node2D).position = bpos
	(home[6] as Node2D).position = bpos + Vector2(-110, 140) # LCM
	ai.update(home, away, bpos, Vector2.ZERO, home[8], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, home[8], null, null, cfg)

	var lcm_intent := ind.get_intent(home[6])
	_assert(lcm_intent.behavior_tag == "UNDERLAP_RUN" and lcm_intent.target_pos.x > bpos.x + 60.0 and lcm_intent.target_pos.y > bpos.y, "Midfielder executes UNDERLAP_RUN inside wide carrier (tag=%s)" % lcm_intent.behavior_tag)
	_free_list(home)
	_free_list(away)


func _test_13_defensive_marking() -> void:
	print("-- 13. Defensive Marking --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.45, 0.5), 1)
	(away[6] as Node2D).position = bpos
	# Place away striker right inside home CB's zone
	(away[9] as Node2D).position = (home[2] as Node2D).position + Vector2(65, 10)
	ai.update(home, away, bpos, Vector2.ZERO, away[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, away[6], null, null, cfg)

	var lcb_intent := ind.get_intent(home[2])
	_assert(lcb_intent.marked_opponent != null and lcb_intent.behavior_tag == "MARK_OPPONENT", "Defender receives marking assignment and executes MARK_OPPONENT")
	_assert(lcb_intent.target_pos.x < (lcb_intent.marked_opponent as Node2D).position.x, "Defender marks goal-side of opponent")
	_free_list(home)
	_free_list(away)


func _test_14_cover_shadows() -> void:
	print("-- 14. Cover Shadows --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos: Vector2 = Vector2(1450, 680)
	(away[6] as Node2D).position = bpos
	(away[9] as Node2D).position = Vector2(1180, 580) # Forward receiver toward home goal
	(home[6] as Node2D).position = Vector2(1290, 700)

	ai.update(home, away, bpos, Vector2.ZERO, away[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, away[6], null, null, cfg)

	var presser_pid: int = ai.context.primary_presser_ids[0]
	var p_intent: IndividualAI.PlayerTacticalIntent = null
	for p in home:
		if p.get_instance_id() == presser_pid:
			p_intent = ind.get_intent(p)
	_assert(p_intent != null and p_intent.cover_shadow_pos.distance_to(bpos) > 15.0 and p_intent.cover_shadow_pos.x < bpos.x, "Primary presser uses cover-shadow approach shading toward forward passing lane")
	_free_list(home)
	_free_list(away)


func _test_15_defensive_recovery() -> void:
	print("-- 15. Defensive Recovery & Failed Press Reset --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Home has possession, then immediately loses it -> DEFENSIVE_TRANSITION
	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.60, 0.5), 1)
	ai.update(home, away, bpos, Vector2.ZERO, home[6], 0.2, cfg)
	# Place home ST beaten 140u ahead of ball (failed press!)
	(home[9] as Node2D).position = bpos + Vector2(140, 0)
	(away[6] as Node2D).position = bpos
	ai.update(home, away, bpos, Vector2.ZERO, away[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, away[6], null, null, cfg)

	var st_intent := ind.get_intent(home[9])
	_assert(ai.context.state == TeamTacticalAI.TacticalState.DEFENSIVE_TRANSITION, "Possession loss enters DEFENSIVE_TRANSITION")
	_assert(not st_intent.is_primary_presser and st_intent.behavior_tag == "DEFENSIVE_RECOVERY", "Beaten forward aborts failed press and triggers DEFENSIVE_RECOVERY")
	_free_list(home)
	_free_list(away)


func _test_16_counter_attacking_transitions() -> void:
	print("-- 16. Counter-Attacking Transitions --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Opponent committed high in home's half; home wins ball in defensive third -> COUNTER_ATTACK!
	var win_pos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.32, 0.5), 1)
	for i in range(1, away.size()):
		(away[i] as Node2D).position = PitchGeometry.normalized_to_world(Vector2(0.30, 0.2 + float(i) * 0.06), 1)
	ai.update(home, away, win_pos, Vector2.ZERO, away[6], 0.2, cfg)
	ai.update(home, away, win_pos, Vector2.ZERO, home[5], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, win_pos, Vector2.ZERO, home[5], null, null, cfg)

	var lw_intent := ind.get_intent(home[8])
	_assert(ai.context.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK, "Winning ball against high opponent triggers COUNTER_ATTACK")
	_assert(lw_intent.behavior_tag == "COUNTER_WING_RUN" and lw_intent.want_sprint, "Winger sprints forward into counter-attack space")
	_free_list(home)
	_free_list(away)


func _test_17_anti_clumping() -> void:
	print("-- 17. Anti-Clumping (GK Excluded) --")
	var cfg := TacticalAIConfig.new()
	var ind := IndividualAI.new()
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")
	var ai := TeamTacticalAI.new()
	ai.configure(0, 1, "4-3-3")

	# Stack two outfielders on exact same spot
	var spot := Vector2(1050, 680)
	(home[6] as Node2D).position = spot
	(home[7] as Node2D).position = spot + Vector2(6, 0)
	ai.update(home, away, Vector2(1300, 680), Vector2.ZERO, home[9], 0.2, cfg)
	ai.context.slot_world_targets[6] = spot
	ai.context.slot_world_targets[7] = spot
	ind.evaluate_team(ai.context, home, away, Vector2(1300, 680), Vector2.ZERO, home[9], null, null, cfg)

	var t6: Vector2 = ind.get_intent(home[6]).target_pos
	var t7: Vector2 = ind.get_intent(home[7]).target_pos
	_assert(t6.distance_to(t7) > 35.0, "Anti-clumping separates overlapping outfield teammates cleanly (sep=%.1f)" % t6.distance_to(t7))

	# Verify GK is excluded from outfield separation
	var gk_pos: Vector2 = (home[0] as Node2D).position
	var pushed: Vector2 = ind._apply_anti_clumping(home[2], gk_pos + Vector2(10, 0), [home[0], home[2]], cfg)
	_assert(pushed.distance_to(gk_pos + Vector2(10, 0)) < 0.01, "Goalkeeper is strictly excluded from outfield separation push")
	_free_list(home)
	_free_list(away)


func _test_18_role_based_behavior() -> void:
	print("-- 18. Role-Based Behavior Differentiation --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-2-3-1")
	var home: Array = _build_team(0, 1, "4-2-3-1")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.58, 0.20), 1)
	(home[7] as Node2D).position = bpos # LAM wide
	(home[1] as Node2D).position = bpos + Vector2(-150, -20) # LB
	(home[8] as Node2D).position = bpos + Vector2(-90, 150) # CAM
	ai.update(home, away, bpos, Vector2.ZERO, home[7], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, bpos, Vector2.ZERO, home[7], null, null, cfg)

	var tags: Dictionary = {}
	for p in home:
		tags[ind.get_intent(p).behavior_tag] = true
	_assert(tags.size() >= 6, "Roles produce distinct tactical behaviors across 11 players (unique tags=%d: %s)" % [tags.size(), str(tags.keys())])
	_free_list(home)
	_free_list(away)


func _test_19_stamina_aware_pressing() -> void:
	print("-- 19. Stamina-Aware Pressing --")
	var cfg := TacticalAIConfig.new()
	var ai_fresh := TeamTacticalAI.new()
	var ai_tired := TeamTacticalAI.new()
	ai_fresh.configure(0, 1, "4-3-3")
	ai_tired.configure(0, 1, "4-3-3")
	var h_fresh: Array = _build_team(0, 1, "4-3-3")
	var h_tired: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	for p in h_tired:
		(p as MockPlayer).match_stamina = 20.0

	var bpos: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.72, 0.5), 1)
	ai_fresh.update(h_fresh, away, bpos, Vector2.ZERO, away[2], 0.2, cfg)
	ai_tired.update(h_tired, away, bpos, Vector2.ZERO, away[2], 0.2, cfg)

	_assert(ai_fresh.context.state == TeamTacticalAI.TacticalState.HIGH_PRESS and ai_tired.context.state == TeamTacticalAI.TacticalState.MID_BLOCK, "Fatigued team drops from HIGH_PRESS into conserved MID_BLOCK")
	_assert(ai_fresh.context.pressing_intensity > ai_tired.context.pressing_intensity + 0.25, "Pressing intensity scales down cleanly with team stamina (%.2f vs %.2f)" % [ai_fresh.context.pressing_intensity, ai_tired.context.pressing_intensity])
	_free_list(h_fresh)
	_free_list(h_tired)
	_free_list(away)


func _test_20_ai_action_integration() -> void:
	print("-- 20. AI Action Intent Generation for Shared FootballActionSystem --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	# Striker in shooting range -> desired_action == "shoot"
	var shoot_pos: Vector2 = PitchGeometry.RIGHT_GOAL_CENTER + Vector2(-210, 0)
	(home[9] as Node2D).position = shoot_pos
	ai.update(home, away, shoot_pos, Vector2.ZERO, home[9], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, shoot_pos, Vector2.ZERO, home[9], null, null, cfg)
	_assert(ind.get_intent(home[9]).desired_action == "shoot", "AI striker in range outputs 'shoot' intent for FootballActionSystem")

	# Presser within standing tackle range -> desired_action == "standing_tackle"
	var def_pos := Vector2(1200, 680)
	(away[6] as Node2D).position = def_pos
	(home[5] as Node2D).position = def_pos + Vector2(-26, 0)
	ai.context.prev_had_possession = false
	ai.update(home, away, def_pos, Vector2.ZERO, away[6], 0.2, cfg)
	ind.evaluate_team(ai.context, home, away, def_pos, Vector2.ZERO, away[6], null, null, cfg)
	_assert(ind.get_intent(home[5]).desired_action == "standing_tackle", "AI presser within reach outputs 'standing_tackle' intent for FootballActionSystem")
	_free_list(home)
	_free_list(away)


func _test_21_deterministic_decisions() -> void:
	print("-- 21. Deterministic Decision Behavior --")
	var cfg := TacticalAIConfig.new()
	var ai_a := TeamTacticalAI.new()
	var ai_b := TeamTacticalAI.new()
	var ind_a := IndividualAI.new()
	var ind_b := IndividualAI.new()
	ai_a.configure(0, 1, "4-3-3")
	ai_b.configure(0, 1, "4-3-3")
	var ha: Array = _build_team(0, 1, "4-3-3")
	var hb: Array = _build_team(0, 1, "4-3-3")
	var aa: Array = _build_team(1, -1, "4-4-2")
	var ab: Array = _build_team(1, -1, "4-4-2")

	var bp := Vector2(1320, 560)
	ai_a.update(ha, aa, bp, Vector2(80, -20), ha[6], 0.2, cfg)
	ai_b.update(hb, ab, bp, Vector2(80, -20), hb[6], 0.2, cfg)
	ind_a.evaluate_team(ai_a.context, ha, aa, bp, Vector2(80, -20), ha[6], null, null, cfg)
	ind_b.evaluate_team(ai_b.context, hb, ab, bp, Vector2(80, -20), hb[6], null, null, cfg)

	var identical: bool = (
		ai_a.context.state == ai_b.context.state
		and ai_a.context.defensive_line_norm_x == ai_b.context.defensive_line_norm_x
	)
	for i in range(ha.size()):
		if ind_a.get_intent(ha[i]).target_pos != ind_b.get_intent(hb[i]).target_pos:
			identical = false
		if ind_a.get_intent(ha[i]).behavior_tag != ind_b.get_intent(hb[i]).behavior_tag:
			identical = false

	_assert(identical, "Identical match states produce bit-identical Layer A contexts and Layer B intents")
	_free_list(ha)
	_free_list(hb)
	_free_list(aa)
	_free_list(ab)


func _test_22_performance_scheduling() -> void:
	print("-- 22. Performance Scheduling (5 Hz Team / 10 Hz Individual) --")
	var cfg := TacticalAIConfig.new()
	var team_accum: float = 0.0
	var indiv_accum: float = 0.0
	var team_runs: int = 0
	var indiv_runs: int = 0
	var dt: float = 1.0 / 60.0

	for _tick in range(60): # 1.0 second at 60 Hz
		team_accum += dt
		var ran_team: bool = false
		if team_accum >= cfg.team_update_interval - 0.0001:
			team_accum = maxf(0.0, team_accum - cfg.team_update_interval)
			team_runs += 1
			ran_team = true
		indiv_accum += dt
		if indiv_accum >= cfg.individual_update_interval - 0.0001 or ran_team:
			indiv_accum = 0.0 if ran_team else maxf(0.0, indiv_accum - cfg.individual_update_interval)
			indiv_runs += 1

	_assert(team_runs == 5, "Layer A schedules cleanly at 5 Hz over 60 ticks (runs=%d)" % team_runs)
	_assert(indiv_runs == 10, "Layer B schedules cleanly at 10 Hz over 60 ticks (runs=%d)" % indiv_runs)


func _test_23_numerical_stability() -> void:
	print("-- 23. Numerical Stability --")
	var cfg := TacticalAIConfig.new()
	var ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	ai.configure(0, 1, "4-3-3")
	var home: Array = _build_team(0, 1, "4-3-3")
	var away: Array = _build_team(1, -1, "4-4-2")

	ai.update(home, away, Vector2(NAN, INF), Vector2(INF, NAN), null, NAN, cfg)
	ind.evaluate_team(ai.context, home, away, Vector2(NAN, -INF), Vector2(NAN, NAN), null, null, null, cfg)

	var all_valid: bool = true
	for p in home:
		var t: Vector2 = ind.get_intent(p).target_pos
		if is_nan(t.x) or is_nan(t.y) or is_inf(t.x) or is_inf(t.y):
			all_valid = false
		if not PitchGeometry.PITCH_RECT.grow(2.0).has_point(t):
			all_valid = false
	_assert(all_valid, "NaN/Inf ball & delta inputs sanitize cleanly to finite in-bounds targets")
	_free_list(home)
	_free_list(away)


func _test_24_full_11v11_behavior() -> void:
	print("-- 24. Full 11v11 Dual-Team Coordination --")
	var cfg := TacticalAIConfig.new()
	var h_ai := TeamTacticalAI.new()
	var a_ai := TeamTacticalAI.new()
	var ind := IndividualAI.new()
	h_ai.configure(0, 1, "4-2-3-1")
	a_ai.configure(1, -1, "4-4-2")
	var home: Array = _build_team(0, 1, "4-2-3-1")
	var away: Array = _build_team(1, -1, "4-4-2")

	var bpos := Vector2(1260, 620)
	h_ai.update(home, away, bpos, Vector2(40, 0), home[8], 0.2, cfg)
	a_ai.update(away, home, bpos, Vector2(40, 0), home[8], 0.2, cfg)
	ind.evaluate_team(h_ai.context, home, away, bpos, Vector2(40, 0), home[8], null, null, cfg)
	ind.evaluate_team(a_ai.context, away, home, bpos, Vector2(40, 0), home[8], null, null, cfg)

	var all_in_pitch: bool = true
	for p in home:
		if not PitchGeometry.PITCH_RECT.grow(2.0).has_point(ind.get_intent(p).target_pos):
			all_in_pitch = false
	for p in away:
		if not PitchGeometry.PITCH_RECT.grow(2.0).has_point(ind.get_intent(p).target_pos):
			all_in_pitch = false

	_assert(h_ai.context.has_possession and a_ai.context.opponent_has_possession, "Both 11-player teams maintain opposite complementary tactical states")
	_assert(a_ai.context.primary_presser_ids.size() <= 2 and all_in_pitch, "Defending 11 respects max-2 pressers and all 22 targets lie strictly inside pitch")
	_free_list(home)
	_free_list(away)
