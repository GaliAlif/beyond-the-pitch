class_name PlayerAnimationState
extends RefCounted

## Phase 9 Authoritative Visual Animation State Enumeration & Shared Frame Maps.
## Completely decoupled from physics/gameplay authority.
## Maps every locomotion, football action, goalkeeper, and celebration state
## to exact frame sequences on the shared 12x4 (384x128) 16-bit sprite sheet.

enum AnimState {
	# Locomotion (Row 0 + Row 1)
	IDLE,
	WALK,
	JOG,
	RUN,
	SPRINT,
	ACCELERATE,
	DECELERATE,
	BRAKE,
	SHARP_TURN,
	SHIELD,

	# Football Actions (Row 1 + Row 2)
	DRIBBLE,
	PASS_GROUND,
	PASS_THROUGH,
	PASS_LOFTED,
	PASS_DRIVEN,
	SHOT_NORMAL,
	SHOT_POWER,
	SHOT_FINESSE,
	SHOT_FIRST_TIME,
	TACKLE_STANDING,
	TACKLE_SLIDING,
	INTERCEPT,
	HEADER,

	# Goalkeeper Specialist (Row 3)
	GK_IDLE,
	GK_READY,
	GK_LATERAL,
	GK_ANTICIPATE,
	GK_DIVE_LEFT,
	GK_DIVE_RIGHT,
	GK_DIVE_HIGH,
	GK_DIVE_LOW,
	GK_CATCH,
	GK_PARRY,
	GK_RECOVERY,
	GK_DISTRIBUTE,

	# Presentation & Lifecycle
	CELEBRATE_SCORER,
	CELEBRATE_TEAMMATE,
	GK_CONCEDED_REACTION,
	DISMISSED
}

# Preallocated constant frame sequences (zero per-frame heap allocations)
const SEQ_IDLE: PackedInt32Array = [0, 1]
const SEQ_STRIDE: PackedInt32Array = [2, 3, 4, 5]
const SEQ_SPRINT: PackedInt32Array = [6, 7, 8, 9]
const SEQ_BRAKE: PackedInt32Array = [10]
const SEQ_TURN: PackedInt32Array = [11]
const SEQ_SHIELD: PackedInt32Array = [12, 13]
const SEQ_DRIBBLE: PackedInt32Array = [14, 15, 2, 4]
const SEQ_PASS_FLAT: PackedInt32Array = [16, 17]
const SEQ_PASS_LOFT: PackedInt32Array = [18, 19]
const SEQ_SHOT_POWER: PackedInt32Array = [20, 21]
const SEQ_SHOT_FINESSE: PackedInt32Array = [22, 23]
const SEQ_TACKLE_STAND: PackedInt32Array = [24, 25]
const SEQ_TACKLE_SLIDE: PackedInt32Array = [26, 27]
const SEQ_INTERCEPT: PackedInt32Array = [28, 29]
const SEQ_HEADER: PackedInt32Array = [30, 31]
const SEQ_CELEBRATE: PackedInt32Array = [32, 33, 34, 33]
const SEQ_CONCEDED: PackedInt32Array = [35]
const SEQ_GK_READY: PackedInt32Array = [36, 37]
const SEQ_GK_LATERAL: PackedInt32Array = [38, 39]
const SEQ_GK_DIVE_LOW: PackedInt32Array = [40, 41]
const SEQ_GK_DIVE_HIGH: PackedInt32Array = [42, 43]
const SEQ_GK_CATCH: PackedInt32Array = [44, 45]
const SEQ_GK_PARRY: PackedInt32Array = [46]
const SEQ_GK_DIST: PackedInt32Array = [47]


