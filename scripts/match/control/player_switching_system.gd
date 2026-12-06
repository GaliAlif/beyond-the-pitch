class_name PlayerSwitchingSystem
extends RefCounted

## Phase 8 Player Switching System.
## Coordinates manual switching (nearest / directional) and automatic switching
## (pass receiver, possession acquisition, defensive contest) with explicit
## cooldown timers, hysteresis anti-thrashing guards, and stoppage restrictions.
## Pure, deterministic, autoload-free.

var manual_cooldown_timer: float = 0.0
var auto_cooldown_timer: float = 0.0
var _last_ball_owner_id: int = -1
var _last_ball_owner_team: int = -1


func reset() -> void:
	manual_cooldown_timer = 0.0
	auto_cooldown_timer = 0.0
	_last_ball_owner_id = -1
	_last_ball_owner_team = -1


func step_timers(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.25) if (not is_nan(delta) and not is_inf(delta)) else 0.0
	if manual_cooldown_timer > 0.0:
		manual_cooldown_timer = maxf(0.0, manual_cooldown_timer - dt)
	if auto_cooldown_timer > 0.0:
		auto_cooldown_timer = maxf(0.0, auto_cooldown_timer - dt)


func request_manual_switch(
	selection: PlayerSelectionSystem,
	team_players: Array,
	team_id: int,
	current: Node,
	input_dir: Vector2,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	is_live_allowed: bool,
	cfg: PlayerControlConfig
) -> Dictionary:
	if not is_live_allowed:
		return {"switched": false, "target": current, "reason": "blocked_stoppage"}
	if manual_cooldown_timer > 0.0:
		return {"switched": false, "target": current, "reason": "blocked_cooldown"}

	var use_directional: bool = input_dir.length_squared() >= 0.09
	var candidate: Node = null
	var reason: String = "manual_nearest"
	if use_directional:
		candidate = selection.select_directional(team_players, team_id, current, input_dir, ball_pos, ball_owner, cfg)
		reason = "manual_directional"
	else:
		candidate = selection.select_nearest_to_ball(team_players, team_id, current, ball_pos, ball_vel, ball_owner, true, cfg, true)
		reason = "manual_nearest"

	if candidate == null or candidate == current:
		return {"switched": false, "target": current, "reason": "no_candidate"}

	manual_cooldown_timer = cfg.manual_switch_cooldown
	# Give user brief breathing room before auto-switch overrides a deliberate manual switch
	auto_cooldown_timer = maxf(auto_cooldown_timer, cfg.auto_switch_cooldown * 0.75)
	return {"switched": true, "target": candidate, "reason": reason}


func evaluate_pass_auto_switch(
	selection: PlayerSelectionSystem,
	team_players: Array,
	team_id: int,
	current: Node,
	passer: Node,
	ball_pos: Vector2,
	ball_vel: Vector2,
	is_live_allowed: bool,
	cfg: PlayerControlConfig
) -> Dictionary:
	if not is_live_allowed:
		return {"switched": false, "target": current, "reason": "blocked_stoppage"}
	if passer == null or not is_instance_valid(passer):
		return {"switched": false, "target": current, "reason": "invalid_passer"}
	if int(passer.get("team_id")) != team_id:
		return {"switched": false, "target": current, "reason": "opponent_pass"}

	var pass_dir: Vector2 = ball_vel.normalized() if ball_vel.length_squared() > 1.0 else (passer.get("facing_dir") as Vector2 if passer.get("facing_dir") != null else Vector2(1.0 if team_id == 0 else -1.0, 0.0))
	var receiver: Node = selection.select_pass_receiver(team_players, team_id, passer, pass_dir, ball_pos, ball_vel, cfg)
	if receiver == null or receiver == current:
		return {"switched": false, "target": current, "reason": "no_receiver"}

	auto_cooldown_timer = cfg.pass_auto_switch_cooldown
	return {"switched": true, "target": receiver, "reason": "auto_pass_receiver"}


