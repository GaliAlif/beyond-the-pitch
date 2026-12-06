class_name MatchRulesSystem
extends RefCounted

## Phase 7 Authoritative Match Flow & Rules State Machine.
## Enforces explicit legal state transitions across all 11 football match states,
## prevents live actions during stoppages, and classifies out-of-play restarts.
## Pure, deterministic, autoload-free.

enum FlowState {
	KICKOFF,
	LIVE,
	STOPPAGE,
	FOUL,
	FREE_KICK,
	PENALTY,
	THROW_IN,
	CORNER,
	GOAL_KICK,
	HALF_TIME,
	FULL_TIME
}

const LEGAL_TRANSITIONS: Dictionary = {
	FlowState.KICKOFF: [FlowState.LIVE, FlowState.FULL_TIME],
	FlowState.LIVE: [
		FlowState.STOPPAGE,
		FlowState.FOUL,
		FlowState.FREE_KICK,
		FlowState.PENALTY,
		FlowState.THROW_IN,
		FlowState.CORNER,
		FlowState.GOAL_KICK,
		FlowState.KICKOFF,
		FlowState.HALF_TIME,
		FlowState.FULL_TIME
	],
	FlowState.STOPPAGE: [
		FlowState.LIVE,
		FlowState.KICKOFF,
		FlowState.FREE_KICK,
		FlowState.PENALTY,
		FlowState.THROW_IN,
		FlowState.CORNER,
		FlowState.GOAL_KICK,
		FlowState.HALF_TIME,
		FlowState.FULL_TIME
	],
	FlowState.FOUL: [
		FlowState.FREE_KICK,
		FlowState.PENALTY,
		FlowState.STOPPAGE,
		FlowState.FULL_TIME
	],
	FlowState.FREE_KICK: [FlowState.LIVE, FlowState.STOPPAGE, FlowState.FULL_TIME],
	FlowState.PENALTY: [FlowState.LIVE, FlowState.STOPPAGE, FlowState.KICKOFF, FlowState.FULL_TIME],
	FlowState.THROW_IN: [FlowState.LIVE, FlowState.STOPPAGE, FlowState.FULL_TIME],
	FlowState.CORNER: [FlowState.LIVE, FlowState.STOPPAGE, FlowState.FULL_TIME],
	FlowState.GOAL_KICK: [FlowState.LIVE, FlowState.STOPPAGE, FlowState.FULL_TIME],
	FlowState.HALF_TIME: [FlowState.KICKOFF, FlowState.FULL_TIME],
	FlowState.FULL_TIME: []
}

var state: int = FlowState.KICKOFF
var previous_state: int = FlowState.KICKOFF
var last_transition_reason: String = "init"
var current_half: int = 1
var half_time_completed: bool = false
var transition_count: int = 0


static func get_state_name(flow_state: int) -> String:
	match flow_state:
		FlowState.KICKOFF: return "KICKOFF"
		FlowState.LIVE: return "LIVE"
		FlowState.STOPPAGE: return "STOPPAGE"
		FlowState.FOUL: return "FOUL"
		FlowState.FREE_KICK: return "FREE_KICK"
		FlowState.PENALTY: return "PENALTY"
		FlowState.THROW_IN: return "THROW_IN"
		FlowState.CORNER: return "CORNER"
		FlowState.GOAL_KICK: return "GOAL_KICK"
		FlowState.HALF_TIME: return "HALF_TIME"
		FlowState.FULL_TIME: return "FULL_TIME"
		_: return "UNKNOWN"


func reset() -> void:
	state = FlowState.KICKOFF
	previous_state = FlowState.KICKOFF
	last_transition_reason = "reset"
	current_half = 1
	half_time_completed = false
	transition_count = 0


func is_transition_legal(from_state: int, to_state: int) -> bool:
	if from_state == to_state:
		return false
	var allowed: Array = LEGAL_TRANSITIONS.get(from_state, []) as Array
	return allowed.has(to_state)


func transition_to(next_state: int, reason: String = "") -> Dictionary:
	if not is_transition_legal(state, next_state):
		return {
			"ok": false,
			"from": state,
			"to": next_state,
			"reason": "illegal_transition_%s_to_%s" % [get_state_name(state), get_state_name(next_state)]
		}
	previous_state = state
	state = next_state
	last_transition_reason = reason
	transition_count += 1
	if next_state == FlowState.HALF_TIME:
		half_time_completed = true
	elif previous_state == FlowState.HALF_TIME and next_state == FlowState.KICKOFF:
		current_half = 2
	return {
		"ok": true,
		"from": previous_state,
		"to": state,
		"reason": reason
	}


