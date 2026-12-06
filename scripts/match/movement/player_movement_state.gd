class_name PlayerMovementState
extends RefCounted

## Authoritative locomotion state definitions and transition classifier.
## Used by PlayerMovementComponent, animation hooks, HUD, and automated QA.

enum State {
	IDLE,
	WALKING,
	JOGGING,
	RUNNING,
	SPRINTING,
	BRAKING,
	TURNING,
	SHIELDING,
	RECOVERING
}


static func get_state_name(state: int) -> String:
	match state:
		State.IDLE:
			return "IDLE"
		State.WALKING:
			return "WALKING"
		State.JOGGING:
			return "JOGGING"
		State.RUNNING:
			return "RUNNING"
		State.SPRINTING:
			return "SPRINTING"
		State.BRAKING:
			return "BRAKING"
		State.TURNING:
			return "TURNING"
		State.SHIELDING:
			return "SHIELDING"
		State.RECOVERING:
			return "RECOVERING"
		_:
			return "UNKNOWN"


static func is_moving_state(state: int) -> bool:
	return state != State.IDLE and state != State.RECOVERING


static func is_intense_state(state: int) -> bool:
	return state == State.SPRINTING or state == State.BRAKING or state == State.TURNING


static func classify_state(
	speed: float,
	max_run_speed: float,
	is_sprinting: bool,
	is_braking: bool,
	is_turning: bool,
	is_shielding: bool,
	is_recovering: bool,
	has_input: bool,
	config: MovementConfig
) -> int:
	if is_shielding:
		return State.SHIELDING
	if is_braking:
		return State.BRAKING
	if is_turning:
		return State.TURNING
	if speed <= config.stop_speed_threshold and not has_input:
		if is_recovering:
			return State.RECOVERING
		return State.IDLE
	if is_sprinting and speed >= max_run_speed * 0.85:
		return State.SPRINTING

	var safe_run: float = maxf(1.0, max_run_speed)
	var ratio: float = speed / safe_run
	if ratio < config.walk_speed_factor + 0.10:
		return State.WALKING
	if ratio < config.jog_speed_factor + 0.12:
		return State.JOGGING
	if is_sprinting:
		return State.SPRINTING
	return State.RUNNING
