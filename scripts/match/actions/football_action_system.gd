class_name FootballActionSystem
extends RefCounted

## Phase 4 Centralized Unified Football Action System.
## Coordinates action validation, cooldowns, stamina costs, passing, shooting,
## standing/sliding tackles, lane interceptions, physical duels, and loose-ball
## contests for BOTH user-controlled and AI-controlled footballers.
## Pure, deterministic (with optional seeded RNG), and autoload-free.

const NO_EVENT_OUT: Dictionary = {"event": "none", "player": null}

var config: FootballActionConfig = FootballActionConfig.new()
var _cooldowns: Dictionary = {} # player_instance_id -> Dictionary(action_key -> float)
var _active_cooldown_count: int = 0
var last_action_usec: int = 0
var last_step_usec: int = 0


func reset() -> void:
	_cooldowns.clear()
	_active_cooldown_count = 0
	last_action_usec = 0
	last_step_usec = 0


func tick_cooldowns(delta: float) -> void:
	if _active_cooldown_count <= 0 or delta <= 0.0 or is_nan(delta) or is_inf(delta):
		return
	var dt: float = minf(delta, 0.05)
	var remaining_active: int = 0
	for pid in _cooldowns:
		var bucket: Dictionary = _cooldowns[pid]
		for key in bucket:
			var cur_val: float = float(bucket[key])
			if cur_val > 0.0:
				var next_val: float = maxf(0.0, cur_val - dt)
				bucket[key] = next_val
				if next_val > 0.0:
					remaining_active += 1
	_active_cooldown_count = remaining_active


func get_cooldown(actor: Node, action_key: String) -> float:
	if actor == null or not is_instance_valid(actor):
		return 0.0
	var pid: int = actor.get_instance_id()
	if not _cooldowns.has(pid):
		return 0.0
	return float((_cooldowns[pid] as Dictionary).get(action_key, 0.0))


func set_cooldown(actor: Node, action_key: String, duration: float) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var pid: int = actor.get_instance_id()
	if not _cooldowns.has(pid):
		_cooldowns[pid] = {}
	var safe_dur: float = maxf(0.0, duration)
	(_cooldowns[pid] as Dictionary)[action_key] = safe_dur
	if safe_dur > 0.0:
		_active_cooldown_count += 1


func validate_action(actor: Node, action_key: String, require_active: bool = true) -> Dictionary:
	if actor == null or not is_instance_valid(actor):
		return {"ok": false, "reason": "invalid_actor"}
	if require_active:
		var stun_raw: Variant = actor.get("stun_timer")
		if stun_raw != null and float(stun_raw) > 0.0:
			return {"ok": false, "reason": "actor_stunned"}
		var slide_raw: Variant = actor.get("slide_recovery_timer")
		if slide_raw != null and float(slide_raw) > 0.0:
			return {"ok": false, "reason": "actor_recovering"}
	var cd: float = get_cooldown(actor, action_key)
	if cd > 0.0:
		return {"ok": false, "reason": "on_cooldown", "remaining": cd}
	return {"ok": true, "reason": "ok"}


