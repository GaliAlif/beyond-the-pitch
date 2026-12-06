class_name MatchBall
extends Node2D

## Independent 2.5D top-down football entity backed by BallPhysicsComponent,
## BallControlSystem, BallInteractionSystem, and BallPhysicsConfig.
## Preserves full backward-compatible MatchManager and MatchFootballer interfaces.

signal goal_entered(scored_by_home: bool)
signal possession_changed(new_owner: Node)
signal ball_bounced(impact_vz: float, world_pos: Vector2)
signal ball_trapped(player: Node, quality: float)
signal ball_deflected(player: Node, new_velocity: Vector2)
signal post_hit(world_pos: Vector2)
signal ball_out_of_play(boundary_side: String, cross_pos: Vector2, last_touch: Node)
signal pass_launched(passer: Node, ball_pos: Vector2, kick_type: int)

const PITCH_RECT: Rect2 = PitchGeometry.PITCH_RECT
const GOAL_Y_MIN: float = PitchGeometry.GOAL_Y_MIN
const GOAL_Y_MAX: float = PitchGeometry.GOAL_Y_MAX
const GOAL_DEPTH: float = PitchGeometry.GOAL_DEPTH
const BALL_RADIUS: float = 9.0

@export var config: BallPhysicsConfig = null

@onready var _sprite: Sprite2D = $Sprite2D

var physics: BallPhysicsComponent = BallPhysicsComponent.new()
var control: BallControlSystem = BallControlSystem.new()
var presentation: BallPresentationController = BallPresentationController.new()

var last_touch_player: Node = null
var previous_touch_player: Node = null
var pending_pass_sender: Node = null
var last_kick_was_shot: bool = false
var last_kick_type: int = BallTrajectory.KickType.GROUND_PASS
var is_goal_scored: bool = false
var is_active: bool = false

# Ring buffer of recent world positions for subtle readable motion trail on fast kicks
var _trail_points: Array[Vector2] = []
var _trail_heights: Array[float] = []
const MAX_TRAIL_POINTS: int = 8

# Single-source-of-truth compatibility accessors
var velocity: Vector2:
	get:
		return physics.velocity
	set(v):
		physics.velocity = v

var height: float:
	get:
		return physics.height
	set(v):
		physics.height = maxf(0.0, v)

var vertical_velocity: float:
	get:
		return physics.vertical_velocity
	set(v):
		physics.vertical_velocity = v

var spin: Vector3:
	get:
		return physics.spin
	set(v):
		physics.spin = v

var owner_player: Node:
	get:
		return control.owner_player
	set(v):
		control.owner_player = v

var steal_lock_timer: float:
	get:
		return control.contest_lock_timer
	set(v):
		control.contest_lock_timer = maxf(0.0, v)


func _ready() -> void:
	if config == null:
		config = BallPhysicsConfig.new()
	physics.position = global_position
	_update_visuals()