func evaluate_auto_switch(
	selection: PlayerSelectionSystem,
	team_players: Array,
	team_id: int,
	current: Node,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	own_goal_pos: Vector2,
	is_live_allowed: bool,
	cfg: PlayerControlConfig,
	input_dir: Vector2 = Vector2.ZERO
) -> Dictionary:
	if not is_live_allowed:
		return {"switched": false, "target": current, "reason": "blocked_stoppage"}

	var owner_valid: bool = ball_owner != null and is_instance_valid(ball_owner)
	var owner_id: int = ball_owner.get_instance_id() if owner_valid else -1
	var prev_owner_team: int = _last_ball_owner_team
	var ownership_changed: bool = (owner_id != _last_ball_owner_id)
	_last_ball_owner_id = owner_id
	_last_ball_owner_team = int(ball_owner.get("team_id")) if owner_valid else -1

	# Never strip control away from a player who currently holds the ball
	if owner_valid and ball_owner == current and PlayerSelectionSystem.is_player_eligible(current, team_id, true):
		return {"switched": false, "target": current, "reason": "current_owns_ball"}

	var user_actively_steering: bool = input_dir.length_squared() >= 0.09

	# 1. Attacking possession acquisition by an eligible teammate (respecting GK auto-switch policy)
	if owner_valid and int(ball_owner.get("team_id")) == team_id:
		var has_outfield: bool = not selection.get_eligible_outfield_players(team_players, team_id).is_empty()
		var gk_ok: bool = true
		if ball_owner.get("is_goalkeeper") == true:
			gk_ok = PlayerSelectionSystem.is_gk_selectable(ball_owner, team_id, ball_pos, ball_owner, has_outfield, false, cfg)
		if ball_owner != current and gk_ok and PlayerSelectionSystem.is_player_eligible(ball_owner, team_id, true):
			# Guard against yanking control mid-sprint when a distant non-Career-Pro AI teammate picks up an off-screen ball
			var distant_pickup: bool = (
				user_actively_steering
				and ball_owner.get("is_career_pro") != true
				and current != null
				and is_instance_valid(current)
				and current is Node2D
				and (current as Node2D).global_position.distance_to(ball_pos) > 540.0
			)
			if not distant_pickup and (ownership_changed or auto_cooldown_timer <= 0.0):
				auto_cooldown_timer = cfg.pass_auto_switch_cooldown
				return {"switched": true, "target": ball_owner, "reason": "auto_possession"}
		return {"switched": false, "target": current, "reason": "teammate_possession_wait"}

	# 2. Current player became invalid/dismissed — bypass cooldown and recover immediately
	var current_valid: bool = PlayerSelectionSystem.is_player_eligible(current, team_id, true)
	if not current_valid:
		var recovery: Node = selection.select_nearest_to_ball(team_players, team_id, null, ball_pos, ball_vel, ball_owner, false, cfg, false)
		if recovery != null:
			auto_cooldown_timer = cfg.auto_switch_cooldown
			return {"switched": true, "target": recovery, "reason": "auto_recover_invalid"}
		return {"switched": false, "target": null, "reason": "no_eligible_player"}

	# 3. Defensive / loose-ball automatic switch with cooldown, hysteresis & active-steering guard
	if auto_cooldown_timer > 0.0:
		return {"switched": false, "target": current, "reason": "blocked_cooldown"}

	# Do not yank control out from under the user while they are actively steering manually
	if user_actively_steering:
		return {"switched": false, "target": current, "reason": "user_steering_guard"}

	var eval_res: Dictionary = selection.evaluate_defensive_candidates(
		team_players, team_id, current, ball_pos, ball_vel, ball_owner, own_goal_pos, cfg
	)
	var best: Node = eval_res.get("best_player", null) as Node
	if best == null or best == current:
		return {"switched": false, "target": current, "reason": "current_is_best"}

	var best_dist: float = float(eval_res.get("best_dist", INF))
	var cur_dist: float = float(eval_res.get("current_dist", INF))
	var best_score: float = float(eval_res.get("best_score", -999.0))
	var cur_score: float = float(eval_res.get("current_score", -999.0))

	# Must be within realistic ball-contest range AND beat both distance & score hysteresis
	if best_dist > cfg.defensive_urgency_radius and cur_dist <= cfg.defensive_urgency_radius * 1.35:
		return {"switched": false, "target": current, "reason": "outside_urgency_radius"}

	var dist_gain: float = cur_dist - best_dist
	var score_gain: float = best_score - cur_score
	if dist_gain < cfg.auto_switch_hysteresis_dist or score_gain < cfg.auto_switch_hysteresis_score:
		return {"switched": false, "target": current, "reason": "blocked_hysteresis"}

	auto_cooldown_timer = cfg.auto_switch_cooldown
	return {"switched": true, "target": best, "reason": "auto_defensive"}
