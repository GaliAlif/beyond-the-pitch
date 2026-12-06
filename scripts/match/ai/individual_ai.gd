class_name IndividualAI
extends RefCounted

## Layer B — Individual Tactical AI (10 Hz).
## Converts Layer A's TeamTacticalContext + player role + real PlayerData attributes
## into concrete movement & action intents (ball-carrier actions, support triangles,
## through-ball runs, overlapping fullbacks, underlapping mids, coordinated pressing
## with cover shadows, passing-lane blocking, marking, defensive recovery, and anti-clumping).
## Pure, deterministic, autoload-free. Never executes physics or teleports players.

enum RoleCategory {
	GK,
	CB,
	FB,
	CDM,
	CM,
	CAM,
	WINGER,
	STRIKER
}


class PlayerTacticalIntent extends RefCounted:
	var player_id: int = 0
	var role_category: int = RoleCategory.CM
	var behavior_tag: String = "HOLD_SHAPE"
	var target_pos: Vector2 = PitchGeometry.CENTER_SPOT
	var want_sprint: bool = false
	var want_shield: bool = false
	var desired_action: String = "none" # "none" | "pass" | "shoot" | "standing_tackle" | "sliding_tackle"
	var action_dir: Vector2 = Vector2.RIGHT
	var action_charge: float = 0.20
	var action_want_sprint: bool = false
	var action_want_finesse: bool = false
	var pass_target: Node = null
	var is_primary_presser: bool = false
	var is_lane_cover: bool = false
	var marked_opponent: Node = null
	var cover_shadow_pos: Vector2 = Vector2.ZERO


var _intents: Dictionary = {} # player_instance_id -> PlayerTacticalIntent
var _back_xs_buf: Array[float] = []
var last_update_usec: int = 0


func reset() -> void:
	_intents.clear()
	last_update_usec = 0


func get_intent(player: Node) -> PlayerTacticalIntent:
	if player == null or not is_instance_valid(player):
		return null
	return _intents.get(player.get_instance_id(), null) as PlayerTacticalIntent


