class_name TeamTacticalAI
extends RefCounted

## Layer A — Team Tactical AI (5 Hz).
## Evaluates team tactical state, dynamic formation shape (4-3-3 / 4-4-2 / 4-2-3-1),
## defensive line, width, depth, compactness, coordinated pressing (strictly max 1-2
## primary pressers), passing-lane coverage, marking assignments, and attack/defense transitions.
## Pure, deterministic, autoload-free, using cached reusable TeamTacticalContext.

enum TacticalState {
	ATTACKING,
	BUILD_UP,
	FINAL_THIRD,
	DEFENSIVE_TRANSITION,
	DEFENDING,
	HIGH_PRESS,
	MID_BLOCK,
	LOW_BLOCK,
	COUNTER_ATTACK
}


class TeamTacticalContext extends RefCounted:
	var team_id: int = 0
	var attack_direction: int = 1
	var formation_id: String = "4-3-3"
	var state: int = TacticalState.MID_BLOCK
	var prev_state: int = TacticalState.MID_BLOCK
	var has_possession: bool = false
	var prev_had_possession: bool = false
	var opponent_has_possession: bool = false
	var transition_timer: float = 0.0
	var counter_timer: float = 0.0
	var state_elapsed: float = 0.0

	var ball_world_pos: Vector2 = PitchGeometry.CENTER_SPOT
	var ball_norm_pos: Vector2 = Vector2(0.5, 0.5)
	var defensive_line_norm_x: float = 0.25
	var defensive_line_world_x: float = 690.0
	var team_width_scale: float = 1.0
	var team_depth_scale: float = 1.0
	var horizontal_compactness: float = 0.85
	var vertical_compactness: float = 0.85
	var pressing_intensity: float = 0.5
	var avg_team_stamina: float = 100.0
	var press_trigger_active: bool = false
	var active_player_count: int = 11
	var set_piece_active: bool = false
	var set_piece_type: String = ""
	var set_piece_awarded_team: int = -1

	# Reusable collections (cleared in place to avoid per-tick reallocations)
	var primary_presser_ids: Array[int] = []
	var lane_cover_ids: Array[int] = []
	var marking_assignments: Dictionary = {}   # defender_pid -> opponent Node
	var slot_world_targets: Dictionary = {}    # formation_slot -> Vector2
	var last_update_usec: int = 0


var context: TeamTacticalContext = TeamTacticalContext.new()
var _formation: FormationData = null
var _presser_candidates: Array[Dictionary] = []
var _assigned_defs: Dictionary = {}


static func get_state_name(state_id: int) -> String:
	match state_id:
		TacticalState.ATTACKING:
			return "ATTACKING"
		TacticalState.BUILD_UP:
			return "BUILD_UP"
		TacticalState.FINAL_THIRD:
			return "FINAL_THIRD"
		TacticalState.DEFENSIVE_TRANSITION:
			return "DEFENSIVE_TRANSITION"
		TacticalState.DEFENDING:
			return "DEFENDING"
		TacticalState.HIGH_PRESS:
			return "HIGH_PRESS"
		TacticalState.MID_BLOCK:
			return "MID_BLOCK"
		TacticalState.LOW_BLOCK:
			return "LOW_BLOCK"
		TacticalState.COUNTER_ATTACK:
			return "COUNTER_ATTACK"
		_:
			return "UNKNOWN"


func configure(p_team_id: int, p_attack_dir: int, p_formation_id: String) -> void:
	context.team_id = p_team_id
	context.attack_direction = 1 if p_attack_dir >= 0 else -1
	context.formation_id = p_formation_id
	_formation = FormationData.get_formation(p_formation_id)
	reset()


func reset() -> void:
	context.state = TacticalState.MID_BLOCK
	context.prev_state = TacticalState.MID_BLOCK
	context.has_possession = false
	context.prev_had_possession = false
	context.opponent_has_possession = false
	context.transition_timer = 0.0
	context.counter_timer = 0.0
	context.state_elapsed = 0.0
	context.primary_presser_ids.clear()
	context.lane_cover_ids.clear()
	context.marking_assignments.clear()
	context.slot_world_targets.clear()
	context.last_update_usec = 0