func is_live_action_allowed() -> bool:
	return state == FlowState.LIVE


func is_stoppage_or_set_piece() -> bool:
	return state in [
		FlowState.KICKOFF,
		FlowState.STOPPAGE,
		FlowState.FOUL,
		FlowState.FREE_KICK,
		FlowState.PENALTY,
		FlowState.THROW_IN,
		FlowState.CORNER,
		FlowState.GOAL_KICK,
		FlowState.HALF_TIME,
		FlowState.FULL_TIME
	]


func is_set_piece_state() -> bool:
	return state in [
		FlowState.KICKOFF,
		FlowState.FREE_KICK,
		FlowState.PENALTY,
		FlowState.THROW_IN,
		FlowState.CORNER,
		FlowState.GOAL_KICK
	]


static func is_inside_penalty_area(world_pos: Vector2, defending_team_id: int) -> bool:
	var pen_rect: Rect2 = PitchGeometry.LEFT_PENALTY_RECT if defending_team_id == 0 else PitchGeometry.RIGHT_PENALTY_RECT
	return pen_rect.has_point(world_pos)


## Classifies a pitch boundary exit (non-goal) into Throw-In, Corner Kick, or Goal Kick.
static func classify_boundary_out_of_play(
	boundary_side: String,
	cross_pos: Vector2,
	last_touch_team: int
) -> Dictionary:
	var safe_team: int = 0 if last_touch_team == 0 else 1
	var opposing_team: int = 1 - safe_team
	var pr: Rect2 = PitchGeometry.PITCH_RECT
	var safe_pos := Vector2(
		clampf(cross_pos.x, pr.position.x + 12.0, pr.end.x - 12.0),
		clampf(cross_pos.y, pr.position.y + 4.0, pr.end.y - 4.0)
	)

	match boundary_side:
		"top":
			return {
				"restart_state": FlowState.THROW_IN,
				"restart_type": "throw_in",
				"awarded_team_id": opposing_team,
				"spot": Vector2(safe_pos.x, pr.position.y + 4.0),
				"is_direct": false
			}
		"bottom":
			return {
				"restart_state": FlowState.THROW_IN,
				"restart_type": "throw_in",
				"awarded_team_id": opposing_team,
				"spot": Vector2(safe_pos.x, pr.end.y - 4.0),
				"is_direct": false
			}
		"left_end":
			# Home (team 0) defends the LEFT goal line
			if safe_team == 0:
				var corner_spot: Vector2 = PitchGeometry.CORNER_TOP_LEFT if cross_pos.y < PitchGeometry.CENTER_SPOT.y else PitchGeometry.CORNER_BOTTOM_LEFT
				return {
					"restart_state": FlowState.CORNER,
					"restart_type": "corner",
					"awarded_team_id": 1,
					"spot": corner_spot,
					"is_direct": true
				}
			return {
				"restart_state": FlowState.GOAL_KICK,
				"restart_type": "goal_kick",
				"awarded_team_id": 0,
				"spot": Vector2(PitchGeometry.LEFT_GOAL_AREA_RECT.end.x - 18.0, PitchGeometry.CENTER_SPOT.y),
				"is_direct": true
			}
		"right_end":
			# Away (team 1) defends the RIGHT goal line
			if safe_team == 1:
				var corner_spot: Vector2 = PitchGeometry.CORNER_TOP_RIGHT if cross_pos.y < PitchGeometry.CENTER_SPOT.y else PitchGeometry.CORNER_BOTTOM_RIGHT
				return {
					"restart_state": FlowState.CORNER,
					"restart_type": "corner",
					"awarded_team_id": 0,
					"spot": corner_spot,
					"is_direct": true
				}
			return {
				"restart_state": FlowState.GOAL_KICK,
				"restart_type": "goal_kick",
				"awarded_team_id": 1,
				"spot": Vector2(PitchGeometry.RIGHT_GOAL_AREA_RECT.position.x + 18.0, PitchGeometry.CENTER_SPOT.y),
				"is_direct": true
			}
		_:
			return {
				"restart_state": FlowState.STOPPAGE,
				"restart_type": "none",
				"awarded_team_id": opposing_team,
				"spot": PitchGeometry.CENTER_SPOT,
				"is_direct": false
			}
