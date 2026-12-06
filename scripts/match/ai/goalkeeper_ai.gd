class_name GoalkeeperAI
extends RefCounted

## Phase 6 — Specialized Goalkeeper AI.
## Operates independently from outfield IndividualAI while integrating with
## MatchAIController, TeamTacticalAI, Phase 2 BallTrajectory/BallPhysicsComponent,
## Phase 3 PlayerMovementComponent, and Phase 4 FootballActionSystem.
##
## Features:
## - Angle-bisection goal positioning with boundary clamps & anti-oscillation
## - Trajectory prediction reusing BallTrajectory + scratch BallPhysicsComponent
## - Bounded PlayerData attribute reaction delay (reflexes, handling, positioning, agility, composure, decisions)
## - Committed diving system (left/right/high/low/standing/aerial catch) with recovery delay
## - Catch vs Safe-Zone Parry vs Emergency Deflection (never intentionally parrying centrally)
## - Rebound recovery with defender coordination
## - Tactical distribution (Short / Medium / Long) coordinated with Phase 5 TeamTacticalAI

enum GKState {
	POSITIONING,
	REACTING,
	DIVING,
	CATCHING,
	PARRYING,
	REBOUND_RECOVERY,
	DISTRIBUTING
}

enum SaveAction {
	NONE,
	STANDING_SAVE,
	AERIAL_CATCH,
	DIVE_LEFT,
	DIVE_RIGHT,
	DIVE_LOW,
	DIVE_HIGH
}

enum DistributionType {
	NONE,
	SHORT_PASS,
	MEDIUM_PASS,
	LONG_KICK
}


class GKDecision extends RefCounted:
	var state: int = GKState.POSITIONING
	var save_action: int = SaveAction.NONE
	var target_pos: Vector2 = PitchGeometry.LEFT_GOAL_CENTER
	var dive_dir: Vector2 = Vector2.ZERO
	var dive_speed: float = 0.0
	var dive_duration: float = 0.0
	var dive_recovery: float = 0.0
	var dive_reach_bonus: float = 0.0
	var dive_height_bonus: float = 0.0
	var want_sprint: bool = false
	var should_commit_dive: bool = false
	var claiming_rebound: bool = false
	var predicted_intercept: Vector2 = Vector2.ZERO
	var predicted_height: float = 0.0
	var predicted_time: float = 0.0
	var shot_on_target: bool = false
	var shot_threat_active: bool = false
	var distribution_type: int = DistributionType.NONE
	var distribution_kick_type: int = BallTrajectory.KickType.GROUND_PASS
	var distribution_target: Node2D = null
	var distribution_aim_dir: Vector2 = Vector2.RIGHT
	var distribution_charge: float = 0.25
	var distribution_want_sprint: bool = false
	var execute_distribution: bool = false
	var state_tag: String = "POSITIONING"


var decision: GKDecision = GKDecision.new()
var last_update_usec: int = 0
var decision_update_count: int = 0
var set_piece_paused: bool = false
var penalty_line_lock: bool = false

var _decision_accum: float = 99.0
var _smoothed_anchor: Vector2 = Vector2.ZERO
var _has_anchor: bool = false
var _reaction_timer: float = 0.0
var _pending_shot_active: bool = false
var _last_shot_vel_sig: Vector2 = Vector2.ZERO
var _rebound_timer: float = 0.0
var _distribution_hold_timer: float = 0.0
var _was_holding_ball: bool = false
var _last_prediction: Dictionary = {}
var _scratch_physics: BallPhysicsComponent = BallPhysicsComponent.new()
var _cached_gk_id: int = -1
var _cached_gk_attrs: Dictionary = {}


static func get_state_name(state_id: int) -> String:
	match state_id:
		GKState.POSITIONING: return "POSITIONING"
		GKState.REACTING: return "REACTING"
		GKState.DIVING: return "DIVING"
		GKState.CATCHING: return "CATCHING"
		GKState.PARRYING: return "PARRYING"
		GKState.REBOUND_RECOVERY: return "REBOUND_RECOVERY"
		GKState.DISTRIBUTING: return "DISTRIBUTING"
		_: return "POSITIONING"


static func get_save_action_name(action_id: int) -> String:
	match action_id:
		SaveAction.STANDING_SAVE: return "STANDING_SAVE"
		SaveAction.AERIAL_CATCH: return "AERIAL_CATCH"
		SaveAction.DIVE_LEFT: return "DIVE_LEFT"
		SaveAction.DIVE_RIGHT: return "DIVE_RIGHT"
		SaveAction.DIVE_LOW: return "DIVE_LOW"
		SaveAction.DIVE_HIGH: return "DIVE_HIGH"
		_: return "NONE"


static func get_distribution_name(dist_id: int) -> String:
	match dist_id:
		DistributionType.SHORT_PASS: return "SHORT_PASS"
		DistributionType.MEDIUM_PASS: return "MEDIUM_PASS"
		DistributionType.LONG_KICK: return "LONG_KICK"
		_: return "NONE"


func reset() -> void:
	decision = GKDecision.new()
	last_update_usec = 0
	decision_update_count = 0
	set_piece_paused = false
	penalty_line_lock = false
	_decision_accum = 99.0
	_smoothed_anchor = Vector2.ZERO
	_has_anchor = false
	_reaction_timer = 0.0
	_pending_shot_active = false
	_last_shot_vel_sig = Vector2.ZERO
	_rebound_timer = 0.0
	_distribution_hold_timer = 0.0
	_was_holding_ball = false
	_last_prediction.clear()
	_cached_gk_id = -1
	_cached_gk_attrs.clear()


func configure_set_piece(paused: bool, penalty_lock: bool = false) -> void:
	set_piece_paused = paused
	penalty_line_lock = paused and penalty_lock
	if paused:
		_rebound_timer = 0.0
		_pending_shot_active = false
		_reaction_timer = 0.0
		decision.claiming_rebound = false
		decision.should_commit_dive = false
		decision.state = GKState.POSITIONING
		decision.state_tag = "PENALTY_SET" if penalty_line_lock else "SET_PIECE_HOLD"
	else:
		_decision_accum = 99.0