func update(
	teammates: Array,
	opponents: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	dt: float,
	config: TacticalAIConfig,
	pending_pass_sender: Node = null
) -> TeamTacticalContext:
	var t0: int = Time.get_ticks_usec()
	var cfg: TacticalAIConfig = config if config != null else TacticalAIConfig.new()
	var safe_dt: float = clampf(dt, 0.0, 0.5) if (not is_nan(dt) and not is_inf(dt)) else 0.0

	if _formation == null or _formation.id != context.formation_id:
		_formation = FormationData.get_formation(context.formation_id)

	var safe_ball: Vector2 = _sanitize_vec(ball_pos, PitchGeometry.CENTER_SPOT)
	context.ball_world_pos = PitchGeometry.clamp_to_pitch(safe_ball, 8.0)
	context.ball_norm_pos = _to_team_norm(context.ball_world_pos, context.attack_direction)

	# 1. Possession & transition detection (friendly pass in flight preserves team possession!)
	var owner_team: int = -1
	if ball_owner != null and is_instance_valid(ball_owner):
		var tid_raw: Variant = ball_owner.get("team_id")
		if tid_raw != null:
			owner_team = int(tid_raw)
	elif pending_pass_sender != null and is_instance_valid(pending_pass_sender):
		var pass_tid_raw: Variant = pending_pass_sender.get("team_id")
		if pass_tid_raw != null:
			owner_team = int(pass_tid_raw)

	var team_owns: bool = (owner_team == context.team_id)
	var opp_owns: bool = (owner_team >= 0 and owner_team != context.team_id)

	var won_possession: bool = team_owns and not context.prev_had_possession
	var lost_possession: bool = (not team_owns) and context.prev_had_possession

	if won_possession:
		context.transition_timer = 0.0
		# Trigger counter-attack when winning ball in own/mid third while opponent has players pushed up
		if context.ball_norm_pos.x < 0.62 and _count_opponents_behind_ball(opponents, context.ball_norm_pos.x) <= 5:
			context.counter_timer = cfg.counter_attack_window_seconds
		else:
			context.counter_timer = 0.0
	elif lost_possession:
		context.counter_timer = 0.0
		context.transition_timer = cfg.transition_window_seconds
	else:
		if context.transition_timer > 0.0:
			context.transition_timer = maxf(0.0, context.transition_timer - safe_dt)
		if context.counter_timer > 0.0:
			context.counter_timer = maxf(0.0, context.counter_timer - safe_dt)

	context.has_possession = team_owns
	context.opponent_has_possession = opp_owns
	context.avg_team_stamina = _compute_avg_outfield_stamina(teammates)
	var active_cnt: int = 0
	for item in teammates:
		var tp: Node = item as Node
		if tp != null and is_instance_valid(tp) and tp.get("is_substitute") != true and tp.get("is_dismissed") != true:
			active_cnt += 1
	context.active_player_count = active_cnt

	# 2. Context-driven tactical state machine (9 states)
	var next_state: int = _evaluate_tactical_state(team_owns, opp_owns, ball_owner, opponents, cfg)
	if next_state != context.state:
		context.prev_state = context.state
		context.state = next_state
		context.state_elapsed = 0.0
	else:
		context.state_elapsed += safe_dt

	context.prev_had_possession = team_owns

	# 3. Shape parameters (defensive line, width, depth, compactness, pressing intensity)
	_compute_shape_parameters(opponents, cfg)

	# 4. Dynamic formation slot anchors (preserving 4-3-3, 4-4-2, 4-2-3-1 structure)
	_compute_formation_slot_targets()

	# 5. Pressing coordination (strict max 1-2 primary pressers) + lane cover + marking
	_compute_pressing_and_marking(teammates, opponents, ball_owner, ball_vel, cfg)

	context.last_update_usec = Time.get_ticks_usec() - t0
	return context


