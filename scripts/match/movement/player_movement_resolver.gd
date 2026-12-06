class_name PlayerMovementResolver
extends RefCounted

## Pure deterministic locomotion kinematics resolver.
## Computes acceleration curves, natural deceleration, active braking, momentum
## preservation, speed-dependent angular rotation & turning radius, sharp-turn
## momentum loss, ball-carrying penalties, and shielding mobility.
## Uses ONLY real PlayerData attributes: pace, agility, strength, stamina, dribbling.

class StepOutput extends RefCounted:
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var state: int = PlayerMovementState.State.IDLE
	var is_sprinting: bool = false
	var is_braking: bool = false
	var is_sharp_turn: bool = false
	var is_shielding: bool = false
	var turn_angle_rad: float = 0.0
	var ball_control_stress: float = 0.0
	var max_run_speed: float = 200.0
	var target_speed: float = 0.0


static func compute_max_run_speed(pace_attr: int, is_goalkeeper: bool, config: MovementConfig) -> float:
	var pace: float = clampf(float(pace_attr), 1.0, 100.0)
	var spd: float = config.base_run_speed + pace * config.pace_speed_scale
	if is_goalkeeper:
		spd *= config.gk_speed_multiplier
	return clampf(spd, 60.0, config.max_speed_cap)


static func compute_turn_rate(
	current_speed: float,
	max_sprint_speed: float,
	agility_attr: int,
	is_sprinting: bool,
	has_ball: bool,
	is_shielding: bool,
	config: MovementConfig
) -> float:
	var agility: float = clampf(float(agility_attr), 1.0, 100.0)
	var agility_norm: float = (agility - 50.0) / 50.0 # -0.98 .. +1.0
	var speed_ratio: float = clampf(current_speed / maxf(1.0, max_sprint_speed), 0.0, 1.0)
	var base_rate: float = lerpf(config.base_turn_rate_rad, config.sprint_turn_rate_rad, speed_ratio * speed_ratio)
	var rate: float = base_rate * clampf(1.0 + agility_norm * config.agility_turn_scale, 0.76, 1.32)
	if is_sprinting and has_ball:
		rate *= config.sprint_dribble_turn_penalty
	if is_shielding:
		rate *= config.shielding_turn_factor
	return maxf(2.4, rate)


