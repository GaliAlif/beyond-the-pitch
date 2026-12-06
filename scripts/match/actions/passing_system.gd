class_name PassingSystem
extends RefCounted

## Phase 4 Passing System: Contextual pass selection (Ground, Driven, Lofted,
## Through Ball, One-Touch) integrating real PlayerData attributes, preferred foot,
## body orientation, movement velocity, and opponent pressure.
## Delegates 2.5D ball trajectory generation to Phase 2 BallTrajectory.


static func select_contextual_pass(
	origin: Vector2,
	target_pos: Vector2,
	target_vel: Vector2,
	opponents: Array,
	want_sprint: bool,
	charge_ratio: float,
	config: FootballActionConfig
) -> BallTrajectory.KickType:
	var c: float = clampf(charge_ratio, 0.0, 1.0)
	if want_sprint:
		return BallTrajectory.KickType.THROUGH_BALL
	if c >= config.lofted_pass_charge_threshold:
		return BallTrajectory.KickType.LOFTED_PASS
	if c >= config.driven_pass_charge_threshold:
		return BallTrajectory.KickType.DRIVEN_PASS

	# Contextual lane obstruction check on long passes (> 340 units)
	var dist: float = origin.distance_to(target_pos)
	if dist > 360.0 and _is_lane_blocked(origin, target_pos, opponents, 26.0):
		return BallTrajectory.KickType.LOFTED_PASS
	if dist > 260.0 and target_vel.length() > 145.0:
		var to_target: Vector2 = (target_pos - origin).normalized()
		if to_target.dot(target_vel.normalized()) > 0.55:
			return BallTrajectory.KickType.THROUGH_BALL
	return BallTrajectory.KickType.GROUND_PASS


static func compute_pass_modifiers(
	origin: Vector2,
	facing_dir: Vector2,
	actor_vel: Vector2,
	kick_dir: Vector2,
	opponents: Array,
	attrs: Dictionary,
	charge_ratio: float,
	is_one_touch: bool,
	config: FootballActionConfig
) -> Dictionary:
	var passing: float = clampf(float(attrs.get("passing", 60)), 1.0, 100.0)
	var vision: float = clampf(float(attrs.get("vision", 55)), 1.0, 100.0)
	var dribbling: float = clampf(float(attrs.get("dribbling", 55)), 1.0, 100.0)
	var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)
	var preferred_foot: String = str(attrs.get("preferred_foot", "Right"))

	var technique: float = (dribbling * 0.52 + first_touch * 0.48)
	var safe_facing: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var safe_dir: Vector2 = kick_dir.normalized() if kick_dir.length_squared() > 0.0001 else safe_facing

	# 1. Body orientation alignment (passing behind/across body reduces precision & pace)
	var align_dot: float = clampf(safe_facing.dot(safe_dir), -1.0, 1.0)
	var misalign: float = clampf((1.0 - align_dot) * 0.5, 0.0, 1.0) # 0 = straight ahead, 1 = 180 deg behind
	var body_spread_mult: float = 1.0 + misalign * config.body_misalignment_spread_penalty * lerpf(1.15, 0.65, agility / 100.0)
	var body_power_mult: float = 1.0 - misalign * config.body_misalignment_power_penalty

	# 2. Movement velocity stability (sprinting fast makes precision passes slightly harder unless technique is high)
	var move_speed: float = actor_vel.length()
	var speed_norm: float = clampf(move_speed / 300.0, 0.0, 1.0)
	var vel_spread_mult: float = 1.0 + speed_norm * config.high_speed_instability_penalty * lerpf(1.2, 0.55, technique / 100.0)

	# 3. Opponent pressure within pressure_radius (mitigated by composure & vision)
	var raw_pressure: float = _compute_pressure(origin, opponents, config.pressure_radius)
	var composure_resist: float = lerpf(1.15, 0.45, (composure * 0.65 + vision * 0.35) / 100.0)
	var pressure_penalty: float = raw_pressure * config.max_pressure_penalty * composure_resist
	var pressure_spread_mult: float = 1.0 + pressure_penalty * 1.4

	# 4. Preferred foot influence
	var is_weak_foot: bool = _is_weak_foot_angle(safe_facing, safe_dir, preferred_foot)
	var foot_spread_mult: float = config.weak_foot_spread_penalty if is_weak_foot else 1.0
	var foot_power_mult: float = config.weak_foot_power_penalty if is_weak_foot else 1.0

	# 5. One-touch timing influence (driven by first_touch & vision)
	var one_touch_mult: float = 1.0
	if is_one_touch:
		one_touch_mult = lerpf(config.one_touch_spread_penalty * 1.12, 0.94, (first_touch * 0.65 + vision * 0.35) / 100.0)

	# 6. Charge influence (bounded power scaling)
	var c: float = clampf(charge_ratio, 0.0, 1.0)
	var charge_power_mult: float = lerpf(0.95, 1.18, c)

	var total_spread_mult: float = clampf(
		body_spread_mult * vel_spread_mult * pressure_spread_mult * foot_spread_mult * one_touch_mult,
		0.72,
		2.15
	)
	var total_power_mult: float = clampf(body_power_mult * foot_power_mult * charge_power_mult, 0.78, 1.24)

	var base_skill: float = (passing * 0.45 + vision * 0.25 + technique * 0.15 + composure * 0.15) / 100.0
	var quality: float = clampf(base_skill - misalign * 0.22 - pressure_penalty - (0.10 if is_weak_foot else 0.0), 0.15, 1.0)

	var reasons: Array[String] = []
	if misalign > 0.35:
		reasons.append("off_balance_orientation")
	if raw_pressure > 0.35:
		reasons.append("under_pressure")
	if is_weak_foot:
		reasons.append("weak_foot")
	if is_one_touch:
		reasons.append("one_touch")
	if speed_norm > 0.78:
		reasons.append("high_sprint_speed")

	return {
		"quality": quality,
		"spread_mult": total_spread_mult,
		"power_mult": total_power_mult,
		"misalignment": misalign,
		"pressure": raw_pressure,
		"is_weak_foot": is_weak_foot,
		"is_one_touch": is_one_touch,
		"reasons": reasons
	}


