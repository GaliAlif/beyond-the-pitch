class_name PlayerAnimationController
extends RefCounted

## Phase 9 Decoupled 16-Bit Player & Goalkeeper Animation Controller.
## Reads gameplay telemetry (Phase 3 movement, Phase 4 actions, Phase 6 GK AI,
## Phase 7 dismissal, Phase 9 celebration hooks) and computes crisp visual state,
## speed-scaled frame index, directional orientation, and subtle visual juice.
## NEVER modifies physics, collision, ball state, or match rules.
## Pure, deterministic, autoload-free.

var config: PlayerAnimationConfig = PlayerAnimationConfig.new()

var current_state: int = PlayerAnimationState.AnimState.IDLE
var current_frame: int = 0
var frame_cursor: int = 0
var frame_timer: float = 0.0
var playback_fps: float = 2.4
var playback_speed_scale: float = 1.0

var facing_flip_h: bool = false
var facing_octant: int = 0 # 0=E, 1=SE, 2=S, 3=SW, 4=W, 5=NW, 6=N, 7=NE

# Strictly visual transforms applied to Sprite2D (never alters CharacterBody2D)
var visual_offset: Vector2 = Vector2.ZERO
var visual_rotation: float = 0.0
var visual_scale: Vector2 = Vector2.ONE

# Action & celebration overlay timers
var _action_state: int = -1
var _action_timer: float = 0.0
var _action_duration: float = 0.0
var _celebration_state: int = -1
var _locomotion_dwell: float = 0.0
var _prev_speed: float = 0.0
var _phase_accum: float = 0.0

# Telemetry
var transition_count: int = 0
var last_action_anim_state: int = -1


func reset(initial_facing: Vector2 = Vector2.RIGHT, is_gk: bool = false) -> void:
	current_state = PlayerAnimationState.AnimState.GK_IDLE if is_gk else PlayerAnimationState.AnimState.IDLE
	current_frame = 0
	frame_cursor = 0
	frame_timer = 0.0
	playback_fps = config.idle_fps
	playback_speed_scale = 1.0
	facing_flip_h = initial_facing.x < 0.0
	facing_octant = _compute_octant(initial_facing)
	visual_offset = Vector2.ZERO
	visual_rotation = 0.0
	visual_scale = Vector2.ONE
	_action_state = -1
	_action_timer = 0.0
	_action_duration = 0.0
	_celebration_state = -1
	_locomotion_dwell = 0.0
	_prev_speed = 0.0
	_phase_accum = 0.0
	transition_count = 0
	last_action_anim_state = -1


## Synchronized Phase 4 pass execution trigger.
func trigger_pass(kick_type: int) -> void:
	var st: int = PlayerAnimationState.AnimState.PASS_GROUND
	var dur: float = config.pass_anim_duration
	match kick_type:
		BallTrajectory.KickType.THROUGH_BALL:
			st = PlayerAnimationState.AnimState.PASS_THROUGH
		BallTrajectory.KickType.LOFTED_PASS:
			st = PlayerAnimationState.AnimState.PASS_LOFTED
			dur = config.lofted_pass_anim_duration
		BallTrajectory.KickType.DRIVEN_PASS:
			st = PlayerAnimationState.AnimState.PASS_DRIVEN
		_:
			st = PlayerAnimationState.AnimState.PASS_GROUND
	_set_action_override(st, dur)


## Synchronized Phase 4 shot execution trigger.
func trigger_shot(kick_type: int) -> void:
	var st: int = PlayerAnimationState.AnimState.SHOT_NORMAL
	var dur: float = config.shot_anim_duration
	match kick_type:
		BallTrajectory.KickType.POWER_SHOT:
			st = PlayerAnimationState.AnimState.SHOT_POWER
			dur = config.power_shot_anim_duration
		BallTrajectory.KickType.FINESSE_SHOT:
			st = PlayerAnimationState.AnimState.SHOT_FINESSE
		BallTrajectory.KickType.FIRST_TIME_SHOT:
			st = PlayerAnimationState.AnimState.SHOT_FIRST_TIME
		_:
			st = PlayerAnimationState.AnimState.SHOT_NORMAL
	_set_action_override(st, dur)


