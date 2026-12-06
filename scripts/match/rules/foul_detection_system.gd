class_name FoulDetectionSystem
extends RefCounted

## Phase 7 Deterministic Foul Detection System.
## Evaluates tackle contact, sliding direction, player velocity, contact intensity,
## ball-first vs player-first interaction, dangerous challenges, and illegal GK contact
## using strictly real data exposed by DefendingSystem, MatchFootballer, and MatchBall.
## Explicitly does NOT fabricate handball detections because no hand/arm collider exists.


static func evaluate_tackle_challenge(
	challenger: Node,
	victim: Node,
	tackle_result: Dictionary,
	ball_pos: Vector2,
	is_slide: bool,
	config: RefereeConfig = null
) -> Dictionary:
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var base: Dictionary = {
		"is_foul": false,
		"foul_type": "none", # "none" | "standing_foul" | "sliding_foul" | "dangerous_tackle" | "gk_illegal_contact"
		"severity": 0.0,
		"ball_first": false,
		"is_dangerous": false,
		"is_direct_free_kick": true,
		"is_penalty": false,
		"spot": PitchGeometry.CENTER_SPOT,
		"offender": challenger,
		"victim": victim,
		"awarded_team_id": 0,
		"reason": "no_contact"
	}

	if challenger == null or not is_instance_valid(challenger):
		return base
	if victim == null or not is_instance_valid(victim):
		return base

	var ch_team: int = int(challenger.get("team_id"))
	var vi_team: int = int(victim.get("team_id"))
	if ch_team == vi_team:
		return base

	var ch_pos: Vector2 = (challenger as Node2D).global_position
	var vi_pos: Vector2 = (victim as Node2D).global_position
	var ch_vel: Vector2 = _safe_vec(challenger.get("velocity"), Vector2.ZERO)
	var vi_face: Vector2 = _safe_vec(victim.get("facing_dir"), Vector2.RIGHT).normalized()
	if vi_face.length_squared() < 0.001:
		vi_face = Vector2.RIGHT

	var awarded_team: int = vi_team
	var foul_spot: Vector2 = PitchGeometry.clamp_to_pitch(vi_pos, 14.0)
	base["spot"] = foul_spot
	base["awarded_team_id"] = awarded_team
	base["is_penalty"] = MatchRulesSystem.is_inside_penalty_area(foul_spot, ch_team)

	# 1. Illegal goalkeeper contact (tackling / charging a ball-holding goalkeeper)
	var victim_is_gk: bool = (victim.get("is_goalkeeper") == true)
	var reason_str: String = str(tackle_result.get("reason", ""))
	if victim_is_gk and (reason_str == "goalkeeper_protected" or ch_pos.distance_to(vi_pos) <= cfg.gk_illegal_contact_radius):
		var gk_sev: float = clampf(0.68 + (0.18 if is_slide else 0.0) + clampf(ch_vel.length() / 500.0, 0.0, 0.14), 0.65, 0.96)
		base["is_foul"] = true
		base["foul_type"] = "gk_illegal_contact"
		base["severity"] = gk_sev
		base["ball_first"] = false
		base["is_dangerous"] = is_slide or ch_vel.length() >= cfg.dangerous_speed_threshold
		base["reason"] = "illegal_goalkeeper_contact"
		return base

	var outcome: String = str(tackle_result.get("outcome", "whiff"))
	var dist_victim: float = ch_pos.distance_to(vi_pos)
	var dist_ball: float = ch_pos.distance_to(ball_pos)

	# No physical body contact on a clean miss far from the carrier
	var max_contact_dist: float = 52.0 if is_slide else 36.0
	if outcome == "whiff" and dist_victim > max_contact_dist:
		base["reason"] = "whiff_no_contact"
		return base

	# Determine tackle direction vector from real action data
	var tackle_dir: Vector2 = Vector2.RIGHT
	if is_slide and tackle_result.has("slide_dir"):
		tackle_dir = _safe_vec(tackle_result.get("slide_dir"), Vector2.RIGHT).normalized()
	elif tackle_result.has("lunge_dir"):
		tackle_dir = _safe_vec(tackle_result.get("lunge_dir"), Vector2.RIGHT).normalized()
	elif dist_victim > 0.5:
		tackle_dir = (vi_pos - ch_pos).normalized()
	if tackle_dir.length_squared() < 0.001:
		tackle_dir = Vector2.RIGHT

	# 2. Ball-first vs player-first determination from real geometry & outcome
	var ball_first: bool = false
	if outcome == "won_clean":
		ball_first = true
	elif outcome == "deflected_loose":
		# Ball was struck first if ball lay closer along challenge vector than carrier center
		ball_first = (dist_ball <= dist_victim + 8.0)
	base["ball_first"] = ball_first

	# 3. Approach direction (from behind) & physical contact intensity
	var from_behind_dot: float = clampf(vi_face.dot(tackle_dir), -1.0, 1.0)
	var is_from_behind: bool = from_behind_dot >= cfg.from_behind_cos_threshold
	var approach_speed: float = maxf(ch_vel.length(), float(tackle_result.get("slide_speed", 0.0)) if is_slide else float(tackle_result.get("lunge_speed", 0.0)))
	var speed_norm: float = clampf(approach_speed / 420.0, 0.0, 1.2)
	var ch_str: float = clampf(float(challenger.get("strength_attr")) if challenger.get("strength_attr") != null else 55.0, 1.0, 100.0)
	var base_foul_risk: float = clampf(float(tackle_result.get("foul_risk", 0.0)), 0.0, 1.0)

	var intensity: float = clampf(
		base_foul_risk * 0.38
		+ speed_norm * (0.24 if is_slide else 0.16)
		+ (0.18 if is_from_behind else 0.0)
		+ (0.18 if not ball_first else -0.24)
		+ ((ch_str - 55.0) * 0.0012),
		0.0,
		0.86
	)

	# 4. Dangerous challenge evaluation (high-speed slide from behind or reckless missed lunge)
	var is_dangerous: bool = (
		is_slide
		and approach_speed >= cfg.dangerous_speed_threshold
		and is_from_behind
		and (not ball_first or base_foul_risk >= 0.55)
	)
	if is_dangerous:
		var danger_sev: float = clampf(maxf(intensity + 0.24, 0.89), 0.82, 1.0)
		base["is_foul"] = true
		base["foul_type"] = "dangerous_tackle"
		base["severity"] = danger_sev
		base["is_dangerous"] = true
		base["reason"] = "dangerous_slide_from_behind"
		return base

	# Clean ball-first tackles without reckless force are legal plays!
	if ball_first and not is_from_behind and intensity < cfg.yellow_card_severity_threshold:
		base["reason"] = "clean_ball_first_tackle"
		return base

	var threshold: float = cfg.sliding_foul_intensity_threshold if is_slide else cfg.standing_foul_intensity_threshold
	if not ball_first and intensity >= threshold:
		base["is_foul"] = true
		base["foul_type"] = "sliding_foul" if is_slide else "standing_foul"
		base["severity"] = clampf(intensity, 0.35, 0.95)
		base["is_dangerous"] = intensity >= cfg.direct_red_severity_threshold
		base["reason"] = "late_sliding_contact" if is_slide else "reckless_standing_contact"
		return base

	# Even ball-first slide from directly behind with excessive intensity can still be careless/foul
	if ball_first and is_slide and is_from_behind and intensity >= threshold + 0.16:
		base["is_foul"] = true
		base["foul_type"] = "sliding_foul"
		base["severity"] = clampf(intensity, 0.45, 0.84)
		base["reason"] = "reckless_follow_through_from_behind"
		return base

	base["reason"] = "fair_challenge"
	return base


## Handball is explicitly unsupported because the 2D top-down collision model does not
## represent hand/arm hitboxes separately from player body capsules.
static func evaluate_handball(_player: Node, _ball_pos: Vector2, _ball_height: float) -> Dictionary:
	return {
		"supported": false,
		"is_foul": false,
		"reason": "no_hand_collider_data"
	}


static func _safe_vec(v: Variant, fallback: Vector2) -> Vector2:
	if v is Vector2:
		var vec: Vector2 = v as Vector2
		if not is_nan(vec.x) and not is_nan(vec.y) and not is_inf(vec.x) and not is_inf(vec.y):
			return vec
	return fallback
