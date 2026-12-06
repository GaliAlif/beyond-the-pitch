class_name DefendingSystem
extends RefCounted

## Phase 4 Defending System: Standing Tackle & Sliding Tackle physical resolution.
## Evaluates range, facing arc, carrier shielding, real PlayerData attributes
## (tackling, strength, agility, decisions, dribbling, composure, pace),
## slide momentum/duration/recovery, and foul-risk score (for Phase 7 Referee).
## Avoids magnetic ball acquisition.


static func evaluate_standing_tackle(
	challenger_pos: Vector2,
	challenger_facing: Vector2,
	challenger_attrs: Dictionary,
	challenger_stamina: float,
	carrier_pos: Vector2,
	carrier_facing: Vector2,
	carrier_attrs: Dictionary,
	carrier_shielding: bool,
	ball_pos: Vector2,
	ball_height: float,
	ball_steal_locked: bool,
	config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var safe_face: Vector2 = challenger_facing.normalized() if challenger_facing.length_squared() > 0.0001 else Vector2.RIGHT
	var result: Dictionary = {
		"ok": true,
		"action_type": "standing_tackle",
		"outcome": "whiff", # "won_clean" | "deflected_loose" | "resisted" | "whiff"
		"lunge_dir": safe_face,
		"lunge_speed": config.standing_tackle_lunge_speed,
		"lunge_duration": config.standing_tackle_lunge_duration,
		"recovery_delay": 0.18,
		"carrier_stun": 0.0,
		"deflect_velocity": Vector2.ZERO,
		"foul_risk": 0.0,
		"stamina_cost": config.standing_tackle_stamina_cost,
		"cooldown": config.standing_tackle_cooldown
	}

	if ball_height > ball_config.trap_max_height:
		return result

	var to_ball: Vector2 = ball_pos - challenger_pos
	var dist_ball: float = to_ball.length()
	var dist_carrier: float = challenger_pos.distance_to(carrier_pos) if carrier_pos != Vector2.INF else INF
	var effective_dist: float = minf(dist_ball, dist_carrier)

	if effective_dist > config.standing_tackle_range:
		return result

	# Directional facing check (cannot magically tackle a player directly behind you)
	var target_dir: Vector2 = to_ball.normalized() if dist_ball > 0.5 else safe_face
	var face_dot: float = safe_face.dot(target_dir)
	if face_dot < config.standing_tackle_arc_cos:
		result["outcome"] = "whiff"
		return result

	if ball_steal_locked:
		result["outcome"] = "resisted"
		return result

	# Loose ball pickup check (no carrier)
	if carrier_pos == Vector2.INF:
		if dist_ball <= config.standing_tackle_range * 0.88:
			result["outcome"] = "won_clean"
		return result

	# Contested standing challenge against ball carrier
	var ch_tackle: float = clampf(float(challenger_attrs.get("tackling", 55)), 1.0, 100.0)
	var ch_str: float = clampf(float(challenger_attrs.get("strength", 55)), 1.0, 100.0)
	var ch_agi: float = clampf(float(challenger_attrs.get("agility", 55)), 1.0, 100.0)
	var ch_dec: float = clampf(float(challenger_attrs.get("decisions", 55)), 1.0, 100.0)

	var ca_drib: float = clampf(float(carrier_attrs.get("dribbling", 55)), 1.0, 100.0)
	var ca_str: float = clampf(float(carrier_attrs.get("strength", 55)), 1.0, 100.0)
	var ca_agi: float = clampf(float(carrier_attrs.get("agility", 55)), 1.0, 100.0)
	var ca_comp: float = clampf(float(carrier_attrs.get("composure", 55)), 1.0, 100.0)

	var ch_score: float = ch_tackle * 0.44 + ch_str * 0.24 + ch_agi * 0.16 + ch_dec * 0.16
	var ca_score: float = ca_drib * 0.42 + ca_agi * 0.24 + ca_str * 0.20 + ca_comp * 0.14

	# Timing & positioning bonus (tighter distance and front-on approach favor defender)
	var dist_bonus: float = clampf(1.0 - (effective_dist / config.standing_tackle_range), 0.0, 1.0) * 0.16
	var stamina_factor: float = lerpf(-0.08, 0.04, clampf(challenger_stamina / 100.0, 0.0, 1.0))

	# Shielding resistance if carrier's back is between defender and ball
	var shield_penalty: float = 0.0
	if carrier_shielding:
		var safe_ca_face: Vector2 = carrier_facing.normalized() if carrier_facing.length_squared() > 0.0001 else Vector2.RIGHT
		var ch_from_ca: Vector2 = (challenger_pos - carrier_pos).normalized()
		var behind_factor: float = clampf((-safe_ca_face.dot(ch_from_ca) + 1.0) * 0.5, 0.25, 1.0)
		shield_penalty = (0.16 + clampf((ca_str - 50.0) * 0.0025, -0.04, 0.12)) * behind_factor

	var win_prob: float = clampf(0.46 + (ch_score - ca_score) * 0.0072 + dist_bonus + stamina_factor - shield_penalty, 0.14, 0.88)
	var roll: float = _randf(rng)

	if roll <= win_prob * 0.72:
		result["outcome"] = "won_clean"
		result["carrier_stun"] = 0.40
		result["recovery_delay"] = 0.10
	elif roll <= win_prob:
		# Poke tackle knocks ball loose rather than snapping cleanly to feet
		result["outcome"] = "deflected_loose"
		result["carrier_stun"] = 0.24
		var poke_dir: Vector2 = (target_dir + Vector2(-target_dir.y, target_dir.x) * _rand_range(-0.35, 0.35, rng)).normalized()
		result["deflect_velocity"] = poke_dir * (195.0 + ch_str * 1.1)
	else:
		result["outcome"] = "resisted"
		result["recovery_delay"] = 0.26

	# Record foul-risk metadata for future Phase 7 Referee evaluation
	var from_behind: float = clampf(carrier_facing.normalized().dot(target_dir), 0.0, 1.0)
	result["foul_risk"] = clampf(from_behind * 0.35 * (1.0 - ch_tackle / 120.0), 0.0, 0.45)
	result["win_prob"] = win_prob
	return result


static func evaluate_sliding_tackle(
	challenger_pos: Vector2,
	slide_dir: Vector2,
	challenger_attrs: Dictionary,
	challenger_stamina: float,
	carrier_pos: Vector2,
	carrier_facing: Vector2,
	carrier_attrs: Dictionary,
	carrier_shielding: bool,
	ball_pos: Vector2,
	ball_height: float,
	ball_steal_locked: bool,
	config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var safe_dir: Vector2 = slide_dir.normalized() if slide_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var ch_tackle: float = clampf(float(challenger_attrs.get("tackling", 55)), 1.0, 100.0)
	var ch_pace: float = clampf(float(challenger_attrs.get("pace", 60)), 1.0, 100.0)
	var ch_str: float = clampf(float(challenger_attrs.get("strength", 55)), 1.0, 100.0)
	var ch_agi: float = clampf(float(challenger_attrs.get("agility", 55)), 1.0, 100.0)
	var ch_dec: float = clampf(float(challenger_attrs.get("decisions", 55)), 1.0, 100.0)

	var slide_speed: float = config.sliding_tackle_speed * lerpf(0.90, 1.14, ch_pace / 100.0)
	var recovery_delay: float = config.sliding_tackle_recovery * lerpf(1.18, 0.78, ch_agi / 100.0)

	var result: Dictionary = {
		"ok": true,
		"action_type": "sliding_tackle",
		"outcome": "whiff",
		"slide_dir": safe_dir,
		"slide_speed": slide_speed,
		"slide_duration": config.sliding_tackle_duration,
		"recovery_delay": recovery_delay,
		"carrier_stun": 0.0,
		"deflect_velocity": Vector2.ZERO,
		"foul_risk": 0.0,
		"stamina_cost": config.sliding_tackle_stamina_cost,
		"cooldown": config.sliding_tackle_cooldown
	}

	if ball_height > ball_config.trap_max_height + 6.0:
		return result

	# Project ball onto forward slide sweep corridor
	var to_ball: Vector2 = ball_pos - challenger_pos
	var forward_proj: float = to_ball.dot(safe_dir)
	var lateral_err: float = absf(safe_dir.cross(to_ball))
	var max_reach: float = config.sliding_tackle_range * lerpf(0.92, 1.10, (ch_pace + ch_tackle) / 200.0)

	if forward_proj < -6.0 or forward_proj > max_reach or lateral_err > 28.0:
		return result

	if ball_steal_locked:
		result["outcome"] = "resisted"
		return result

	# Loose ball slide clearance / recovery
	if carrier_pos == Vector2.INF:
		result["outcome"] = "deflected_loose"
		result["deflect_velocity"] = safe_dir * (260.0 + ch_str * 1.4)
		return result

	var ca_drib: float = clampf(float(carrier_attrs.get("dribbling", 55)), 1.0, 100.0)
	var ca_agi: float = clampf(float(carrier_attrs.get("agility", 55)), 1.0, 100.0)
	var ca_str: float = clampf(float(carrier_attrs.get("strength", 55)), 1.0, 100.0)

	var ch_score: float = ch_tackle * 0.46 + ch_dec * 0.20 + ch_str * 0.18 + ch_pace * 0.16
	var ca_score: float = ca_drib * 0.44 + ca_agi * 0.34 + ca_str * 0.22
	var alignment_bonus: float = clampf(1.0 - lateral_err / 28.0, 0.0, 1.0) * 0.14
	var stamina_factor: float = lerpf(-0.10, 0.05, clampf(challenger_stamina / 100.0, 0.0, 1.0))
	var shield_pen: float = 0.10 if carrier_shielding else 0.0

	var win_prob: float = clampf(0.50 + (ch_score - ca_score) * 0.0068 + alignment_bonus + stamina_factor - shield_pen, 0.16, 0.90)
	var roll: float = _randf(rng)

	# Compute foul-risk score (higher when sliding from behind or missing the ball — deferred to Phase 7)
	var from_behind: float = clampf(carrier_facing.normalized().dot(safe_dir), 0.0, 1.0)
	result["foul_risk"] = clampf(0.18 + from_behind * 0.48 + (0.22 if roll > win_prob else 0.0) - (ch_tackle * 0.0025), 0.05, 0.95)
	result["win_prob"] = win_prob

	if roll <= win_prob * 0.45:
		result["outcome"] = "won_clean"
		result["carrier_stun"] = 0.52
	elif roll <= win_prob:
		result["outcome"] = "deflected_loose"
		result["carrier_stun"] = 0.42
		var sweep_dir: Vector2 = (safe_dir + Vector2(-safe_dir.y, safe_dir.x) * _rand_range(-0.28, 0.28, rng)).normalized()
		result["deflect_velocity"] = sweep_dir * (255.0 + ch_str * 1.4)
	else:
		result["outcome"] = "resisted"

	return result


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()


static func _rand_range(min_val: float, max_val: float, rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf_range(min_val, max_val)
	return randf_range(min_val, max_val)
