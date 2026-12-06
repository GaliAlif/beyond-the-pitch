class_name BallContestSystem
extends RefCounted

## Phase 4 Loose-Ball Contest System: Estimates player arrival times, evaluates
## reach, body orientation, balance, and reactions across competing players,
## resolving either a single physical winner or a 50/50 ricochet knock without
## teleportation or duplicate ownership.


static func estimate_arrival_time(
	player_pos: Vector2,
	player_vel: Vector2,
	facing_dir: Vector2,
	ball_pos: Vector2,
	ball_vel: Vector2,
	pace_attr: int,
	agility_attr: int
) -> float:
	# Predict short ball drift (~0.15s) to estimate realistic intercept point
	var target_pos: Vector2 = ball_pos + ball_vel * 0.15
	var to_ball: Vector2 = target_pos - player_pos
	var dist: float = to_ball.length()
	if dist <= 1.0:
		return 0.0

	var dir: Vector2 = to_ball / dist
	var safe_face: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.0001 else dir
	var turn_angle: float = absf(safe_face.angle_to(dir))
	var agi: float = clampf(float(agility_attr), 1.0, 100.0)
	var turn_delay: float = (turn_angle / lerpf(6.5, 12.5, agi / 100.0))

	var top_speed: float = 132.0 + clampf(float(pace_attr), 1.0, 100.0) * 1.15
	var closing_speed: float = maxf(top_speed * 0.65, player_vel.dot(dir) * 0.5 + top_speed * 0.5)
	return (dist / maxf(40.0, closing_speed)) + turn_delay


const NO_CONTEST_OUT: Dictionary = {
	"outcome": "none",
	"winner": null,
	"runner_up": null,
	"contestants": 0
}


static func resolve_loose_ball_contest(
	all_players: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_height: float,
	last_touch_player: Node,
	pending_pass_sender: Node,
	last_kick_was_shot: bool,
	contest_lock_timer: float,
	config: FootballActionConfig,
	ball_config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var best_player: Node = null
	var second_player: Node = null
	var best_score: float = -INF
	var second_score: float = -INF
	var best_arrival: float = INF
	var contestant_count: int = 0

	var has_sender: bool = (pending_pass_sender != null and is_instance_valid(pending_pass_sender))
	var sender_tid: int = int(pending_pass_sender.get("team_id")) if has_sender else -1
	var outfield_reach: float = maxf(ball_config.trap_radius, config.loose_contest_reach)

	for item in all_players:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		if p.get("is_substitute") == true or p.get("is_dismissed") == true:
			continue
		var stun_raw: Variant = p.get("stun_timer")
		var blk_raw: Variant = p.get("pickup_block_timer")
		if (stun_raw != null and float(stun_raw) > 0.0) or (blk_raw != null and float(blk_raw) > 0.0):
			continue
		if contest_lock_timer > 0.0 and last_touch_player == p:
			continue

		var is_gk: bool = (p.get("is_goalkeeper") == true)
		var max_h: float = ball_config.gk_reach_height if is_gk else ball_config.trap_max_height
		if ball_height > max_h:
			continue

		var reach: float = ball_config.gk_trap_radius if is_gk else outfield_reach
		if has_sender and pending_pass_sender != p and sender_tid == int(p.get("team_id")):
			reach += 6.0

		var dist_sq: float = p.global_position.distance_squared_to(ball_pos)
		if dist_sq > reach * reach:
			continue

		var dist: float = sqrt(dist_sq)
		contestant_count += 1
		var attrs: Dictionary = BallInteractionSystem.extract_player_attrs(p)
		var p_vel_raw: Variant = p.get("velocity")
		var p_vel: Vector2 = p_vel_raw as Vector2 if p_vel_raw is Vector2 else Vector2.ZERO
		var p_face_raw: Variant = p.get("facing_dir")
		var p_face: Vector2 = p_face_raw as Vector2 if p_face_raw is Vector2 else Vector2.RIGHT
		var pace: int = int(attrs.get("pace", 58))
		var agility: int = int(attrs.get("agility", 58))
		var strength: float = float(attrs.get("strength", 55))
		var first_touch: float = float(attrs.get("first_touch", 55))
		var decisions: float = float(attrs.get("decisions", 55))
		var stamina_raw: Variant = p.get("match_stamina")
		var sta: float = float(stamina_raw) if stamina_raw != null else 100.0

		var arrival: float = estimate_arrival_time(p.global_position, p_vel, p_face, ball_pos, ball_vel, pace, agility)
		var to_ball_dir: Vector2 = (ball_pos - p.global_position).normalized() if dist > 0.5 else p_face.normalized()
		var face_align: float = clampf((p_face.normalized().dot(to_ball_dir) + 1.0) * 0.5, 0.0, 1.0)

		var balance_reactions: float = (float(agility) * 0.30 + strength * 0.25 + decisions * 0.25 + first_touch * 0.20) / 100.0
		var score: float = (
			clampf(1.0 - (dist / reach), 0.0, 1.0) * 0.42
			+ clampf(1.0 - arrival * 1.6, 0.0, 1.0) * 0.22
			+ balance_reactions * 0.22
			+ face_align * 0.10
			+ clampf(sta / 100.0, 0.0, 1.0) * 0.04
		)
		if is_gk and last_kick_was_shot:
			score += 0.35

		if score > best_score:
			second_score = best_score
			second_player = best_player
			best_score = score
			best_player = p
			best_arrival = arrival
		elif score > second_score:
			second_score = score
			second_player = p

	if best_player == null:
		return NO_CONTEST_OUT

	# Check for dead-even 50/50 clash between two opposing outfielders -> physical knock/ricochet
	if (
		second_player != null
		and int(best_player.get("team_id")) != int(second_player.get("team_id"))
		and best_player.get("is_goalkeeper") != true
		and second_player.get("is_goalkeeper") != true
		and (best_score - second_score) <= config.loose_contest_close_tie_margin
		and _randf(rng) < 0.45
	):
		var p1: Vector2 = (best_player as Node2D).global_position
		var p2: Vector2 = (second_player as Node2D).global_position
		var clash_axis: Vector2 = (p2 - p1).normalized() if p1.distance_squared_to(p2) > 1.0 else Vector2.RIGHT
		var perp: Vector2 = Vector2(-clash_axis.y, clash_axis.x) * (1.0 if _randf(rng) >= 0.5 else -1.0)
		return {
			"outcome": "contested_ricochet",
			"winner": null,
			"contestant_a": best_player,
			"runner_up": second_player,
			"contestants": contestant_count,
			"ricochet_velocity": perp * config.loose_contest_knock_speed,
			"ricochet_vz": 65.0,
			"recovery_stun": 0.18
		}

	return {
		"outcome": "winner",
		"winner": best_player,
		"runner_up": second_player,
		"winner_score": best_score,
		"runner_up_score": second_score,
		"arrival_time": best_arrival,
		"contestants": contestant_count,
		"loser_recovery": 0.16 if second_player != null and int(second_player.get("team_id")) != int(best_player.get("team_id")) else 0.0
	}


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()
