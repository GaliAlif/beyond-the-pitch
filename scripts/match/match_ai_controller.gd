class_name MatchAIController
extends Node

## Phase 5/6 Two-Layer 11v11 Tactical AI + Specialized Goalkeeper AI Controller.
## Layer A (TeamTacticalAI, ~5 Hz): team state, formation shape, defensive line,
## compactness, pressing coordination (max 1-2 pressers), lane cover, marking.
## Layer B (IndividualAI, ~10 Hz): role-aware attacking/defending movement & action intents.
## GoalkeeperAI (independent ~20 Hz + threat wakeup): angle-bisection positioning,
## trajectory prediction, reaction delay, committed diving, safe-zone parry,
## rebound recovery, and tactical distribution.
## Execution (60 Hz): delegates physical movement to Phase 3 PlayerMovementComponent
## and ball actions to Phase 4 FootballActionSystem.

enum AIState {
	IDLE,
	SUPPORT,
	CHASE_BALL,
	DRIBBLE_ATTACK,
	PASS_OR_SHOOT,
	DEFEND_GOAL,
	GOALKEEPER
}

@export var config: TacticalAIConfig = null
@export var gk_config: GoalkeeperAIConfig = null

var home_tactical_ai: TeamTacticalAI = TeamTacticalAI.new()
var away_tactical_ai: TeamTacticalAI = TeamTacticalAI.new()
var individual_ai: IndividualAI = IndividualAI.new()
var home_gk_ai: GoalkeeperAI = GoalkeeperAI.new()
var away_gk_ai: GoalkeeperAI = GoalkeeperAI.new()

var _action_timers: Dictionary = {}
var _pass_request_target: MatchFootballer = null
var _pass_request_timer: float = 0.0

var _team_0: Array[MatchFootballer] = []
var _team_1: Array[MatchFootballer] = []
var _team_accum_0: float = 0.0
var _team_accum_1: float = 0.0
var _indiv_accum_0: float = 0.0
var _indiv_accum_1: float = 0.0
var _last_owner_id: int = -1
var _last_possessing_team: int = -1

# Performance & scheduling telemetry
var last_team_ai_usec: int = 0
var last_individual_ai_usec: int = 0
var last_gk_ai_usec: int = 0
var last_step_usec: int = 0
var team_update_count: int = 0
var individual_update_count: int = 0
var gk_update_count: int = 0
var set_piece_active: bool = false
var active_set_piece_type: String = ""


func _ready() -> void:
	if config == null:
		config = TacticalAIConfig.new()
	if gk_config == null:
		gk_config = GoalkeeperAIConfig.new()


func configure_teams(home_formation_id: String, away_formation_id: String) -> void:
	if config == null:
		config = TacticalAIConfig.new()
	if gk_config == null:
		gk_config = GoalkeeperAIConfig.new()
	home_tactical_ai.configure(0, 1, home_formation_id)
	away_tactical_ai.configure(1, -1, away_formation_id)
	reset_tactics()


func reset_tactics() -> void:
	home_tactical_ai.reset()
	away_tactical_ai.reset()
	individual_ai.reset()
	home_gk_ai.reset()
	away_gk_ai.reset()
	_action_timers.clear()
	_team_accum_0 = 0.0
	_team_accum_1 = 0.0
	_indiv_accum_0 = 0.0
	_indiv_accum_1 = 0.0
	_last_owner_id = -1
	_last_possessing_team = -1
	last_team_ai_usec = 0
	last_individual_ai_usec = 0
	last_gk_ai_usec = 0
	last_step_usec = 0
	team_update_count = 0
	individual_update_count = 0
	gk_update_count = 0
	set_piece_active = false
	active_set_piece_type = ""


func configure_set_piece(
	active: bool,
	restart_type: String = "",
	awarded_team_id: int = -1,
	gk_penalty_line: bool = false
) -> void:
	set_piece_active = active
	active_set_piece_type = restart_type if active else ""
	home_tactical_ai.context.set_piece_active = active
	home_tactical_ai.context.set_piece_type = active_set_piece_type
	home_tactical_ai.context.set_piece_awarded_team = awarded_team_id
	away_tactical_ai.context.set_piece_active = active
	away_tactical_ai.context.set_piece_type = active_set_piece_type
	away_tactical_ai.context.set_piece_awarded_team = awarded_team_id

	var home_is_defending_pen: bool = active and gk_penalty_line and awarded_team_id == 1
	var away_is_defending_pen: bool = active and gk_penalty_line and awarded_team_id == 0
	home_gk_ai.configure_set_piece(active, home_is_defending_pen)
	away_gk_ai.configure_set_piece(active, away_is_defending_pen)


