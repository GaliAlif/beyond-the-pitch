class_name PlayerSelectionSystem
extends RefCounted

## Phase 8 Player Selection & Eligibility System.
## Caches eligible teammates (excluding dismissed, substitutes, null/freed nodes),
## enforces goalkeeper eligibility rules, and provides deterministic scoring for
## initial selection, nearest-to-ball, directional switching, pass reception,
## defensive ball-contesting, and set-piece taker cycling.
## Pure, deterministic, autoload-free.

var _cached_eligible: Array = []
var _cached_outfield: Array = []
var _cached_team_id: int = -1
var _cached_source_count: int = -1
var _cache_dirty: bool = true
var cache_rebuilds: int = 0


func reset() -> void:
	_cached_eligible.clear()
	_cached_outfield.clear()
	_cached_team_id = -1
	_cached_source_count = -1
	_cache_dirty = true
	cache_rebuilds = 0


func invalidate_cache() -> void:
	_cache_dirty = true


static func is_player_eligible(player: Node, team_id: int, include_gk: bool = true) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if player.get("is_dismissed") == true:
		return false
	if player.get("is_substitute") == true:
		return false
	var p_team: Variant = player.get("team_id")
	if p_team != null and int(p_team) != team_id:
		return false
	if not include_gk and player.get("is_goalkeeper") == true:
		return false
	return true


func get_eligible_players(team_players: Array, team_id: int, force_refresh: bool = false) -> Array:
	var need_rebuild: bool = force_refresh or _cache_dirty or _cached_team_id != team_id or _cached_source_count != team_players.size()
	if not need_rebuild:
		# Lightweight O(N<=11) guard against external dismissal/freeing without invalidating
		for item in _cached_eligible:
			if not is_instance_valid(item) or not (item is Node):
				need_rebuild = true
				break
			var p: Node = item as Node
			if not is_player_eligible(p, team_id, true):
				need_rebuild = true
				break
	if need_rebuild:
		_rebuild_cache(team_players, team_id)
	return _cached_eligible


func get_eligible_outfield_players(team_players: Array, team_id: int, force_refresh: bool = false) -> Array:
	get_eligible_players(team_players, team_id, force_refresh)
	return _cached_outfield


func _rebuild_cache(team_players: Array, team_id: int) -> void:
	_cached_eligible.clear()
	_cached_outfield.clear()
	for item in team_players:
		if not is_instance_valid(item) or not (item is Node):
			continue
		var p: Node = item as Node
		if not is_player_eligible(p, team_id, true):
			continue
		_cached_eligible.append(p)
		if p.get("is_goalkeeper") != true:
			_cached_outfield.append(p)
	_cached_team_id = team_id
	_cached_source_count = team_players.size()
	_cache_dirty = false
	cache_rebuilds += 1


static func is_gk_selectable(
	gk: Node,
	team_id: int,
	ball_pos: Vector2,
	ball_owner: Node,
	has_eligible_outfielders: bool,
	is_manual: bool,
	cfg: PlayerControlConfig
) -> bool:
	if not is_player_eligible(gk, team_id, true):
		return false
	if gk.get("is_goalkeeper") != true:
		return true
	# If all outfield teammates are dismissed, GK is the last eligible teammate
	if not has_eligible_outfielders:
		return true
	# Explicit manual switch can control GK when GK holds the ball or ball is near own penalty area
	if is_manual:
		if ball_owner != null and is_instance_valid(ball_owner) and ball_owner == gk:
			return true
		if cfg.allow_manual_switch_to_gk:
			var atk_dir: int = int(gk.get("attack_direction")) if gk.get("attack_direction") != null else (1 if team_id == 0 else -1)
			var own_goal: Vector2 = PitchGeometry.get_own_goal_center(atk_dir)
			var gk_pos: Vector2 = (gk as Node2D).global_position if gk is Node2D else own_goal
			return ball_pos.distance_to(own_goal) <= cfg.gk_manual_box_radius or ball_pos.distance_to(gk_pos) <= 135.0
		return false
	# Automatic switching respects allow_auto_switch_to_gk so GoalkeeperAI handles saves & distribution cleanly
	return cfg.allow_auto_switch_to_gk and ball_owner != null and is_instance_valid(ball_owner) and ball_owner == gk