func notify_parry(cfg: GoalkeeperAIConfig = null) -> void:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	_rebound_timer = c.rebound_recovery_window
	_pending_shot_active = false
	_reaction_timer = 0.0
	decision.state = GKState.REBOUND_RECOVERY
	decision.state_tag = "REBOUND_RECOVERY"


# ==============================================================================
# A. GOAL POSITIONING (ANGLE BISECTION)
# ==============================================================================

static func compute_angle_bisection_position(
	ball_pos: Vector2,
	attack_dir: int,
	gk_attrs: Dictionary,
	cfg: GoalkeeperAIConfig = null
) -> Vector2:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var own_goal: Vector2 = PitchGeometry.get_own_goal_center(attack_dir)
	var safe_ball: Vector2 = PitchGeometry.clamp_to_pitch(_sanitize_vec(ball_pos, PitchGeometry.CENTER_SPOT), 8.0)

	var positioning_attr: float = clampf(float(gk_attrs.get("positioning", 60)), 1.0, 100.0)
	var decisions_attr: float = clampf(float(gk_attrs.get("decisions", 58)), 1.0, 100.0)
	var pos_skill: float = (positioning_attr * 0.65 + decisions_attr * 0.35) / 100.0

	var top_post := Vector2(own_goal.x, PitchGeometry.GOAL_Y_MIN)
	var bot_post := Vector2(own_goal.x, PitchGeometry.GOAL_Y_MAX)

	var v_top: Vector2 = (top_post - safe_ball)
	var v_bot: Vector2 = (bot_post - safe_ball)
	var bisector: Vector2 = Vector2(-dir_sign, 0.0)
	if v_top.length_squared() > 1.0 and v_bot.length_squared() > 1.0:
		var sum_v: Vector2 = v_top.normalized() + v_bot.normalized()
		if sum_v.length_squared() > 0.0001:
			bisector = sum_v.normalized()

	var dist_to_goal: float = safe_ball.distance_to(own_goal)
	var lateral_offset: float = absf(safe_ball.y - own_goal.y)

	# Dynamic stand-off depth:
	# - Close 1v1 / edge of box: step out to narrow shooting angle (scaled by positioning skill)
	# - Mid-range shots: hold balanced 46-88 units off goal line
	# - Ball deep in opponent half: step toward edge of box as sweeper keeper
	var desired_depth: float = 48.0
	if dist_to_goal > 1180.0:
		desired_depth = lerpf(115.0, c.sweeper_max_depth, clampf((dist_to_goal - 1180.0) / 850.0, 0.0, 1.0))
	elif dist_to_goal < 420.0:
		# Narrow angle on close central threats, stay tighter to near post on acute wide angles
		var central_factor: float = clampf(1.0 - (lateral_offset / 420.0), 0.25, 1.0)
		desired_depth = lerpf(c.min_line_depth + 10.0, c.max_line_depth * lerpf(0.84, 1.0, pos_skill), central_factor * clampf((dist_to_goal - 80.0) / 260.0, 0.2, 1.0))
	else:
		desired_depth = lerpf(54.0, 92.0, clampf((dist_to_goal - 420.0) / 760.0, 0.0, 1.0))

	# Never push past the ball itself
	var ball_depth_from_line: float = (safe_ball.x - own_goal.x) * dir_sign
	if ball_depth_from_line > 16.0:
		desired_depth = minf(desired_depth, maxf(c.min_line_depth, ball_depth_from_line * 0.62))
	else:
		desired_depth = c.min_line_depth

	var max_pen_depth: float = PitchGeometry.PENALTY_AREA_WIDTH - c.penalty_area_margin
	desired_depth = clampf(desired_depth, c.min_line_depth, max_pen_depth)
	var target_x: float = own_goal.x + dir_sign * desired_depth

	# Intersect angle bisector ray from ball with x = target_x
	var bisected_y: float = own_goal.y
	if absf(bisector.x) > 0.05:
		var t_ray: float = (target_x - safe_ball.x) / bisector.x
		if t_ray > 0.0:
			bisected_y = safe_ball.y + bisector.y * t_ray
		else:
			bisected_y = lerpf(own_goal.y, safe_ball.y, 0.22)

	# Blend smoothly with lateral goal-mouth coverage & clamp within goal/penalty constraints
	var direct_y: float = lerpf(own_goal.y, safe_ball.y, clampf(desired_depth / maxf(120.0, dist_to_goal), 0.08, 0.55))
	var raw_y: float = lerpf(direct_y, bisected_y, c.angle_bisection_weight)

	# When defending acute wide positions, guard near post tightly while staying inside posts + small flare
	var max_y_half_span: float = (PitchGeometry.GOAL_WIDTH * 0.5 - c.goal_post_clamp_margin) + clampf((desired_depth - 45.0) * 0.28, 0.0, 34.0)
	var pen_rect: Rect2 = PitchGeometry.LEFT_PENALTY_RECT if attack_dir >= 0 else PitchGeometry.RIGHT_PENALTY_RECT
	var y_min: float = maxf(pen_rect.position.y + c.penalty_area_margin, own_goal.y - max_y_half_span)
	var y_max: float = minf(pen_rect.end.y - c.penalty_area_margin, own_goal.y + max_y_half_span)
	var clamped_y: float = clampf(raw_y, y_min, y_max)

	# Hard clamp strictly inside own penalty box & goal-line boundary
	var x_min: float = pen_rect.position.x + c.min_line_depth if attack_dir >= 0 else pen_rect.position.x + c.penalty_area_margin
	var x_max: float = pen_rect.end.x - c.penalty_area_margin if attack_dir >= 0 else pen_rect.end.x - c.min_line_depth
	return Vector2(clampf(target_x, x_min, x_max), clamped_y)