static func build_pass_execution(
	kick_type: BallTrajectory.KickType,
	origin: Vector2,
	facing_dir: Vector2,
	actor_vel: Vector2,
	target_pos: Vector2,
	target_vel: Vector2,
	opponents: Array,
	attrs: Dictionary,
	charge_ratio: float,
	is_one_touch: bool,
	action_config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var raw_dir: Vector2 = (target_pos - origin).normalized() if origin.distance_squared_to(target_pos) > 1.0 else facing_dir.normalized()
	var mods: Dictionary = compute_pass_modifiers(
		origin, facing_dir, actor_vel, raw_dir, opponents, attrs, charge_ratio, is_one_touch, action_config
	)

	# Delegate base 2.5D trajectory math to Phase 2 BallTrajectory (no physics duplication!)
	var traj: Dictionary = BallTrajectory.calculate_pass(
		kick_type, origin, target_pos, target_vel, attrs, ball_config, rng
	)
	var base_vel: Vector2 = traj.get("velocity", raw_dir * 420.0) as Vector2
	var base_speed: float = base_vel.length()
	var base_dir: Vector2 = base_vel.normalized() if base_speed > 0.01 else raw_dir

	# Apply bounded Phase 4 contextual accuracy & power adjustments
	var spread_mult: float = float(mods.get("spread_mult", 1.0))
	var extra_spread_deg: float = maxf(0.0, (spread_mult - 1.0) * 5.2)
	var extra_rad: float = deg_to_rad(extra_spread_deg)
	var err_angle: float = _rand_range(-extra_rad, extra_rad, rng) if extra_rad > 0.0001 else 0.0
	var final_dir: Vector2 = base_dir.rotated(err_angle).normalized()
	var final_speed: float = clampf(base_speed * float(mods.get("power_mult", 1.0)), 240.0, ball_config.max_horizontal_speed)

	traj["velocity"] = final_dir * final_speed
	traj["is_one_touch"] = is_one_touch
	traj["quality"] = float(mods.get("quality", 0.7))
	traj["modifiers"] = mods

	var stamina_cost: float = action_config.ground_pass_stamina_cost
	match kick_type:
		BallTrajectory.KickType.DRIVEN_PASS:
			stamina_cost = action_config.driven_pass_stamina_cost
		BallTrajectory.KickType.LOFTED_PASS:
			stamina_cost = action_config.lofted_pass_stamina_cost
		BallTrajectory.KickType.THROUGH_BALL:
			stamina_cost = action_config.through_ball_stamina_cost

	return {
		"ok": true,
		"action_type": "pass",
		"kick_type": int(kick_type),
		"is_one_touch": is_one_touch,
		"trajectory": traj,
		"quality": float(mods.get("quality", 0.7)),
		"modifiers": mods,
		"stamina_cost": stamina_cost,
		"cooldown": action_config.pass_cooldown
	}


static func _compute_pressure(origin: Vector2, opponents: Array, radius: float) -> float:
	if radius <= 1.0:
		return 0.0
	var pressure: float = 0.0
	for opp in opponents:
		var node: Node2D = opp as Node2D
		if node == null or not is_instance_valid(node):
			continue
		var d: float = origin.distance_to(node.global_position)
		if d < radius:
			pressure += (1.0 - d / radius)
	return clampf(pressure, 0.0, 1.0)


static func _is_lane_blocked(origin: Vector2, target_pos: Vector2, opponents: Array, corridor: float) -> bool:
	var seg: Vector2 = target_pos - origin
	var seg_len_sq: float = seg.length_squared()
	if seg_len_sq < 400.0:
		return false
	for opp in opponents:
		var node: Node2D = opp as Node2D
		if node == null or not is_instance_valid(node):
			continue
		var rel: Vector2 = node.global_position - origin
		var t: float = clampf(rel.dot(seg) / seg_len_sq, 0.0, 1.0)
		if t < 0.12 or t > 0.88:
			continue
		var proj: Vector2 = origin + seg * t
		if node.global_position.distance_to(proj) <= corridor:
			return true
	return false


static func _is_weak_foot_angle(facing: Vector2, kick_dir: Vector2, preferred_foot: String) -> bool:
	if preferred_foot == "Both":
		return false
	# Cross product in 2D (Y-down): positive = clockwise (right side of player), negative = counter-clockwise (left side)
	var cross_val: float = facing.cross(kick_dir)
	if preferred_foot == "Right":
		return cross_val < -0.45 or kick_dir.y < -0.60
	if preferred_foot == "Left":
		return cross_val > 0.45 or kick_dir.y > 0.60
	return false


static func _rand_range(min_val: float, max_val: float, rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf_range(min_val, max_val)
	return randf_range(min_val, max_val)