func _evaluate_tactical_state(
	team_owns: bool,
	opp_owns: bool,
	ball_owner: Node,
	opponents: Array,
	cfg: TacticalAIConfig
) -> int:
	var bx: float = context.ball_norm_pos.x

	if team_owns:
		if context.counter_timer > 0.0 and bx < 0.78:
			return TacticalState.COUNTER_ATTACK
		if bx >= cfg.final_third_min_x:
			return TacticalState.FINAL_THIRD
		if bx <= cfg.build_up_max_x:
			return TacticalState.BUILD_UP
		return TacticalState.ATTACKING

	if context.transition_timer > 0.0:
		return TacticalState.DEFENSIVE_TRANSITION

	if opp_owns:
		var trigger: bool = _check_press_trigger(ball_owner, opponents)
		context.press_trigger_active = trigger
		if bx <= cfg.low_block_max_x:
			return TacticalState.LOW_BLOCK
		if (bx >= cfg.high_press_min_x or trigger) and context.avg_team_stamina >= cfg.min_stamina_for_high_press:
			return TacticalState.HIGH_PRESS
		return TacticalState.MID_BLOCK

	# Loose / contested ball
	context.press_trigger_active = false
	if bx <= cfg.low_block_max_x:
		return TacticalState.LOW_BLOCK
	return TacticalState.DEFENDING


func _compute_shape_parameters(opponents: Array, cfg: TacticalAIConfig) -> void:
	var bx: float = context.ball_norm_pos.x
	var sta_factor: float = clampf(context.avg_team_stamina / 100.0, 0.25, 1.0)
	var line_x: float = cfg.mid_block_line_x
	var width_s: float = 1.0
	var depth_s: float = 1.0
	var h_comp: float = 0.85
	var v_comp: float = 0.85
	var press_int: float = 0.50

	match context.state:
		TacticalState.BUILD_UP:
			line_x = clampf(cfg.build_up_line_x + bx * 0.16, 0.14, 0.30)
			width_s = 1.12
			depth_s = 1.06
			h_comp = 0.72
			v_comp = 0.78
			press_int = 0.20
		TacticalState.ATTACKING:
			line_x = clampf(cfg.attacking_line_x + (bx - 0.5) * 0.28, 0.26, 0.48)
			width_s = 1.14
			depth_s = 1.10
			h_comp = 0.74
			v_comp = 0.76
			press_int = 0.25
		TacticalState.FINAL_THIRD:
			line_x = clampf(cfg.final_third_line_x + (bx - 0.7) * 0.18, 0.40, 0.56)
			width_s = 1.10
			depth_s = 0.96
			h_comp = 0.82
			v_comp = 0.88
			press_int = 0.30
		TacticalState.COUNTER_ATTACK:
			line_x = clampf(cfg.counter_attack_line_x + bx * 0.22, 0.22, 0.44)
			width_s = 1.16
			depth_s = 1.24
			h_comp = 0.68
			v_comp = 0.64
			press_int = 0.25
		TacticalState.DEFENSIVE_TRANSITION:
			line_x = clampf(bx - 0.22, 0.16, 0.42)
			width_s = 0.84
			depth_s = 0.88
			h_comp = 0.92
			v_comp = 0.90
			press_int = clampf(0.88 * sta_factor, 0.35, 0.92)
		TacticalState.HIGH_PRESS:
			line_x = clampf(cfg.high_press_line_x + (bx - 0.65) * 0.18, 0.34, 0.52)
			width_s = 0.88
			depth_s = 0.92
			h_comp = 0.90
			v_comp = 0.92
			press_int = clampf(0.95 * sta_factor, 0.40, 1.0)
		TacticalState.MID_BLOCK:
			line_x = clampf(cfg.mid_block_line_x + (bx - 0.45) * 0.26, 0.20, 0.38)
			width_s = 0.82
			depth_s = 0.82
			h_comp = 0.94
			v_comp = 0.94
			press_int = clampf(0.62 * sta_factor, 0.28, 0.72)
		TacticalState.LOW_BLOCK:
			line_x = clampf(cfg.low_block_line_x + bx * 0.14, 0.12, 0.24)
			width_s = 0.74
			depth_s = 0.70
			h_comp = 0.98
			v_comp = 0.98
			press_int = clampf(0.40 * sta_factor, 0.20, 0.52)
		_: # DEFENDING
			line_x = clampf(cfg.mid_block_line_x + (bx - 0.45) * 0.22, 0.18, 0.36)
			width_s = 0.84
			depth_s = 0.84
			h_comp = 0.90
			v_comp = 0.90
			press_int = clampf(0.58 * sta_factor, 0.25, 0.68)

	# Keep defensive line aware of deepest threatening opponent attacker (avoid dropping behind goal line or pushing past striker recklessly)
	var deepest_opp_x: float = _find_deepest_opponent_norm_x(opponents)
	if not context.has_possession and deepest_opp_x < line_x + 0.04:
		line_x = clampf(lerpf(line_x, maxf(0.12, deepest_opp_x - 0.03), 0.45), 0.12, 0.54)

	# Adapt shape automatically when short-handed after a red-card dismissal (< 11 active players)
	if context.active_player_count > 0 and context.active_player_count < 11:
		var missing: int = clampi(11 - context.active_player_count, 1, 4)
		h_comp = clampf(h_comp + float(missing) * 0.04, 0.55, 1.0)
		width_s = clampf(width_s - float(missing) * 0.04, 0.66, 1.16)
		if not context.has_possession:
			line_x = clampf(line_x - float(missing) * 0.03, 0.12, 0.52)
			press_int = clampf(press_int - float(missing) * 0.12, 0.18, 0.85)

	context.defensive_line_norm_x = line_x
	context.defensive_line_world_x = PitchGeometry.normalized_to_world(Vector2(line_x, 0.5), context.attack_direction).x
	context.team_width_scale = width_s
	context.team_depth_scale = depth_s
	context.horizontal_compactness = h_comp
	context.vertical_compactness = v_comp
	context.pressing_intensity = press_int


