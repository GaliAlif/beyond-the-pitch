class_name BallControlSystem
extends RefCounted

## Manages independent ball ownership, trapping, first touch, discrete physical
## dribbling touches, and loose-ball recovery.
## The ball is NEVER permanently glued to the player; carrier dribbles via physical touches.

enum ControlState {
	LOOSE,
	CONTROLLED,
	CONTESTED,
	IN_FLIGHT
}

var control_state: ControlState = ControlState.LOOSE
var owner_player: Node = null
var contest_lock_timer: float = 0.0
var dribble_touch_timer: float = 0.0
var last_touch_quality: float = 1.0


func reset() -> void:
	control_state = ControlState.LOOSE
	owner_player = null
	contest_lock_timer = 0.0
	dribble_touch_timer = 0.0
	last_touch_quality = 1.0


func validate_ownership() -> bool:
	if owner_player != null and not is_instance_valid(owner_player):
		owner_player = null
		control_state = ControlState.LOOSE
		return false
	if owner_player == null and control_state == ControlState.CONTROLLED:
		control_state = ControlState.LOOSE
	return true


func set_in_flight(lock_time: float = 0.14) -> void:
	owner_player = null
	control_state = ControlState.IN_FLIGHT
	contest_lock_timer = maxf(0.0, lock_time)
	dribble_touch_timer = 0.0


func release_to_loose(clear_lock: bool = true) -> void:
	owner_player = null
	control_state = ControlState.LOOSE
	if clear_lock:
		contest_lock_timer = 0.0
	dribble_touch_timer = 0.0


func compute_first_touch_quality(
	attrs: Dictionary,
	incoming_speed: float,
	incoming_height: float
) -> float:
	var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
	var dribbling: float = clampf(float(attrs.get("dribbling", 55)), 1.0, 100.0)
	var composure: float = clampf(float(attrs.get("composure", 55)), 1.0, 100.0)
	var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)

	var skill: float = (first_touch * 0.48 + dribbling * 0.22 + composure * 0.16 + agility * 0.14) / 100.0
	var speed_difficulty: float = clampf(incoming_speed / 920.0, 0.0, 0.58)
	var height_difficulty: float = clampf(incoming_height / 65.0, 0.0, 0.30)
	return clampf(0.45 + skill * 0.62 - speed_difficulty * 0.42 - height_difficulty * 0.35, 0.18, 1.0)


## Attempts to trap an incoming or loose ball physically, applying a cushioned first-touch
## impulse instead of gluing the ball onto the player.
func attempt_trap(
	physics: BallPhysicsComponent,
	player: Node,
	attrs: Dictionary,
	config: BallPhysicsConfig,
	force_clean: bool = false
) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"trapped": false, "quality": 0.0}

	var is_gk: bool = bool(player.get("is_goalkeeper"))
	var max_h: float = config.gk_reach_height if is_gk else config.trap_max_height
	if not force_clean and physics.height > max_h:
		return {"trapped": false, "quality": 0.0}

	var incoming_speed: float = physics.velocity.length()
	var quality: float = 1.0 if force_clean else compute_first_touch_quality(attrs, incoming_speed, physics.height)
	last_touch_quality = quality

	var facing: Vector2 = _safe_facing(player)
	var player_vel: Vector2 = _safe_velocity(player)
	var player_pos: Vector2 = (player as Node2D).global_position

	# Settle ball smoothly onto turf (trapping kills vertical bounce and spin)
	physics.height = 0.0
	physics.vertical_velocity = 0.0
	physics.is_airborne = false
	physics.spin = Vector3.ZERO

	# Physical first-touch cushion: higher quality = tighter pocket; lower quality = heavier knock-on
	var cushion_dist: float = lerpf(27.0, 16.5, quality)
	var desired_pos: Vector2 = PitchGeometry.clamp_to_pitch(player_pos + facing * cushion_dist, config.ball_radius)
	# Nudge ball cleanly toward first-touch spot without warping across huge distances
	var to_pocket: Vector2 = desired_pos - physics.position
	if to_pocket.length() > 14.0:
		physics.position += to_pocket.normalized() * 14.0
	else:
		physics.position = desired_pos

	var residual_speed: float = incoming_speed * lerpf(0.28, 0.08, quality)
	var touch_vel: Vector2 = player_vel * 0.92 + facing * (residual_speed + 24.0)
	physics.velocity = touch_vel.limit_length(config.max_horizontal_speed)

	owner_player = player
	control_state = ControlState.CONTROLLED
	contest_lock_timer = config.contest_lock_time
	dribble_touch_timer = config.dribble_touch_interval * 0.65

	return {
		"trapped": true,
		"quality": quality,
		"heavy_touch": quality < 0.42
	}