# ==============================================================================
# C. ATTRIBUTE-SCALED REACTION & PHYSICAL REACH
# ==============================================================================

static func compute_reaction_delay(gk_attrs: Dictionary, cfg: GoalkeeperAIConfig = null) -> float:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var reflexes: float = clampf(float(gk_attrs.get("reflexes", 60)), 1.0, 100.0)
	var positioning: float = clampf(float(gk_attrs.get("positioning", 58)), 1.0, 100.0)
	var decisions: float = clampf(float(gk_attrs.get("decisions", 58)), 1.0, 100.0)
	var skill: float = clampf(
		(reflexes * c.anticipation_reflexes_weight + positioning * c.anticipation_positioning_weight + decisions * c.anticipation_decisions_weight) / 100.0,
		0.0,
		1.0
	)
	return lerpf(c.reaction_delay_max, c.reaction_delay_min, skill)


static func compute_physical_dive_reach(gk_attrs: Dictionary, cfg: GoalkeeperAIConfig = null) -> float:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var agility: float = clampf(float(gk_attrs.get("agility", 58)), 1.0, 100.0)
	var reflexes: float = clampf(float(gk_attrs.get("reflexes", 60)), 1.0, 100.0)
	var skill: float = clampf((agility * 0.62 + reflexes * 0.38) / 100.0, 0.0, 1.0)
	return c.base_dive_reach + c.elite_dive_reach_bonus * skill


static func compute_dive_speed(gk_attrs: Dictionary, cfg: GoalkeeperAIConfig = null) -> float:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var agility: float = clampf(float(gk_attrs.get("agility", 58)), 1.0, 100.0)
	var reflexes: float = clampf(float(gk_attrs.get("reflexes", 60)), 1.0, 100.0)
	var skill: float = clampf((agility * 0.65 + reflexes * 0.35) / 100.0, 0.0, 1.0)
	return c.base_dive_speed + c.elite_dive_speed_bonus * skill


static func compute_dive_recovery(gk_attrs: Dictionary, cfg: GoalkeeperAIConfig = null) -> float:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var agility: float = clampf(float(gk_attrs.get("agility", 58)), 1.0, 100.0)
	return lerpf(c.dive_recovery_max, c.dive_recovery_min, agility / 100.0)


# ==============================================================================
# D. DIVE CLASSIFICATION
# ==============================================================================

static func classify_save_action(
	gk_pos: Vector2,
	intercept_pos: Vector2,
	intercept_height: float,
	ball_speed: float,
	attack_dir: int,
	gk_attrs: Dictionary,
	cfg: GoalkeeperAIConfig = null
) -> Dictionary:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var delta_vec: Vector2 = intercept_pos - gk_pos
	var lateral_y: float = delta_vec.y
	var abs_lat: float = absf(lateral_y)
	var total_dist: float = delta_vec.length()
	var max_reach: float = compute_physical_dive_reach(gk_attrs, c)
	var stretch_ratio: float = clampf(total_dist / maxf(1.0, max_reach), 0.0, 1.5)

	# Standing core zone: no dive required
	if abs_lat <= c.standing_save_radius and total_dist <= c.standing_save_radius + 14.0:
		if intercept_height >= c.aerial_catch_min_height and ball_speed <= c.aerial_catch_max_speed:
			return {
				"action": SaveAction.AERIAL_CATCH,
				"needs_dive": false,
				"reachable": true,
				"dive_dir": delta_vec.normalized() if total_dist > 1.0 else Vector2.ZERO,
				"stretch_ratio": stretch_ratio,
				"height_bonus": c.high_dive_height_bonus
			}
		return {
			"action": SaveAction.STANDING_SAVE,
			"needs_dive": false,
			"reachable": true,
			"dive_dir": delta_vec.normalized() if total_dist > 1.0 else Vector2.ZERO,
			"stretch_ratio": stretch_ratio,
			"height_bonus": c.high_dive_height_bonus * 0.5 if intercept_height >= c.high_shot_height_threshold else 0.0
		}

	# Dive required: determine world dive direction (strictly toward intercept point)
	var dive_vec: Vector2 = delta_vec.normalized() if total_dist > 1.0 else Vector2(0.0, 1.0 if lateral_y >= 0.0 else -1.0)
	var reachable: bool = total_dist <= max_reach + c.dive_contact_reach_bonus

	# Determine GK's body-left vs body-right side:
	# Home GK (attack_dir > 0, facing +X): top (-Y) is GK's left, bottom (+Y) is GK's right.
	# Away GK (attack_dir < 0, facing -X): bottom (+Y) is GK's left, top (-Y) is GK's right.
	var is_gk_left: bool = (lateral_y < 0.0) if attack_dir >= 0 else (lateral_y > 0.0)

	var action: int = SaveAction.DIVE_LEFT if is_gk_left else SaveAction.DIVE_RIGHT
	var h_bonus: float = 0.0
	if intercept_height >= c.high_shot_height_threshold:
		action = SaveAction.DIVE_HIGH
		h_bonus = c.high_dive_height_bonus
	elif intercept_height <= 10.0 and abs_lat >= c.standing_save_radius + 20.0 and ball_speed >= 320.0:
		action = SaveAction.DIVE_LOW

	return {
		"action": action,
		"needs_dive": true,
		"reachable": reachable,
		"dive_dir": dive_vec,
		"is_gk_left": is_gk_left,
		"stretch_ratio": stretch_ratio,
		"height_bonus": h_bonus
	}


# ==============================================================================
# E. CATCH VS PARRY & SAFE-ZONE PARRYING
# ==============================================================================