func _physics_process(delta: float) -> void:
	if config == null:
		config = BallPhysicsConfig.new()

	# Sync any external teleport/position assignment cleanly before integrating
	physics.position = global_position

	if not is_active:
		if control.contest_lock_timer > 0.0:
			control.contest_lock_timer = maxf(0.0, control.contest_lock_timer - delta)
		presentation.step(delta, global_position, physics.velocity, physics.height, physics.spin, physics.is_airborne, physics.visual_rotation, last_kick_was_shot)
		_update_visuals()
		return

	# Step independent dribbling control (imparts discrete touches or releases to LOOSE)
	var prev_owner: Node = control.owner_player
	var ctrl_res: Dictionary = control.step_controlled_dribble(physics, delta, config)
	if bool(ctrl_res.get("lost_control", false)) and prev_owner != null:
		possession_changed.emit(null)

	# Integrate independent 2.5D ball kinematics
	var step_events: Dictionary = physics.step(delta, config, not is_goal_scored)
	global_position = physics.position

	if bool(step_events.get("bounced", false)):
		var b_vz: float = float(step_events.get("impact_vz", 0.0))
		presentation.trigger_bounce_impact(global_position, b_vz)
		ball_bounced.emit(b_vz, global_position)

	if bool(step_events.get("hit_post", false)):
		last_kick_was_shot = false
		var p_pos: Vector2 = step_events.get("post_pos", global_position) as Vector2
		presentation.trigger_post_hit(p_pos)
		AudioManager.play_sfx("kick", -4.0)
		post_hit.emit(p_pos)

	if bool(step_events.get("hit_boundary", false)):
		last_kick_was_shot = false
		var b_side: String = str(step_events.get("boundary_side", "none"))
		if b_side != "none":
			var b_pos: Vector2 = step_events.get("boundary_pos", global_position) as Vector2
			ball_out_of_play.emit(b_side, b_pos, last_touch_player)

	var goal_side: int = int(step_events.get("goal_side", 0))
	if goal_side != 0 and not is_goal_scored:
		is_goal_scored = true
		control.release_to_loose(true)
		presentation.trigger_goal_impact(global_position, goal_side > 0)
		goal_entered.emit(goal_side > 0)

	presentation.step(delta, global_position, physics.velocity, physics.height, physics.spin, physics.is_airborne, physics.visual_rotation, last_kick_was_shot)
	_update_visuals()


var _vis_last_pos: Vector2 = Vector2(INF, INF)
var _vis_last_alt: float = -999.0
var _vis_last_scale: float = -1.0
var _vis_last_rot: float = -999.0
var _vis_had_fx: bool = false


func _update_visuals() -> void:
	var alt_changed: bool = absf(presentation.visual_altitude_offset - _vis_last_alt) > 0.05
	var scale_changed: bool = absf(presentation.visual_scale - _vis_last_scale) > 0.002
	var rot_changed: bool = absf(presentation.visual_rotation - _vis_last_rot) > 0.005
	if _sprite != null:
		if alt_changed:
			_sprite.position = Vector2(0.0, presentation.visual_altitude_offset)
		if scale_changed:
			_sprite.scale = Vector2(presentation.visual_scale, presentation.visual_scale)
		if rot_changed:
			_sprite.rotation = presentation.visual_rotation
	var has_fx: bool = (not presentation.trail_points.is_empty()) or (not presentation.bursts.is_empty())
	var pos_changed: bool = global_position.distance_squared_to(_vis_last_pos) > 0.04
	if alt_changed or scale_changed or has_fx or _vis_had_fx or (pos_changed and has_fx):
		queue_redraw()
	_vis_last_pos = global_position
	_vis_last_alt = presentation.visual_altitude_offset
	_vis_last_scale = presentation.visual_scale
	_vis_last_rot = presentation.visual_rotation
	_vis_had_fx = has_fx


func _draw() -> void:
	presentation.draw_on(self, global_position, physics.height, physics.spin, last_kick_was_shot)


func set_owner_player(new_owner: Node, force_clean: bool = true) -> void:
	if new_owner == null or not is_instance_valid(new_owner):
		return
	if config == null:
		config = BallPhysicsConfig.new()

	_handle_pass_and_save_stats_on_acquire(new_owner)
	_register_touch(new_owner)

	var attrs: Dictionary = BallInteractionSystem.extract_player_attrs(new_owner)
	physics.position = global_position
	var trap_res: Dictionary = control.attempt_trap(physics, new_owner, attrs, config, force_clean)
	global_position = physics.position
	possession_changed.emit(control.owner_player)
	ball_trapped.emit(new_owner, float(trap_res.get("quality", 1.0)))


func release_owner() -> void:
	var had_owner: bool = control.owner_player != null
	control.release_to_loose(true)
	if had_owner:
		possession_changed.emit(null)