static func resolve_into(
	out: StepOutput,
	current_velocity: Vector2,
	current_facing: Vector2,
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
	stamina_comp: PlayerStaminaComponent,
	delta: float,
	config: MovementConfig
) -> void:
	# 1. Sanitize inputs and delta for strict numerical stability
	var dt: float = 0.0
	if not is_nan(delta) and not is_inf(delta):
		dt = clampf(delta, 0.0, config.max_delta_step)

	var vel: Vector2 = _sanitize_vec(current_velocity, Vector2.ZERO)
	if vel.length() > config.max_speed_cap:
		vel = vel.normalized() * config.max_speed_cap

	var facing: Vector2 = _sanitize_vec(current_facing, Vector2.RIGHT)
	if facing.length_squared() < 0.0001:
		facing = Vector2.RIGHT
	else:
		facing = facing.normalized()

	var raw_input: Vector2 = _sanitize_vec(move_input, Vector2.ZERO)
	var input_mag: float = minf(1.0, raw_input.length())
	var has_input: bool = input_mag > config.input_deadzone
	var desired_dir: Vector2 = (raw_input / raw_input.length()) if has_input else Vector2.ZERO

	# 2. Extract real PlayerData attribute factors
	var pace: float = clampf(float(pace_attr), 1.0, 100.0)
	var agility: float = clampf(float(agility_attr), 1.0, 100.0)
	var strength: float = clampf(float(strength_attr), 1.0, 100.0)
	var dribbling: float = clampf(float(dribbling_attr), 1.0, 100.0)

	var pace_norm: float = (pace - 50.0) / 50.0
	var agility_norm: float = (agility - 50.0) / 50.0
	var strength_norm: float = (strength - 50.0) / 50.0

	var max_run_speed: float = compute_max_run_speed(pace_attr, is_goalkeeper, config)
	var max_sprint_speed: float = minf(config.max_speed_cap, max_run_speed * config.sprint_multiplier)
	var is_shielding: bool = want_shield and has_ball
	var is_sprinting: bool = stamina_comp.can_sprint(want_sprint, has_input, is_shielding, config)

	var current_speed: float = vel.length()
	var is_stationary: bool = (not has_input) and (current_speed <= config.stop_speed_threshold)

	# 3. Step stamina & fatigue
	if dt > 0.0:
		stamina_comp.step(
			is_sprinting,
			is_shielding and has_input,
			is_stationary,
			stamina_attr,
			dt,
			config
		)
	# Re-verify sprint eligibility after step
	is_sprinting = stamina_comp.can_sprint(want_sprint, has_input, is_shielding, config)

	# 4. Compute target speed with input magnitude, sprint, stamina/fatigue, ball carry, and shielding
	var speed_mult: float = stamina_comp.get_speed_multiplier(config)
	var accel_mult: float = stamina_comp.get_accel_multiplier(config)
	var target_speed: float = 0.0

	if has_input:
		var tier_factor: float = 1.0
		if is_sprinting:
			tier_factor = config.sprint_multiplier
		elif input_mag < config.walk_input_threshold:
			var wt: float = clampf(
				(input_mag - config.input_deadzone) / maxf(0.05, config.walk_input_threshold - config.input_deadzone),
				0.0,
				1.0
			)
			tier_factor = lerpf(config.walk_speed_factor * 0.72, config.walk_speed_factor, wt)
		elif input_mag < config.jog_input_threshold:
			var jt: float = clampf(
				(input_mag - config.walk_input_threshold) / maxf(0.05, config.jog_input_threshold - config.walk_input_threshold),
				0.0,
				1.0
			)
			tier_factor = lerpf(config.walk_speed_factor, config.jog_speed_factor, jt)
		else:
			var rt: float = clampf(
				(input_mag - config.jog_input_threshold) / maxf(0.05, 1.0 - config.jog_input_threshold),
				0.0,
				1.0
			)
			tier_factor = lerpf(config.jog_speed_factor, 1.0, rt)

		target_speed = max_run_speed * tier_factor * speed_mult

		if has_ball:
			var dribble_factor: float = clampf(
				config.dribble_base_speed_factor + dribbling * config.dribble_attr_speed_bonus,
				0.78,
				0.98
			)
			target_speed *= dribble_factor

		if is_shielding:
			var shield_factor: float = clampf(
				config.shielding_speed_factor + strength_norm * config.shielding_strength_bonus * 0.5,
				0.42,
				0.64
			)
			target_speed *= shield_factor

		target_speed = minf(target_speed, config.max_speed_cap)

	# 5. Angular rotation, braking, sharp-turn momentum preservation, and acceleration
	var is_braking: bool = false
	var is_sharp_turn: bool = false
	var turn_angle_rad: float = 0.0
	var ball_control_stress: float = 0.0

	if dt > 0.0:
		if has_input:
			var signed_face_diff: float = facing.angle_to(desired_dir)
			turn_angle_rad = absf(signed_face_diff)
			var turn_rate: float = compute_turn_rate(
				current_speed,
				max_sprint_speed,
				agility_attr,
				is_sprinting,
				has_ball,
				is_shielding,
				config
			)
			var max_step_rad: float = turn_rate * dt
			var applied_rot: float = clampf(signed_face_diff, -max_step_rad, max_step_rad)
			facing = facing.rotated(applied_rot).normalized()

			var vel_dir: Vector2 = (vel / current_speed) if current_speed > config.stop_speed_threshold else desired_dir
			var vel_dot: float = vel_dir.dot(desired_dir)
			var vel_angle_diff: float = absf(vel_dir.angle_to(desired_dir))

			# Active braking when pulling sharply opposite to existing travel direction
			if current_speed >= config.braking_min_speed and vel_dot <= config.braking_dot_threshold:
				is_braking = true
				var brake_rate: float = config.active_braking_deceleration * clampf(
					1.0 + agility_norm * 0.16 + strength_norm * 0.10,
					0.84,
					1.24
				)
				vel = vel.move_toward(Vector2.ZERO, brake_rate * dt)
				if has_ball:
					var dribble_skill: float = clampf((dribbling * 0.65 + agility * 0.35) / 100.0, 0.0, 1.0)
					var speed_norm: float = clampf(current_speed / maxf(1.0, max_sprint_speed), 0.0, 1.0)
					ball_control_stress = clampf(
						speed_norm * lerpf(1.05, 0.28, dribble_skill) * config.sharp_turn_ball_stress_scale,
						0.0,
						1.4
					)
			else:
				# Detect sharp directional change while carrying speed
				if current_speed >= config.sharp_turn_min_speed and vel_angle_diff >= config.sharp_turn_angle_rad:
					is_sharp_turn = true
					var balance_mitigation: float = clampf(
						1.0 - (agility_norm * 0.22 + strength_norm * config.strength_balance_mitigation),
						0.55,
						1.25
					)
					var loss_frac: float = clampf(
						config.sharp_turn_momentum_loss * balance_mitigation * (vel_angle_diff / PI),
						0.0,
						0.55
					)
					var damp: float = maxf(0.25, 1.0 - loss_frac * minf(1.0, dt * 8.5))
					vel *= damp

					if has_ball:
						var dribble_skill: float = clampf((dribbling * 0.65 + agility * 0.35) / 100.0, 0.0, 1.0)
						var speed_norm: float = clampf(current_speed / maxf(1.0, max_sprint_speed), 0.0, 1.0)
						var sprint_boost: float = 1.35 if is_sprinting else 0.85
						ball_control_stress = clampf(
							speed_norm * (vel_angle_diff / PI) * sprint_boost * lerpf(1.45, 0.32, dribble_skill) * config.sharp_turn_ball_stress_scale,
							0.0,
							1.5
						)

				# Speed-dependent acceleration curve (standing burst -> jog -> sprint top-end)
				var speed_ratio: float = clampf(current_speed / maxf(1.0, max_sprint_speed), 0.0, 1.0)
				var base_accel: float = config.accel_jogging
				if current_speed < max_run_speed * 0.35:
					base_accel = config.accel_from_standing
				elif is_sprinting:
					base_accel = config.accel_sprinting

				var pace_accel_mult: float = clampf(1.0 + pace_norm * config.pace_accel_bonus_scale, 0.80, 1.24)
				var eff_accel: float = base_accel * (1.0 - config.accel_speed_falloff * speed_ratio) * pace_accel_mult * accel_mult

				# Preserve momentum gracefully when slowing down from sprint to jog
				if current_speed > target_speed + 6.0 and vel_dot > 0.4:
					var decel_step: float = config.natural_deceleration * dt
					var new_speed: float = maxf(target_speed, current_speed - decel_step)
					var blended_dir: Vector2 = vel_dir.lerp(facing, clampf(turn_rate * dt, 0.0, 1.0)).normalized()
					vel = blended_dir * new_speed
				else:
					# Steer velocity toward facing direction (producing realistic speed-dependent turning radius)
					var desired_vel: Vector2 = facing * target_speed
					# Lateral grip pulls existing velocity smoothly onto the facing arc without snapping
					var grip: float = clampf(
						config.lateral_grip_rate * clampf(1.0 + agility_norm * 0.30, 0.78, 1.30) * (1.0 - 0.35 * speed_ratio) * dt,
						0.0,
						1.0
					)
					var aligned_vel: Vector2 = vel.lerp(facing * current_speed, grip) if current_speed > config.stop_speed_threshold else vel
					vel = aligned_vel.move_toward(desired_vel, eff_accel * dt)
		else:
			# Natural deceleration (coasting) preserving momentum
			vel = vel.move_toward(Vector2.ZERO, config.natural_deceleration * dt)
			if vel.length() <= config.stop_speed_threshold:
				vel = Vector2.ZERO

	# 6. Final safety sanitization & state classification
	vel = _sanitize_vec(vel, Vector2.ZERO)
	if vel.length() > config.max_speed_cap:
		vel = vel.normalized() * config.max_speed_cap
	facing = _sanitize_vec(facing, Vector2.RIGHT)
	facing = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.RIGHT

	var final_speed: float = vel.length()
	var next_state: int = PlayerMovementState.classify_state(
		final_speed,
		max_run_speed,
		is_sprinting,
		is_braking,
		is_sharp_turn,
		is_shielding,
		stamina_comp.is_recovering(),
		has_input,
		config
	)

	out.velocity = vel
	out.facing_dir = facing
	out.state = next_state
	out.is_sprinting = is_sprinting
	out.is_braking = is_braking
	out.is_sharp_turn = is_sharp_turn
	out.is_shielding = is_shielding
	out.turn_angle_rad = turn_angle_rad
	out.ball_control_stress = ball_control_stress
	out.max_run_speed = max_run_speed
	out.target_speed = target_speed


static func _sanitize_vec(v: Vector2, fallback: Vector2) -> Vector2:
	if is_nan(v.x) or is_nan(v.y) or is_inf(v.x) or is_inf(v.y):
		return fallback
	return v
