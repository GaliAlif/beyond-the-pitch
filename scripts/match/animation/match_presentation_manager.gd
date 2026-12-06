class_name MatchPresentationManager
extends RefCounted

## Phase 9 Match Presentation & Contextual Goal Celebration Coordinator.
## Orchestrates:
## - Contextual goal celebrations (individual scorer, gathering teammates, conceding GK reaction)
## - Clean return to kickoff formation without ever blocking MatchManager lifecycle
## - Referee visual signals (whistle, foul, advantage, yellow/red card, kickoff/HT/FT)
## - Match event flash / visual feedback (goal, restart, dismissal, post hit)
## - Full Spectator Mode and Set-Piece compatibility
## Pure, deterministic, autoload-free.

var celebration_active: bool = false
var celebration_timer: float = 0.0
var celebration_scorer: Node = null
var celebration_team_id: int = -1
var celebrating_teammates: Array = []
var conceding_gk: Node = null

var last_presentation_event: String = ""
var event_flash_timer: float = 0.0
var event_flash_color: Color = Color.TRANSPARENT
var last_step_usec: int = 0


func reset() -> void:
	celebration_active = false
	celebration_timer = 0.0
	celebration_scorer = null
	celebration_team_id = -1
	celebrating_teammates.clear()
	conceding_gk = null
	last_presentation_event = ""
	event_flash_timer = 0.0
	event_flash_color = Color.TRANSPARENT
	last_step_usec = 0


func on_kickoff(referee_anim: RefereeAnimationController = null) -> void:
	last_presentation_event = "kickoff"
	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_whistle("KICK OFF", 1.1)


func on_half_time(referee_anim: RefereeAnimationController = null) -> void:
	end_goal_celebration([])
	last_presentation_event = "half_time"
	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_whistle("HALF TIME", 1.5)


func on_full_time(referee_anim: RefereeAnimationController = null) -> void:
	end_goal_celebration([])
	last_presentation_event = "full_time"
	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_match_signal("FULL TIME", 1.8)


func on_restart_executed(restart_type: String, referee_anim: RefereeAnimationController = null) -> void:
	last_presentation_event = "restart_" + restart_type
	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_whistle("PLAY ON", 0.7)


func on_foul_event(ref_ev: Dictionary, referee_anim: RefereeAnimationController = null) -> void:
	var card_ev: Dictionary = ref_ev.get("card", {}) as Dictionary
	var card_kind: String = str(card_ev.get("card", "none"))
	var p_name: String = str(card_ev.get("player_name", ""))
	var awarded_team: int = int(ref_ev.get("awarded_team_id", 0))

	if card_kind == "direct_red" or card_kind == "second_yellow_red":
		last_presentation_event = "red_card"
		event_flash_color = Color(0.98, 0.22, 0.22, 0.24)
		event_flash_timer = 0.45
		if referee_anim != null and is_instance_valid(referee_anim):
			referee_anim.trigger_red_card(p_name, 2.0)
	elif card_kind == "yellow":
		last_presentation_event = "yellow_card"
		event_flash_color = Color(1.0, 0.88, 0.16, 0.18)
		event_flash_timer = 0.35
		if referee_anim != null and is_instance_valid(referee_anim):
			referee_anim.trigger_yellow_card(p_name, 1.8)
	else:
		last_presentation_event = "foul_signal"
		if referee_anim != null and is_instance_valid(referee_anim):
			referee_anim.trigger_foul_signal(awarded_team, 1.3)


func on_advantage_played(awarded_team_id: int, referee_anim: RefereeAnimationController = null) -> void:
	last_presentation_event = "advantage"
	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_advantage(awarded_team_id, 1.4)


func on_player_dismissed(offender: Node, referee_anim: RefereeAnimationController = null) -> void:
	last_presentation_event = "player_dismissed"
	if offender != null and is_instance_valid(offender) and offender.has_method("set_celebration_visual"):
		offender.call("set_celebration_visual", -1)
	if referee_anim != null and is_instance_valid(referee_anim) and referee_anim.current_state != RefereeAnimationController.RefAnimState.RED_CARD:
		var nm: String = str(offender.get("display_name")) if (offender != null and is_instance_valid(offender)) else ""
		referee_anim.trigger_red_card(nm, 2.0)