func _compute_formation_slot_targets() -> void:
	context.slot_world_targets.clear()
	if _formation == null:
		return

	# Reference formation backline X (~0.15 in formations.json)
	var base_def_x: float = 0.15
	var bx: float = context.ball_norm_pos.x
	var by: float = context.ball_norm_pos.y
	# Ball-side horizontal shift keeps the block compact toward the ball flank
	var flank_shift_y: float = (by - 0.5) * lerpf(0.24, 0.42, context.horizontal_compactness - 0.65)

	for i in range(_formation.slots.size()):
		var slot: Dictionary = _formation.slots[i]
		var base_norm: Vector2 = slot["normalized_pos"] as Vector2
		if bool(slot.get("is_goalkeeper", false)):
			context.slot_world_targets[i] = PitchGeometry.normalized_to_world(base_norm, context.attack_direction)
			continue

		var line_tag: String = str(slot.get("line", "MID"))
		var rel_x: float = maxf(0.0, base_norm.x - base_def_x)
		# Depth & vertical compactness shape the spacing between DEF, MID, and FWD lines
		var line_spacing_scale: float = context.team_depth_scale * lerpf(1.12, 0.78, clampf((context.vertical_compactness - 0.64) / 0.36, 0.0, 1.0))
		var dyn_x: float = context.defensive_line_norm_x + rel_x * line_spacing_scale

		# Forward/midfield extra push during attacking phases & counter-attacks
		if context.has_possession:
			if line_tag == "FWD":
				dyn_x = maxf(dyn_x, clampf(bx + 0.14, 0.48, 0.90))
				if context.state == TacticalState.COUNTER_ATTACK:
					dyn_x = clampf(dyn_x + 0.08, 0.55, 0.91)
			elif line_tag == "MID":
				dyn_x = lerpf(dyn_x, clampf(bx + 0.02, 0.28, 0.78), 0.35)
		else:
			if line_tag == "FWD" and context.state == TacticalState.LOW_BLOCK:
				dyn_x = minf(dyn_x, 0.44)
			elif line_tag == "FWD" and context.state == TacticalState.HIGH_PRESS:
				dyn_x = clampf(maxf(dyn_x, bx - 0.05), 0.52, 0.88)

		dyn_x = clampf(dyn_x, 0.08, 0.93)

		# Width & horizontal compactness around ball-shifted spine
		var rel_y: float = (base_norm.y - 0.5) * context.team_width_scale
		var dyn_y: float = clampf(0.5 + rel_y + flank_shift_y, 0.07, 0.93)

		var world_pt: Vector2 = PitchGeometry.normalized_to_world(Vector2(dyn_x, dyn_y), context.attack_direction)
		context.slot_world_targets[i] = PitchGeometry.clamp_to_pitch(world_pt, 28.0)


