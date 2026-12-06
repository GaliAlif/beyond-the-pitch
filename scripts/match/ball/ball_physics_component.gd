class_name BallPhysicsComponent
extends RefCounted

## Deterministic 2.5D ball kinematics engine:
## Independent horizontal velocity/acceleration, ground friction & rolling drag,
## aerial height/gravity/air drag, bounce energy loss, topspin/backspin/sidespin
## (Magnus effect + bounce coupling), goalpost rebounds, and pitch boundary collisions.

var position: Vector2 = PitchGeometry.CENTER_SPOT
var velocity: Vector2 = Vector2.ZERO
var acceleration: Vector2 = Vector2.ZERO

var height: float = 0.0
var vertical_velocity: float = 0.0

## spin.x = topspin(+) / backspin(-), spin.y = sidespin right(+) / left(-), spin.z = visual roll rate
var spin: Vector3 = Vector3.ZERO

var is_airborne: bool = false
var bounce_count: int = 0
var visual_rotation: float = 0.0
var last_step_usec: int = 0


func reset(pos: Vector2) -> void:
	position = _sanitize_vec2(pos, PitchGeometry.CENTER_SPOT)
	velocity = Vector2.ZERO
	acceleration = Vector2.ZERO
	height = 0.0
	vertical_velocity = 0.0
	spin = Vector3.ZERO
	is_airborne = false
	bounce_count = 0
	visual_rotation = 0.0


func apply_impulse(
	new_velocity: Vector2,
	new_vz: float = 0.0,
	new_spin: Vector3 = Vector3.ZERO,
	initial_height: float = -1.0,
	config: BallPhysicsConfig = null
) -> void:
	var cfg: BallPhysicsConfig = config if config != null else BallPhysicsConfig.new()
	velocity = _sanitize_vec2(new_velocity, Vector2.ZERO).limit_length(cfg.max_horizontal_speed)
	vertical_velocity = clampf(_sanitize_float(new_vz, 0.0), -cfg.max_vertical_speed, cfg.max_vertical_speed)
	spin = Vector3(
		clampf(_sanitize_float(new_spin.x, 0.0), -cfg.max_spin, cfg.max_spin),
		clampf(_sanitize_float(new_spin.y, 0.0), -cfg.max_spin, cfg.max_spin),
		_sanitize_float(new_spin.z, 0.0)
	)
	if initial_height >= 0.0:
		height = clampf(_sanitize_float(initial_height, 0.0), 0.0, cfg.max_height)
	is_airborne = (height > cfg.ground_height_epsilon) or (vertical_velocity > 1.0)
	if is_airborne:
		bounce_count = 0


func apply_deflection(
	normal: Vector2,
	restitution: float,
	added_velocity: Vector2 = Vector2.ZERO,
	added_vz: float = 0.0,
	config: BallPhysicsConfig = null
) -> void:
	var cfg: BallPhysicsConfig = config if config != null else BallPhysicsConfig.new()
	var n: Vector2 = normal.normalized() if normal.length_squared() > 0.0001 else Vector2.RIGHT
	if velocity.dot(n) < 0.0:
		velocity = velocity.bounce(n) * clampf(restitution, 0.1, 1.0)
	else:
		velocity = velocity * clampf(restitution, 0.1, 1.0) + n * 40.0
	velocity = (velocity + added_velocity).limit_length(cfg.max_horizontal_speed)
	if absf(added_vz) > 0.01:
		vertical_velocity = clampf(vertical_velocity + added_vz, -cfg.max_vertical_speed, cfg.max_vertical_speed)
		if vertical_velocity > 1.0:
			is_airborne = true
	# Deflection dampens existing spin cleanly
	spin.x *= 0.5
	spin.y *= 0.5