func execute_pass(
	actor: Node,
	ball: Node,
	teammates: Array,
	opponents: Array,
	aim_dir: Vector2,
	charge_ratio: float = 0.0,
	want_sprint: bool = false,
	forced_kick_type: int = -1,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(actor, "pass")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "pass", "reason": str(val.get("reason", "invalid"))}
	if ball == null or not is_instance_valid(ball):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "pass", "reason": "invalid_ball"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var ball_cfg: BallPhysicsConfig = _extract_ball_config(ball)
	var actor_pos: Vector2 = (actor as Node2D).global_position
	var ball_pos: Vector2 = (ball as Node2D).global_position
	var ball_h: float = _safe_float(ball.get("height"), 0.0)
	var ball_owner: Variant = ball.get("owner_player")

	var is_owner: bool = (ball_owner == actor)
	var is_one_touch: bool = false
	if not is_owner:
		# One-touch pass allowed on reachable loose/incoming ball within one_touch_reach
		var blk: float = _safe_float(actor.get("pickup_block_timer"), 0.0)
		var can_one_touch: bool = (
			ball_owner == null
			and actor_pos.distance_to(ball_pos) <= cfg.one_touch_reach
			and ball_h <= ball_cfg.trap_max_height
			and blk <= 0.0
		)
		if not can_one_touch:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "pass", "reason": "no_possession", "request_pass": true}
		is_one_touch = true

	var safe_face: Vector2 = _safe_vec(actor.get("facing_dir"), Vector2.RIGHT)
	if safe_face.length_squared() < 0.0001:
		safe_face = Vector2.RIGHT
	else:
		safe_face = safe_face.normalized()
	var desired_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.04 else safe_face

	var best_mate: Node2D = _find_best_pass_target(actor, teammates, desired_dir)
	var target_pos: Vector2 = PitchGeometry.clamp_to_pitch(actor_pos + desired_dir * lerpf(240.0, 420.0, clampf(charge_ratio, 0.0, 1.0)), 24.0)
	var target_vel: Vector2 = Vector2.ZERO
	if best_mate != null:
		target_pos = best_mate.global_position
		target_vel = _safe_vec(best_mate.get("velocity"), Vector2.ZERO)

	var kick_type: BallTrajectory.KickType
	if forced_kick_type >= 0:
		kick_type = forced_kick_type as BallTrajectory.KickType
	else:
		kick_type = PassingSystem.select_contextual_pass(
			actor_pos, target_pos, target_vel, opponents, want_sprint, charge_ratio, cfg
		)

	var attrs: Dictionary = BallInteractionSystem.extract_player_attrs(actor)
	var actor_vel: Vector2 = _safe_vec(actor.get("velocity"), Vector2.ZERO)
	var res: Dictionary = PassingSystem.build_pass_execution(
		kick_type,
		actor_pos,
		safe_face,
		actor_vel,
		target_pos,
		target_vel,
		opponents,
		attrs,
		charge_ratio,
		is_one_touch,
		cfg,
		ball_cfg,
		rng
	)

	res["target_player"] = best_mate
	_apply_stamina_cost(actor, float(res.get("stamina_cost", 1.5)))
	set_cooldown(actor, "pass", float(res.get("cooldown", cfg.pass_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


func execute_shoot(
	actor: Node,
	ball: Node,
	opponents: Array,
	aim_dir: Vector2,
	charge_ratio: float = 0.25,
	want_sprint: bool = false,
	want_finesse: bool = false,
	forced_kick_type: int = -1,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(actor, "shoot")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shoot", "reason": str(val.get("reason", "invalid"))}
	if ball == null or not is_instance_valid(ball):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shoot", "reason": "invalid_ball"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var ball_cfg: BallPhysicsConfig = _extract_ball_config(ball)
	var actor_pos: Vector2 = (actor as Node2D).global_position
	var ball_pos: Vector2 = (ball as Node2D).global_position
	var ball_h: float = _safe_float(ball.get("height"), 0.0)
	var ball_owner: Variant = ball.get("owner_player")

	var is_first_time: bool = (forced_kick_type == int(BallTrajectory.KickType.FIRST_TIME_SHOT))
	if ball_owner != actor:
		var blk: float = _safe_float(actor.get("pickup_block_timer"), 0.0)
		var can_first_time: bool = (
			ball_owner == null
			and actor_pos.distance_to(ball_pos) <= cfg.one_touch_reach
			and ball_h <= ball_cfg.trap_max_height
			and blk <= 0.0
		)
		if not can_first_time:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "shoot", "reason": "no_possession"}
		is_first_time = true

	var attack_dir: int = int(actor.get("attack_direction")) if actor.get("attack_direction") != null else 1
	var goal_center: Vector2 = PitchGeometry.get_attack_goal_center(attack_dir)
	var target_y: float = goal_center.y
	if absf(aim_dir.y) > 0.15:
		target_y = clampf(goal_center.y + aim_dir.y * 66.0, PitchGeometry.GOAL_Y_MIN + 14.0, PitchGeometry.GOAL_Y_MAX - 14.0)
	else:
		var r: float = rng.randf_range(PitchGeometry.GOAL_Y_MIN + 18.0, PitchGeometry.GOAL_Y_MAX - 18.0) if rng != null else randf_range(PitchGeometry.GOAL_Y_MIN + 18.0, PitchGeometry.GOAL_Y_MAX - 18.0)
		target_y = r
	var target_point := Vector2(goal_center.x, target_y)

	var attrs: Dictionary = BallInteractionSystem.extract_player_attrs(actor)
	var kick_type: BallTrajectory.KickType
	if forced_kick_type >= 0 and not is_first_time:
		kick_type = forced_kick_type as BallTrajectory.KickType
	else:
		kick_type = ShootingSystem.select_contextual_shot(
			actor_pos, goal_center, want_sprint, want_finesse, charge_ratio, is_first_time, attrs, cfg
		)

	var safe_face: Vector2 = _safe_vec(actor.get("facing_dir"), Vector2(float(attack_dir), 0.0))
	var actor_vel: Vector2 = _safe_vec(actor.get("velocity"), Vector2.ZERO)
	var res: Dictionary = ShootingSystem.build_shot_execution(
		kick_type,
		actor_pos,
		target_point,
		safe_face,
		actor_vel,
		opponents,
		attrs,
		attack_dir,
		clampf(charge_ratio, 0.0, 1.0),
		is_first_time,
		cfg,
		ball_cfg,
		rng
	)

	_apply_stamina_cost(actor, float(res.get("stamina_cost", 2.5)))
	set_cooldown(actor, "shoot", float(res.get("cooldown", cfg.shoot_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


func execute_standing_tackle(
	actor: Node,
	ball: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(actor, "tackle")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "standing_tackle", "reason": str(val.get("reason", "invalid"))}
	if ball == null or not is_instance_valid(ball):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "standing_tackle", "reason": "invalid_ball"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var ball_cfg: BallPhysicsConfig = _extract_ball_config(ball)
	var actor_pos: Vector2 = (actor as Node2D).global_position
	var actor_face: Vector2 = _safe_vec(actor.get("facing_dir"), Vector2.RIGHT)
	var actor_attrs: Dictionary = BallInteractionSystem.extract_player_attrs(actor)
	var actor_sta: float = _safe_float(actor.get("match_stamina"), 100.0)

	var ball_owner: Node = ball.get("owner_player") as Node
	var carrier: Node = null
	if ball_owner != null and is_instance_valid(ball_owner):
		if ball_owner.get("is_goalkeeper") == true:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "standing_tackle", "reason": "goalkeeper_protected"}
		if int(ball_owner.get("team_id")) != int(actor.get("team_id")):
			carrier = ball_owner
		else:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "standing_tackle", "reason": "teammate_owns_ball"}

	var carrier_pos: Vector2 = (carrier as Node2D).global_position if carrier != null else Vector2.INF
	var carrier_face: Vector2 = _safe_vec(carrier.get("facing_dir"), Vector2.RIGHT) if carrier != null else Vector2.RIGHT
	var carrier_attrs: Dictionary = BallInteractionSystem.extract_player_attrs(carrier) if carrier != null else {}
	var carrier_shielding: bool = (carrier != null and carrier.get("is_shielding") == true)
	var steal_locked: bool = _safe_float(ball.get("steal_lock_timer"), 0.0) > 0.0

	var res: Dictionary = DefendingSystem.evaluate_standing_tackle(
		actor_pos,
		actor_face,
		actor_attrs,
		actor_sta,
		carrier_pos,
		carrier_face,
		carrier_attrs,
		carrier_shielding,
		(ball as Node2D).global_position,
		_safe_float(ball.get("height"), 0.0),
		steal_locked,
		cfg,
		ball_cfg,
		rng
	)
	res["carrier"] = carrier
	_apply_stamina_cost(actor, float(res.get("stamina_cost", cfg.standing_tackle_stamina_cost)))
	set_cooldown(actor, "tackle", float(res.get("cooldown", cfg.standing_tackle_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


func execute_sliding_tackle(
	actor: Node,
	ball: Node,
	slide_dir: Vector2,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(actor, "tackle")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "sliding_tackle", "reason": str(val.get("reason", "invalid"))}
	if ball == null or not is_instance_valid(ball):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "sliding_tackle", "reason": "invalid_ball"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var ball_cfg: BallPhysicsConfig = _extract_ball_config(ball)
	var actor_pos: Vector2 = (actor as Node2D).global_position
	var safe_slide_dir: Vector2 = slide_dir.normalized() if slide_dir.length_squared() > 0.04 else _safe_vec(actor.get("facing_dir"), Vector2.RIGHT).normalized()
	var actor_attrs: Dictionary = BallInteractionSystem.extract_player_attrs(actor)
	var actor_sta: float = _safe_float(actor.get("match_stamina"), 100.0)

	var ball_owner: Node = ball.get("owner_player") as Node
	var carrier: Node = null
	if ball_owner != null and is_instance_valid(ball_owner):
		if ball_owner.get("is_goalkeeper") == true:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "sliding_tackle", "reason": "goalkeeper_protected"}
		if int(ball_owner.get("team_id")) != int(actor.get("team_id")):
			carrier = ball_owner
		else:
			last_action_usec = Time.get_ticks_usec() - t0
			return {"ok": false, "action_type": "sliding_tackle", "reason": "teammate_owns_ball"}

	var carrier_pos: Vector2 = (carrier as Node2D).global_position if carrier != null else Vector2.INF
	var carrier_face: Vector2 = _safe_vec(carrier.get("facing_dir"), Vector2.RIGHT) if carrier != null else Vector2.RIGHT
	var carrier_attrs: Dictionary = BallInteractionSystem.extract_player_attrs(carrier) if carrier != null else {}
	var carrier_shielding: bool = (carrier != null and carrier.get("is_shielding") == true)
	var steal_locked: bool = _safe_float(ball.get("steal_lock_timer"), 0.0) > 0.0

	var res: Dictionary = DefendingSystem.evaluate_sliding_tackle(
		actor_pos,
		safe_slide_dir,
		actor_attrs,
		actor_sta,
		carrier_pos,
		carrier_face,
		carrier_attrs,
		carrier_shielding,
		(ball as Node2D).global_position,
		_safe_float(ball.get("height"), 0.0),
		steal_locked,
		cfg,
		ball_cfg,
		rng
	)
	res["carrier"] = carrier
	_apply_stamina_cost(actor, float(res.get("stamina_cost", cfg.sliding_tackle_stamina_cost)))
	set_cooldown(actor, "tackle", float(res.get("cooldown", cfg.sliding_tackle_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


func execute_shoulder_challenge(
	challenger: Node,
	carrier: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(challenger, "duel")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shoulder_challenge", "reason": str(val.get("reason", "invalid"))}
	if carrier == null or not is_instance_valid(carrier):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shoulder_challenge", "reason": "invalid_target"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var res: Dictionary = PhysicalDuelSystem.resolve_shoulder_challenge(
		(challenger as Node2D).global_position,
		_safe_vec(challenger.get("velocity"), Vector2.ZERO),
		BallInteractionSystem.extract_player_attrs(challenger),
		_safe_float(challenger.get("match_stamina"), 100.0),
		(carrier as Node2D).global_position,
		_safe_vec(carrier.get("velocity"), Vector2.ZERO),
		BallInteractionSystem.extract_player_attrs(carrier),
		_safe_float(carrier.get("match_stamina"), 100.0),
		carrier.get("is_shielding") == true,
		cfg,
		rng
	)
	if bool(res.get("ok", false)):
		_apply_stamina_cost(challenger, float(res.get("stamina_cost", cfg.shoulder_challenge_stamina_cost)))
		set_cooldown(challenger, "duel", float(res.get("cooldown", cfg.shoulder_challenge_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


func execute_shielding_contest(
	challenger: Node,
	carrier: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var val: Dictionary = validate_action(challenger, "duel")
	if not bool(val.get("ok", false)):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shielding_contest", "reason": str(val.get("reason", "invalid"))}
	if carrier == null or not is_instance_valid(carrier):
		last_action_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "action_type": "shielding_contest", "reason": "invalid_target"}

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var res: Dictionary = PhysicalDuelSystem.resolve_shielding_contest(
		(challenger as Node2D).global_position,
		BallInteractionSystem.extract_player_attrs(challenger),
		_safe_float(challenger.get("match_stamina"), 100.0),
		(carrier as Node2D).global_position,
		_safe_vec(carrier.get("facing_dir"), Vector2.RIGHT),
		BallInteractionSystem.extract_player_attrs(carrier),
		_safe_float(carrier.get("match_stamina"), 100.0),
		cfg,
		rng
	)
	if bool(res.get("ok", false)):
		_apply_stamina_cost(challenger, float(res.get("stamina_cost", cfg.shoulder_challenge_stamina_cost)))
		set_cooldown(challenger, "duel", float(res.get("cooldown", cfg.shoulder_challenge_cooldown)))
	last_action_usec = Time.get_ticks_usec() - t0
	return res


## Per-frame step handling cooldown decay, passing-lane interceptions, and
## loose-ball contests across all 22 players.
func step_match_actions(
	all_players: Array,
	ball: Node,
	delta: float,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	tick_cooldowns(delta)

	if ball == null or not is_instance_valid(ball):
		last_step_usec = Time.get_ticks_usec() - t0
		return NO_EVENT_OUT
	if ball.get("is_active") != true or ball.get("is_goal_scored") == true:
		last_step_usec = Time.get_ticks_usec() - t0
		return NO_EVENT_OUT

	var cfg: FootballActionConfig = config if config != null else FootballActionConfig.new()
	var ball_cfg: BallPhysicsConfig = _extract_ball_config(ball)
	var ball_owner: Node = ball.get("owner_player") as Node
	var ball_pos: Vector2 = (ball as Node2D).global_position
	var ball_vel: Vector2 = _safe_vec(ball.get("velocity"), Vector2.ZERO)
	var ball_h: float = _safe_float(ball.get("height"), 0.0)

	# 1. If a carrier is actively shielding or running side-by-side with a close opposing defender,
	#    allow organic close-quarters physical duels (shoulder challenge / shielding contest).
	if ball_owner != null and is_instance_valid(ball_owner):
		if ball_owner.get("is_goalkeeper") == true:
			last_step_usec = Time.get_ticks_usec() - t0
			return NO_EVENT_OUT
		var carrier_team: int = int(ball_owner.get("team_id"))
		var carrier_pos: Vector2 = (ball_owner as Node2D).global_position
		var carrier_shielding: bool = (ball_owner.get("is_shielding") == true)
		var closest_opp: Node = null
		var max_r: float = cfg.shielding_contest_range if carrier_shielding else cfg.shoulder_challenge_range
		var closest_dist_sq: float = max_r * max_r
		for item in all_players:
			var p: Node2D = item as Node2D
			if p == null or not is_instance_valid(p) or p == ball_owner or p.get("is_goalkeeper") == true:
				continue
			if int(p.get("team_id")) == carrier_team:
				continue
			var d_sq: float = p.global_position.distance_squared_to(carrier_pos)
			if d_sq < closest_dist_sq and get_cooldown(p, "duel") <= 0.0:
				closest_dist_sq = d_sq
				closest_opp = p

		if closest_opp != null:
			var duel_res: Dictionary = (
				execute_shielding_contest(closest_opp, ball_owner, rng)
				if carrier_shielding
				else execute_shoulder_challenge(closest_opp, ball_owner, rng)
			)
			if bool(duel_res.get("ok", false)):
				last_step_usec = Time.get_ticks_usec() - t0
				return {
					"event": str(duel_res.get("action_type", "duel")),
					"player": null,
					"challenger": closest_opp,
					"carrier": ball_owner,
					"duel": duel_res
				}

		last_step_usec = Time.get_ticks_usec() - t0
		return NO_EVENT_OUT

	# 2. Loose / In-flight pass: evaluate passing-lane interception first for opposing defenders
	var pending_sender: Node = ball.get("pending_pass_sender") as Node
	if pending_sender != null and is_instance_valid(pending_sender):
		var pass_team: int = int(pending_sender.get("team_id"))
		var inter_res: Dictionary = InterceptionSystem.find_best_lane_interceptor(
			all_players, ball_pos, ball_vel, ball_h, pass_team, cfg, ball_cfg, rng
		)
		if bool(inter_res.get("intercepted", false)):
			var interceptor: Node = inter_res.get("player", null) as Node
			if interceptor != null and get_cooldown(interceptor, "intercept") <= 0.0:
				set_cooldown(interceptor, "intercept", cfg.interception_cooldown)
				last_step_usec = Time.get_ticks_usec() - t0
				return {
					"event": "interception",
					"player": interceptor,
					"interception": inter_res
				}

	# 3. Loose-ball contest across competing players (arrival time + reach + balance + reactions)
	var last_touch: Node = ball.get("last_touch_player") as Node
	var last_was_shot: bool = (ball.get("last_kick_was_shot") == true)
	var lock_t: float = _safe_float(ball.get("steal_lock_timer"), 0.0)
	var contest_res: Dictionary = BallContestSystem.resolve_loose_ball_contest(
		all_players, ball_pos, ball_vel, ball_h, last_touch, pending_sender, last_was_shot, lock_t, cfg, ball_cfg, rng
	)
	var c_outcome: String = str(contest_res.get("outcome", "none"))
	if c_outcome != "none":
		last_step_usec = Time.get_ticks_usec() - t0
		return {
			"event": "loose_contest",
			"player": contest_res.get("winner", null),
			"contest": contest_res
		}

	last_step_usec = Time.get_ticks_usec() - t0
	return NO_EVENT_OUT


func _find_best_pass_target(actor: Node, teammates: Array, desired_dir: Vector2) -> Node2D:
	var actor_pos: Vector2 = (actor as Node2D).global_position
	var max_dist: float = 1150.0 if (actor.get("is_goalkeeper") == true) else 680.0
	var best: Node2D = null
	var best_score: float = -9999.0
	for item in teammates:
		var mate: Node2D = item as Node2D
		if mate == null or mate == actor or not is_instance_valid(mate):
			continue
		var to_mate: Vector2 = mate.global_position - actor_pos
		var dist: float = to_mate.length()
		if dist < 24.0 or dist > max_dist:
			continue
		var align: float = desired_dir.dot(to_mate / dist)
		var score: float = align * 2.3 - (dist / (max_dist * 0.85))
		if score > best_score:
			best_score = score
			best = mate
	return best


func _apply_stamina_cost(actor: Node, cost: float) -> void:
	if actor == null or not is_instance_valid(actor) or cost <= 0.0:
		return
	var cur_raw: Variant = actor.get("match_stamina")
	if cur_raw != null:
		actor.set("match_stamina", maxf(0.0, float(cur_raw) - cost))


static func _extract_ball_config(ball: Node) -> BallPhysicsConfig:
	var cfg_raw: Variant = ball.get("config")
	if cfg_raw is BallPhysicsConfig:
		return cfg_raw as BallPhysicsConfig
	return BallPhysicsConfig.new()


static func _safe_vec(v: Variant, fallback: Vector2) -> Vector2:
	if v is Vector2:
		var vec: Vector2 = v as Vector2
		if not (is_nan(vec.x) or is_nan(vec.y) or is_inf(vec.x) or is_inf(vec.y)):
			return vec
	return fallback


static func _safe_float(v: Variant, fallback: float) -> float:
	if v == null:
		return fallback
	var f: float = float(v)
	if is_nan(f) or is_inf(f):
		return fallback
	return f