func _compute_pressing_and_marking(
	teammates: Array,
	opponents: Array,
	ball_owner: Node,
	_ball_vel: Vector2,
	cfg: TacticalAIConfig
) -> void:
	context.primary_presser_ids.clear()
	context.lane_cover_ids.clear()
	context.marking_assignments.clear()

	if context.has_possession:
		return

	# Determine target number of primary pressers (STRICTLY 1 to max_primary_pressers <= 2)
	var desired_pressers: int = 1
	if (
		(context.state == TacticalState.HIGH_PRESS or context.state == TacticalState.DEFENSIVE_TRANSITION)
		and context.pressing_intensity >= 0.55
		and context.opponent_has_possession
	):
		desired_pressers = mini(2, cfg.max_primary_pressers)
	elif context.state == TacticalState.MID_BLOCK and context.press_trigger_active and context.avg_team_stamina >= cfg.min_stamina_for_high_press:
		desired_pressers = mini(2, cfg.max_primary_pressers)
	desired_pressers = clampi(desired_pressers, 1, mini(2, cfg.max_primary_pressers))

	# Score eligible outfielders for primary pressing (exclude GK, user, stunned, or beaten behind ball!)
	_presser_candidates.clear()
	for item in teammates:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		if p.get("is_goalkeeper") == true or p.get("is_substitute") == true:
			continue
		var sta: float = _safe_float(p.get("match_stamina"), 100.0)
		if desired_pressers > 1 and sta < cfg.min_player_stamina_to_press:
			continue

		var p_norm: Vector2 = _to_team_norm(p.global_position, context.attack_direction)
		var ball_x: float = context.ball_norm_pos.x
		# Failed-press check: if defender is already beaten well ahead of ball, force recovery instead of chasing from behind
		var ahead_of_ball_units: float = (p_norm.x - ball_x) * PitchGeometry.PITCH_WIDTH
		var is_beaten: bool = ahead_of_ball_units > cfg.failed_press_behind_margin
		var beaten_penalty: float = (1200.0 + ahead_of_ball_units) if is_beaten else 0.0

		var dist: float = p.global_position.distance_to(context.ball_world_pos)
		var dec: float = float(_extract_attr(p, "decisions", 55))
		var sta_bonus: float = (sta - 50.0) * 0.65
		var is_user: bool = (p.get("is_user_controlled") == true)
		var user_pen: float = 120.0 if is_user else 0.0
		var score: float = dist + beaten_penalty + user_pen - sta_bonus - dec * 0.45
		_presser_candidates.append({"node": p, "pid": p.get_instance_id(), "score": score, "dist": dist, "beaten": is_beaten, "is_user": is_user})

	_presser_candidates.sort_custom(_sort_presser_asc)

	for idx in range(mini(desired_pressers, _presser_candidates.size())):
		var cand: Dictionary = _presser_candidates[idx]
		# Second presser only joins if close enough and not already beaten behind the ball
		if idx == 1 and (float(cand["dist"]) > cfg.press_trigger_pressure_dist or bool(cand["beaten"])):
			break
		context.primary_presser_ids.append(int(cand["pid"]))

	# Select up to max_lane_cover_players secondary teammates to block passing lanes (skip beaten players)
	var max_cover: int = maxi(0, cfg.max_lane_cover_players)
	for cand in _presser_candidates:
		if context.lane_cover_ids.size() >= max_cover:
			break
		if bool(cand["beaten"]) or bool(cand["is_user"]):
			continue
		var pid: int = int(cand["pid"])
		if context.primary_presser_ids.has(pid):
			continue
		if float(cand["dist"]) < 420.0:
			context.lane_cover_ids.append(pid)

	# Assign marking duties via nearest-defender matching (squared distance, zero sqrt)
	_assigned_defs.clear()
	const MARK_MAX_DIST_SQ: float = 340.0 * 340.0
	for o_item in opponents:
		var opp: Node2D = o_item as Node2D
		if opp == null or not is_instance_valid(opp) or opp.get("is_goalkeeper") == true:
			continue
		if ball_owner != null and opp == ball_owner:
			continue

		var opp_pos: Vector2 = opp.global_position
		var best_def_pid: int = -1
		var best_dist_sq: float = MARK_MAX_DIST_SQ
		for item in teammates:
			var def_p: Node2D = item as Node2D
			if def_p == null or not is_instance_valid(def_p):
				continue
			if def_p.get("is_goalkeeper") == true or def_p.get("is_user_controlled") == true:
				continue
			var dpid: int = def_p.get_instance_id()
			if _assigned_defs.has(dpid) or context.primary_presser_ids.has(dpid) or context.lane_cover_ids.has(dpid):
				continue
			var s_raw: Variant = def_p.get("formation_slot")
			var slot_idx: int = int(s_raw) if s_raw != null else -1
			var anchor: Vector2 = context.slot_world_targets.get(slot_idx, def_p.global_position) as Vector2
			var d_sq: float = minf(anchor.distance_squared_to(opp_pos), def_p.global_position.distance_squared_to(opp_pos))
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_def_pid = dpid

		if best_def_pid != -1:
			_assigned_defs[best_def_pid] = true
			context.marking_assignments[best_def_pid] = opp