static func get_state_name(state_id: int) -> String:
	match state_id:
		AnimState.IDLE: return "IDLE"
		AnimState.WALK: return "WALK"
		AnimState.JOG: return "JOG"
		AnimState.RUN: return "RUN"
		AnimState.SPRINT: return "SPRINT"
		AnimState.ACCELERATE: return "ACCELERATE"
		AnimState.DECELERATE: return "DECELERATE"
		AnimState.BRAKE: return "BRAKE"
		AnimState.SHARP_TURN: return "SHARP_TURN"
		AnimState.SHIELD: return "SHIELD"
		AnimState.DRIBBLE: return "DRIBBLE"
		AnimState.PASS_GROUND: return "PASS_GROUND"
		AnimState.PASS_THROUGH: return "PASS_THROUGH"
		AnimState.PASS_LOFTED: return "PASS_LOFTED"
		AnimState.PASS_DRIVEN: return "PASS_DRIVEN"
		AnimState.SHOT_NORMAL: return "SHOT_NORMAL"
		AnimState.SHOT_POWER: return "SHOT_POWER"
		AnimState.SHOT_FINESSE: return "SHOT_FINESSE"
		AnimState.SHOT_FIRST_TIME: return "SHOT_FIRST_TIME"
		AnimState.TACKLE_STANDING: return "TACKLE_STANDING"
		AnimState.TACKLE_SLIDING: return "TACKLE_SLIDING"
		AnimState.INTERCEPT: return "INTERCEPT"
		AnimState.HEADER: return "HEADER"
		AnimState.GK_IDLE: return "GK_IDLE"
		AnimState.GK_READY: return "GK_READY"
		AnimState.GK_LATERAL: return "GK_LATERAL"
		AnimState.GK_ANTICIPATE: return "GK_ANTICIPATE"
		AnimState.GK_DIVE_LEFT: return "GK_DIVE_LEFT"
		AnimState.GK_DIVE_RIGHT: return "GK_DIVE_RIGHT"
		AnimState.GK_DIVE_HIGH: return "GK_DIVE_HIGH"
		AnimState.GK_DIVE_LOW: return "GK_DIVE_LOW"
		AnimState.GK_CATCH: return "GK_CATCH"
		AnimState.GK_PARRY: return "GK_PARRY"
		AnimState.GK_RECOVERY: return "GK_RECOVERY"
		AnimState.GK_DISTRIBUTE: return "GK_DISTRIBUTE"
		AnimState.CELEBRATE_SCORER: return "CELEBRATE_SCORER"
		AnimState.CELEBRATE_TEAMMATE: return "CELEBRATE_TEAMMATE"
		AnimState.GK_CONCEDED_REACTION: return "GK_CONCEDED_REACTION"
		AnimState.DISMISSED: return "DISMISSED"
		_: return "UNKNOWN"


static func get_frame_sequence(state_id: int) -> PackedInt32Array:
	match state_id:
		AnimState.IDLE, AnimState.GK_IDLE, AnimState.DISMISSED:
			return SEQ_IDLE
		AnimState.WALK, AnimState.JOG, AnimState.RUN, AnimState.DECELERATE:
			return SEQ_STRIDE
		AnimState.SPRINT, AnimState.ACCELERATE:
			return SEQ_SPRINT
		AnimState.BRAKE:
			return SEQ_BRAKE
		AnimState.SHARP_TURN:
			return SEQ_TURN
		AnimState.SHIELD:
			return SEQ_SHIELD
		AnimState.DRIBBLE:
			return SEQ_DRIBBLE
		AnimState.PASS_GROUND, AnimState.PASS_THROUGH, AnimState.PASS_DRIVEN:
			return SEQ_PASS_FLAT
		AnimState.PASS_LOFTED:
			return SEQ_PASS_LOFT
		AnimState.SHOT_NORMAL, AnimState.SHOT_POWER, AnimState.SHOT_FIRST_TIME:
			return SEQ_SHOT_POWER
		AnimState.SHOT_FINESSE:
			return SEQ_SHOT_FINESSE
		AnimState.TACKLE_STANDING:
			return SEQ_TACKLE_STAND
		AnimState.TACKLE_SLIDING:
			return SEQ_TACKLE_SLIDE
		AnimState.INTERCEPT:
			return SEQ_INTERCEPT
		AnimState.HEADER:
			return SEQ_HEADER
		AnimState.GK_READY, AnimState.GK_ANTICIPATE:
			return SEQ_GK_READY
		AnimState.GK_LATERAL:
			return SEQ_GK_LATERAL
		AnimState.GK_DIVE_LEFT, AnimState.GK_DIVE_RIGHT, AnimState.GK_DIVE_LOW:
			return SEQ_GK_DIVE_LOW
		AnimState.GK_DIVE_HIGH:
			return SEQ_GK_DIVE_HIGH
		AnimState.GK_CATCH:
			return SEQ_GK_CATCH
		AnimState.GK_PARRY:
			return SEQ_GK_PARRY
		AnimState.GK_RECOVERY, AnimState.GK_DISTRIBUTE:
			return SEQ_GK_DIST
		AnimState.CELEBRATE_SCORER, AnimState.CELEBRATE_TEAMMATE:
			return SEQ_CELEBRATE
		AnimState.GK_CONCEDED_REACTION:
			return SEQ_CONCEDED
		_:
			return SEQ_IDLE


static func is_action_state(state_id: int) -> bool:
	return state_id >= AnimState.PASS_GROUND and state_id <= AnimState.HEADER


static func is_gk_dive_state(state_id: int) -> bool:
	return (
		state_id == AnimState.GK_DIVE_LEFT
		or state_id == AnimState.GK_DIVE_RIGHT
		or state_id == AnimState.GK_DIVE_HIGH
		or state_id == AnimState.GK_DIVE_LOW
	)


static func is_celebration_state(state_id: int) -> bool:
	return (
		state_id == AnimState.CELEBRATE_SCORER
		or state_id == AnimState.CELEBRATE_TEAMMATE
		or state_id == AnimState.GK_CONCEDED_REACTION
	)
