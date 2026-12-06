class_name ShootingSystem
extends RefCounted

## Phase 4 Shooting System: Normal, Power, Finesse, Charged, First-Time, and
## Contextual shot selection integrating real PlayerData attributes (shooting,
## composure, dribbling, first_touch, strength, agility, preferred_foot),
## bounded charge power-vs-accuracy trade-offs, balance, velocity, distance, and angle.
## Delegates base 2.5D trajectory math to Phase 2 BallTrajectory.


static func select_contextual_shot(
	origin: Vector2,
	goal_center: Vector2,
	want_sprint: bool,
	want_finesse: bool,
	charge_ratio: float,
	is_first_time: bool,
	attrs: Dictionary,
	config: FootballActionConfig
) -> BallTrajectory.KickType:
	if is_first_time:
		return BallTrajectory.KickType.FIRST_TIME_SHOT
	if want_finesse:
		return BallTrajectory.KickType.FINESSE_SHOT
	var c: float = clampf(charge_ratio, 0.0, 1.0)
	if c >= config.power_shot_charge_threshold or want_sprint:
		return BallTrajectory.KickType.POWER_SHOT

	# Contextual finesse when cutting inside from an angled channel with good shooting+dribbling
	var to_goal: Vector2 = goal_center - origin
	var dist: float = to_goal.length()
	var lateral: float = absf(origin.y - goal_center.y)
	var shooting: float = float(attrs.get("shooting", 60))
	var dribbling: float = float(attrs.get("dribbling", 55))
	if dist > 140.0 and dist < 340.0 and lateral > 110.0 and (shooting + dribbling) >= 135.0:
		return BallTrajectory.KickType.FINESSE_SHOT
	return BallTrajectory.KickType.NORMAL_SHOT


