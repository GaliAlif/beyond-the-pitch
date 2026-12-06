class_name PlayerMovementComponent
extends RefCounted

## Unified player locomotion component shared by all 22 footballers (user & AI).
## Composes MovementConfig, PlayerStaminaComponent, PlayerMovementResolver, and
## PlayerMovementState with zero per-frame heap allocations.

var config: MovementConfig = MovementConfig.new()
var stamina_component: PlayerStaminaComponent = PlayerStaminaComponent.new()

var velocity: Vector2 = Vector2.ZERO
var facing_dir: Vector2 = Vector2.RIGHT
var state: int = PlayerMovementState.State.IDLE
var is_sprinting: bool = false
var is_braking: bool = false
var is_sharp_turn: bool = false
var is_shielding: bool = false
var last_turn_angle_rad: float = 0.0
var last_turn_stress: float = 0.0
var last_max_run_speed: float = 200.0
var last_target_speed: float = 0.0
var last_step_usec: int = 0

var _step_out: PlayerMovementResolver.StepOutput = PlayerMovementResolver.StepOutput.new()


func reset(initial_facing: Vector2 = Vector2.RIGHT, initial_stamina: float = 100.0) -> void:
	velocity = Vector2.ZERO
	facing_dir = initial_facing.normalized() if initial_facing.length_squared() > 0.0001 else Vector2.RIGHT
	state = PlayerMovementState.State.IDLE
	is_sprinting = false
	is_braking = false
	is_sharp_turn = false
	is_shielding = false
	last_turn_angle_rad = 0.0
	last_turn_stress = 0.0
	last_step_usec = 0
	stamina_component.reset(initial_stamina)


func step(
	move_input: Vector2,
	want_sprint: bool,
	has_ball: bool,
	want_shield: bool,
	pace_attr: int,
	agility_attr: int,
	strength_attr: int,
	stamina_attr: int,
	dribbling_attr: int,
	is_goalkeeper: bool,
	delta: float
) -> void:
	var t0: int = Time.get_ticks_usec()
	if config == null:
		config = MovementConfig.new()

	PlayerMovementResolver.resolve_into(
		_step_out,
		velocity,
		facing_dir,
		move_input,
		want_sprint,
		has_ball,
		want_shield,
		pace_attr,
		agility_attr,
		strength_attr,
		stamina_attr,
		dribbling_attr,
		is_goalkeeper,
		stamina_component,
		delta,
		config
	)

	velocity = _step_out.velocity
	facing_dir = _step_out.facing_dir
	state = _step_out.state
	is_sprinting = _step_out.is_sprinting
	is_braking = _step_out.is_braking
	is_sharp_turn = _step_out.is_sharp_turn
	is_shielding = _step_out.is_shielding
	last_turn_angle_rad = _step_out.turn_angle_rad
	if _step_out.ball_control_stress >= last_turn_stress:
		last_turn_stress = _step_out.ball_control_stress
	else:
		last_turn_stress = maxf(_step_out.ball_control_stress, last_turn_stress - clampf(delta, 0.0, config.max_delta_step) * 2.6)
	last_max_run_speed = _step_out.max_run_speed
	last_target_speed = _step_out.target_speed
	last_step_usec = Time.get_ticks_usec() - t0


func step_from_player_data(
	move_input: Vector2,
	want_sprint: bool,
	has_ball: bool,
	want_shield: bool,
	player_data: PlayerData,
	is_goalkeeper: bool,
	delta: float
) -> void:
	var p: int = player_data.pace if player_data != null else 60
	var a: int = player_data.agility if player_data != null else 58
	var s: int = player_data.strength if player_data != null else 55
	var st: int = player_data.stamina if player_data != null else 60
	var d: int = player_data.dribbling if player_data != null else 60
	step(move_input, want_sprint, has_ball, want_shield, p, a, s, st, d, is_goalkeeper, delta)


func sync_external_velocity(ext_velocity: Vector2) -> void:
	if not is_nan(ext_velocity.x) and not is_nan(ext_velocity.y) and not is_inf(ext_velocity.x) and not is_inf(ext_velocity.y):
		velocity = ext_velocity


func get_state_name() -> String:
	return PlayerMovementState.get_state_name(state)