func notify_pass_request(requester: MatchFootballer) -> void:
	_pass_request_target = requester
	_pass_request_timer = 1.25


func notify_control_handoff(released_player: Node, acquired_player: Node) -> void:
	# Clear any cached AI intent for the newly user-controlled player (prevents conflicting commands)
	if acquired_player != null and is_instance_valid(acquired_player):
		individual_ai.clear_intent(acquired_player)
		_action_timers.erase(acquired_player.get_instance_id())
	# Immediately refresh Layer B on next frame so the released player smoothly resumes role-aware AI
	if released_player != null and is_instance_valid(released_player):
		if _pass_request_target == released_player:
			_pass_request_target = null
			_pass_request_timer = 0.0
		if config != null:
			_indiv_accum_0 = maxf(_indiv_accum_0, config.individual_update_interval)
			_indiv_accum_1 = maxf(_indiv_accum_1, config.individual_update_interval)
		else:
			_indiv_accum_0 = 0.10
			_indiv_accum_1 = 0.10


func notify_gk_parry(gk_player: Node) -> void:
	if gk_player == null or not is_instance_valid(gk_player):
		return
	var gk_ai: GoalkeeperAI = get_gk_ai(int(gk_player.get("team_id")))
	gk_ai.notify_parry(gk_config)


func get_team_context(team_id: int) -> TeamTacticalAI.TeamTacticalContext:
	return home_tactical_ai.context if team_id == 0 else away_tactical_ai.context


func get_gk_ai(team_id: int) -> GoalkeeperAI:
	return home_gk_ai if team_id == 0 else away_gk_ai


func get_player_intent(player: Node) -> IndividualAI.PlayerTacticalIntent:
	return individual_ai.get_intent(player)