func select_initial_player(team_players: Array, team_id: int, career_pro: Node) -> Node:
	if is_player_eligible(career_pro, team_id, true):
		return career_pro
	var outfield: Array = get_eligible_outfield_players(team_players, team_id)
	if not outfield.is_empty():
		var best: Node = null
		var best_rank: float = -9999.0
		for item in outfield:
			var p: Node = item as Node
			var pos_code: String = str(p.get("position_code")) if p.get("position_code") != null else ""
			var rank: float = 1.0
			if pos_code in ["ST", "CF", "LW", "RW"]:
				rank = 4.0
			elif pos_code in ["CAM", "CM", "LM", "RM"]:
				rank = 3.0
			elif pos_code in ["CDM", "LB", "RB"]:
				rank = 2.0
			if rank > best_rank:
				best_rank = rank
				best = p
		if best != null:
			return best
	var all_elig: Array = get_eligible_players(team_players, team_id)
	return all_elig[0] as Node if not all_elig.is_empty() else null


func select_nearest_to_ball(
	team_players: Array,
	team_id: int,
	current: Node,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	is_manual: bool,
	cfg: PlayerControlConfig,
	exclude_current: bool = true
) -> Node:
	var eligible: Array = get_eligible_players(team_players, team_id)
	if eligible.is_empty():
		return null
	var has_outfield: bool = not _cached_outfield.is_empty()
	var predicted_ball: Vector2 = PitchGeometry.clamp_to_pitch(ball_pos + ball_vel * cfg.defensive_ball_lead_time, 14.0)

	var best: Node = null
	var best_dist: float = INF
	for item in eligible:
		var p: Node = item as Node
		if exclude_current and p == current:
			continue
		if p.get("is_goalkeeper") == true:
			if not is_gk_selectable(p, team_id, ball_pos, ball_owner, has_outfield, is_manual, cfg):
				continue
		if not (p is Node2D):
			continue
		var d: float = (p as Node2D).global_position.distance_to(predicted_ball)
		if d < best_dist:
			best_dist = d
			best = p

	if best == null and exclude_current and is_player_eligible(current, team_id, true):
		return current
	return best


func select_directional(
	team_players: Array,
	team_id: int,
	current: Node,
	input_dir: Vector2,
	ball_pos: Vector2,
	ball_owner: Node,
	cfg: PlayerControlConfig
) -> Node:
	if input_dir.length_squared() < 0.04:
		return select_nearest_to_ball(team_players, team_id, current, ball_pos, Vector2.ZERO, ball_owner, true, cfg, true)

	var eligible: Array = get_eligible_players(team_players, team_id)
	if eligible.is_empty():
		return null

	var has_outfield: bool = not _cached_outfield.is_empty()
	var dir_n: Vector2 = input_dir.normalized()
	var origin: Vector2 = (current as Node2D).global_position if (current != null and is_instance_valid(current) and current is Node2D) else ball_pos

	var best: Node = null
	var best_score: float = -99999.0
	for item in eligible:
		var p: Node = item as Node
		if p == current:
			continue
		if p.get("is_goalkeeper") == true:
			if not is_gk_selectable(p, team_id, ball_pos, ball_owner, has_outfield, true, cfg):
				continue
		if not (p is Node2D):
			continue
		var p_pos: Vector2 = (p as Node2D).global_position
		var offset: Vector2 = p_pos - origin
		var dist: float = offset.length()
		if dist < 4.0 or dist > cfg.directional_max_distance:
			continue
		var align: float = dir_n.dot(offset / dist)
		if align < cfg.directional_cone_min_dot:
			continue
		var dist_norm: float = dist / maxf(1.0, cfg.directional_max_distance)
		var ball_dist_norm: float = clampf(p_pos.distance_to(ball_pos) / 700.0, 0.0, 1.0)
		var score: float = align * cfg.directional_angle_weight - dist_norm * cfg.directional_distance_weight - ball_dist_norm * cfg.directional_ball_bias_weight
		if score > best_score:
			best_score = score
			best = p

	if best != null:
		return best
	# Fallback to nearest eligible player if nobody lies inside the requested directional cone
	return select_nearest_to_ball(team_players, team_id, current, ball_pos, Vector2.ZERO, ball_owner, true, cfg, true)


