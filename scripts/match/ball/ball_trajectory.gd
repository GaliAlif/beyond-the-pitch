class_name BallTrajectory
extends RefCounted

## Calculates deterministic 2.5D ground & lofted ball trajectories for passes and shots,
## integrating authentic PlayerData attributes (passing, shooting, first_touch, dribbling,
## vision, composure, decisions, agility, strength, preferred_foot).

enum KickType {
	GROUND_PASS,
	THROUGH_BALL,
	LOFTED_PASS,
	DRIVEN_PASS,
	NORMAL_SHOT,
	POWER_SHOT,
	FINESSE_SHOT,
	FIRST_TIME_SHOT
}


static func calculate_pass(
	kick_type: KickType,
	origin: Vector2,
	target_pos: Vector2,
	target_velocity: Vector2,
	attrs: Dictionary,
	config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var passing: float = clampf(float(attrs.get("passing", 60)), 1.0, 100.0)
	var vision: float = clampf(float(attrs.get("vision", 55)), 1.0, 100.0)
	var decisions: float = clampf(float(attrs.get("decisions", 55)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
	var preferred_foot: String = str(attrs.get("preferred_foot", "Right"))

	var raw_vec: Vector2 = target_pos - origin
	var base_dist: float = maxf(24.0, raw_vec.length())
	var aim_pos: Vector2 = target_pos
	var speed: float = 420.0
	var vz: float = 0.0
	var spin: Vector3 = Vector3.ZERO
	var base_spread_deg: float = 7.0
	var flight_time: float = 0.35

	match kick_type:
		KickType.GROUND_PASS:
			# Lead teammate gently; speed scaled smoothly to distance (precision driven by passing)
			var lead_t: float = clampf(base_dist / 580.0, 0.08, 0.38)
			aim_pos = target_pos + target_velocity * lead_t
			var dist: float = maxf(24.0, origin.distance_to(aim_pos))
			# Physics-informed speed so ball reaches receiver crisply against turf friction
			speed = clampf(sqrt(2.0 * config.ground_friction * dist * 1.15) + 145.0, 320.0, 620.0)
			vz = 0.0
			spin = Vector3(0.14, 0.0, 0.0)
			base_spread_deg = lerpf(8.5, 1.4, (passing * 0.72 + composure * 0.28) / 100.0)
			flight_time = dist / maxf(1.0, speed)

		KickType.THROUGH_BALL:
			# Lead runner aggressively into open space ahead; backspin checks the ball on turf
			var vision_lead_bonus: float = lerpf(0.28, 0.56, (vision * 0.6 + decisions * 0.4) / 100.0)
			var run_dir: Vector2 = target_velocity.normalized() if target_velocity.length_squared() > 25.0 else raw_vec.normalized()
			var lead_dist: float = clampf(target_velocity.length() * vision_lead_bonus + 58.0, 48.0, 175.0)
			aim_pos = PitchGeometry.clamp_to_pitch(target_pos + run_dir * lead_dist, 24.0)
			var dist: float = maxf(32.0, origin.distance_to(aim_pos))
			speed = clampf(sqrt(2.0 * config.ground_friction * dist * 1.08) + 175.0, 360.0, 680.0)
			vz = 26.0
			spin = Vector3(-0.28, 0.0, 0.0)
			base_spread_deg = lerpf(10.5, 1.8, (passing * 0.50 + vision * 0.35 + decisions * 0.15) / 100.0)
			flight_time = dist / maxf(1.0, speed)

		KickType.LOFTED_PASS:
			# High parabolic arc clearing midfield defenders with softening backspin
			var lead_t: float = clampf(base_dist / 460.0, 0.18, 0.65)
			aim_pos = PitchGeometry.clamp_to_pitch(target_pos + target_velocity * lead_t, 24.0)
			var dist: float = maxf(60.0, origin.distance_to(aim_pos))
			flight_time = clampf(dist / 410.0, 0.45, 1.25)
			# Compensate slightly for air drag during flight
			speed = clampf((dist / flight_time) * (1.0 + config.air_drag * flight_time * 0.48), 260.0, 680.0)
			var backspin: float = -0.35
			var eff_g: float = maxf(config.gravity * 0.5, config.gravity + backspin * config.backspin_lift_factor)
			vz = clampf(0.5 * eff_g * flight_time, 185.0, 480.0)
			spin = Vector3(backspin, 0.0, 0.0)
			base_spread_deg = lerpf(11.5, 2.0, (passing * 0.60 + vision * 0.25 + first_touch * 0.15) / 100.0)

		KickType.DRIVEN_PASS:
			# Fast, flat drilled pass across lines with slight topspin
			var lead_t: float = clampf(base_dist / 780.0, 0.05, 0.24)
			aim_pos = target_pos + target_velocity * lead_t
			var dist: float = maxf(28.0, origin.distance_to(aim_pos))
			speed = clampf(540.0 + dist * 0.48, 520.0, 820.0)
			vz = 32.0
			spin = Vector3(0.24, 0.0, 0.0)
			base_spread_deg = lerpf(9.5, 1.5, (passing * 0.65 + first_touch * 0.20 + composure * 0.15) / 100.0)
			flight_time = dist / maxf(1.0, speed)

		_:
			return calculate_pass(KickType.GROUND_PASS, origin, target_pos, target_velocity, attrs, config, rng)

	var dir: Vector2 = (aim_pos - origin).normalized()
	if dir.length_squared() < 0.001:
		dir = Vector2.RIGHT

	var weak_penalty: float = _weak_foot_spread_multiplier(dir, preferred_foot)
	var spread_rad: float = deg_to_rad(base_spread_deg * weak_penalty)
	var angle_err: float = _rand_range(-spread_rad, spread_rad, rng)
	dir = dir.rotated(angle_err)

	return {
		"velocity": dir * speed,
		"vz": vz,
		"spin": spin,
		"is_shot": false,
		"is_pass": true,
		"kick_type": int(kick_type),
		"flight_time": flight_time,
		"aim_point": aim_pos
	}


static func calculate_shot(
	kick_type: KickType,
	origin: Vector2,
	target_goal_point: Vector2,
	attrs: Dictionary,
	config: BallPhysicsConfig,
	attack_dir: int = 1,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var shooting: float = clampf(float(attrs.get("shooting", 60)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var dribbling: float = clampf(float(attrs.get("dribbling", 55)), 1.0, 100.0)
	var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
	var strength: float = clampf(float(attrs.get("strength", 55)), 1.0, 100.0)
	var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)
	var preferred_foot: String = str(attrs.get("preferred_foot", "Right"))

	var to_target: Vector2 = target_goal_point - origin
	var dist: float = maxf(24.0, to_target.length())
	var dir: Vector2 = to_target.normalized() if to_target.length_squared() > 0.001 else Vector2(float(attack_dir), 0.0)

	# Precision skill improves consistency; power stays balanced across ratings
	var shot_precision: float = (shooting * 0.65 + composure * 0.35) / 100.0
	var strength_bonus: float = lerpf(-20.0, 55.0, strength / 100.0)

	var speed: float = 650.0
	var vz: float = 78.0
	var spin: Vector3 = Vector3(0.22, 0.0, 0.0)
	var base_spread_deg: float = 8.0

	match kick_type:
		KickType.NORMAL_SHOT:
			speed = clampf(615.0 + strength_bonus + (shooting * 1.15), 560.0, 820.0)
			vz = clampf(52.0 + dist * 0.14, 48.0, 135.0)
			spin = Vector3(0.22, 0.0, 0.0)
			base_spread_deg = lerpf(9.5, 1.6, shot_precision)

		KickType.POWER_SHOT:
			speed = clampf(760.0 + strength_bonus * 1.25 + (shooting * 1.1), 710.0, 990.0)
			vz = clampf(68.0 + dist * 0.16, 56.0, 160.0)
			spin = Vector3(0.32, 0.0, 0.0)
			# Power shots demand higher shooting & composure to stay accurate
			base_spread_deg = lerpf(13.0, 2.8, shot_precision)

		KickType.FINESSE_SHOT:
			speed = clampf(560.0 + (shooting * 0.95), 520.0, 720.0)
			vz = clampf(72.0 + dist * 0.14, 62.0, 145.0)
			# Curve away from keeper toward target corner using sidespin + dipping topspin
			var curve_sign: float = -1.0 if target_goal_point.y < PitchGeometry.CENTER_SPOT.y else 1.0
			if attack_dir < 0:
				curve_sign = -curve_sign
			var curve_strength: float = lerpf(0.55, 0.96, (shooting * 0.5 + dribbling * 0.5) / 100.0)
			spin = Vector3(0.42, curve_sign * curve_strength, 0.0)
			# Pre-aim slightly wide so Magnus curve bends the ball cleanly inside the post!
			dir = dir.rotated(-curve_sign * deg_to_rad(5.5 * curve_strength))
			base_spread_deg = lerpf(8.5, 1.3, (shooting * 0.50 + dribbling * 0.25 + composure * 0.25) / 100.0)

		KickType.FIRST_TIME_SHOT:
			speed = clampf(640.0 + strength_bonus + (shooting * 1.0), 580.0, 860.0)
			vz = clampf(60.0 + dist * 0.15, 50.0, 145.0)
			spin = Vector3(0.18, 0.0, 0.0)
			var ft_skill: float = (first_touch * 0.40 + shooting * 0.35 + agility * 0.15 + composure * 0.10) / 100.0
			base_spread_deg = lerpf(12.5, 2.4, ft_skill)

		_:
			return calculate_shot(KickType.NORMAL_SHOT, origin, target_goal_point, attrs, config, attack_dir, rng)

	var weak_penalty: float = _weak_foot_spread_multiplier(dir, preferred_foot)
	var spread_rad: float = deg_to_rad(base_spread_deg * weak_penalty)
	dir = dir.rotated(_rand_range(-spread_rad, spread_rad, rng))

	return {
		"velocity": dir * speed,
		"vz": vz,
		"spin": spin,
		"is_shot": true,
		"is_pass": false,
		"kick_type": int(kick_type),
		"flight_time": dist / maxf(1.0, speed),
		"aim_point": target_goal_point
	}


static func _weak_foot_spread_multiplier(kick_dir: Vector2, preferred_foot: String) -> float:
	if preferred_foot == "Both":
		return 1.0
	# Subtle weak-foot accuracy factor when striking strongly across the weaker side
	if preferred_foot == "Right" and kick_dir.y < -0.55:
		return 1.18
	if preferred_foot == "Left" and kick_dir.y > 0.55:
		return 1.18
	return 1.0


static func _rand_range(min_val: float, max_val: float, rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf_range(min_val, max_val)
	return randf_range(min_val, max_val)


## Predicts where an in-flight/rolling ball will cross a target vertical plane (target_x)
## by stepping a reusable BallPhysicsComponent instance — guaranteeing zero duplicated physics
## and accounting for exact height, vertical velocity, gravity, air drag, ground friction,
## bounce restitution, and Magnus spin curves.
static func predict_intercept_at_x(
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	ball_vz: float,
	ball_spin: Vector3,
	target_x: float,
	goal_x: float,
	attack_dir: int,
	config: BallPhysicsConfig,
	scratch_phys: BallPhysicsComponent = null,
	max_horizon: float = 1.6,
	step_dt: float = 0.04
) -> Dictionary:
	var cfg: BallPhysicsConfig = config if config != null else BallPhysicsConfig.new()
	var res: Dictionary = {
		"approaching": false,
		"reaches_plane": false,
		"reaches_goal_line": false,
		"on_target": false,
		"time_to_plane": 0.0,
		"plane_pos": ball_pos,
		"plane_height": maxf(0.0, ball_height),
		"plane_speed": 0.0,
		"goal_line_pos": Vector2(goal_x, ball_pos.y),
		"goal_line_height": maxf(0.0, ball_height),
		"landing_pos": ball_pos,
		"landing_time": 0.0,
		"will_bounce_before_plane": false,
		"peak_height": maxf(0.0, ball_height)
	}

	if is_nan(ball_pos.x) or is_nan(ball_pos.y) or is_inf(ball_pos.x) or is_inf(ball_pos.y):
		return res
	if is_nan(ball_vel.x) or is_nan(ball_vel.y) or is_inf(ball_vel.x) or is_inf(ball_vel.y):
		return res

	# Ball is moving toward own goal if attack_dir > 0 (defends LEFT goal) and vel.x < 0,
	# or attack_dir < 0 (defends RIGHT goal) and vel.x > 0.
	var moving_toward_goal: bool = (attack_dir >= 0 and ball_vel.x < -25.0) or (attack_dir < 0 and ball_vel.x > 25.0)
	if not moving_toward_goal:
		return res

	res["approaching"] = true

	var sim: BallPhysicsComponent = scratch_phys if scratch_phys != null else BallPhysicsComponent.new()
	sim.position = ball_pos
	sim.velocity = ball_vel.limit_length(cfg.max_horizontal_speed)
	sim.acceleration = Vector2.ZERO
	sim.height = clampf(ball_height if (not is_nan(ball_height) and not is_inf(ball_height)) else 0.0, 0.0, cfg.max_height)
	sim.vertical_velocity = clampf(ball_vz if (not is_nan(ball_vz) and not is_inf(ball_vz)) else 0.0, -cfg.max_vertical_speed, cfg.max_vertical_speed)
	sim.spin = Vector3(
		clampf(ball_spin.x if (not is_nan(ball_spin.x) and not is_inf(ball_spin.x)) else 0.0, -cfg.max_spin, cfg.max_spin),
		clampf(ball_spin.y if (not is_nan(ball_spin.y) and not is_inf(ball_spin.y)) else 0.0, -cfg.max_spin, cfg.max_spin),
		0.0
	)
	sim.is_airborne = (sim.height > cfg.ground_height_epsilon) or (sim.vertical_velocity > 0.5)
	sim.bounce_count = 0

	var dt: float = clampf(step_dt, 0.016, 0.05)
	var elapsed: float = 0.0
	var found_plane: bool = false
	var found_goal: bool = false
	var found_landing: bool = not sim.is_airborne
	var peak_h: float = sim.height

	# Already past plane?
	if (attack_dir >= 0 and sim.position.x <= target_x) or (attack_dir < 0 and sim.position.x >= target_x):
		found_plane = true
		res["reaches_plane"] = true
		res["time_to_plane"] = 0.0
		res["plane_pos"] = sim.position
		res["plane_height"] = sim.height
		res["plane_speed"] = sim.velocity.length()

	var max_steps: int = int(ceilf(max_horizon / dt))
	for _i in range(max_steps):
		var prev_pos: Vector2 = sim.position
		var prev_h: float = sim.height
		var prev_spd: float = sim.velocity.length()
		var ev: Dictionary = sim.step(dt, cfg, false)
		elapsed += dt
		if sim.height > peak_h:
			peak_h = sim.height

		if not found_landing and (bool(ev.get("bounced", false)) or bool(ev.get("landed", false))):
			found_landing = true
			res["landing_pos"] = sim.position
			res["landing_time"] = elapsed
			if not found_plane:
				res["will_bounce_before_plane"] = true

		# Check target intercept plane crossing with linear sub-step interpolation
		if not found_plane:
			var crossed_plane: bool = (
				(attack_dir >= 0 and prev_pos.x > target_x and sim.position.x <= target_x)
				or (attack_dir < 0 and prev_pos.x < target_x and sim.position.x >= target_x)
			)
			if crossed_plane:
				var dx_total: float = sim.position.x - prev_pos.x
				var frac: float = clampf((target_x - prev_pos.x) / dx_total, 0.0, 1.0) if absf(dx_total) > 0.0001 else 1.0
				found_plane = true
				res["reaches_plane"] = true
				res["time_to_plane"] = (elapsed - dt) + dt * frac
				res["plane_pos"] = prev_pos.lerp(sim.position, frac)
				res["plane_height"] = lerpf(prev_h, sim.height, frac)
				res["plane_speed"] = lerpf(prev_spd, sim.velocity.length(), frac)

		# Check actual goal-line crossing to evaluate on-target accuracy & crossbar clearance
		if not found_goal:
			var crossed_goal: bool = (
				(attack_dir >= 0 and prev_pos.x > goal_x and sim.position.x <= goal_x)
				or (attack_dir < 0 and prev_pos.x < goal_x and sim.position.x >= goal_x)
			)
			if crossed_goal:
				var dx_g: float = sim.position.x - prev_pos.x
				var frac_g: float = clampf((goal_x - prev_pos.x) / dx_g, 0.0, 1.0) if absf(dx_g) > 0.0001 else 1.0
				var g_pos: Vector2 = prev_pos.lerp(sim.position, frac_g)
				var g_h: float = lerpf(prev_h, sim.height, frac_g)
				found_goal = true
				res["reaches_goal_line"] = true
				res["goal_line_pos"] = g_pos
				res["goal_line_height"] = g_h
				var post_pad: float = cfg.ball_radius + 14.0
				var in_y: bool = g_pos.y >= PitchGeometry.GOAL_Y_MIN - post_pad and g_pos.y <= PitchGeometry.GOAL_Y_MAX + post_pad
				var under_bar: bool = g_h <= cfg.crossbar_height + 16.0
				res["on_target"] = in_y and under_bar
				if found_plane:
					break

		if sim.velocity.length_squared() < 100.0 and not sim.is_airborne:
			break
		if (attack_dir >= 0 and sim.velocity.x >= -5.0) or (attack_dir < 0 and sim.velocity.x <= 5.0):
			break

	if not found_landing:
		res["landing_pos"] = sim.position
		res["landing_time"] = elapsed
	res["peak_height"] = peak_h
	return res