static func compute_safe_parry_direction(
	gk_pos: Vector2,
	ball_pos: Vector2,
	ball_vel: Vector2,
	attack_dir: int,
	opponents: Array,
	cfg: GoalkeeperAIConfig = null
) -> Vector2:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var center_y: float = PitchGeometry.CENTER_SPOT.y

	# Evaluate two wide safe flank options (top-wide & bottom-wide), NEVER straight down center
	var cand_top := Vector2(dir_sign * 0.46, -0.888).normalized()
	var cand_bot := Vector2(dir_sign * 0.46, 0.888).normalized()
	var cand_corner_top := Vector2(dir_sign * 0.24, -0.971).normalized()
	var cand_corner_bot := Vector2(dir_sign * 0.24, 0.971).normalized()
	var candidates: Array[Vector2] = [cand_top, cand_bot, cand_corner_top, cand_corner_bot]

	var best_dir: Vector2 = cand_top if ball_pos.y <= center_y else cand_bot
	var best_score: float = -99999.0

	for cand in candidates:
		var proj_pos: Vector2 = gk_pos + cand * 210.0
		var score: float = 0.0

		# 1. Strongly reward pushing ball outside central penalty area corridor
		var dist_from_center_y: float = absf(proj_pos.y - center_y)
		score += minf(dist_from_center_y, 320.0) * 0.55
		if dist_from_center_y < c.parry_safe_flank_min_y_offset:
			score -= 220.0

		# 2. Natural deflection physics: slightly favor continuing ball's lateral side rather than crossing body
		var ball_side: float = ball_pos.y - gk_pos.y
		if absf(ball_side) > 4.0 and signf(cand.y) == signf(ball_side):
			score += 36.0
		elif absf(ball_vel.y) > 40.0 and signf(cand.y) == signf(ball_vel.y):
			score += 24.0

		# 3. Avoid parrying toward nearby opposing attackers!
		for opp_item in opponents:
			var opp: Node2D = opp_item as Node2D
			if opp == null or not is_instance_valid(opp):
				continue
			var d_opp: float = opp.global_position.distance_to(proj_pos)
			if d_opp < 240.0:
				score -= (240.0 - d_opp) * 1.15
			# Also penalize if opponent lies directly along parry ray
			var to_opp: Vector2 = opp.global_position - gk_pos
			var dist_gk_opp: float = to_opp.length()
			if dist_gk_opp > 8.0 and dist_gk_opp < 260.0:
				var align: float = cand.dot(to_opp / dist_gk_opp)
				if align > 0.78:
					score -= (align - 0.75) * 320.0

		if score > best_score:
			best_score = score
			best_dir = cand

	return best_dir