## Synchronized Phase 4 standing/sliding tackle trigger.
func trigger_tackle(is_slide: bool) -> void:
	if is_slide:
		_set_action_override(PlayerAnimationState.AnimState.TACKLE_SLIDING, config.sliding_tackle_anim_duration)
	else:
		_set_action_override(PlayerAnimationState.AnimState.TACKLE_STANDING, config.standing_tackle_anim_duration)


## Synchronized Phase 4 interception trigger.
func trigger_intercept() -> void:
	_set_action_override(PlayerAnimationState.AnimState.INTERCEPT, config.intercept_anim_duration)


## Synchronized aerial header trigger (when ball height is in header band on touch/shot/clear).
func trigger_header() -> void:
	_set_action_override(PlayerAnimationState.AnimState.HEADER, config.header_anim_duration)


## Synchronized Phase 6 Goalkeeper catch/parry trigger.
func trigger_gk_save(is_parry: bool, _is_aerial: bool = false) -> void:
	if is_parry:
		_set_action_override(PlayerAnimationState.AnimState.GK_PARRY, config.gk_parry_anim_duration)
	else:
		_set_action_override(PlayerAnimationState.AnimState.GK_CATCH, config.gk_catch_anim_duration)


## Synchronized Phase 6 Goalkeeper distribution trigger.
func trigger_gk_distribution() -> void:
	_set_action_override(PlayerAnimationState.AnimState.GK_DISTRIBUTE, config.gk_distribute_anim_duration)


## Sets or clears contextual Goal Celebration presentation state (-1 clears).
func set_celebration_state(state_id: int) -> void:
	_celebration_state = state_id
	if state_id >= 0:
		_action_state = -1
		_action_timer = 0.0
		_transition_to(state_id, true)


func clear_celebration() -> void:
	if _celebration_state >= 0:
		_celebration_state = -1
		_transition_to(PlayerAnimationState.AnimState.IDLE, true)


func _set_action_override(state_id: int, duration: float) -> void:
	_action_state = state_id
	_action_duration = maxf(0.10, duration)
	_action_timer = _action_duration
	last_action_anim_state = state_id
	_transition_to(state_id, true)


## Advances animation state machine & frame clock from authoritative gameplay state.
func step(
	delta: float,
	movement_state: int,
	velocity: Vector2,
	max_run_speed: float,
	facing_dir: Vector2,
	has_ball: bool,
	is_goalkeeper: bool,
	is_dismissed: bool,
	is_sliding: bool,
	tackle_lunge_timer: float,
	is_diving: bool,
	dive_type: int,
	dive_dir: Vector2,
	dive_recovery_timer: float,
	gk_state_tag: String
) -> int:
	var dt: float = clampf(delta, 0.0, 0.1) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	# Dismissed players strictly halt animation updates
	if is_dismissed:
		if current_state != PlayerAnimationState.AnimState.DISMISSED:
			_action_state = -1
			_action_timer = 0.0
			_celebration_state = -1
			_transition_to(PlayerAnimationState.AnimState.DISMISSED, true)
		visual_offset = Vector2.ZERO
		visual_rotation = 0.0
		visual_scale = Vector2.ONE
		return current_frame

	var speed: float = velocity.length()
	var accel_rate: float = (speed - _prev_speed) / maxf(0.001, dt) if dt > 0.0 else 0.0
	_prev_speed = speed
	_locomotion_dwell += dt
	_phase_accum += dt

	# Smooth directional orientation (flip_h + 8-way octant)
	var orient_vec: Vector2 = dive_dir if (is_diving and dive_dir.length_squared() > 0.01) else (velocity if speed > 18.0 else facing_dir)
	if absf(orient_vec.x) > 0.12:
		facing_flip_h = orient_vec.x < 0.0
	if orient_vec.length_squared() > 0.01:
		facing_octant = _compute_octant(orient_vec)

	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - dt)
		if _action_timer <= 0.0:
			_action_state = -1

	var desired_state: int = _resolve_desired_state(
		movement_state, speed, accel_rate, has_ball, is_goalkeeper,
		is_sliding, tackle_lunge_timer, is_diving, dive_type, dive_dir,
		dive_recovery_timer, gk_state_tag
	)

	var urgent: bool = (
		desired_state == _action_state
		or desired_state == _celebration_state
		or PlayerAnimationState.is_gk_dive_state(desired_state)
		or desired_state == PlayerAnimationState.AnimState.TACKLE_SLIDING
		or desired_state == PlayerAnimationState.AnimState.BRAKE
		or desired_state == PlayerAnimationState.AnimState.SHARP_TURN
	)
	if desired_state != current_state:
		if urgent or _locomotion_dwell >= config.min_locomotion_dwell:
			_transition_to(desired_state, urgent)

	_advance_frames(dt, speed, maxf(1.0, max_run_speed))
	_compute_visual_transforms(dt, speed, maxf(1.0, max_run_speed), is_diving, dive_type, dive_dir)
	return current_frame