func step(delta: float, config: BallPhysicsConfig, check_world_bounds: bool = true) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var dt: float = clampf(_sanitize_float(delta, 0.0), 0.0, 0.05)

	var events: Dictionary = {
		"bounced": false,
		"landed": false,
		"stopped": false,
		"hit_post": false,
		"hit_boundary": false,
		"boundary_side": "none", # "top" | "bottom" | "left_end" | "right_end"
		"boundary_pos": Vector2.ZERO,
		"goal_side": 0, # +1 = right goal (Home scores), -1 = left goal (Away scores)
		"impact_vz": 0.0,
		"post_pos": Vector2.ZERO
	}

	if dt <= 0.0:
		last_step_usec = Time.get_ticks_usec() - t0
		return events

	# Sanitize prior state against NaN/Inf
	position = _sanitize_vec2(position, PitchGeometry.CENTER_SPOT)
	velocity = _sanitize_vec2(velocity, Vector2.ZERO).limit_length(config.max_horizontal_speed)
	acceleration = _sanitize_vec2(acceleration, Vector2.ZERO)

	# Determine airborne state
	is_airborne = (height > config.ground_height_epsilon) or (vertical_velocity > 0.5)

	# 1. Horizontal acceleration + Magnus sidespin curve
	var total_accel: Vector2 = acceleration
	var speed: float = velocity.length()
	if speed > 10.0 and absf(spin.y) > 0.01:
		var vel_dir: Vector2 = velocity / speed
		var right_perp := Vector2(-vel_dir.y, vel_dir.x)
		var magnus_scale: float = 1.0 if is_airborne else 0.28
		var speed_factor: float = clampf(speed / 450.0, 0.25, 1.35)
		total_accel += right_perp * (spin.y * config.sidespin_magnus_accel * magnus_scale * speed_factor)

	velocity += total_accel * dt
	acceleration = Vector2.ZERO

	# 2. Drag & friction
	if is_airborne:
		var air_factor: float = maxf(0.0, 1.0 - config.air_drag * dt)
		velocity *= air_factor
		# Vertical kinematics with topspin dip / backspin float
		var eff_gravity: float = config.gravity
		if spin.x > 0.0:
			eff_gravity += spin.x * config.topspin_gravity_factor
		elif spin.x < 0.0:
			eff_gravity = maxf(config.gravity * 0.45, eff_gravity + spin.x * config.backspin_lift_factor)

		vertical_velocity = clampf(vertical_velocity - eff_gravity * dt, -config.max_vertical_speed, cfg_max_vz(config))
		height += vertical_velocity * dt
		if height > config.max_height:
			height = config.max_height
			vertical_velocity = minf(0.0, vertical_velocity)

		# Spin decay in air
		var air_spin_keep: float = maxf(0.0, 1.0 - config.spin_decay_air * dt)
		spin.x *= air_spin_keep
		spin.y *= air_spin_keep
	else:
		height = 0.0
		vertical_velocity = 0.0
		# Ground rolling resistance + linear grass friction
		var roll_factor: float = maxf(0.0, 1.0 - config.rolling_drag * dt)
		velocity *= roll_factor
		velocity = velocity.move_toward(Vector2.ZERO, config.ground_friction * dt)

		var ground_spin_keep: float = maxf(0.0, 1.0 - config.spin_decay_ground * dt)
		spin.x *= ground_spin_keep
		spin.y *= ground_spin_keep

	velocity = velocity.limit_length(config.max_horizontal_speed)

	# 3. Integrate horizontal position
	position += velocity * dt

	# 4. Ground landing & bounce resolution
	if is_airborne and height <= 0.0:
		height = 0.0
		var impact_vz: float = absf(vertical_velocity)
		events["impact_vz"] = impact_vz
		if impact_vz >= config.min_bounce_vz:
			bounce_count += 1
			vertical_velocity = impact_vz * config.bounce_restitution
			# Apply horizontal bounce retention + spin-to-velocity coupling
			var pre_dir: Vector2 = velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.ZERO
			velocity *= config.bounce_horizontal_retention
			if pre_dir.length_squared() > 0.5:
				# Topspin kicks forward; backspin checks/brakes on turf impact
				var forward_impulse: float = spin.x * config.spin_bounce_forward_factor
				var new_speed: float = maxf(0.0, velocity.length() + forward_impulse)
				velocity = pre_dir * new_speed
				var right_perp := Vector2(-pre_dir.y, pre_dir.x)
				velocity += right_perp * (spin.y * config.spin_bounce_lateral_factor)
			spin.x *= 0.58
			spin.y *= 0.65
			events["bounced"] = true
			is_airborne = true
		else:
			vertical_velocity = 0.0
			is_airborne = false
			events["landed"] = true

	# 5. Stopping threshold on ground
	if not is_airborne and velocity.length() < config.stop_speed_threshold:
		if velocity.length_squared() > 0.0:
			events["stopped"] = true
		velocity = Vector2.ZERO
		spin = Vector3.ZERO

	# Visual rotation proportional to ground/air speed & spin
	visual_rotation += (velocity.length() * 0.042 + spin.y * 6.0) * dt

	# 6. Goalposts, goals, and pitch boundary collisions
	if check_world_bounds:
		_resolve_goalposts_and_bounds(config, events)

	last_step_usec = Time.get_ticks_usec() - t0
	return events