static func _sort_presser_asc(a: Dictionary, b: Dictionary) -> bool:
	return float(a["score"]) < float(b["score"])


func _check_press_trigger(ball_owner: Node, opponents: Array) -> bool:
	if ball_owner == null or not is_instance_valid(ball_owner):
		return false
	# Trigger press if carrier is pinned near touchline or facing their own goal!
	var by: float = context.ball_norm_pos.y
	if by < 0.16 or by > 0.84:
		return true
	var face_raw: Variant = ball_owner.get("facing_dir")
	if face_raw is Vector2:
		var facing: Vector2 = (face_raw as Vector2).normalized()
		var toward_opp_goal := Vector2(float(context.attack_direction), 0.0)
		if facing.dot(toward_opp_goal) > 0.45:
			return true
	return opponents.size() > 0 and context.ball_norm_pos.x > 0.66


func _count_opponents_behind_ball(opponents: Array, ball_norm_x: float) -> int:
	var count: int = 0
	for item in opponents:
		var opp: Node2D = item as Node2D
		if opp == null or not is_instance_valid(opp) or opp.get("is_goalkeeper") == true:
			continue
		var onorm: Vector2 = _to_team_norm(opp.global_position, context.attack_direction)
		if onorm.x > ball_norm_x + 0.02:
			count += 1
	return count


func _find_deepest_opponent_norm_x(opponents: Array) -> float:
	var min_x: float = 0.55
	for item in opponents:
		var opp: Node2D = item as Node2D
		if opp == null or not is_instance_valid(opp) or opp.get("is_goalkeeper") == true:
			continue
		var onorm: Vector2 = _to_team_norm(opp.global_position, context.attack_direction)
		if onorm.x < min_x:
			min_x = onorm.x
	return min_x


static func _to_team_norm(world_pos: Vector2, attack_dir: int) -> Vector2:
	var n: Vector2 = PitchGeometry.world_to_normalized(world_pos)
	if attack_dir < 0:
		return Vector2(1.0 - n.x, 1.0 - n.y)
	return n


func _compute_avg_outfield_stamina(teammates: Array) -> float:
	var total: float = 0.0
	var count: int = 0
	for item in teammates:
		var p: Node = item as Node
		if p == null or not is_instance_valid(p) or p.get("is_goalkeeper") == true:
			continue
		total += _safe_float(p.get("match_stamina"), 100.0)
		count += 1
	return (total / float(count)) if count > 0 else 100.0


static func _extract_attr(player: Node, key: String, fallback: int) -> int:
	# Check direct cached *_attr first (avoids double lookup through PlayerData.get_attribute)
	var v: Variant = player.get(key + "_attr")
	if v != null:
		return int(v)
	var pd: Variant = player.get("player_data")
	if pd is PlayerData:
		return (pd as PlayerData).get_attribute(key)
	return fallback


static func _safe_float(v: Variant, fallback: float) -> float:
	if v == null:
		return fallback
	var f: float = float(v)
	return fallback if (is_nan(f) or is_inf(f)) else f


static func _sanitize_vec(v: Vector2, fallback: Vector2) -> Vector2:
	if is_nan(v.x) or is_nan(v.y) or is_inf(v.x) or is_inf(v.y):
		return fallback
	return v