func _resolve_desired_state(
	movement_state: int,
	speed: float,
	accel_rate: float,
	has_ball: bool,
	is_goalkeeper: bool,
	is_sliding: bool,
	tackle_lunge_timer: float,
	is_diving: bool,
	dive_type: int,
	dive_dir: Vector2,
	dive_recovery_timer: float,
	gk_state_tag: String
) -> int:
	# 1. Contextual Goal Celebration (only active during GOAL_CELEBRATION)
	if _celebration_state >= 0:
		return _celebration_state

	# 2. Goalkeeper committed dive & recovery (synchronized to Phase 6 GoalkeeperAI)
	if is_goalkeeper:
		if is_diving:
			if dive_type == GoalkeeperAI.SaveAction.DIVE_HIGH:
				return PlayerAnimationState.AnimState.GK_DIVE_HIGH
			elif dive_type == GoalkeeperAI.SaveAction.DIVE_LOW:
				return PlayerAnimationState.AnimState.GK_DIVE_LOW
			elif dive_type == GoalkeeperAI.SaveAction.DIVE_LEFT or dive_dir.y < -0.25:
				return PlayerAnimationState.AnimState.GK_DIVE_LEFT
			else:
				return PlayerAnimationState.AnimState.GK_DIVE_RIGHT
		if _action_state >= 0:
			return _action_state
		if dive_recovery_timer > 0.0:
			return PlayerAnimationState.AnimState.GK_RECOVERY
		if gk_state_tag == "REACTING":
			return PlayerAnimationState.AnimState.GK_ANTICIPATE
		if gk_state_tag == "DISTRIBUTING":
			return PlayerAnimationState.AnimState.GK_DISTRIBUTE
		if speed > 22.0:
			return PlayerAnimationState.AnimState.GK_LATERAL
		if gk_state_tag == "POSITIONING" or gk_state_tag == "PENALTY_SET":
			return PlayerAnimationState.AnimState.GK_READY
		return PlayerAnimationState.AnimState.GK_IDLE

	# 3. Synchronized active tackles & action animations
	if is_sliding:
		return PlayerAnimationState.AnimState.TACKLE_SLIDING
	if _action_state >= 0:
		return _action_state
	if tackle_lunge_timer > 0.0:
		return PlayerAnimationState.AnimState.TACKLE_STANDING

	# 4. Authoritative Phase 3 Locomotion states (with natural accel/decel & dribble expression)
	match movement_state:
		PlayerMovementState.State.SHIELDING:
			return PlayerAnimationState.AnimState.SHIELD
		PlayerMovementState.State.BRAKING:
			return PlayerAnimationState.AnimState.BRAKE
		PlayerMovementState.State.TURNING:
			return PlayerAnimationState.AnimState.SHARP_TURN
		PlayerMovementState.State.SPRINTING:
			return PlayerAnimationState.AnimState.SPRINT
		PlayerMovementState.State.RUNNING:
			if has_ball:
				return PlayerAnimationState.AnimState.DRIBBLE
			if accel_rate >= config.accel_threshold_per_sec and speed > 95.0:
				return PlayerAnimationState.AnimState.ACCELERATE
			if accel_rate <= config.decel_threshold_per_sec:
				return PlayerAnimationState.AnimState.DECELERATE
			return PlayerAnimationState.AnimState.RUN
		PlayerMovementState.State.JOGGING:
			if has_ball:
				return PlayerAnimationState.AnimState.DRIBBLE
			if accel_rate <= config.decel_threshold_per_sec and speed > 35.0:
				return PlayerAnimationState.AnimState.DECELERATE
			return PlayerAnimationState.AnimState.JOG
		PlayerMovementState.State.WALKING:
			if has_ball and speed > 18.0:
				return PlayerAnimationState.AnimState.DRIBBLE
			return PlayerAnimationState.AnimState.WALK
		_:
			return PlayerAnimationState.AnimState.IDLE