func _resolve_goalposts_and_bounds(config: BallPhysicsConfig, events: Dictionary) -> void:
	var pr: Rect2 = PitchGeometry.PITCH_RECT
	var r: float = config.ball_radius

	# Goalpost circle-circle collision (4 posts)
	if height <= config.crossbar_height + 6.0:
		var posts: Array[Vector2] = [
			Vector2(pr.position.x, PitchGeometry.GOAL_Y_MIN),
			Vector2(pr.position.x, PitchGeometry.GOAL_Y_MAX),
			Vector2(pr.end.x, PitchGeometry.GOAL_Y_MIN),
			Vector2(pr.end.x, PitchGeometry.GOAL_Y_MAX)
		]
		var min_dist: float = r + config.goalpost_radius
		for post in posts:
			var diff: Vector2 = position - post
			var dist: float = diff.length()
			if dist > 0.001 and dist < min_dist:
				var normal: Vector2 = diff / dist
				position = post + normal * (min_dist + 0.5)
				apply_deflection(normal, config.goalpost_restitution, Vector2.ZERO, 25.0, config)
				events["hit_post"] = true
				events["post_pos"] = post
				return

	var in_goal_mouth: bool = PitchGeometry.is_in_goal_mouth_y(position.y)
	var under_crossbar: bool = height <= config.crossbar_height

	# Right Goal Line (Home scores when entering right goal mouth under crossbar)
	if position.x > pr.end.x + 3.0:
		if in_goal_mouth and under_crossbar:
			position.x = minf(position.x, pr.end.x + PitchGeometry.GOAL_DEPTH - r)
			velocity *= 0.25
			vertical_velocity *= 0.25
			events["goal_side"] = 1
			return
		# Crossbar graze if right at crossbar height in goal mouth
		if in_goal_mouth and height <= config.crossbar_height + 12.0:
			position.x = pr.end.x - r
			velocity.x = -absf(velocity.x) * config.goalpost_restitution
			vertical_velocity = absf(vertical_velocity) * 0.55 + 85.0
			is_airborne = true
			events["hit_post"] = true
			events["post_pos"] = Vector2(pr.end.x, position.y)
			return
		position.x = pr.end.x - r
		velocity.x = -absf(velocity.x) * config.boundary_restitution
		events["hit_boundary"] = true
		events["boundary_side"] = "right_end"
		events["boundary_pos"] = Vector2(pr.end.x, position.y)

	# Left Goal Line (Away scores when entering left goal mouth under crossbar)
	if position.x < pr.position.x - 3.0:
		if in_goal_mouth and under_crossbar:
			position.x = maxf(position.x, pr.position.x - PitchGeometry.GOAL_DEPTH + r)
			velocity *= 0.25
			vertical_velocity *= 0.25
			events["goal_side"] = -1
			return
		if in_goal_mouth and height <= config.crossbar_height + 12.0:
			position.x = pr.position.x + r
			velocity.x = absf(velocity.x) * config.goalpost_restitution
			vertical_velocity = absf(vertical_velocity) * 0.55 + 85.0
			is_airborne = true
			events["hit_post"] = true
			events["post_pos"] = Vector2(pr.position.x, position.y)
			return
		position.x = pr.position.x + r
		velocity.x = absf(velocity.x) * config.boundary_restitution
		events["hit_boundary"] = true
		events["boundary_side"] = "left_end"
		events["boundary_pos"] = Vector2(pr.position.x, position.y)

	# Top & bottom touchlines
	if position.y < pr.position.y + r:
		position.y = pr.position.y + r
		velocity.y = absf(velocity.y) * config.boundary_restitution
		events["hit_boundary"] = true
		events["boundary_side"] = "top"
		events["boundary_pos"] = Vector2(position.x, pr.position.y)
	elif position.y > pr.end.y - r:
		position.y = pr.end.y - r
		velocity.y = -absf(velocity.y) * config.boundary_restitution
		events["hit_boundary"] = true
		events["boundary_side"] = "bottom"
		events["boundary_pos"] = Vector2(position.x, pr.end.y)


static func cfg_max_vz(config: BallPhysicsConfig) -> float:
	return config.max_vertical_speed


static func _sanitize_float(val: float, fallback: float) -> float:
	if is_nan(val) or is_inf(val):
		return fallback
	return val


static func _sanitize_vec2(v: Vector2, fallback: Vector2) -> Vector2:
	if is_nan(v.x) or is_inf(v.x) or is_nan(v.y) or is_inf(v.y):
		return fallback
	return v
