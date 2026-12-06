class_name PhysicalDuelSystem
extends RefCounted

## Phase 4 Physical Duel System: Shoulder challenges, shielding contests,
## balance contests, and post-contact recovery.
## Uses real PlayerData attributes (strength, agility, pace, dribbling, composure,
## tackling, decisions) + Phase 3 stamina & velocity so strength is NEVER the sole factor.


static func resolve_shoulder_challenge(
	challenger_pos: Vector2,
	challenger_vel: Vector2,
	challenger_attrs: Dictionary,
	challenger_stamina: float,
	carrier_pos: Vector2,
	carrier_vel: Vector2,
	carrier_attrs: Dictionary,
	carrier_stamina: float,
	carrier_shielding: bool,
	config: FootballActionConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var dist: float = challenger_pos.distance_to(carrier_pos)
	if dist > config.shoulder_challenge_range:
		return {
			"ok": false,
			"action_type": "shoulder_challenge",
			"reason": "out_of_range",
			"winner": "none"
		}

	var ch_rating: float = _compute_duel_rating(challenger_attrs, challenger_vel, challenger_stamina, false, false)
	var ca_rating: float = _compute_duel_rating(carrier_attrs, carrier_vel, carrier_stamina, true, carrier_shielding)

	# Slight defender momentum advantage when matching carrier's stride side-by-side
	var side_align: float = 0.0
	if challenger_vel.length_squared() > 25.0 and carrier_vel.length_squared() > 25.0:
		side_align = maxf(0.0, challenger_vel.normalized().dot(carrier_vel.normalized())) * 4.5
	ch_rating += side_align

	var diff: float = ch_rating - ca_rating
	var ch_win_prob: float = clampf(0.48 + diff * 0.012, 0.14, 0.86)
	var roll: float = _randf(rng)

	var push_axis: Vector2 = (carrier_pos - challenger_pos).normalized() if dist > 0.5 else Vector2.RIGHT
	var challenger_won: bool = roll <= ch_win_prob
	var ball_dislodged: bool = challenger_won and (roll <= ch_win_prob * 0.65)

	return {
		"ok": true,
		"action_type": "shoulder_challenge",
		"winner": "challenger" if challenger_won else "carrier",
		"ball_dislodged": ball_dislodged,
		"challenger_rating": ch_rating,
		"carrier_rating": ca_rating,
		"challenger_win_prob": ch_win_prob,
		"challenger_push_vel": (-push_axis) * (config.duel_push_velocity * (0.45 if challenger_won else 1.0)),
		"carrier_push_vel": push_axis * (config.duel_push_velocity * (1.0 if challenger_won else 0.40)),
		"challenger_stun": config.duel_winner_recovery_time if challenger_won else config.duel_loser_stun_time,
		"carrier_stun": config.duel_loser_stun_time if challenger_won else config.duel_winner_recovery_time,
		"stamina_cost": config.shoulder_challenge_stamina_cost,
		"cooldown": config.shoulder_challenge_cooldown
	}


static func resolve_shielding_contest(
	challenger_pos: Vector2,
	challenger_attrs: Dictionary,
	challenger_stamina: float,
	carrier_pos: Vector2,
	carrier_facing: Vector2,
	carrier_attrs: Dictionary,
	carrier_stamina: float,
	config: FootballActionConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var dist: float = challenger_pos.distance_to(carrier_pos)
	if dist > config.shielding_contest_range:
		return {
			"ok": false,
			"action_type": "shielding_contest",
			"reason": "out_of_range",
			"carrier_protected": true
		}

	# Positioning advantage: shielding is strongest when carrier keeps their back between challenger and ball
	var safe_face: Vector2 = carrier_facing.normalized() if carrier_facing.length_squared() > 0.0001 else Vector2.RIGHT
	var to_challenger: Vector2 = (challenger_pos - carrier_pos).normalized() if dist > 0.5 else -safe_face
	var back_protection: float = clampf((-safe_face.dot(to_challenger) + 1.0) * 0.5, 0.0, 1.0) # 1 = directly behind back

	var ca_str: float = clampf(float(carrier_attrs.get("strength", 55)), 1.0, 100.0)
	var ca_agi: float = clampf(float(carrier_attrs.get("agility", 55)), 1.0, 100.0)
	var ca_drib: float = clampf(float(carrier_attrs.get("dribbling", 55)), 1.0, 100.0)
	var ca_comp: float = clampf(float(carrier_attrs.get("composure", 55)), 1.0, 100.0)

	var ch_str: float = clampf(float(challenger_attrs.get("strength", 55)), 1.0, 100.0)
	var ch_tackle: float = clampf(float(challenger_attrs.get("tackling", 55)), 1.0, 100.0)
	var ch_agi: float = clampf(float(challenger_attrs.get("agility", 55)), 1.0, 100.0)
	var ch_dec: float = clampf(float(challenger_attrs.get("decisions", 55)), 1.0, 100.0)

	# Multi-attribute balance + ball protection (strength 32%, agility/balance 24%, dribbling 22%, composure 12%, stamina 10%)
	var carrier_score: float = (
		ca_str * 0.32 + ca_agi * 0.24 + ca_drib * 0.22 + ca_comp * 0.12 + clampf(carrier_stamina, 0.0, 100.0) * 0.10
		+ back_protection * 14.0
	)
	var challenger_score: float = (
		ch_tackle * 0.34 + ch_str * 0.28 + ch_agi * 0.18 + ch_dec * 0.10 + clampf(challenger_stamina, 0.0, 100.0) * 0.10
	)

	var protect_prob: float = clampf(0.56 + (carrier_score - challenger_score) * 0.011, 0.18, 0.92)
	var carrier_protected: bool = _randf(rng) <= protect_prob
	var push_dir: Vector2 = to_challenger

	return {
		"ok": true,
		"action_type": "shielding_contest",
		"carrier_protected": carrier_protected,
		"back_protection": back_protection,
		"protect_prob": protect_prob,
		"carrier_score": carrier_score,
		"challenger_score": challenger_score,
		"challenger_push_vel": push_dir * (config.duel_push_velocity * (0.95 if carrier_protected else 0.35)),
		"carrier_push_vel": (-push_dir) * (config.duel_push_velocity * (0.25 if carrier_protected else 0.85)),
		"challenger_stun": 0.28 if carrier_protected else 0.10,
		"carrier_stun": 0.0 if carrier_protected else 0.32,
		"stamina_cost": config.shoulder_challenge_stamina_cost * 0.85,
		"cooldown": config.shoulder_challenge_cooldown
	}


static func _compute_duel_rating(
	attrs: Dictionary,
	vel: Vector2,
	stamina_val: float,
	is_carrier: bool,
	is_shielding: bool
) -> float:
	var strength: float = clampf(float(attrs.get("strength", 55)), 1.0, 100.0)
	var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)
	var pace: float = clampf(float(attrs.get("pace", 55)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var dribbling: float = clampf(float(attrs.get("dribbling", 55)), 1.0, 100.0)
	var tackling: float = clampf(float(attrs.get("tackling", 55)), 1.0, 100.0)

	var momentum_bonus: float = clampf(vel.length() / 280.0, 0.0, 1.0) * 8.0
	var stamina_score: float = clampf(stamina_val, 0.0, 100.0)
	var skill: float = (dribbling * 0.6 + composure * 0.4) if is_carrier else (tackling * 0.6 + composure * 0.4)

	# Strength is 32%, agility/balance is 26%, pace/momentum 18%, technical/mental skill 14%, stamina 10%
	var total: float = (
		strength * 0.32
		+ agility * 0.26
		+ pace * 0.18
		+ skill * 0.14
		+ stamina_score * 0.10
		+ momentum_bonus
	)
	if is_carrier and is_shielding:
		total += 9.0
	return total


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()