func clear_intent(player: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	_intents.erase(player.get_instance_id())


static func classify_role(role_tag: String, position_code: String, is_goalkeeper: bool) -> int:
	if is_goalkeeper or role_tag == "GK" or position_code == "GK":
		return RoleCategory.GK
	match role_tag:
		"LCB", "RCB", "CB":
			return RoleCategory.CB
		"LB", "RB":
			return RoleCategory.FB
		"CDM", "LCDM", "RCDM":
			return RoleCategory.CDM
		"CAM":
			return RoleCategory.CAM
		"LW", "RW", "LM", "RM", "LAM", "RAM":
			return RoleCategory.WINGER
		"ST", "LST", "RST":
			return RoleCategory.STRIKER
	match position_code:
		"CB":
			return RoleCategory.CB
		"LB", "RB":
			return RoleCategory.FB
		"CDM":
			return RoleCategory.CDM
		"CAM":
			return RoleCategory.CAM
		"LW", "RW":
			return RoleCategory.WINGER
		"ST":
			return RoleCategory.STRIKER
		_:
			return RoleCategory.CM


static func get_role_name(role_cat: int) -> String:
	match role_cat:
		RoleCategory.GK: return "GK"
		RoleCategory.CB: return "CB"
		RoleCategory.FB: return "FB"
		RoleCategory.CDM: return "CDM"
		RoleCategory.CM: return "CM"
		RoleCategory.CAM: return "CAM"
		RoleCategory.WINGER: return "WINGER"
		RoleCategory.STRIKER: return "STRIKER"
		_: return "CM"


func evaluate_team(
	ctx: TeamTacticalAI.TeamTacticalContext,
	teammates: Array,
	opponents: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	pending_pass_sender: Node,
	pass_request_target: Node,
	config: TacticalAIConfig
) -> void:
	var t0: int = Time.get_ticks_usec()
	var cfg: TacticalAIConfig = config if config != null else TacticalAIConfig.new()
	var safe_ball: Vector2 = PitchGeometry.clamp_to_pitch(TeamTacticalAI._sanitize_vec(ball_pos, PitchGeometry.CENTER_SPOT), 8.0)
	var safe_ball_vel: Vector2 = TeamTacticalAI._sanitize_vec(ball_vel, Vector2.ZERO)

	for item in teammates:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		var pid: int = p.get_instance_id()
		var intent: PlayerTacticalIntent = _intents.get(pid, null) as PlayerTacticalIntent
		if intent == null:
			intent = PlayerTacticalIntent.new()
			intent.player_id = pid
			_intents[pid] = intent

		var is_gk: bool = (p.get("is_goalkeeper") == true)
		var role_raw: Variant = p.get("role_tag")
		var pos_raw: Variant = p.get("position_code")
		var role_str: String = str(role_raw) if role_raw != null else "CM"
		var pos_str: String = str(pos_raw) if pos_raw != null else "CM"
		var raw_s: Variant = p.get("formation_slot")
		var slot_idx: int = int(raw_s) if raw_s != null else -1
		intent.role_category = classify_role(role_str, pos_str, is_gk)
		intent.desired_action = "none"
		intent.want_sprint = false
		intent.want_shield = false
		intent.pass_target = null
		intent.is_primary_presser = ctx.primary_presser_ids.has(pid)
		intent.is_lane_cover = ctx.lane_cover_ids.has(pid)
		intent.marked_opponent = ctx.marking_assignments.get(pid, null) as Node

		if is_gk:
			intent.behavior_tag = "GOALKEEPER"
			intent.target_pos = p.global_position
			continue

		var formation_anchor: Vector2 = ctx.slot_world_targets.get(slot_idx, p.global_position) as Vector2
		var has_ball: bool = (ball_owner == p)

		if has_ball:
			_evaluate_ball_carrier(intent, p, ctx, teammates, opponents, pass_request_target, cfg)
		elif ctx.has_possession:
			_evaluate_attacking_off_ball(intent, p, ctx, formation_anchor, teammates, opponents, safe_ball, ball_owner, cfg)
		else:
			_evaluate_defending_off_ball(intent, p, ctx, formation_anchor, teammates, opponents, safe_ball, safe_ball_vel, ball_owner, pending_pass_sender, cfg)

		# Apply spatial anti-clumping (strictly excluding GK, preserving formation backbone)
		if not has_ball and not intent.is_primary_presser:
			intent.target_pos = _apply_anti_clumping(p, intent.target_pos, teammates, cfg)
		intent.target_pos = PitchGeometry.clamp_to_pitch(TeamTacticalAI._sanitize_vec(intent.target_pos, formation_anchor), 26.0)

	last_update_usec = Time.get_ticks_usec() - t0


func _evaluate_ball_carrier(
	intent: PlayerTacticalIntent,
	p: Node2D,
	ctx: TeamTacticalAI.TeamTacticalContext,
	teammates: Array,
	opponents: Array,
	pass_request_target: Node,
	cfg: TacticalAIConfig
) -> void:
	var goal_pos: Vector2 = PitchGeometry.get_attack_goal_center(ctx.attack_direction)
	var goal_dist: float = p.global_position.distance_to(goal_pos)
	var sta: float = TeamTacticalAI._safe_float(p.get("match_stamina"), 100.0)
	var shooting: float = float(TeamTacticalAI._extract_attr(p, "shooting", 58))
	var passing: float = float(TeamTacticalAI._extract_attr(p, "passing", 58))
	var vision: float = float(TeamTacticalAI._extract_attr(p, "vision", 55))
	var dribbling: float = float(TeamTacticalAI._extract_attr(p, "dribbling", 58))
	var strength: float = float(TeamTacticalAI._extract_attr(p, "strength", 55))

	# 1. Honor user pass call swiftly
	if ctx.team_id == 0 and pass_request_target != null and is_instance_valid(pass_request_target) and pass_request_target != p:
		var to_u: Vector2 = (pass_request_target as Node2D).global_position - p.global_position
		var du: float = to_u.length()
		if du > 24.0:
			intent.behavior_tag = "PASS_TO_USER"
			intent.desired_action = "pass"
			intent.pass_target = pass_request_target
			intent.action_dir = to_u / du
			intent.action_charge = clampf((du - 160.0) / 360.0, 0.05, 0.85)
			intent.action_want_sprint = du > 270.0
			intent.target_pos = p.global_position + intent.action_dir * 40.0
			return

	# 2. Shooting opportunity (range scales slightly with shooting attribute)
	var eff_shoot_range: float = cfg.ai_shoot_range + (shooting - 60.0) * 1.4
	if goal_dist <= eff_shoot_range:
		var aim: Vector2 = (goal_pos - p.global_position).normalized()
		var lateral: float = absf(p.global_position.y - goal_pos.y)
		intent.behavior_tag = "SHOOT_OPPORTUNITY"
		intent.desired_action = "shoot"
		intent.action_dir = aim
		intent.action_want_finesse = lateral > 95.0 and (shooting + dribbling) >= 122.0
		intent.action_want_sprint = goal_dist > 220.0 and not intent.action_want_finesse
		intent.action_charge = clampf(0.32 + (goal_dist / 420.0) * 0.40, 0.25, 0.76)
		intent.target_pos = goal_pos
		return

	# 3. Evaluate progressive / support passing options under pressure or counter-attack
	var nearest_opp_dist: float = _nearest_opponent_dist(p.global_position, opponents)
	var best_pass: Dictionary = _find_best_pass_option(p, ctx, teammates, opponents, vision, passing)
	var best_mate: Node2D = best_pass.get("mate", null) as Node2D
	var best_score: float = float(best_pass.get("score", -99.0))

	var should_pass: bool = false
	if best_mate != null:
		if nearest_opp_dist <= cfg.ai_pass_pressure_dist:
			should_pass = true
		elif ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK and best_score > 0.65:
			should_pass = true
		elif ctx.state == TeamTacticalAI.TacticalState.BUILD_UP and intent.role_category == RoleCategory.CB and best_score > 0.35:
			should_pass = true
		elif best_score > 0.85 and (passing + vision) >= 120.0:
			should_pass = true

	if should_pass and best_mate != null:
		var to_mate: Vector2 = best_mate.global_position - p.global_position
		var dist_m: float = maxf(1.0, to_mate.length())
		var lane_blocked: bool = bool(best_pass.get("blocked", false))
		intent.behavior_tag = "PROGRESSIVE_PASS"
		intent.desired_action = "pass"
		intent.pass_target = best_mate
		intent.action_dir = to_mate / dist_m
		intent.action_want_sprint = bool(best_pass.get("is_through", false))
		intent.action_charge = 0.78 if (lane_blocked and dist_m > 300.0) else clampf((dist_m - 150.0) / 420.0, 0.05, 0.58)
		intent.target_pos = p.global_position + intent.action_dir * 45.0
		return

	# 4. Controlled dribble with evasion or shielding under tight body pressure
	var carry_dir: Vector2 = (goal_pos - p.global_position).normalized()
	for o_item in opponents:
		var opp: Node2D = o_item as Node2D
		if opp == null or not is_instance_valid(opp):
			continue
		var away: Vector2 = p.global_position - opp.global_position
		var d: float = away.length()
		if d > 1.0 and d < 100.0:
			carry_dir += (away / d) * (1.0 - d / 100.0) * 0.82
	carry_dir = carry_dir.normalized() if carry_dir.length_squared() > 0.01 else Vector2(float(ctx.attack_direction), 0.0)

	intent.want_shield = nearest_opp_dist < 46.0 and strength >= 55.0
	intent.want_sprint = (not intent.want_shield) and sta > 34.0 and nearest_opp_dist > 70.0
	intent.behavior_tag = "SHIELD_BALL" if intent.want_shield else "DRIBBLE_CARRY"
	intent.target_pos = p.global_position + carry_dir * 140.0


func _evaluate_attacking_off_ball(
	intent: PlayerTacticalIntent,
	p: Node2D,
	ctx: TeamTacticalAI.TeamTacticalContext,
	anchor: Vector2,
	_teammates: Array,
	opponents: Array,
	ball_pos: Vector2,
	ball_owner: Node,
	cfg: TacticalAIConfig
) -> void:
	var atk: float = float(ctx.attack_direction)
	var sta: float = TeamTacticalAI._safe_float(p.get("match_stamina"), 100.0)
	var pos_attr: float = float(TeamTacticalAI._extract_attr(p, "positioning", 55))
	var pace_attr: float = float(TeamTacticalAI._extract_attr(p, "pace", 58))
	var dist_ball: float = p.global_position.distance_to(ball_pos)
	var pr: Rect2 = PitchGeometry.PITCH_RECT

	var target: Vector2 = anchor
	intent.behavior_tag = "ATTACK_SHAPE"

	var carrier_on_same_flank: bool = (absf(p.global_position.y - ball_pos.y) < 340.0)
	var carrier_is_wide: bool = absf(ball_pos.y - PitchGeometry.CENTER_SPOT.y) > 250.0
	var p_side_sign: float = -1.0 if anchor.y < PitchGeometry.CENTER_SPOT.y else 1.0

	match intent.role_category:
		RoleCategory.CB:
			# Split wide in build-up; hold structured rest-defense line in attack/final third
			if ctx.state == TeamTacticalAI.TacticalState.BUILD_UP:
				target = Vector2(anchor.x, clampf(anchor.y + p_side_sign * 70.0, pr.position.y + 90.0, pr.end.y - 90.0))
				intent.behavior_tag = "BUILD_UP_SPLIT"
			else:
				target = anchor
				intent.behavior_tag = "REST_DEFENSE"

		RoleCategory.FB:
			# Overlapping fullback run outside winger when ball is on same flank in Attacking/Final Third
			if (
				(ctx.state == TeamTacticalAI.TacticalState.ATTACKING or ctx.state == TeamTacticalAI.TacticalState.FINAL_THIRD)
				and carrier_on_same_flank
				and sta > 38.0
				and ctx.ball_norm_pos.x > 0.42
			):
				var touchline_y: float = pr.position.y + 72.0 if p_side_sign < 0.0 else pr.end.y - 72.0
				target = Vector2(
					clampf(ball_pos.x + atk * cfg.overlap_forward_offset, pr.position.x + 120.0, pr.end.x - 100.0),
					touchline_y
				)
				intent.behavior_tag = "OVERLAP_RUN"
				intent.want_sprint = sta > 42.0 and pace_attr >= 54.0
			else:
				target = anchor
				intent.behavior_tag = "FB_BALANCE"

		RoleCategory.CDM:
			# Anchor pivot behind ball as reliable recycle outlet & rest-defense cover
			var pivot_x: float = clampf(ball_pos.x - atk * 185.0, pr.position.x + 180.0, pr.end.x - 180.0)
			var pivot_y: float = lerpf(anchor.y, ball_pos.y, 0.38)
			target = Vector2(lerpf(anchor.x, pivot_x, 0.60), pivot_y)
			intent.behavior_tag = "PIVOT_SUPPORT"

		RoleCategory.CM, RoleCategory.CAM:
			# Underlapping run into the half-space when ball is wide on same flank; else passing triangle support
			if (
				(ctx.state == TeamTacticalAI.TacticalState.ATTACKING or ctx.state == TeamTacticalAI.TacticalState.FINAL_THIRD)
				and carrier_is_wide
				and carrier_on_same_flank
				and sta > 35.0
			):
				var half_space_y: float = PitchGeometry.CENTER_SPOT.y + p_side_sign * 185.0
				target = Vector2(
					clampf(ball_pos.x + atk * cfg.underlap_forward_offset, pr.position.x + 160.0, pr.end.x - 120.0),
					half_space_y
				)
				intent.behavior_tag = "UNDERLAP_RUN"
				intent.want_sprint = sta > 40.0
			elif ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK:
				target = Vector2(clampf(anchor.x + atk * 240.0, pr.position.x + 140.0, pr.end.x - 120.0), anchor.y)
				intent.behavior_tag = "COUNTER_SUPPORT"
				intent.want_sprint = sta > 34.0
			else:
				# Short support triangle at ideal passing distance
				target = _compute_support_pocket(anchor, ball_pos, atk, pos_attr, cfg)
				intent.behavior_tag = "SHORT_SUPPORT"

		RoleCategory.WINGER:
			if ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK:
				var wide_y: float = pr.position.y + 130.0 if p_side_sign < 0.0 else pr.end.y - 130.0
				target = Vector2(clampf(ball_pos.x + atk * 310.0, pr.position.x + 140.0, pr.end.x - 110.0), wide_y)
				intent.behavior_tag = "COUNTER_WING_RUN"
				intent.want_sprint = sta > 30.0
			elif ctx.state == TeamTacticalAI.TacticalState.FINAL_THIRD and not carrier_on_same_flank:
				# Back-post diagonal attack when ball is on opposite wing
				target = Vector2(
					clampf(PitchGeometry.get_attack_goal_center(ctx.attack_direction).x - atk * 180.0, pr.position.x + 140.0, pr.end.x - 140.0),
					PitchGeometry.CENTER_SPOT.y + p_side_sign * 160.0
				)
				intent.behavior_tag = "FAR_POST_RUN"
				intent.want_sprint = sta > 38.0
			else:
				# Hold wide lane to stretch defensive block
				var stretch_y: float = pr.position.y + 115.0 if p_side_sign < 0.0 else pr.end.y - 115.0
				target = Vector2(lerpf(anchor.x, ball_pos.x + atk * 120.0, 0.35), lerpf(anchor.y, stretch_y, 0.65))
				intent.behavior_tag = "WIDE_STRETCH"

		RoleCategory.STRIKER:
			var opp_line_x: float = _estimate_opponent_backline_x(opponents, ctx.attack_direction)
			var carrier_facing_fwd: bool = false
			if ball_owner != null and is_instance_valid(ball_owner):
				var cf: Variant = ball_owner.get("facing_dir")
				if cf is Vector2:
					carrier_facing_fwd = (cf as Vector2).dot(Vector2(atk, 0.0)) > 0.35

			if ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK or (carrier_facing_fwd and dist_ball < 540.0 and sta > 36.0):
				# Timed through-ball run stretching behind opposition backline
				var run_x: float = clampf(opp_line_x + atk * 65.0, pr.position.x + 130.0, pr.end.x - 115.0)
				var run_y: float = clampf(lerpf(anchor.y, PitchGeometry.CENTER_SPOT.y + (ball_pos.y - PitchGeometry.CENTER_SPOT.y) * 0.25, 0.5), pr.position.y + 150.0, pr.end.y - 150.0)
				target = Vector2(run_x, run_y)
				intent.behavior_tag = "THROUGH_BALL_RUN"
				intent.want_sprint = sta > 32.0
			else:
				target = Vector2(lerpf(anchor.x, opp_line_x - atk * 35.0, 0.55), anchor.y)
				intent.behavior_tag = "CENTRAL_STRIKER"

	intent.target_pos = target
	if not intent.want_sprint:
		intent.want_sprint = p.global_position.distance_to(target) > 220.0 and sta > 45.0


func _evaluate_defending_off_ball(
	intent: PlayerTacticalIntent,
	p: Node2D,
	ctx: TeamTacticalAI.TeamTacticalContext,
	anchor: Vector2,
	_teammates: Array,
	opponents: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	pending_pass_sender: Node,
	cfg: TacticalAIConfig
) -> void:
	var sta: float = TeamTacticalAI._safe_float(p.get("match_stamina"), 100.0)
	var tackling: float = float(TeamTacticalAI._extract_attr(p, "tackling", 55))
	var interceptions: float = float(TeamTacticalAI._extract_attr(p, "interceptions", 55))
	var marking: float = float(TeamTacticalAI._extract_attr(p, "marking", 55))
	var own_goal: Vector2 = PitchGeometry.get_own_goal_center(ctx.attack_direction)

	# 1. Primary Presser (strictly 1-2 per team selected by Layer A)
	if intent.is_primary_presser:
		# Respect goalkeeper release space: screen short passing lane instead of standing inside GK punt arc
		if ball_owner != null and is_instance_valid(ball_owner) and ball_owner.get("is_goalkeeper") == true:
			var gk_pos: Vector2 = (ball_owner as Node2D).global_position
			var gk_atk: float = float(ball_owner.get("attack_direction")) if ball_owner.get("attack_direction") != null else -ctx.attack_direction
			var stand_off: Vector2 = PitchGeometry.clamp_to_pitch(gk_pos + Vector2(gk_atk * 135.0, clampf(p.global_position.y - gk_pos.y, -95.0, 95.0)), 24.0)
			intent.target_pos = stand_off
			intent.behavior_tag = "GK_SCREEN_PRESS"
			intent.want_sprint = p.global_position.distance_to(stand_off) > 90.0 and sta > cfg.min_player_stamina_to_press
			return

		# Cover shadow approach: press from slight angle blocking carrier's forward pass lane
		var lead_ball: Vector2 = ball_pos + ball_vel * 0.12
		var cover_pos: Vector2 = _compute_cover_shadow_approach(lead_ball, ball_owner, opponents, own_goal, cfg)
		intent.cover_shadow_pos = cover_pos
		intent.target_pos = cover_pos if p.global_position.distance_to(lead_ball) > 52.0 else lead_ball
		intent.behavior_tag = "PRIMARY_PRESS"
		intent.want_sprint = sta > cfg.min_player_stamina_to_press and (ctx.pressing_intensity > 0.45 or p.global_position.distance_to(lead_ball) > 75.0)

		# Action trigger: standing or sliding tackle via shared FootballActionSystem
		if ball_owner != null and is_instance_valid(ball_owner) and int(ball_owner.get("team_id")) != ctx.team_id:
			var opp_pos: Vector2 = (ball_owner as Node2D).global_position
			var opp_dist: float = p.global_position.distance_to(opp_pos)
			if opp_dist <= cfg.ai_standing_tackle_range:
				intent.desired_action = "standing_tackle"
				intent.action_dir = (opp_pos - p.global_position).normalized()
			elif opp_dist >= cfg.ai_sliding_tackle_min_range and opp_dist <= cfg.ai_sliding_tackle_max_range and tackling >= 62.0 and sta > 32.0:
				intent.desired_action = "sliding_tackle"
				intent.action_dir = (opp_pos - p.global_position).normalized()
		return

	# 2. Active Opponent Pass Interception Read (nearby non-pressing defender steps into passing lane)
	if ball_owner == null and pending_pass_sender != null and is_instance_valid(pending_pass_sender):
		if int(pending_pass_sender.get("team_id")) != ctx.team_id and ball_vel.length() > 165.0:
			var intercept_pt: Vector2 = ball_pos + ball_vel * 0.22
			var read_range: float = lerpf(115.0, 185.0, interceptions / 100.0)
			if p.global_position.distance_to(intercept_pt) < read_range:
				intent.behavior_tag = "INTERCEPT_LANE"
				intent.target_pos = intercept_pt
				intent.want_sprint = sta > 28.0
				return

	# 3. Passing-Lane Coverage (secondary pressing role blocking dangerous passing outlets)
	if intent.is_lane_cover and ball_owner != null and is_instance_valid(ball_owner):
		var lane_pt: Vector2 = _compute_passing_lane_block(p, ball_owner, opponents, anchor, own_goal)
		intent.behavior_tag = "LANE_COVER"
		intent.target_pos = lane_pt
		intent.want_sprint = p.global_position.distance_to(lane_pt) > 120.0 and sta > 32.0
		return

	# 4. Immediate Defensive Recovery during Attack->Defense Transition
	if ctx.state == TeamTacticalAI.TacticalState.DEFENSIVE_TRANSITION:
		intent.behavior_tag = "DEFENSIVE_RECOVERY"
		intent.target_pos = anchor
		intent.want_sprint = p.global_position.distance_to(anchor) > 90.0 and sta > 26.0
		return

	# 5. Marking assigned dangerous opponent while respecting defensive line & formation anchor
	if intent.marked_opponent != null and is_instance_valid(intent.marked_opponent):
		var opp_pos: Vector2 = (intent.marked_opponent as Node2D).global_position
		var to_goal: Vector2 = (own_goal - opp_pos).normalized()
		var tightness: float = lerpf(0.45, 0.78, marking / 100.0)
		var mark_spot: Vector2 = opp_pos + to_goal * cfg.marking_goal_side_offset
		# Blend between dynamic formation anchor and goal-side mark spot so shape isn't broken!
		var blended: Vector2 = anchor.lerp(mark_spot, tightness)
		if intent.role_category == RoleCategory.CB:
			# CBs stay tethered to team defensive line, but ALWAYS drop goal-side if marked striker slips behind
			blended.x = lerpf(blended.x, ctx.defensive_line_world_x, 0.45)
			if ctx.attack_direction >= 0:
				blended.x = minf(blended.x, mark_spot.x)
			else:
				blended.x = maxf(blended.x, mark_spot.x)
		intent.behavior_tag = "MARK_OPPONENT"
		intent.target_pos = blended
		intent.want_sprint = p.global_position.distance_to(blended) > 150.0 and sta > 34.0
		return

	# 6. Structured Formation Block & Defensive Support
	intent.behavior_tag = "DEFENSIVE_SHAPE"
	intent.target_pos = anchor
	intent.want_sprint = p.global_position.distance_to(anchor) > 170.0 and sta > 38.0


func _compute_cover_shadow_approach(
	ball_pos: Vector2,
	ball_owner: Node,
	opponents: Array,
	own_goal: Vector2,
	cfg: TacticalAIConfig
) -> Vector2:
	# Find carrier's most dangerous forward passing target and shade slightly onto that shadow line
	var threat_dir: Vector2 = (own_goal - ball_pos).normalized()
	if ball_owner != null and is_instance_valid(ball_owner):
		var best_opp: Node2D = null
		var best_d: float = 420.0
		for item in opponents:
			var o: Node2D = item as Node2D
			if o == null or not is_instance_valid(o) or o == ball_owner or o.get("is_goalkeeper") == true:
				continue
			var d_ball: float = o.global_position.distance_to(ball_pos)
			if d_ball < best_d and o.global_position.distance_to(own_goal) < ball_pos.distance_to(own_goal):
				best_d = d_ball
				best_opp = o
		if best_opp != null:
			threat_dir = (best_opp.global_position - ball_pos).normalized()
	return ball_pos + threat_dir * cfg.cover_shadow_offset


func _compute_passing_lane_block(
	p: Node2D,
	ball_owner: Node,
	opponents: Array,
	anchor: Vector2,
	own_goal: Vector2
) -> Vector2:
	var bpos: Vector2 = (ball_owner as Node2D).global_position
	var best_lane_pt: Vector2 = anchor
	var best_score: float = -INF
	for item in opponents:
		var o: Node2D = item as Node2D
		if o == null or not is_instance_valid(o) or o == ball_owner or o.get("is_goalkeeper") == true:
			continue
		var d: float = bpos.distance_to(o.global_position)
		if d < 60.0 or d > 540.0:
			continue
		var mid_lane: Vector2 = bpos.lerp(o.global_position, 0.45)
		var danger: float = clampf(1.0 - (o.global_position.distance_to(own_goal) / 2200.0), 0.0, 1.0)
		var reach_cost: float = p.global_position.distance_to(mid_lane) / 600.0
		var score: float = danger * 1.6 - reach_cost
		if score > best_score:
			best_score = score
			best_lane_pt = mid_lane
	return anchor.lerp(best_lane_pt, 0.72)


func _compute_support_pocket(
	anchor: Vector2,
	ball_pos: Vector2,
	atk_dir: float,
	positioning_attr: float,
	cfg: TacticalAIConfig
) -> Vector2:
	var to_anchor: Vector2 = anchor - ball_pos
	var dist: float = to_anchor.length()
	if dist < cfg.support_ideal_min_dist:
		var push_dir: Vector2 = to_anchor.normalized() if dist > 1.0 else Vector2(atk_dir, 0.6).normalized()
		return ball_pos + push_dir * cfg.support_ideal_min_dist
	if dist > cfg.support_ideal_max_dist:
		var pull: float = lerpf(0.28, 0.52, positioning_attr / 100.0)
		return anchor.lerp(ball_pos + to_anchor.normalized() * cfg.support_ideal_max_dist, pull)
	return anchor


func _find_best_pass_option(
	carrier: Node2D,
	ctx: TeamTacticalAI.TeamTacticalContext,
	teammates: Array,
	opponents: Array,
	vision: float,
	passing: float
) -> Dictionary:
	var atk: float = float(ctx.attack_direction)
	var best_mate: Node2D = null
	var best_score: float = -99.0
	var best_blocked: bool = false
	var best_through: bool = false

	for item in teammates:
		var mate: Node2D = item as Node2D
		if mate == null or mate == carrier or not is_instance_valid(mate) or mate.get("is_goalkeeper") == true:
			continue
		var diff: Vector2 = mate.global_position - carrier.global_position
		var dist: float = diff.length()
		if dist < 55.0 or dist > 620.0:
			continue

		var forward_gain: float = (diff.x * atk) / 420.0
		var blocked: bool = _is_lane_crowded(carrier.global_position, mate.global_position, opponents, 30.0)
		var opp_near_mate: float = _nearest_opponent_dist(mate.global_position, opponents)
		var openness: float = clampf(opp_near_mate / 120.0, 0.0, 1.0)
		var mate_vel_raw: Variant = mate.get("velocity")
		var mate_vel: Vector2 = mate_vel_raw as Vector2 if mate_vel_raw is Vector2 else Vector2.ZERO
		var running_fwd: bool = (mate_vel.x * atk) > 125.0 and forward_gain > 0.20

		var vision_bonus: float = (vision / 100.0) * 0.25 if forward_gain > 0.25 else 0.0
		var pass_range_pen: float = maxf(0.0, (dist - 360.0) / 400.0) * lerpf(0.65, 0.20, passing / 100.0)
		var score: float = forward_gain * 0.85 + openness * 0.70 + vision_bonus - pass_range_pen - (0.55 if blocked else 0.0) + (0.25 if running_fwd else 0.0)
		if score > best_score:
			best_score = score
			best_mate = mate
			best_blocked = blocked
			best_through = running_fwd

	return {"mate": best_mate, "score": best_score, "blocked": best_blocked, "is_through": best_through}


func _apply_anti_clumping(
	p: Node2D,
	desired_target: Vector2,
	teammates: Array,
	cfg: TacticalAIConfig
) -> Vector2:
	var push: Vector2 = Vector2.ZERO
	var min_sep: float = cfg.min_teammate_separation
	var min_sep_sq: float = min_sep * min_sep
	for item in teammates:
		var mate: Node2D = item as Node2D
		if mate == null or mate == p or not is_instance_valid(mate):
			continue
		# Strictly exclude goalkeeper from outfield separation rules
		if mate.get("is_goalkeeper") == true:
			continue
		var away: Vector2 = desired_target - mate.global_position
		var dist_sq: float = away.length_squared()
		if dist_sq < min_sep_sq:
			var dist: float = sqrt(dist_sq)
			var dir: Vector2
			if dist > 2.0:
				dir = away / dist
			else:
				var body_away: Vector2 = p.global_position - mate.global_position
				if body_away.length_squared() > 0.25:
					dir = body_away.normalized()
				else:
					dir = Vector2(1.0, 0.0) if p.get_instance_id() > mate.get_instance_id() else Vector2(-1.0, 0.0)
			push += dir * ((min_sep - dist) / min_sep) * cfg.separation_push_strength
	return desired_target + push.limit_length(cfg.separation_push_strength * 1.35)


func _estimate_opponent_backline_x(opponents: Array, attack_dir: int) -> float:
	_back_xs_buf.clear()
	for item in opponents:
		var o: Node2D = item as Node2D
		if o == null or not is_instance_valid(o) or o.get("is_goalkeeper") == true:
			continue
		_back_xs_buf.append(o.global_position.x)
	if _back_xs_buf.is_empty():
		return PitchGeometry.CENTER_SPOT.x + float(attack_dir) * 400.0
	_back_xs_buf.sort()
	# Deepest outfield defenders (closest to opponent goal)
	if attack_dir >= 0:
		var idx: int = maxi(0, _back_xs_buf.size() - 2)
		return _back_xs_buf[idx]
	var idx_l: int = mini(_back_xs_buf.size() - 1, 1)
	return _back_xs_buf[idx_l]


static func _nearest_opponent_dist(pos: Vector2, opponents: Array) -> float:
	var best_sq: float = INF
	for item in opponents:
		var o: Node2D = item as Node2D
		if o == null or not is_instance_valid(o):
			continue
		var d_sq: float = pos.distance_squared_to(o.global_position)
		if d_sq < best_sq:
			best_sq = d_sq
	return sqrt(best_sq) if best_sq < INF else INF


static func _is_lane_crowded(a: Vector2, b: Vector2, opponents: Array, corridor: float) -> bool:
	var seg: Vector2 = b - a
	var len_sq: float = seg.length_squared()
	if len_sq < 400.0:
		return false
	var corr_sq: float = corridor * corridor
	for item in opponents:
		var o: Node2D = item as Node2D
		if o == null or not is_instance_valid(o):
			continue
		var t: float = clampf((o.global_position - a).dot(seg) / len_sq, 0.0, 1.0)
		if t < 0.12 or t > 0.88:
			continue
		if o.global_position.distance_squared_to(a + seg * t) <= corr_sq:
			return true
	return false