func begin_goal_celebration(
	scored_by_home: bool,
	scorer: Node,
	all_players: Array,
	duration: float = 1.9,
	referee_anim: RefereeAnimationController = null
) -> Dictionary:
	celebration_active = true
	celebration_timer = maxf(0.5, duration)
	celebration_team_id = 0 if scored_by_home else 1
	celebration_scorer = null
	celebrating_teammates.clear()
	conceding_gk = null
	last_presentation_event = "goal_celebration"
	event_flash_color = Color(1.0, 0.86, 0.24, 0.28) if scored_by_home else Color(0.36, 0.72, 1.0, 0.24)
	event_flash_timer = 0.50

	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.trigger_match_signal("GOAL!", duration)

	# Identify actual scorer (fallback to closest eligible attacker on scoring team if own goal / null)
	if scorer != null and is_instance_valid(scorer) and scorer.get("is_dismissed") != true and int(scorer.get("team_id")) == celebration_team_id:
		celebration_scorer = scorer

	var scorer_pos: Vector2 = (celebration_scorer as Node2D).global_position if (celebration_scorer is Node2D) else PitchGeometry.get_attack_goal_center(1 if scored_by_home else -1)
	var team_candidates: Array = []

	for item in all_players:
		if not is_instance_valid(item) or not (item is Node):
			continue
		var p: Node = item as Node
		if p.get("is_dismissed") == true or p.get("is_substitute") == true:
			continue
		var t_id: int = int(p.get("team_id"))
		if t_id == celebration_team_id:
			if celebration_scorer == null and p.get("is_goalkeeper") != true:
				celebration_scorer = p
				if p is Node2D:
					scorer_pos = (p as Node2D).global_position
			elif p != celebration_scorer and p.get("is_goalkeeper") != true:
				team_candidates.append(p)
		else:
			if p.get("is_goalkeeper") == true:
				conceding_gk = p

	# Pick up to 3 nearest outfield teammates to gather around the scorer
	team_candidates.sort_custom(func(a: Node, b: Node) -> bool:
		var da: float = (a as Node2D).global_position.distance_squared_to(scorer_pos) if a is Node2D else INF
		var db: float = (b as Node2D).global_position.distance_squared_to(scorer_pos) if b is Node2D else INF
		return da < db
	)
	var gather_count: int = mini(3, team_candidates.size())
	for i in range(gather_count):
		celebrating_teammates.append(team_candidates[i])

	# Apply celebration visual states (never touches MatchManager or rules)
	if celebration_scorer != null and is_instance_valid(celebration_scorer) and celebration_scorer.has_method("set_celebration_visual"):
		celebration_scorer.call("set_celebration_visual", PlayerAnimationState.AnimState.CELEBRATE_SCORER)
	for mate in celebrating_teammates:
		if is_instance_valid(mate) and mate.has_method("set_celebration_visual"):
			mate.call("set_celebration_visual", PlayerAnimationState.AnimState.CELEBRATE_TEAMMATE)
	if conceding_gk != null and is_instance_valid(conceding_gk) and conceding_gk.has_method("set_celebration_visual"):
		conceding_gk.call("set_celebration_visual", PlayerAnimationState.AnimState.GK_CONCEDED_REACTION)

	return {
		"active": true,
		"scorer": celebration_scorer,
		"teammates_count": celebrating_teammates.size(),
		"conceding_gk": conceding_gk
	}


func step(
	delta: float,
	all_players: Array,
	ball_pos: Vector2,
	focus_pos: Vector2,
	referee_anim: RefereeAnimationController = null,
	is_advantage_active: bool = false
) -> void:
	var t0: int = Time.get_ticks_usec()
	var dt: float = clampf(delta, 0.0, 0.1) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	if event_flash_timer > 0.0:
		event_flash_timer = maxf(0.0, event_flash_timer - dt)

	# Step contextual celebration gathering motion (strictly bounded & non-blocking)
	if celebration_active:
		celebration_timer = maxf(0.0, celebration_timer - dt)
		_step_celebration_motion(dt)
		if celebration_timer <= 0.0:
			end_goal_celebration(all_players)

	if referee_anim != null and is_instance_valid(referee_anim):
		referee_anim.step_visual(dt, ball_pos, focus_pos, is_advantage_active)

	last_step_usec = Time.get_ticks_usec() - t0


func _step_celebration_motion(dt: float) -> void:
	if celebration_scorer == null or not is_instance_valid(celebration_scorer) or not (celebration_scorer is Node2D):
		return
	var scorer_node: Node2D = celebration_scorer as Node2D
	# Scorer runs a joyful short victory arc toward nearest touchline/corner inside pitch bounds
	var cheer_dir: Vector2 = Vector2(0.35 if celebration_team_id == 0 else -0.35, -0.85 if scorer_node.global_position.y < PitchGeometry.CENTER_SPOT.y else 0.85).normalized()
	scorer_node.global_position = PitchGeometry.clamp_to_pitch(scorer_node.global_position + cheer_dir * 72.0 * dt, 24.0)
	if celebration_scorer.has_method("step_animation_only"):
		celebration_scorer.call("step_animation_only", dt)

	# Nearby teammates jog in to celebrate together
	var s_pos: Vector2 = scorer_node.global_position
	for i in range(celebrating_teammates.size()):
		var mate: Node = celebrating_teammates[i] as Node
		if not is_instance_valid(mate) or not (mate is Node2D):
			continue
		var m_node: Node2D = mate as Node2D
		var angle: float = (float(i) - 1.0) * 1.15
		var gather_spot: Vector2 = PitchGeometry.clamp_to_pitch(s_pos + Vector2(cos(angle), sin(angle)) * 34.0, 22.0)
		var diff: Vector2 = gather_spot - m_node.global_position
		if diff.length() > 8.0:
			m_node.global_position = PitchGeometry.clamp_to_pitch(m_node.global_position + diff.normalized() * minf(diff.length(), 145.0 * dt), 22.0)
		if mate.has_method("step_animation_only"):
			mate.call("step_animation_only", dt)

	if conceding_gk != null and is_instance_valid(conceding_gk) and conceding_gk.has_method("step_animation_only"):
		conceding_gk.call("step_animation_only", dt)


func end_goal_celebration(all_players: Array) -> void:
	if celebration_scorer != null and is_instance_valid(celebration_scorer) and celebration_scorer.has_method("set_celebration_visual"):
		celebration_scorer.call("set_celebration_visual", -1)
	for mate in celebrating_teammates:
		if is_instance_valid(mate) and mate.has_method("set_celebration_visual"):
			mate.call("set_celebration_visual", -1)
	if conceding_gk != null and is_instance_valid(conceding_gk) and conceding_gk.has_method("set_celebration_visual"):
		conceding_gk.call("set_celebration_visual", -1)
	for item in all_players:
		if is_instance_valid(item) and (item is Node) and (item as Node).has_method("set_celebration_visual"):
			(item as Node).call("set_celebration_visual", -1)
	celebration_active = false
	celebration_timer = 0.0
	celebration_scorer = null
	celebrating_teammates.clear()
	conceding_gk = null