## Unified Phase 2 kick interface consuming a BallTrajectory dictionary.
func apply_kick_result(traj: Dictionary, kicker: Node) -> void:
	if config == null:
		config = BallPhysicsConfig.new()
	var vel: Vector2 = traj.get("velocity", Vector2.RIGHT * 400.0) as Vector2
	var vz: float = float(traj.get("vz", 0.0))
	var sp: Vector3 = traj.get("spin", Vector3.ZERO) as Vector3
	var is_shot: bool = bool(traj.get("is_shot", false))
	var is_pass: bool = bool(traj.get("is_pass", false))
	last_kick_type = int(traj.get("kick_type", BallTrajectory.KickType.GROUND_PASS))

	var dir_norm: Vector2 = vel.normalized() if vel.length_squared() > 0.001 else Vector2.RIGHT
	_register_touch(kicker)
	control.set_in_flight(0.14)
	last_kick_was_shot = is_shot
	pending_pass_sender = kicker if is_pass else null

	var kicker_pos: Vector2 = (kicker as Node2D).global_position if kicker is Node2D else global_position
	var launch_pos: Vector2 = PitchGeometry.clamp_to_pitch(kicker_pos + dir_norm * 19.0, config.ball_radius)
	physics.position = launch_pos
	global_position = launch_pos
	physics.apply_impulse(vel, vz, sp, 0.0, config)
	presentation.trigger_kick_impact(launch_pos, last_kick_type, is_shot, sp.y)
	possession_changed.emit(null)
	if is_pass and kicker != null and is_instance_valid(kicker):
		pass_launched.emit(kicker, launch_pos, last_kick_type)
	_update_visuals()


## Backward-compatible kick() signature delegating to unified physics impulse.
func kick(
	direction: Vector2,
	power: float,
	kicker: Node,
	is_shot: bool = false,
	is_pass: bool = false,
	vz: float = 0.0,
	spin_vec: Vector3 = Vector3.ZERO
) -> void:
	if direction.length_squared() < 0.001:
		direction = Vector2.RIGHT
	apply_kick_result({
		"velocity": direction.normalized() * power,
		"vz": vz,
		"spin": spin_vec,
		"is_shot": is_shot,
		"is_pass": is_pass,
		"kick_type": BallTrajectory.KickType.NORMAL_SHOT if is_shot else BallTrajectory.KickType.GROUND_PASS
	}, kicker)


## Evaluates a single player attempting to trap/intercept/save this ball.
func try_interact_player(player: Node, rng: RandomNumberGenerator = null, opponents: Array = []) -> Dictionary:
	if not is_active or is_goal_scored or player == null or not is_instance_valid(player):
		return {"action": "none", "quality": 0.0}
	if config == null:
		config = BallPhysicsConfig.new()
	physics.position = global_position

	var outcome: Dictionary = BallInteractionSystem.evaluate_player_ball_contact(
		physics,
		control,
		player,
		last_touch_player,
		pending_pass_sender,
		last_kick_was_shot,
		config,
		rng,
		opponents
	)
	_apply_interaction_outcome(outcome, player)
	return outcome


## Resolves loose-ball recovery, interceptions, deflections, and GK saves across all 22 players.
func process_loose_interactions(all_players: Array[MatchFootballer], rng: RandomNumberGenerator = null) -> Dictionary:
	if not is_active or is_goal_scored or control.owner_player != null:
		return {"action": "none", "player": null, "quality": 0.0}
	if config == null:
		config = BallPhysicsConfig.new()
	physics.position = global_position

	var outcome: Dictionary = BallInteractionSystem.resolve_loose_ball_interactions(
		physics,
		control,
		all_players,
		last_touch_player,
		pending_pass_sender,
		last_kick_was_shot,
		config,
		rng
	)
	var actor: Node = outcome.get("player", null) as Node
	if actor != null:
		_apply_interaction_outcome(outcome, actor)
	return outcome