static func compute_shot_modifiers(
	origin: Vector2,
	goal_center: Vector2,
	facing_dir: Vector2,
	actor_vel: Vector2,
	kick_dir: Vector2,
	opponents: Array,
	attrs: Dictionary,
	charge_ratio: float,
	is_first_time: bool,
	config: FootballActionConfig
) -> Dictionary:
	var shooting: float = clampf(float(attrs.get("shooting", 60)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var dribbling: float = clampf(float(attrs.get("dribbling", 55)), 1.0, 100.0)
	var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
	var strength: float = clampf(float(attrs.get("strength", 55)), 1.0, 100.0)
	var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)
	var preferred_foot: String = str(attrs.get("preferred_foot", "Right"))

	var technique: float = dribbling * 0.52 + first_touch * 0.48
	var balance: float = strength * 0.45 + agility * 0.55

	var safe_facing: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var safe_dir: Vector2 = kick_dir.normalized() if kick_dir.length_squared() > 0.0001 else safe_facing

	# 1. Bounded charge power-vs-accuracy trade-off
	var c: float = clampf(charge_ratio, 0.0, 1.0)
	var charge_power_mult: float = lerpf(config.min_charge_power_mult, config.max_charge_power_mult, c)
	var charge_spread_mult: float = 1.0
	var is_overcharged: bool = c > config.overcharge_threshold
	if c > 0.55:
		var high_t: float = clampf((c - 0.55) / 0.45, 0.0, 1.0)
		var control_resist: float = lerpf(1.22, 0.62, (shooting * 0.55 + composure * 0.45) / 100.0)
		charge_spread_mult = 1.0 + high_t * (config.overcharge_spread_penalty - 1.0) * control_resist
		if is_overcharged:
			charge_spread_mult *= 1.18

	# 2. Body orientation & balance
	var align_dot: float = clampf(safe_facing.dot(safe_dir), -1.0, 1.0)
	var misalign: float = clampf((1.0 - align_dot) * 0.5, 0.0, 1.0)
	var balance_spread_mult: float = 1.0 + misalign * config.body_misalignment_spread_penalty * lerpf(1.20, 0.62, balance / 100.0)
	var balance_power_mult: float = 1.0 - misalign * config.body_misalignment_power_penalty

	# 3. Distance & shooting angle difficulty
	var to_goal: Vector2 = goal_center - origin
	var dist: float = maxf(24.0, to_goal.length())
	var dist_norm: float = clampf((dist - 160.0) / 480.0, 0.0, 1.0)
	var goal_axis: Vector2 = Vector2(1.0 if goal_center.x > PitchGeometry.CENTER_SPOT.x else -1.0, 0.0)
	var angle_cos: float = absf(to_goal.normalized().dot(goal_axis))
	var tight_angle_penalty: float = clampf((0.75 - angle_cos) / 0.55, 0.0, 1.0)
	var dist_angle_spread: float = 1.0 + dist_norm * 0.32 * lerpf(1.2, 0.65, (shooting * 0.6 + strength * 0.4) / 100.0) + tight_angle_penalty * 0.28

	# 4. Movement velocity stability
	var speed_norm: float = clampf(actor_vel.length() / 300.0, 0.0, 1.0)
	var vel_spread: float = 1.0 + speed_norm * config.high_speed_instability_penalty * lerpf(1.18, 0.58, (balance * 0.5 + technique * 0.5) / 100.0)

	# 5. Pressure & preferred foot
	var raw_pressure: float = PassingSystem._compute_pressure(origin, opponents, config.pressure_radius)
	var pressure_spread: float = 1.0 + raw_pressure * config.max_pressure_penalty * lerpf(1.25, 0.48, composure / 100.0) * 1.45

	var is_weak_foot: bool = PassingSystem._is_weak_foot_angle(safe_facing, safe_dir, preferred_foot)
	var foot_spread: float = config.weak_foot_spread_penalty if is_weak_foot else 1.0
	var foot_power: float = config.weak_foot_power_penalty if is_weak_foot else 1.0

	var first_time_mult: float = 1.0
	if is_first_time:
		first_time_mult = lerpf(1.28, 0.94, (first_touch * 0.55 + agility * 0.25 + composure * 0.20) / 100.0)

	var total_spread_mult: float = clampf(
		charge_spread_mult * balance_spread_mult * dist_angle_spread * vel_spread * pressure_spread * foot_spread * first_time_mult,
		0.72,
		2.40
	)
	var total_power_mult: float = clampf(charge_power_mult * balance_power_mult * foot_power, 0.78, 1.32)

	var quality: float = clampf(
		(shooting * 0.46 + composure * 0.24 + technique * 0.16 + balance * 0.14) / 100.0
		- misalign * 0.20 - raw_pressure * 0.18 - tight_angle_penalty * 0.14 - (0.12 if is_overcharged else 0.0),
		0.12,
		1.0
	)

	return {
		"quality": quality,
		"spread_mult": total_spread_mult,
		"power_mult": total_power_mult,
		"charge_ratio": c,
		"is_overcharged": is_overcharged,
		"is_weak_foot": is_weak_foot,
		"misalignment": misalign,
		"pressure": raw_pressure,
		"distance": dist,
		"tight_angle": tight_angle_penalty
	}


static func build_shot_execution(
	kick_type: BallTrajectory.KickType,
	origin: Vector2,
	target_goal_point: Vector2,
	facing_dir: Vector2,
	actor_vel: Vector2,
	opponents: Array,
	attrs: Dictionary,
	attack_dir: int,
	charge_ratio: float,
	is_first_time: bool,
	action_config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var goal_center: Vector2 = PitchGeometry.get_attack_goal_center(attack_dir)
	var raw_dir: Vector2 = (target_goal_point - origin).normalized() if origin.distance_squared_to(target_goal_point) > 1.0 else Vector2(float(attack_dir), 0.0)
	var mods: Dictionary = compute_shot_modifiers(
		origin, goal_center, facing_dir, actor_vel, raw_dir, opponents, attrs, charge_ratio, is_first_time, action_config
	)

	var traj: Dictionary = BallTrajectory.calculate_shot(
		kick_type, origin, target_goal_point, attrs, ball_config, attack_dir, rng
	)
	var base_vel: Vector2 = traj.get("velocity", raw_dir * 650.0) as Vector2
	var base_speed: float = base_vel.length()
	var base_dir: Vector2 = base_vel.normalized() if base_speed > 0.01 else raw_dir

	var spread_mult: float = float(mods.get("spread_mult", 1.0))
	var extra_spread_deg: float = maxf(0.0, (spread_mult - 1.0) * 6.5)
	var extra_rad: float = deg_to_rad(extra_spread_deg)
	var err_angle: float = PassingSystem._rand_range(-extra_rad, extra_rad, rng) if extra_rad > 0.0001 else 0.0
	var final_dir: Vector2 = base_dir.rotated(err_angle).normalized()
	var final_speed: float = clampf(base_speed * float(mods.get("power_mult", 1.0)), 440.0, ball_config.max_horizontal_speed)

	# Overcharged shots also climb higher (risk of sailing over crossbar)
	var vz: float = float(traj.get("vz", 72.0))
	var c: float = clampf(charge_ratio, 0.0, 1.0)
	if bool(mods.get("is_overcharged", false)):
		vz = clampf(vz * lerpf(1.12, 1.38, (c - action_config.overcharge_threshold) / maxf(0.05, 1.0 - action_config.overcharge_threshold)), 48.0, 225.0)
	else:
		vz = clampf(vz * lerpf(0.92, 1.12, c), 42.0, 185.0)

	traj["velocity"] = final_dir * final_speed
	traj["vz"] = vz
	traj["quality"] = float(mods.get("quality", 0.7))
	traj["charge_ratio"] = c
	traj["modifiers"] = mods

	# Predict on-target trajectory toward opponent goal mouth
	var on_target: bool = false
	if (attack_dir >= 0 and final_dir.x > 0.2) or (attack_dir < 0 and final_dir.x < -0.2):
		var t: float = (goal_center.x - origin.x) / final_dir.x
		if t > 0.0:
			var projected_y: float = origin.y + final_dir.y * t
			on_target = (projected_y >= PitchGeometry.GOAL_Y_MIN - 10.0 and projected_y <= PitchGeometry.GOAL_Y_MAX + 10.0)

	var stamina_cost: float = action_config.normal_shot_stamina_cost
	if kick_type == BallTrajectory.KickType.POWER_SHOT:
		stamina_cost = action_config.power_shot_stamina_cost
	elif kick_type == BallTrajectory.KickType.FINESSE_SHOT:
		stamina_cost = action_config.finesse_shot_stamina_cost

	return {
		"ok": true,
		"action_type": "shoot",
		"kick_type": int(kick_type),
		"is_first_time": is_first_time,
		"on_target": on_target,
		"trajectory": traj,
		"quality": float(mods.get("quality", 0.7)),
		"charge_ratio": c,
		"modifiers": mods,
		"stamina_cost": stamina_cost,
		"cooldown": action_config.shoot_cooldown
	}