func step_all(
	all_players: Array[MatchFootballer],
	ball: MatchBall,
	delta: float
) -> void:
	var t_total_0: int = Time.get_ticks_usec()
	if ball == null:
		last_step_usec = 0
		return
	if config == null:
		config = TacticalAIConfig.new()

	var safe_dt: float = clampf(delta, 0.0, 0.05) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	if _pass_request_timer > 0.0:
		_pass_request_timer = maxf(0.0, _pass_request_timer - safe_dt)
		if _pass_request_timer <= 0.0:
			_pass_request_target = null

	# Partition active teams into reusable buffers (skip dismissed players, zero per-frame array allocations)
	_team_0.clear()
	_team_1.clear()
	for p in all_players:
		if not is_instance_valid(p) or p.is_dismissed or p.is_substitute:
			continue
		if p.team_id == 0:
			_team_0.append(p)
		else:
			_team_1.append(p)

	# During active set-piece / stoppage freeze, hold all players in legal positions
	if set_piece_active:
		for p in all_players:
			if is_instance_valid(p) and not p.is_dismissed and not p.is_user_controlled:
				p.step_movement(Vector2.ZERO, false, false, safe_dt, false)
				if p.is_goalkeeper:
					p.gk_state_tag = get_gk_ai(p.team_id).decision.state_tag
		last_step_usec = Time.get_ticks_usec() - t_total_0
		return

	var ball_owner: Node = ball.owner_player
	var ball_pos: Vector2 = ball.global_position
	var ball_vel: Vector2 = ball.velocity
	var owner_id: int = ball_owner.get_instance_id() if (ball_owner != null and is_instance_valid(ball_owner)) else -1
	var owner_team: int = -1
	if ball_owner is MatchFootballer:
		owner_team = (ball_owner as MatchFootballer).team_id
	elif ball_owner != null and is_instance_valid(ball_owner):
		var raw_tid: Variant = ball_owner.get("team_id")
		if raw_tid != null:
			owner_team = int(raw_tid)

	# Trigger immediate reaction on genuine team possession turnover (ignores transient loose-ball micro-bounces within same team)
	var possession_flipped: bool = (owner_team >= 0 and owner_team != _last_possessing_team)
	_last_owner_id = owner_id
	if owner_team >= 0:
		_last_possessing_team = owner_team

	# Layer A — TeamTacticalAI (~5 Hz, staggered Home/Away across frames to halve peak spikes)
	var team_iv: float = config.team_update_interval
	_team_accum_0 += safe_dt
	_team_accum_1 += safe_dt
	var initial_team_tick: bool = (team_update_count == 0)
	var run_team_0: bool = initial_team_tick or possession_flipped or (_team_accum_0 >= team_iv - 0.0001)
	var run_team_1: bool = initial_team_tick or possession_flipped or (_team_accum_1 >= team_iv - 0.0001)
	if run_team_0 or run_team_1:
		var t_a0: int = Time.get_ticks_usec()
		if run_team_0:
			var dt_t0: float = minf(_team_accum_0, 0.35)
			_team_accum_0 = 0.0 if (possession_flipped or initial_team_tick) else maxf(0.0, _team_accum_0 - team_iv)
			home_tactical_ai.update(_team_0, _team_1, ball_pos, ball_vel, ball_owner, dt_t0, config, ball.pending_pass_sender)
		if run_team_1:
			var dt_t1: float = minf(_team_accum_1, 0.35)
			# Offset Away team by half interval after initial/flip tick so future ticks stagger smoothly
			_team_accum_1 = (team_iv * 0.5) if (possession_flipped or initial_team_tick) else maxf(0.0, _team_accum_1 - team_iv)
			away_tactical_ai.update(_team_1, _team_0, ball_pos, ball_vel, ball_owner, dt_t1, config, ball.pending_pass_sender)
		last_team_ai_usec = Time.get_ticks_usec() - t_a0
		team_update_count += 1

	# Layer B — IndividualAI (~10 Hz, staggered Home/Away across frames + immediate refresh on Layer A or pass call)
	var indiv_iv: float = config.individual_update_interval
	_indiv_accum_0 += safe_dt
	_indiv_accum_1 += safe_dt
	var pass_call_urgent: bool = (_pass_request_target != null and is_instance_valid(_pass_request_target))
	var initial_indiv_tick: bool = (individual_update_count == 0)
	var run_indiv_0: bool = initial_indiv_tick or run_team_0 or pass_call_urgent or (_indiv_accum_0 >= indiv_iv - 0.0001)
	var run_indiv_1: bool = initial_indiv_tick or run_team_1 or (_indiv_accum_1 >= indiv_iv - 0.0001)
	if run_indiv_0 or run_indiv_1:
		var t_b0: int = Time.get_ticks_usec()
		if run_indiv_0:
			_indiv_accum_0 = 0.0 if (run_team_0 or pass_call_urgent or initial_indiv_tick) else maxf(0.0, _indiv_accum_0 - indiv_iv)
			individual_ai.evaluate_team(
				home_tactical_ai.context, _team_0, _team_1,
				ball_pos, ball_vel, ball_owner, ball.pending_pass_sender, _pass_request_target, config
			)
		if run_indiv_1:
			_indiv_accum_1 = (indiv_iv * 0.5) if (initial_indiv_tick or possession_flipped) else (0.0 if run_team_1 else maxf(0.0, _indiv_accum_1 - indiv_iv))
			individual_ai.evaluate_team(
				away_tactical_ai.context, _team_1, _team_0,
				ball_pos, ball_vel, ball_owner, ball.pending_pass_sender, null, config
			)
		last_individual_ai_usec = Time.get_ticks_usec() - t_b0
		individual_update_count += 1

	# 60 Hz Steering & Action Execution via existing Phase 3 locomotion & Phase 4 FootballActionSystem
	if gk_config == null:
		gk_config = GoalkeeperAIConfig.new()
	var gk_usec_sum: int = 0
	var ball_is_loose: bool = (ball_owner == null)
	for p in all_players:
		if not is_instance_valid(p) or p.is_user_controlled or p.is_dismissed or p.is_substitute:
			continue

		var pid: int = p.get_instance_id()
		var cd: float = float(_action_timers.get(pid, 0.0))
		if cd > 0.0:
			cd = maxf(0.0, cd - safe_dt)
			_action_timers[pid] = cd

		var teammates: Array[MatchFootballer] = _team_0 if p.team_id == 0 else _team_1
		var opponents: Array[MatchFootballer] = _team_1 if p.team_id == 0 else _team_0

		if p.is_goalkeeper:
			p.ai_state = AIState.GOALKEEPER
			gk_usec_sum += _run_goalkeeper(p, ball, teammates, opponents, ball_owner == p, safe_dt)
			continue

		var intent: IndividualAI.PlayerTacticalIntent = individual_ai.get_intent(p)
		_execute_outfield_intent(p, intent, ball, teammates, opponents, pid, cd, safe_dt)
		# Only evaluate ball pickup when ball is loose and player is within plausible reach (48 px)
		if ball_is_loose and p.global_position.distance_squared_to(ball_pos) <= 2304.0:
			if p.try_pickup_ball(ball):
				ball_is_loose = (ball.owner_player == null)

	last_gk_ai_usec = gk_usec_sum
	gk_update_count = home_gk_ai.decision_update_count + away_gk_ai.decision_update_count
	last_step_usec = Time.get_ticks_usec() - t_total_0