func _apply_interaction_outcome(outcome: Dictionary, player: Node) -> void:
	var act: String = str(outcome.get("action", "none"))
	if act == "none":
		return
	global_position = physics.position

	match act:
		"trapped", "gk_catch":
			_handle_pass_and_save_stats_on_acquire(player)
			_register_touch(player)
			possession_changed.emit(control.owner_player)
			ball_trapped.emit(player, float(outcome.get("quality", 1.0)))
			if act == "gk_catch":
				AudioManager.play_sfx("pass", -3.0)
				if player.has_method("trigger_action_feedback"):
					var tag: String = "GK_AERIAL" if bool(outcome.get("aerial", false)) else "GK_CATCH"
					player.call("trigger_action_feedback", tag, 0.36)
		"gk_parry":
			if last_kick_was_shot and last_touch_player != null and int(last_touch_player.get("team_id")) != int(player.get("team_id")):
				MatchManager.record_save(bool(player.get("is_career_pro")))
			last_kick_was_shot = false
			pending_pass_sender = null
			_register_touch(player)
			AudioManager.play_sfx("tackle", -2.0)
			if player.has_method("trigger_action_feedback"):
				player.call("trigger_action_feedback", "GK_PARRY", 0.38)
			ball_deflected.emit(player, physics.velocity)
		"deflected":
			last_kick_was_shot = false
			pending_pass_sender = null
			_register_touch(player)
			AudioManager.play_sfx("pass", -5.0)
			ball_deflected.emit(player, physics.velocity)


func _handle_pass_and_save_stats_on_acquire(new_owner: Node) -> void:
	if pending_pass_sender != null and is_instance_valid(pending_pass_sender):
		if pending_pass_sender != new_owner:
			var sender_team: int = int(pending_pass_sender.get("team_id"))
			var receiver_team: int = int(new_owner.get("team_id"))
			if sender_team == receiver_team and bool(pending_pass_sender.get("is_career_pro")):
				MatchManager.record_pass_completed(true)
		pending_pass_sender = null

	if last_kick_was_shot and bool(new_owner.get("is_goalkeeper")):
		if last_touch_player != null and int(last_touch_player.get("team_id")) != int(new_owner.get("team_id")):
			MatchManager.record_save(bool(new_owner.get("is_career_pro")))
	last_kick_was_shot = false


func _register_touch(player: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	if last_touch_player != player:
		if last_touch_player != null and is_instance_valid(last_touch_player):
			if int(last_touch_player.get("team_id")) == int(player.get("team_id")):
				previous_touch_player = last_touch_player
			else:
				previous_touch_player = null
		last_touch_player = player


func get_goal_scorer_info(scored_by_home: bool) -> Dictionary:
	var scoring_team: int = 0 if scored_by_home else 1
	var scorer_name: String = "Home Striker" if scored_by_home else "Away Striker"
	var scorer_is_user: bool = false
	var assister_name: String = ""
	var assister_is_user: bool = false

	if last_touch_player != null and is_instance_valid(last_touch_player):
		if int(last_touch_player.get("team_id")) == scoring_team:
			scorer_name = str(last_touch_player.get("display_name"))
			scorer_is_user = bool(last_touch_player.get("is_career_pro"))
			if previous_touch_player != null and is_instance_valid(previous_touch_player):
				if previous_touch_player != last_touch_player and int(previous_touch_player.get("team_id")) == scoring_team:
					assister_name = str(previous_touch_player.get("display_name"))
					assister_is_user = bool(previous_touch_player.get("is_career_pro"))
		else:
			scorer_name = "Own Goal"

	return {
		"scorer_name": scorer_name,
		"scorer_is_user": scorer_is_user,
		"assister_name": assister_name,
		"assister_is_user": assister_is_user
	}


func get_last_physics_usec() -> int:
	return physics.last_step_usec


func reset_to_center() -> void:
	control.reset()
	physics.reset(PitchGeometry.CENTER_SPOT)
	global_position = PitchGeometry.CENTER_SPOT
	last_touch_player = null
	previous_touch_player = null
	pending_pass_sender = null
	last_kick_was_shot = false
	is_goal_scored = false
	_trail_points.clear()
	_trail_heights.clear()
	presentation.reset()
	_update_visuals()
	possession_changed.emit(null)