## Steps independent dribbling touches while a player holds possession.
## The ball continues to be integrated by BallPhysicsComponent; the carrier imparts
## discrete physical touches to keep it in their stride, or loses control if separated.
func step_controlled_dribble(
	physics: BallPhysicsComponent,
	delta: float,
	config: BallPhysicsConfig
) -> Dictionary:
	var result: Dictionary = {"dribble_touched": false, "lost_control": false}
	if contest_lock_timer > 0.0:
		contest_lock_timer = maxf(0.0, contest_lock_timer - delta)
	if dribble_touch_timer > 0.0:
		dribble_touch_timer = maxf(0.0, dribble_touch_timer - delta)

	validate_ownership()
	if owner_player == null:
		if control_state == ControlState.IN_FLIGHT and not physics.is_airborne and physics.velocity.length() < 90.0:
			control_state = ControlState.LOOSE
		return result

	var carrier: Node2D = owner_player as Node2D
	var dist: float = carrier.global_position.distance_to(physics.position)

	# If ball bounced too high or moved past max control distance, it transitions to LOOSE!
	if dist > config.dribble_max_control_distance or physics.height > config.trap_max_height:
		release_to_loose(false)
		result["lost_control"] = true
		return result

	var facing: Vector2 = _safe_facing(owner_player)
	var carrier_vel: Vector2 = _safe_velocity(owner_player)
	var carrier_speed: float = carrier_vel.length()
	var dribble_raw: Variant = owner_player.get("dribbling_attr")
	var agility_raw: Variant = owner_player.get("agility_attr")
	var sprinting_raw: Variant = owner_player.get("is_sprinting")
	var shielding_raw: Variant = owner_player.get("is_shielding")
	var stress_raw: Variant = owner_player.get("last_turn_stress")
	var dribble_attr: float = clampf(float(dribble_raw) if dribble_raw != null else 55.0, 1.0, 100.0)
	var agility_attr: float = clampf(float(agility_raw) if agility_raw != null else 55.0, 1.0, 100.0)
	var carrier_sprinting: bool = (sprinting_raw == true)
	var carrier_shielding: bool = (shielding_raw == true)
	var turn_stress: float = clampf(float(stress_raw) if stress_raw != null else 0.0, 0.0, 1.5)

	# Ideal dribble pocket slightly ahead of stride (scales with speed, sprinting, shielding, and dribbling)
	var lead: float = config.dribble_lead_distance + clampf(carrier_speed * 0.032, 0.0, 9.5) - (dribble_attr * 0.04)
	if carrier_shielding:
		lead = maxf(10.5, lead * 0.68)
	elif carrier_sprinting:
		lead += lerpf(7.5, 2.2, dribble_attr / 100.0)

	var pocket: Vector2 = PitchGeometry.clamp_to_pitch(carrier.global_position + facing * lead, config.ball_radius)
	var offset: Vector2 = pocket - physics.position
	var offset_dist: float = offset.length()

	# High turn stress during sharp cuts makes the ball resist instant recapture (lower dribbling -> wider drift / loose ball)
	var dribble_skill: float = clampf((dribble_attr * 0.65 + agility_attr * 0.35) / 100.0, 0.0, 1.0)
	var touch_trigger_dist: float = 14.0 + turn_stress * lerpf(24.0, 2.5, dribble_skill)

	# Heavy miscontrol during an over-aggressive sprint cut by a low-dribbling carrier:
	# a clumsy heavy touch pushes the ball along its prior momentum, naturally triggering loose-ball separation.
	if not carrier_shielding and turn_stress > 0.45 and dribble_skill < 0.58:
		var miscontrol_factor: float = clampf((turn_stress - 0.40) * (1.0 - dribble_skill / 0.58), 0.0, 1.0)
		var roll_dir: Vector2 = physics.velocity.normalized() if physics.velocity.length_squared() > 1.0 else facing
		var knock_speed: float = maxf(physics.velocity.length(), carrier_speed * 1.02) + 280.0 * miscontrol_factor
		physics.velocity = (roll_dir * knock_speed).limit_length(config.max_horizontal_speed)
		dribble_touch_timer = maxf(dribble_touch_timer, 0.24)
		return result

	# Execute a discrete physical dribble touch when timer elapses or ball drifts out of pocket
	if dribble_touch_timer <= 0.0 or offset_dist > touch_trigger_dist:
		var responsiveness: float = lerpf(5.8, 9.4, dribble_skill)
		if carrier_shielding:
			responsiveness *= 1.18
		elif turn_stress > 0.15:
			responsiveness *= clampf(1.0 - turn_stress * lerpf(0.70, 0.12, dribble_skill), 0.18, 1.0)

		var target_vel: Vector2 = carrier_vel + offset * responsiveness
		var blend_weight: float = 0.72
		if carrier_shielding:
			blend_weight = 0.80
		elif turn_stress > 0.15:
			blend_weight = clampf(0.72 - turn_stress * lerpf(0.55, 0.10, dribble_skill), 0.14, 0.72)

		# Keep ball moving cleanly with slight forward touch momentum (never permanently glued)
		physics.velocity = physics.velocity.lerp(target_vel, blend_weight).limit_length(config.max_horizontal_speed)
		physics.height = 0.0
		physics.vertical_velocity = 0.0
		physics.is_airborne = false

		var interval_mult: float = 1.14 if carrier_sprinting else (0.85 if carrier_shielding else 1.0)
		dribble_touch_timer = lerpf(config.dribble_touch_interval * 1.15, config.dribble_touch_interval * 0.72, dribble_attr / 100.0) * interval_mult
		result["dribble_touched"] = true

	return result


static func _safe_facing(player: Node) -> Vector2:
	var f: Variant = player.get("facing_dir")
	if f is Vector2 and (f as Vector2).length_squared() > 0.001:
		return (f as Vector2).normalized()
	return Vector2.RIGHT


static func _safe_velocity(player: Node) -> Vector2:
	var v: Variant = player.get("velocity")
	if v is Vector2:
		return v as Vector2
	return Vector2.ZERO
