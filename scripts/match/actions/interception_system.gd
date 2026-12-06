class_name InterceptionSystem
extends RefCounted

## Phase 4 Interception System: Evaluates passing lanes, anticipation, reactions,
## body orientation, movement direction, distance, and timing without magnetic snapping.
## Uses real PlayerData attributes: interceptions, decisions, positioning, agility, first_touch.


static func evaluate_passing_lane_interception(
	defender_pos: Vector2,
	defender_vel: Vector2,
	defender_facing: Vector2,
	defender_attrs: Dictionary,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var out: Dictionary = {
		"intercepted": false,
		"outcome": "none", # "clean_intercept" | "deflected" | "none"
		"intercept_score": 0.0,
		"lane_distance": INF,
		"time_to_lane": INF,
		"deflect_velocity": Vector2.ZERO
	}

	var ball_speed: float = ball_vel.length()
	if ball_speed < config.interception_min_ball_speed:
		return out
	if ball_height > ball_config.trap_max_height:
		return out

	var ball_dir: Vector2 = ball_vel / ball_speed
	var to_def: Vector2 = defender_pos - ball_pos
	var proj_along: float = to_def.dot(ball_dir)
	var lookahead_dist: float = ball_speed * config.interception_lookahead
	# Ball must be approaching or directly passing alongside the defender
	if proj_along < -10.0 or proj_along > maxf(config.interception_max_reach, lookahead_dist):
		return out

	var closest_point: Vector2 = ball_pos + ball_dir * clampf(proj_along, 0.0, lookahead_dist)
	var lane_dist: float = defender_pos.distance_to(closest_point)
	var dist_to_ball: float = defender_pos.distance_to(ball_pos)
	var time_to_lane: float = maxf(0.0, proj_along / maxf(1.0, ball_speed))

	out["lane_distance"] = lane_dist
	out["time_to_lane"] = time_to_lane

	# No magnetic acquisition: ball must actually be within realistic lunging interception reach now!
	if dist_to_ball > config.interception_max_reach or lane_dist > config.interception_lane_width:
		return out

	var interceptions: float = clampf(float(defender_attrs.get("interceptions", 50)), 1.0, 100.0)
	var decisions: float = clampf(float(defender_attrs.get("decisions", 52)), 1.0, 100.0)
	var positioning: float = clampf(float(defender_attrs.get("positioning", 52)), 1.0, 100.0)
	var agility: float = clampf(float(defender_attrs.get("agility", 55)), 1.0, 100.0)
	var first_touch: float = clampf(float(defender_attrs.get("first_touch", 52)), 1.0, 100.0)

	var anticipation: float = (interceptions * 0.48 + decisions * 0.24 + positioning * 0.16 + agility * 0.12) / 100.0

	# Body orientation toward the incoming ball (facing the pass = better read)
	var safe_face: Vector2 = defender_facing.normalized() if defender_facing.length_squared() > 0.0001 else Vector2.RIGHT
	var to_ball_dir: Vector2 = (ball_pos - defender_pos).normalized() if dist_to_ball > 0.5 else -ball_dir
	var face_align: float = clampf((safe_face.dot(to_ball_dir) + 1.0) * 0.5, 0.0, 1.0)

	# Movement alignment toward the interception point
	var move_align: float = 0.5
	if defender_vel.length_squared() > 25.0 and lane_dist > 1.0:
		var to_lane_dir: Vector2 = (closest_point - defender_pos).normalized()
		move_align = clampf((defender_vel.normalized().dot(to_lane_dir) + 1.0) * 0.5, 0.0, 1.0)

	var reach_factor: float = clampf(1.0 - (dist_to_ball / config.interception_max_reach), 0.0, 1.0)
	var speed_difficulty: float = clampf((ball_speed - 360.0) / 720.0, 0.0, 0.42)
	var height_difficulty: float = clampf(ball_height / maxf(1.0, ball_config.trap_max_height), 0.0, 0.30)

	var intercept_score: float = clampf(
		0.18 + anticipation * 0.46 + reach_factor * 0.24 + face_align * 0.12 + move_align * 0.10 - speed_difficulty - height_difficulty,
		0.05,
		0.94
	)
	out["intercept_score"] = intercept_score

	var roll: float = _randf(rng)
	if roll > intercept_score:
		return out

	# Interception succeeds: high interceptions + first_touch = clean trap; otherwise physical deflection!
	var clean_skill: float = (interceptions * 0.42 + first_touch * 0.38 + agility * 0.20) / 100.0
	var clean_prob: float = clampf(0.32 + clean_skill * 0.55 - speed_difficulty * 0.85, 0.18, 0.90)
	out["intercepted"] = true
	if _randf(rng) <= clean_prob:
		out["outcome"] = "clean_intercept"
	else:
		out["outcome"] = "deflected"
		var deflect_dir: Vector2 = (safe_face * 0.65 - ball_dir * 0.35).normalized()
		if deflect_dir.length_squared() < 0.01:
			deflect_dir = -ball_dir
		out["deflect_velocity"] = deflect_dir * clampf(ball_speed * 0.42, 130.0, 320.0)

	return out


const NO_INTERCEPT_OUT: Dictionary = {"intercepted": false, "player": null, "outcome": "none"}


static func find_best_lane_interceptor(
	all_players: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	passing_team_id: int,
	config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	# Fast pre-checks before iterating all 22 players (eliminates per-frame dict allocations!)
	if ball_height > ball_config.trap_max_height:
		return NO_INTERCEPT_OUT
	if ball_vel.length_squared() < config.interception_min_ball_speed * config.interception_min_ball_speed:
		return NO_INTERCEPT_OUT

	var max_reach_sq: float = config.interception_max_reach * config.interception_max_reach
	var best_player: Node = null
	var best_eval: Dictionary = {}
	var best_score: float = -1.0

	for item in all_players:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		if p.get("is_substitute") == true or p.get("is_goalkeeper") == true or p.get("is_dismissed") == true:
			continue
		var tid_raw: Variant = p.get("team_id")
		if tid_raw != null and int(tid_raw) == passing_team_id:
			continue
		var stun_raw: Variant = p.get("stun_timer")
		var blk_raw: Variant = p.get("pickup_block_timer")
		if (stun_raw != null and float(stun_raw) > 0.0) or (blk_raw != null and float(blk_raw) > 0.0):
			continue

		# Spatial culling BEFORE extracting attrs or allocating evaluation dictionaries
		if p.global_position.distance_squared_to(ball_pos) > max_reach_sq:
			continue

		var p_vel_raw: Variant = p.get("velocity")
		var p_vel: Vector2 = p_vel_raw as Vector2 if p_vel_raw is Vector2 else Vector2.ZERO
		var p_face_raw: Variant = p.get("facing_dir")
		var p_face: Vector2 = p_face_raw as Vector2 if p_face_raw is Vector2 else Vector2.RIGHT
		var attrs: Dictionary = BallInteractionSystem.extract_player_attrs(p)

		var eval_res: Dictionary = evaluate_passing_lane_interception(
			p.global_position, p_vel, p_face, attrs, ball_pos, ball_vel, ball_height, config, ball_config, rng
		)
		if bool(eval_res.get("intercepted", false)):
			var sc: float = float(eval_res.get("intercept_score", 0.0))
			if sc > best_score:
				best_score = sc
				best_player = p
				best_eval = eval_res

	if best_player == null:
		return NO_INTERCEPT_OUT

	best_eval["player"] = best_player
	return best_eval


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()