static func decide_catch_or_parry(
	gk_pos: Vector2,
	gk_attrs: Dictionary,
	attack_dir: int,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	is_diving: bool,
	stretch_ratio: float,
	opponents: Array,
	cfg: GoalkeeperAIConfig = null,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var reflexes: float = clampf(float(gk_attrs.get("reflexes", 60)), 1.0, 100.0)
	var handling: float = clampf(float(gk_attrs.get("handling", 58)), 1.0, 100.0)
	var composure: float = clampf(float(gk_attrs.get("composure", 58)), 1.0, 100.0)
	var agility: float = clampf(float(gk_attrs.get("agility", 58)), 1.0, 100.0)

	var ball_speed: float = ball_vel.length()
	var safe_h: float = maxf(0.0, ball_height)
	var stretch: float = clampf(stretch_ratio, 0.0, 1.5)

	# Count opponents lurking nearby in rebound danger zone
	var nearby_opponents: int = 0
	for opp_item in opponents:
		var opp: Node2D = opp_item as Node2D
		if opp == null or not is_instance_valid(opp):
			continue
		if opp.global_position.distance_to(gk_pos) <= c.rebound_danger_opponent_radius:
			nearby_opponents += 1

	# 1. Save reliability (bounded so low-rated GKs can still save, elite GKs dominate tight saves)
	var speed_pen: float = clampf((ball_speed - 520.0) / 1350.0, 0.0, 0.28)
	var stretch_pen: float = clampf((stretch - 0.65) * 0.34, 0.0, 0.24)
	var save_prob: float = clampf(
		0.48 + (reflexes * 0.0038 + agility * 0.0014) - speed_pen - stretch_pen,
		0.32,
		0.94
	)

	var roll_save: float = _randf(rng)
	if roll_save > save_prob:
		return {
			"outcome": "miss",
			"save_prob": save_prob,
			"catch_prob": 0.0,
			"parry_dir": Vector2.ZERO,
			"parry_speed": 0.0,
			"parry_vz": 0.0
		}

	# 2. Catch vs Controlled Safe-Zone Parry vs Emergency Deflection
	var handling_score: float = (handling * 0.65 + composure * 0.22 + reflexes * 0.13) / 100.0
	var speed_catch_pen: float = clampf((ball_speed - 380.0) / 760.0, 0.0, 0.52)
	var height_catch_pen: float = clampf((safe_h - 40.0) / 85.0, 0.0, 0.22)
	var dive_catch_pen: float = (0.28 + stretch * 0.24) if is_diving else 0.0
	# If attackers are lurking right on the rebound, high-composure/handling GKs try slightly harder to hold cleanly
	var rebound_hold_bonus: float = 0.05 if (nearby_opponents > 0 and not is_diving and ball_speed < c.catch_base_max_speed) else 0.0

	var catch_prob: float = clampf(
		0.36 + handling_score * 0.56 + rebound_hold_bonus - speed_catch_pen - height_catch_pen - dive_catch_pen,
		0.08,
		0.92
	)

	# Extreme full-stretch power shots force emergency deflection rather than clean catch
	var is_extreme_stretch: bool = is_diving and (stretch > 0.92 or ball_speed > 760.0)
	if not is_extreme_stretch and _randf(rng) <= catch_prob:
		return {
			"outcome": "catch",
			"save_prob": save_prob,
			"catch_prob": catch_prob,
			"parry_dir": Vector2.ZERO,
			"parry_speed": 0.0,
			"parry_vz": 0.0
		}

	var parry_dir: Vector2 = compute_safe_parry_direction(gk_pos, ball_pos, ball_vel, attack_dir, opponents, c)
	if is_extreme_stretch:
		return {
			"outcome": "emergency_deflect",
			"save_prob": save_prob,
			"catch_prob": catch_prob,
			"parry_dir": parry_dir,
			"parry_speed": c.emergency_deflect_speed_base + ball_speed * 0.22,
			"parry_vz": 145.0
		}

	return {
		"outcome": "parry_safe",
		"save_prob": save_prob,
		"catch_prob": catch_prob,
		"parry_dir": parry_dir,
		"parry_speed": c.parry_outward_speed_base + ball_speed * c.parry_outward_speed_scale,
		"parry_vz": 105.0
	}


# ==============================================================================
# G. TACTICAL DISTRIBUTION (COORDINATED WITH PHASE 5 TEAM TACTICAL AI)
# ==============================================================================

static func select_distribution(
	gk: Node2D,
	teammates: Array,
	opponents: Array,
	team_ctx: TeamTacticalAI.TeamTacticalContext,
	cfg: GoalkeeperAIConfig = null
) -> Dictionary:
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var gk_pos: Vector2 = gk.global_position
	var attack_dir: int = int(gk.get("attack_direction")) if gk.get("attack_direction") != null else 1
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var t_state: int = team_ctx.state if team_ctx != null else TeamTacticalAI.TacticalState.BUILD_UP

	# Check immediate high pressure around own penalty box
	var box_pressure: int = 0
	for opp_item in opponents:
		var opp: Node2D = opp_item as Node2D
		if opp == null or not is_instance_valid(opp):
			continue
		if opp.global_position.distance_to(gk_pos) <= c.high_pressure_opponent_dist * 1.45:
			box_pressure += 1

	var best_target: Node2D = null
	var best_score: float = -99999.0
	var best_dist_type: int = DistributionType.MEDIUM_PASS
	var best_kick_type: int = BallTrajectory.KickType.GROUND_PASS
	var best_charge: float = 0.25
	var best_sprint: bool = false
	var best_reason: String = "default_forward"

	for mate_item in teammates:
		var mate: Node2D = mate_item as Node2D
		if mate == null or not is_instance_valid(mate) or mate == gk:
			continue
		if mate.get("is_substitute") == true or mate.get("is_goalkeeper") == true:
			continue

		var to_mate: Vector2 = mate.global_position - gk_pos
		var dist: float = to_mate.length()
		if dist < 75.0 or dist > 1350.0:
			continue

		var fwd_gain: float = (mate.global_position.x - gk_pos.x) * dir_sign
		if fwd_gain < -25.0:
			continue

		# Compute openness (nearest opponent to receiver) & lane safety
		var nearest_opp_dist: float = 9999.0
		var lane_blocked: bool = false
		var lane_dir: Vector2 = to_mate / dist
		for opp_item in opponents:
			var opp: Node2D = opp_item as Node2D
			if opp == null or not is_instance_valid(opp):
				continue
			var d_rec: float = opp.global_position.distance_to(mate.global_position)
			if d_rec < nearest_opp_dist:
				nearest_opp_dist = d_rec
			var rel: Vector2 = opp.global_position - gk_pos
			var proj: float = rel.dot(lane_dir)
			if proj > 25.0 and proj < dist - 22.0:
				var perp: float = absf(rel.cross(lane_dir))
				if perp < 38.0:
					lane_blocked = true

		var role_str: String = str(mate.get("position_code")) if mate.get("position_code") != null else ""
		var is_defender: bool = role_str in ["CB", "LCB", "RCB", "LB", "RB", "CDM"]
		var is_attacker: bool = role_str in ["ST", "LW", "RW", "CAM"]

		var dist_type: int = DistributionType.MEDIUM_PASS
		var kick_type: int = BallTrajectory.KickType.DRIVEN_PASS
		var charge: float = 0.42
		var want_sprint: bool = false

		if dist <= c.short_pass_max_dist and not lane_blocked:
			dist_type = DistributionType.SHORT_PASS
			kick_type = BallTrajectory.KickType.GROUND_PASS
			charge = 0.16
		elif dist >= c.long_kick_min_dist or lane_blocked:
			dist_type = DistributionType.LONG_KICK
			kick_type = BallTrajectory.KickType.LOFTED_PASS
			charge = 0.78
		else:
			dist_type = DistributionType.MEDIUM_PASS
			kick_type = BallTrajectory.KickType.DRIVEN_PASS
			charge = 0.44

		var score: float = clampf(nearest_opp_dist, 0.0, 260.0) * 0.65
		if lane_blocked and kick_type != BallTrajectory.KickType.LOFTED_PASS:
			score -= 140.0
		if nearest_opp_dist < 85.0:
			score -= (85.0 - nearest_opp_dist) * 2.1

		# Coordinate with Phase 5 tactical states
		match t_state:
			TeamTacticalAI.TacticalState.BUILD_UP:
				if dist_type == DistributionType.SHORT_PASS and nearest_opp_dist >= 95.0 and box_pressure <= 2:
					score += 125.0
					if is_defender:
						score += 32.0
				elif dist_type == DistributionType.MEDIUM_PASS and not lane_blocked:
					score += 55.0
				elif box_pressure >= 3 and dist_type == DistributionType.LONG_KICK:
					score += 95.0
			TeamTacticalAI.TacticalState.COUNTER_ATTACK:
				score += clampf(fwd_gain, 0.0, 900.0) * 0.24
				if is_attacker:
					score += 90.0
				if dist_type == DistributionType.LONG_KICK:
					score += 75.0
				elif dist_type == DistributionType.MEDIUM_PASS and fwd_gain > 320.0:
					score += 65.0
					var mate_vel: Vector2 = _sanitize_vec(mate.get("velocity"), Vector2.ZERO)
					if mate_vel.length() > 110.0 and not lane_blocked:
						kick_type = BallTrajectory.KickType.THROUGH_BALL
						want_sprint = true
			TeamTacticalAI.TacticalState.ATTACKING, TeamTacticalAI.TacticalState.FINAL_THIRD:
				score += clampf(fwd_gain, 0.0, 750.0) * 0.14
				if dist_type == DistributionType.MEDIUM_PASS:
					score += 62.0
				elif dist_type == DistributionType.LONG_KICK and box_pressure >= 2:
					score += 68.0
				elif dist_type == DistributionType.SHORT_PASS and nearest_opp_dist > 125.0:
					score += 48.0
			_:
				if box_pressure >= 2 and dist_type == DistributionType.LONG_KICK:
					score += 78.0
				elif dist_type == DistributionType.SHORT_PASS and nearest_opp_dist > 110.0:
					score += 65.0
				elif dist_type == DistributionType.MEDIUM_PASS:
					score += 50.0

		if score > best_score:
			best_score = score
			best_target = mate
			best_dist_type = dist_type
			best_kick_type = kick_type
			best_charge = charge
			best_sprint = want_sprint
			best_reason = "%s_%s" % [TeamTacticalAI.get_state_name(t_state), get_distribution_name(dist_type)]

	var aim_dir: Vector2 = Vector2(dir_sign, 0.0)
	if best_target != null:
		var v: Vector2 = best_target.global_position - gk_pos
		if v.length_squared() > 1.0:
			aim_dir = v.normalized()
	else:
		# Safe long clearance fallback upfield
		best_dist_type = DistributionType.LONG_KICK
		best_kick_type = BallTrajectory.KickType.LOFTED_PASS
		best_charge = 0.78
		best_reason = "safe_long_clearance"

	return {
		"type": best_dist_type,
		"kick_type": int(best_kick_type),
		"target": best_target,
		"aim_dir": aim_dir,
		"charge": best_charge,
		"want_sprint": best_sprint,
		"reason": best_reason
	}


# ==============================================================================
# MAIN INDEPENDENT UPDATE STEP (CONFIGURABLE DECISION INTERVAL)
# ==============================================================================

func update(
	gk: Node2D,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	ball_vz: float,
	ball_spin: Vector3,
	ball_owner: Node,
	last_kick_was_shot: bool,
	teammates: Array,
	opponents: Array,
	team_ctx: TeamTacticalAI.TeamTacticalContext,
	delta: float,
	cfg: GoalkeeperAIConfig = null,
	ball_cfg: BallPhysicsConfig = null
) -> GKDecision:
	var t0: int = Time.get_ticks_usec()
	var c: GoalkeeperAIConfig = cfg if cfg != null else GoalkeeperAIConfig.new()
	var b_cfg: BallPhysicsConfig = ball_cfg if ball_cfg != null else BallPhysicsConfig.new()
	var dt: float = clampf(delta, 0.0, 0.05) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	if gk == null or not is_instance_valid(gk):
		last_update_usec = Time.get_ticks_usec() - t0
		return decision

	var safe_ball: Vector2 = PitchGeometry.clamp_to_pitch(_sanitize_vec(ball_pos, PitchGeometry.CENTER_SPOT), 8.0)
	var safe_vel: Vector2 = _sanitize_vec(ball_vel, Vector2.ZERO)
	var safe_h: float = clampf(ball_height if (not is_nan(ball_height) and not is_inf(ball_height)) else 0.0, 0.0, b_cfg.max_height)
	var safe_vz: float = clampf(ball_vz if (not is_nan(ball_vz) and not is_inf(ball_vz)) else 0.0, -b_cfg.max_vertical_speed, b_cfg.max_vertical_speed)
	var safe_spin: Vector3 = _sanitize_vec3(ball_spin, Vector3.ZERO)

	var atk_raw: Variant = gk.get("attack_direction")
	var attack_dir: int = int(atk_raw) if atk_raw != null else 1
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var own_goal: Vector2 = PitchGeometry.get_own_goal_center(attack_dir)

	# Decay internal timers smoothly every tick
	var prev_reaction_timer: float = _reaction_timer
	if _rebound_timer > 0.0:
		_rebound_timer = maxf(0.0, _rebound_timer - dt)
	if _reaction_timer > 0.0:
		_reaction_timer = maxf(0.0, _reaction_timer - dt)
	var reaction_just_completed: bool = (_pending_shot_active and prev_reaction_timer > 0.0 and _reaction_timer <= 0.0)

	decision.should_commit_dive = false
	decision.execute_distribution = false

	# 0. Phase 7 Set-Piece / Stoppage coordination: pause normal sweeping & rebound recovery
	if set_piece_paused:
		decision.state = GKState.POSITIONING
		decision.save_action = SaveAction.NONE
		decision.claiming_rebound = false
		decision.shot_threat_active = false
		decision.want_sprint = false
		if penalty_line_lock:
			decision.target_pos = Vector2(own_goal.x + dir_sign * 10.0, PitchGeometry.CENTER_SPOT.y)
			decision.state_tag = "PENALTY_SET"
		else:
			decision.target_pos = gk.global_position
			decision.state_tag = "SET_PIECE_HOLD"
		last_update_usec = Time.get_ticks_usec() - t0
		return decision

	# 1. Holding the ball -> Distribution flow
	var has_ball: bool = (ball_owner == gk)
	if has_ball:
		if not _was_holding_ball:
			var gk_attrs_hold: Dictionary = _get_cached_gk_attrs(gk)
			var comp: float = clampf(float(gk_attrs_hold.get("composure", 58)), 1.0, 100.0)
			var t_state: int = team_ctx.state if team_ctx != null else TeamTacticalAI.TacticalState.BUILD_UP
			var base_hold: float = lerpf(c.distribution_hold_max, c.distribution_hold_min, comp / 100.0)
			if t_state == TeamTacticalAI.TacticalState.COUNTER_ATTACK:
				base_hold *= 0.45
			_distribution_hold_timer = base_hold
			_was_holding_ball = true
			_pending_shot_active = false
			_rebound_timer = 0.0
		else:
			_distribution_hold_timer = maxf(0.0, _distribution_hold_timer - dt)

		var dist_plan: Dictionary = select_distribution(gk, teammates, opponents, team_ctx, c)
		decision.state = GKState.DISTRIBUTING
		decision.state_tag = "DISTRIBUTING"
		decision.save_action = SaveAction.NONE
		decision.target_pos = gk.global_position
		decision.want_sprint = false
		decision.claiming_rebound = false
		decision.shot_threat_active = false
		decision.distribution_type = int(dist_plan.get("type", DistributionType.MEDIUM_PASS))
		decision.distribution_kick_type = int(dist_plan.get("kick_type", BallTrajectory.KickType.GROUND_PASS))
		decision.distribution_target = dist_plan.get("target", null) as Node2D
		decision.distribution_aim_dir = dist_plan.get("aim_dir", Vector2(dir_sign, 0.0)) as Vector2
		decision.distribution_charge = float(dist_plan.get("charge", 0.25))
		decision.distribution_want_sprint = bool(dist_plan.get("want_sprint", false))
		decision.execute_distribution = (_distribution_hold_timer <= 0.0)
		last_update_usec = Time.get_ticks_usec() - t0
		return decision

	_was_holding_ball = false

	# 2. Currently committed mid-dive: preserve commitment (prevent instant direction reversal)
	if gk.get("is_diving") == true:
		decision.state = GKState.DIVING
		decision.state_tag = get_save_action_name(decision.save_action)
		decision.claiming_rebound = false
		last_update_usec = Time.get_ticks_usec() - t0
		return decision

	# 3. Check whether an incoming shot/deflection velocity changed sharply (immediate wake-up only in threat range!)
	var ball_speed: float = safe_vel.length()
	var dist_ball_goal: float = safe_ball.distance_to(own_goal)
	var approaching_own: bool = (
		ball_owner == null
		and ball_speed >= c.threat_min_ball_speed
		and ((attack_dir >= 0 and safe_vel.x < -35.0) or (attack_dir < 0 and safe_vel.x > 35.0))
	)
	var threat_range: bool = approaching_own and (last_kick_was_shot or dist_ball_goal < 960.0)
	var vel_changed_sharply: bool = threat_range and safe_vel.distance_squared_to(_last_shot_vel_sig) > 3600.0

	_decision_accum += dt
	var should_eval: bool = (_decision_accum >= c.decision_interval - 0.0001) or vel_changed_sharply or reaction_just_completed
	if not should_eval:
		last_update_usec = Time.get_ticks_usec() - t0
		return decision

	_decision_accum = 0.0 if (vel_changed_sharply or _decision_accum > c.decision_interval * 2.0) else maxf(0.0, _decision_accum - c.decision_interval)
	decision_update_count += 1
	var gk_attrs: Dictionary = _get_cached_gk_attrs(gk)

	# 4. Evaluate Shot Trajectory Threat (reusing BallTrajectory.predict_intercept_at_x)
	var plane_x: float = gk.global_position.x

	if threat_range:
		if vel_changed_sharply or _last_prediction.is_empty():
			_last_prediction = BallTrajectory.predict_intercept_at_x(
				safe_ball,
				safe_vel,
				safe_h,
				safe_vz,
				safe_spin,
				plane_x,
				own_goal.x,
				attack_dir,
				b_cfg,
				_scratch_physics,
				c.prediction_max_horizon,
				c.prediction_step_dt
			)
			# Start reaction delay only when a brand-new dangerous shot/deflection arrives
			if not _pending_shot_active or safe_vel.distance_squared_to(_last_shot_vel_sig) > 14400.0:
				_reaction_timer = compute_reaction_delay(gk_attrs, c)
				_pending_shot_active = true
			_last_shot_vel_sig = safe_vel

		var reaches_plane: bool = bool(_last_prediction.get("reaches_plane", false))
		var on_target: bool = bool(_last_prediction.get("on_target", false))
		var pred_pos: Vector2 = _last_prediction.get("plane_pos", safe_ball) as Vector2
		var pred_h: float = float(_last_prediction.get("plane_height", safe_h))
		var pred_t: float = float(_last_prediction.get("time_to_plane", 0.0))
		var pred_spd: float = float(_last_prediction.get("plane_speed", ball_speed))

		decision.predicted_intercept = pred_pos
		decision.predicted_height = pred_h
		decision.predicted_time = pred_t
		decision.shot_on_target = on_target
		decision.shot_threat_active = reaches_plane and on_target

		if reaches_plane and on_target:
			# Respect bounded reaction delay strictly (no superhuman 0ms bypass on point-blank shots)
			if _reaction_timer > 0.0:
				decision.state = GKState.REACTING
				decision.state_tag = "REACTING"
				decision.save_action = SaveAction.NONE
				decision.target_pos = _smoothed_anchor if _has_anchor else gk.global_position
				decision.want_sprint = false
				last_update_usec = Time.get_ticks_usec() - t0
				return decision

			# Clamp intercept target inside goal mouth + small post reach margin
			var clamped_intercept := Vector2(
				plane_x,
				clampf(pred_pos.y, PitchGeometry.GOAL_Y_MIN - 14.0, PitchGeometry.GOAL_Y_MAX + 14.0)
			)
			var cls: Dictionary = classify_save_action(
				gk.global_position,
				clamped_intercept,
				pred_h,
				pred_spd,
				attack_dir,
				gk_attrs,
				c
			)
			decision.save_action = int(cls.get("action", SaveAction.STANDING_SAVE))
			var needs_dive: bool = bool(cls.get("needs_dive", false))
			var dive_rec_timer: float = float(gk.get("dive_recovery_timer")) if gk.get("dive_recovery_timer") != null else 0.0

			if needs_dive and pred_t <= c.dive_trigger_max_time and dive_rec_timer <= 0.0:
				decision.state = GKState.DIVING
				decision.state_tag = get_save_action_name(decision.save_action)
				decision.should_commit_dive = true
				decision.dive_dir = cls.get("dive_dir", Vector2.ZERO) as Vector2
				decision.dive_speed = compute_dive_speed(gk_attrs, c)
				decision.dive_duration = c.dive_duration
				decision.dive_recovery = compute_dive_recovery(gk_attrs, c)
				decision.dive_reach_bonus = c.dive_contact_reach_bonus
				decision.dive_height_bonus = float(cls.get("height_bonus", 0.0))
				decision.target_pos = clamped_intercept
				decision.want_sprint = true
			else:
				decision.state = GKState.CATCHING if decision.save_action == SaveAction.AERIAL_CATCH else GKState.POSITIONING
				decision.state_tag = get_save_action_name(decision.save_action)
				decision.target_pos = clamped_intercept
				decision.want_sprint = gk.global_position.distance_to(clamped_intercept) > 18.0
				decision.dive_height_bonus = float(cls.get("height_bonus", 0.0))

			decision.claiming_rebound = false
			last_update_usec = Time.get_ticks_usec() - t0
			return decision
		else:
			# Ball is NOT on target (going wide or sailing over crossbar) -> hold smart angle position without diving!
			decision.shot_threat_active = false
			decision.shot_on_target = false
			decision.save_action = SaveAction.NONE
	else:
		_pending_shot_active = false
		_last_shot_vel_sig = Vector2.ZERO
		_last_prediction.clear()
		decision.shot_threat_active = false
		decision.shot_on_target = false
		decision.save_action = SaveAction.NONE

	# 5. Rebound Recovery & Loose-Ball Sweep (coordinated with defenders)
	var in_rebound: bool = (_rebound_timer > 0.0)
	var pen_rect: Rect2 = PitchGeometry.LEFT_PENALTY_RECT if attack_dir >= 0 else PitchGeometry.RIGHT_PENALTY_RECT
	var ball_in_box: bool = pen_rect.has_point(safe_ball)
	if ball_owner == null and (in_rebound or (ball_in_box and dist_ball_goal <= c.rebound_claim_max_dist)):
		var gk_dist: float = gk.global_position.distance_to(safe_ball)
		var ball_moving_away: bool = (safe_ball - gk.global_position).dot(safe_vel) > 0.0 and ball_speed > c.rebound_max_chase_ball_speed
		var nearest_def_dist: float = _find_nearest_outfield_dist(teammates, gk, safe_ball)
		var nearest_opp_dist: float = _find_nearest_outfield_dist(opponents, null, safe_ball)

		var defender_claims: bool = nearest_def_dist + c.rebound_defender_yield_margin < gk_dist
		var reachable_loose: bool = (
			not ball_moving_away
			and dist_ball_goal <= c.rebound_claim_max_dist
			and safe_h <= b_cfg.gk_reach_height
			and gk_dist <= nearest_opp_dist + 42.0
		)

		if reachable_loose and not defender_claims:
			decision.state = GKState.REBOUND_RECOVERY
			decision.state_tag = "REBOUND_CLAIM" if in_rebound else "SWEEP_CLAIM"
			decision.target_pos = safe_ball + safe_vel * 0.12
			decision.target_pos = Vector2(
				clampf(decision.target_pos.x, pen_rect.position.x + 16.0, pen_rect.end.x - 16.0),
				clampf(decision.target_pos.y, pen_rect.position.y + 16.0, pen_rect.end.y - 16.0)
			)
			decision.want_sprint = gk_dist > 26.0
			decision.claiming_rebound = true
			last_update_usec = Time.get_ticks_usec() - t0
			return decision

	# 6. Default Goal-Angle Bisection Positioning (with anti-oscillation deadzone & smoothing)
	var raw_anchor: Vector2 = compute_angle_bisection_position(safe_ball, attack_dir, gk_attrs, c)
	if not _has_anchor:
		_smoothed_anchor = raw_anchor
		_has_anchor = true
	elif _smoothed_anchor.distance_to(raw_anchor) > c.positioning_deadzone:
		_smoothed_anchor = _smoothed_anchor.lerp(raw_anchor, c.positioning_smoothing)

	decision.state = GKState.REBOUND_RECOVERY if in_rebound else GKState.POSITIONING
	decision.state_tag = "REBOUND_RECOVER" if in_rebound else "POSITIONING"
	decision.target_pos = _smoothed_anchor
	decision.want_sprint = in_rebound or (gk.global_position.distance_to(_smoothed_anchor) > 48.0 and dist_ball_goal < 520.0)
	decision.claiming_rebound = false
	last_update_usec = Time.get_ticks_usec() - t0
	return decision


# ==============================================================================
# HELPERS
# ==============================================================================

func _get_cached_gk_attrs(gk: Node2D) -> Dictionary:
	var gid: int = gk.get_instance_id()
	if gid != _cached_gk_id or _cached_gk_attrs.is_empty():
		_cached_gk_id = gid
		_cached_gk_attrs = BallInteractionSystem.extract_player_attrs(gk)
	return _cached_gk_attrs

static func _find_nearest_outfield_dist(players: Array, exclude_node: Node, pos: Vector2) -> float:
	var best: float = 99999.0
	for item in players:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p) or p == exclude_node:
			continue
		if p.get("is_substitute") == true or p.get("is_goalkeeper") == true:
			continue
		var d: float = p.global_position.distance_to(pos)
		if d < best:
			best = d
	return best


static func _sanitize_vec(v: Variant, fallback: Vector2) -> Vector2:
	if v is Vector2:
		var vec: Vector2 = v as Vector2
		if not is_nan(vec.x) and not is_nan(vec.y) and not is_inf(vec.x) and not is_inf(vec.y):
			return vec
	return fallback


static func _sanitize_vec3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		var vec: Vector3 = v as Vector3
		if not is_nan(vec.x) and not is_nan(vec.y) and not is_nan(vec.z) and not is_inf(vec.x) and not is_inf(vec.y) and not is_inf(vec.z):
			return vec
	return fallback


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()