func _execute_outfield_intent(
	p: MatchFootballer,
	intent: IndividualAI.PlayerTacticalIntent,
	ball: MatchBall,
	teammates: Array[MatchFootballer],
	opponents: Array[MatchFootballer],
	pid: int,
	action_cd: float,
	delta: float
) -> void:
	var has_ball: bool = (ball.owner_player == p)
	if intent == null:
		p.ai_state = AIState.IDLE
		p.step_movement(Vector2.ZERO, false, has_ball, delta, false)
		return

	# Keep legacy ai_state enum mapped cleanly for any external debug/inspector readers
	if has_ball:
		p.ai_state = AIState.PASS_OR_SHOOT if (intent.desired_action == "pass" or intent.desired_action == "shoot") else AIState.DRIBBLE_ATTACK
	elif intent.is_primary_presser:
		p.ai_state = AIState.CHASE_BALL
	elif get_team_context(p.team_id).has_possession:
		p.ai_state = AIState.SUPPORT
	else:
		p.ai_state = AIState.DEFEND_GOAL

	# Execute decided football action via unified Phase 4 FootballActionSystem
	if action_cd <= 0.0 and intent.desired_action != "none":
		match intent.desired_action:
			"pass":
				if has_ball:
					var ok_p: bool = p.perform_pass(
						ball, teammates, intent.action_dir, -1, opponents, intent.action_charge, intent.action_want_sprint
					)
					if ok_p:
						_action_timers[pid] = config.ai_action_cooldown
						if intent.behavior_tag == "PASS_TO_USER":
							_pass_request_target = null
							_pass_request_timer = 0.0
						return
			"shoot":
				if has_ball:
					var ok_s: bool = p.perform_shoot(
						ball, intent.action_dir, -1, opponents, intent.action_charge, intent.action_want_sprint, intent.action_want_finesse
					)
					if ok_s:
						_action_timers[pid] = config.ai_action_cooldown + 0.22
						return
			"standing_tackle":
				if not has_ball:
					p.perform_tackle(ball, [], false)
					_action_timers[pid] = 0.90
			"sliding_tackle":
				if not has_ball:
					p.perform_tackle(ball, [], true, intent.action_dir)
					_action_timers[pid] = 1.40

	# Smooth 60 Hz steering toward Layer B's target position using Phase 3 PlayerMovementComponent
	# Coordinate with own goalkeeper when GK is claiming a loose rebound inside the box
	var move_target: Vector2 = intent.target_pos
	var own_gk_ai: GoalkeeperAI = get_gk_ai(p.team_id)
	if own_gk_ai.decision.claiming_rebound and not has_ball:
		var claim_pt: Vector2 = own_gk_ai.decision.target_pos
		if move_target.distance_to(claim_pt) < 62.0:
			var clear_dir: Vector2 = (p.global_position - claim_pt)
			if clear_dir.length_squared() < 1.0:
				clear_dir = Vector2(float(p.attack_direction), 0.5)
			move_target = PitchGeometry.clamp_to_pitch(claim_pt + clear_dir.normalized() * 72.0, 18.0)

	var diff: Vector2 = move_target - p.global_position
	var dist: float = diff.length()
	if dist > 8.0:
		# Smooth analog arrival throttling when close to tactical anchor (avoids jitter)
		var mag: float = 1.0 if dist > 36.0 else clampf(dist / 36.0, 0.35, 1.0)
		var move_vec: Vector2 = (diff / dist) * mag
		p.step_movement(move_vec, intent.want_sprint and dist > 26.0, has_ball, delta, intent.want_shield)
	else:
		p.step_movement(Vector2.ZERO, false, has_ball, delta, intent.want_shield)