func _transition_to(next_state: int, reset_cursor: bool) -> void:
	if next_state == current_state:
		return
	var prev_seq: PackedInt32Array = PlayerAnimationState.get_frame_sequence(current_state)
	var next_seq: PackedInt32Array = PlayerAnimationState.get_frame_sequence(next_state)
	current_state = next_state
	_locomotion_dwell = 0.0
	transition_count += 1

	# Avoid abrupt animation resets when switching smoothly between compatible stride states
	if reset_cursor or prev_seq.size() != next_seq.size():
		frame_cursor = 0
		frame_timer = 0.0
	else:
		frame_cursor = frame_cursor % maxi(1, next_seq.size())
	current_frame = next_seq[frame_cursor] if not next_seq.is_empty() else 0


func _advance_frames(dt: float, speed: float, max_run_speed: float) -> void:
	var seq: PackedInt32Array = PlayerAnimationState.get_frame_sequence(current_state)
	if seq.is_empty():
		current_frame = 0
		return

	# Action states progress deterministically across their action duration (windup -> follow-through)
	if _action_state == current_state and _action_duration > 0.0 and seq.size() >= 2:
		var prog: float = 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		frame_cursor = mini(seq.size() - 1, int(floor(prog * float(seq.size()))))
		current_frame = seq[frame_cursor]
		playback_speed_scale = 1.0
		return

	var base_fps: float = config.idle_fps
	var speed_ratio: float = clampf(speed / maxf(1.0, max_run_speed), 0.0, 1.55)
	match current_state:
		PlayerAnimationState.AnimState.WALK:
			base_fps = config.walk_base_fps
			playback_speed_scale = clampf(0.65 + speed_ratio * 0.9, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.JOG, PlayerAnimationState.AnimState.DECELERATE:
			base_fps = config.jog_base_fps
			playback_speed_scale = clampf(0.70 + speed_ratio * 0.85, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.RUN:
			base_fps = config.run_base_fps
			playback_speed_scale = clampf(0.75 + speed_ratio * 0.80, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.SPRINT, PlayerAnimationState.AnimState.ACCELERATE:
			base_fps = config.sprint_base_fps
			playback_speed_scale = clampf(0.85 + speed_ratio * 0.65, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.DRIBBLE:
			base_fps = config.dribble_fps
			playback_speed_scale = clampf(0.75 + speed_ratio * 0.75, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.SHIELD:
			base_fps = config.shield_fps
			playback_speed_scale = 1.0
		PlayerAnimationState.AnimState.GK_READY, PlayerAnimationState.AnimState.GK_ANTICIPATE:
			base_fps = config.gk_ready_fps * (1.45 if current_state == PlayerAnimationState.AnimState.GK_ANTICIPATE else 1.0)
			playback_speed_scale = 1.0
		PlayerAnimationState.AnimState.GK_LATERAL:
			base_fps = config.gk_lateral_fps
			playback_speed_scale = clampf(0.75 + speed_ratio * 0.85, config.min_speed_scale, config.max_speed_scale)
		PlayerAnimationState.AnimState.CELEBRATE_SCORER, PlayerAnimationState.AnimState.CELEBRATE_TEAMMATE:
			base_fps = config.celebration_fps
			playback_speed_scale = 1.0
		_:
			base_fps = config.idle_fps
			playback_speed_scale = 1.0

	playback_fps = maxf(0.5, base_fps * playback_speed_scale)
	if seq.size() == 1:
		frame_cursor = 0
		current_frame = seq[0]
		return

	frame_timer += dt * playback_fps
	if frame_timer >= 1.0:
		var step_cnt: int = int(floor(frame_timer))
		frame_timer -= float(step_cnt)
		frame_cursor = (frame_cursor + step_cnt) % seq.size()
	current_frame = seq[frame_cursor]


func _compute_visual_transforms(
	dt: float,
	speed: float,
	max_run_speed: float,
	is_diving: bool,
	dive_type: int,
	dive_dir: Vector2
) -> void:
	var target_offset: Vector2 = Vector2.ZERO
	var target_rot: float = 0.0
	var target_scale: Vector2 = Vector2.ONE
	var sign_x: float = -1.0 if facing_flip_h else 1.0

	if is_diving:
		var lift: float = -8.0 if dive_type == GoalkeeperAI.SaveAction.DIVE_HIGH else -2.0
		target_offset = Vector2(0.0, lift)
		target_rot = (0.18 if dive_dir.y >= 0.0 else -0.18) * sign_x
		target_scale = Vector2(1.08, 0.94)
	elif current_state == PlayerAnimationState.AnimState.TACKLE_SLIDING:
		target_offset = Vector2(0.0, 2.0)
		target_rot = 0.0
		target_scale = Vector2(1.08, 0.94)
	elif current_state == PlayerAnimationState.AnimState.HEADER:
		var h_prog: float = 1.0 - clampf(_action_timer / maxf(0.05, _action_duration), 0.0, 1.0)
		target_offset = Vector2(0.0, -sin(h_prog * PI) * 9.0)
		target_scale = Vector2(0.96, 1.08)
	elif current_state == PlayerAnimationState.AnimState.CELEBRATE_SCORER:
		var jump: float = absf(sin(_phase_accum * 8.5)) * 7.0
		target_offset = Vector2(0.0, -jump)
		target_scale = Vector2(1.04, 1.04)
	elif current_state == PlayerAnimationState.AnimState.CELEBRATE_TEAMMATE:
		var hop: float = absf(sin(_phase_accum * 7.0)) * 4.5
		target_offset = Vector2(0.0, -hop)
	elif current_state == PlayerAnimationState.AnimState.BRAKE:
		target_rot = -0.09 * sign_x
		target_scale = Vector2(0.96, 1.04)
	elif current_state == PlayerAnimationState.AnimState.SHARP_TURN:
		target_rot = 0.07 * sign_x
		target_scale = Vector2(1.04, 0.96)
	elif current_state == PlayerAnimationState.AnimState.SPRINT or current_state == PlayerAnimationState.AnimState.ACCELERATE:
		var r: float = clampf(speed / maxf(1.0, max_run_speed * 1.3), 0.0, 1.0)
		target_offset = Vector2(0.0, -absf(sin(_phase_accum * 15.0)) * lerpf(1.0, 2.4, r))
		target_rot = 0.07 * sign_x
	elif current_state == PlayerAnimationState.AnimState.SHOT_POWER or current_state == PlayerAnimationState.AnimState.SHOT_NORMAL or current_state == PlayerAnimationState.AnimState.SHOT_FINESSE or current_state == PlayerAnimationState.AnimState.SHOT_FIRST_TIME:
		target_rot = 0.08 * sign_x
		target_scale = Vector2(1.06, 0.96)
	elif speed > 14.0 and current_state != PlayerAnimationState.AnimState.IDLE:
		var r2: float = clampf(speed / maxf(1.0, max_run_speed), 0.0, 1.0)
		target_offset = Vector2(0.0, -absf(sin(_phase_accum * 10.5)) * lerpf(0.6, 1.6, r2))

	var blend: float = minf(1.0, dt * 18.0) if dt > 0.0 else 1.0
	visual_offset = visual_offset.lerp(target_offset, blend)
	visual_rotation = lerpf(visual_rotation, target_rot, blend)
	visual_scale = visual_scale.lerp(target_scale, blend)


static func _compute_octant(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return 0
	var ang: float = fposmod(dir.angle() + PI / 8.0, TAU)
	return int(floor(ang / (PI / 4.0))) % 8