func select_pass_receiver(
	team_players: Array,
	team_id: int,
	passer: Node,
	pass_dir: Vector2,
	ball_pos: Vector2,
	ball_vel: Vector2,
	cfg: PlayerControlConfig
) -> Node:
	var eligible: Array = get_eligible_players(team_players, team_id)
	if eligible.is_empty():
		return null
	var has_outfield: bool = not _cached_outfield.is_empty()
	var dir_n: Vector2 = pass_dir.normalized() if pass_dir.length_squared() > 0.01 else (ball_vel.normalized() if ball_vel.length_squared() > 1.0 else Vector2(1.0 if team_id == 0 else -1.0, 0.0))

	var best: Node = null
	var best_score: float = -99999.0
	for item in eligible:
		var p: Node = item as Node
		if p == passer:
			continue
		if not (p is Node2D):
			continue
		var is_gk: bool = p.get("is_goalkeeper") == true
		var p_pos: Vector2 = (p as Node2D).global_position
		var to_p: Vector2 = p_pos - ball_pos
		var dist: float = to_p.length()
		if dist < 18.0 or dist > cfg.pass_receiver_max_distance:
			continue
		var align: float = dir_n.dot(to_p / dist)
		if align < cfg.pass_receiver_min_dot:
			continue
		# Only allow switching to GK on an explicit back-pass straight to them
		if is_gk and has_outfield and align < 0.82:
			continue
		var perp: float = absf(to_p.cross(dir_n))
		var score: float = align * 3.0 - (perp / 160.0) - (dist / cfg.pass_receiver_max_distance) * 0.65
		if score > best_score:
			best_score = score
			best = p
	return best


func evaluate_defensive_candidates(
	team_players: Array,
	team_id: int,
	current: Node,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	own_goal_pos: Vector2,
	cfg: PlayerControlConfig
) -> Dictionary:
	var eligible: Array = get_eligible_players(team_players, team_id)
	var has_outfield: bool = not _cached_outfield.is_empty()
	var predicted_ball: Vector2 = PitchGeometry.clamp_to_pitch(ball_pos + ball_vel * cfg.defensive_ball_lead_time, 14.0)
	var goal_to_ball: Vector2 = predicted_ball - own_goal_pos
	var goal_to_ball_dist: float = maxf(1.0, goal_to_ball.length())

	var best: Node = null
	var best_score: float = -99999.0
	var best_dist: float = INF
	var current_score: float = -99999.0
	var current_dist: float = INF

	for item in eligible:
		var p: Node = item as Node
		if not (p is Node2D):
			continue
		if p.get("is_goalkeeper") == true:
			if not is_gk_selectable(p, team_id, ball_pos, ball_owner, has_outfield, false, cfg):
				continue
		var p_pos: Vector2 = (p as Node2D).global_position
		var d_ball: float = p_pos.distance_to(predicted_ball)
		var d_goal: float = p_pos.distance_to(own_goal_pos)
		var goal_side: float = cfg.goal_side_bonus if d_goal <= goal_to_ball_dist + 28.0 else 0.0
		# Normalized score where closer + goal-side wins cleanly
		var score: float = 1.0 - clampf(d_ball / 560.0, 0.0, 1.5) + goal_side

		if p == current:
			current_score = score
			current_dist = d_ball
		if score > best_score:
			best_score = score
			best_dist = d_ball
			best = p

	return {
		"best_player": best,
		"best_score": best_score,
		"best_dist": best_dist,
		"current_score": current_score,
		"current_dist": current_dist
	}


func select_next_set_piece_taker(
	team_players: Array,
	team_id: int,
	current_taker: Node,
	restart_type: String
) -> Node:
	var pool: Array = []
	if restart_type == "goal_kick":
		pool = get_eligible_players(team_players, team_id).duplicate()
	else:
		pool = get_eligible_outfield_players(team_players, team_id).duplicate()
		if pool.is_empty():
			pool = get_eligible_players(team_players, team_id).duplicate()
	if pool.is_empty():
		return null

	# Sort deterministically by set-piece suitability (shooting for pens/DFK, passing for corners/IFK)
	var prefer_shooting: bool = restart_type in ["penalty", "direct_free_kick"]
	pool.sort_custom(func(a: Node, b: Node) -> bool:
		var a_score: int = int(a.get("shooting_attr")) * 2 + int(a.get("composure_attr")) if prefer_shooting else int(a.get("passing_attr")) * 2 + int(a.get("vision_attr"))
		var b_score: int = int(b.get("shooting_attr")) * 2 + int(b.get("composure_attr")) if prefer_shooting else int(b.get("passing_attr")) * 2 + int(b.get("vision_attr"))
		if a_score != b_score:
			return a_score > b_score
		return a.get_instance_id() < b.get_instance_id()
	)

	var idx: int = pool.find(current_taker)
	if idx < 0:
		return pool[0] as Node
	return pool[(idx + 1) % pool.size()] as Node