func _run_goalkeeper(
	p: MatchFootballer,
	ball: MatchBall,
	teammates: Array[MatchFootballer],
	opponents: Array[MatchFootballer],
	has_ball: bool,
	delta: float
) -> int:
	var gk_ai: GoalkeeperAI = get_gk_ai(p.team_id)
	var team_ctx: TeamTacticalAI.TeamTacticalContext = get_team_context(p.team_id)
	var dec: GoalkeeperAI.GKDecision = gk_ai.update(
		p,
		ball.global_position,
		ball.velocity,
		ball.height,
		ball.vertical_velocity,
		ball.spin,
		ball.owner_player,
		ball.last_kick_was_shot,
		teammates,
		opponents,
		team_ctx,
		delta,
		gk_config,
		ball.config
	)
	p.gk_state_tag = dec.state_tag

	# 1. Distribution through unified Phase 4 FootballActionSystem (no invented APIs)
	if has_ball:
		var pid: int = p.get_instance_id()
		if dec.execute_distribution and float(_action_timers.get(pid, 0.0)) <= 0.0:
			var ok_dist: bool = p.perform_pass(
				ball,
				teammates,
				dec.distribution_aim_dir,
				dec.distribution_kick_type,
				opponents,
				dec.distribution_charge,
				dec.distribution_want_sprint
			)
			if ok_dist:
				_action_timers[pid] = 0.65
				return gk_ai.last_update_usec
		p.step_movement(Vector2.ZERO, false, true, delta, false)
		return gk_ai.last_update_usec

	# 2. Dive commitment (left/right/low/high dive with realistic recovery)
	if dec.should_commit_dive:
		p.start_gk_dive(
			dec.dive_dir,
			dec.dive_speed,
			dec.dive_duration,
			dec.dive_recovery,
			dec.save_action,
			dec.dive_reach_bonus,
			dec.dive_height_bonus
		)

	# Apply standing aerial reach bonus when anticipating a catchable high ball
	if not p.is_diving and p.dive_recovery_timer <= 0.0:
		p.dive_height_bonus = dec.dive_height_bonus

	# 3. Movement execution (either committed dive physics or smooth Phase 3 locomotion)
	if p.is_diving or p.dive_recovery_timer > 0.0:
		p.step_movement(Vector2.ZERO, false, false, delta, false)
	else:
		var diff: Vector2 = dec.target_pos - p.global_position
		var dist: float = diff.length()
		if dist > gk_config.positioning_deadzone * 0.65:
			var mag: float = 1.0 if dist > 30.0 else clampf(dist / 30.0, 0.35, 1.0)
			p.step_movement((diff / dist) * mag, dec.want_sprint and dist > 20.0, false, delta, false)
		else:
			p.step_movement(Vector2.ZERO, false, false, delta, false)
			# Keep GK facing toward the ball when set in goal
			var to_ball: Vector2 = ball.global_position - p.global_position
			if to_ball.length_squared() > 4.0:
				p.facing_dir = to_ball.normalized()

	# 4. Evaluate contact / save (catch vs safe-zone parry) with opponent awareness
	var outcome: Dictionary = ball.try_interact_player(p, null, opponents)
	if str(outcome.get("action", "")) == "gk_parry":
		gk_ai.notify_parry(gk_config)
		p.gk_state_tag = "REBOUND_RECOVERY"

	return gk_ai.last_update_usec
