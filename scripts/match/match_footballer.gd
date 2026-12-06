class_name MatchFootballer
extends CharacterBody2D

## Unified footballer entity used by both the user's character and AI players.
## Handles movement, sprinting, stamina, passing, shooting, and tackling.

signal pass_requested(requester: MatchFootballer)
signal tackle_evaluated(challenger: MatchFootballer, victim: MatchFootballer, tackle_result: Dictionary, is_slide: bool)

const USER_TEX: Texture2D = preload("res://assets/sprites/player_user.png")
const HOME_TEX: Texture2D = preload("res://assets/sprites/player_home.png")
const AWAY_TEX: Texture2D = preload("res://assets/sprites/player_away.png")
const GK_TEX: Texture2D = preload("res://assets/sprites/player_gk.png")

const PICKUP_RADIUS: float = 23.0
const TACKLE_RADIUS: float = 34.0
const TACKLE_COOLDOWN_TIME: float = 0.85

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _name_label: Label = $NameLabel

var player_id: String = ""
var shirt_number: int = 1
var display_name: String = "Player"
var team_id: int = 0 # 0 = Home, 1 = Away
var attack_direction: int = 1 # +1 attacks right, -1 attacks left
var formation_slot: int = 0
var is_career_pro: bool = false
var is_user_controlled: bool = false
var is_goalkeeper: bool = false
var is_substitute: bool = false
var is_dismissed: bool = false
var yellow_cards_received: int = 0
var has_red_card: bool = false
var role_tag: String = "MID"
var position_code: String = "CM"
var home_position: Vector2 = PitchGeometry.CENTER_SPOT
var player_data: PlayerData = null

# Modular Phase 3 locomotion component (shared by user & AI)
var movement: PlayerMovementComponent = PlayerMovementComponent.new()
# Modular Phase 9 decoupled 16-bit animation controller (visual only, zero physics authority)
var anim: PlayerAnimationController = PlayerAnimationController.new()
# Shared Phase 4 football action system (injected by FootballMatch; fallback created lazily)
var action_system: FootballActionSystem = null
var _has_ball_visual: bool = false

# Single-source-of-truth compatibility properties backed by PlayerMovementComponent
var facing_dir: Vector2:
	get:
		return movement.facing_dir
	set(v):
		if v.length_squared() > 0.0001:
			movement.facing_dir = v.normalized()

var match_stamina: float:
	get:
		return movement.stamina_component.stamina
	set(v):
		movement.stamina_component.stamina = clampf(v, 0.0, movement.config.max_stamina)

var movement_state: int:
	get:
		return movement.state

var is_sprinting: bool:
	get:
		return movement.is_sprinting

var is_shielding: bool:
	get:
		return movement.is_shielding

var last_turn_stress: float:
	get:
		return movement.last_turn_stress

# Match-effective attributes (1..100, mapped strictly from PlayerData schema)
var pace_attr: int = 60
var shooting_attr: int = 60
var passing_attr: int = 60
var dribbling_attr: int = 60
var first_touch_attr: int = 58
var agility_attr: int = 58
var vision_attr: int = 55
var decisions_attr: int = 55
var strength_attr: int = 55
var tackling_attr: int = 55
var marking_attr: int = 55
var interceptions_attr: int = 55
var stamina_attr: int = 60
var composure_attr: int = 55
var positioning_attr: int = 58
var reflexes_attr: int = 55
var handling_attr: int = 55
var preferred_foot: String = "Right"

# Dynamic state
var tackle_cooldown: float = 0.0
var tackle_lunge_timer: float = 0.0
var tackle_lunge_dir: Vector2 = Vector2.ZERO
var tackle_lunge_speed: float = 240.0
var is_sliding: bool = false
var slide_timer: float = 0.0
var slide_dir: Vector2 = Vector2.ZERO
var slide_speed: float = 0.0
var slide_recovery_timer: float = 0.0
var is_diving: bool = false
var dive_type: int = 0
var dive_dir: Vector2 = Vector2.ZERO
var dive_timer: float = 0.0
var dive_speed: float = 0.0
var dive_recovery_timer: float = 0.0
var dive_reach_bonus: float = 0.0
var dive_height_bonus: float = 0.0
var gk_state_tag: String = "POSITIONING"
var stun_timer: float = 0.0
var pickup_block_timer: float = 0.0
var ai_state: int = 0
var is_pass_target_highlight: bool = false
var action_feedback_timer: float = 0.0
var last_action_tag: String = ""
var charge_display_ratio: float = 0.0
var switch_feedback_timer: float = 0.0
var set_piece_aim_active: bool = false
var set_piece_aim_dir: Vector2 = Vector2.RIGHT
static var _user_chevron_poly: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -21.0), Vector2(-5.5, -28.0), Vector2(5.5, -28.0)
])
var _aim_head_pts: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _last_drawn_facing: Vector2 = Vector2.RIGHT
var _last_drawn_low_sta: bool = false
var _last_drawn_charge: float = 0.0
var _last_drawn_shield: bool = false
var _stride_phase: float = 0.0
var _last_drawn_state: int = PlayerMovementState.State.IDLE
var _base_sprite_pos: Vector2 = Vector2.ZERO


func configure_from_roster(
	entry: TeamRoster.RosterEntry,
	spawn_world_pos: Vector2,
	p_attack_dir: int,
	p_is_user_controlled: bool
) -> void:
	player_id = entry.player_id
	shirt_number = entry.shirt_number
	display_name = entry.display_name
	team_id = entry.team_id
	attack_direction = 1 if p_attack_dir >= 0 else -1
	formation_slot = entry.formation_slot
	is_career_pro = entry.is_career_pro
	is_user_controlled = p_is_user_controlled
	is_goalkeeper = entry.is_goalkeeper
	is_substitute = entry.is_substitute
	role_tag = entry.role
	position_code = entry.position
	home_position = PitchGeometry.clamp_to_pitch(spawn_world_pos, 18.0)
	facing_dir = Vector2(float(attack_direction), 0.0)
	player_data = entry.player_data

	if player_data != null:
		pace_attr = clampi(player_data.pace, 25, 100)
		shooting_attr = clampi(player_data.shooting, 25, 100)
		passing_attr = clampi(player_data.passing, 25, 100)
		dribbling_attr = clampi(player_data.dribbling, 25, 100)
		first_touch_attr = clampi(player_data.first_touch, 25, 100)
		agility_attr = clampi(player_data.agility, 25, 100)
		vision_attr = clampi(player_data.vision, 25, 100)
		decisions_attr = clampi(player_data.decisions, 25, 100)
		strength_attr = clampi(player_data.strength, 25, 100)
		tackling_attr = clampi(player_data.tackling, 25, 100)
		marking_attr = clampi(player_data.marking, 25, 100)
		interceptions_attr = clampi(player_data.interceptions, 25, 100)
		stamina_attr = clampi(player_data.stamina, 25, 100)
		composure_attr = clampi(player_data.composure, 25, 100)
		positioning_attr = clampi(player_data.positioning, 25, 100)
		reflexes_attr = clampi(player_data.reflexes, 25, 100)
		handling_attr = clampi(player_data.handling, 25, 100)
		preferred_foot = player_data.preferred_foot

	movement.reset(Vector2(float(attack_direction), 0.0), 100.0)
	anim.reset(Vector2(float(attack_direction), 0.0), is_goalkeeper)
	global_position = home_position
	_apply_visuals()


func configure(config: Dictionary) -> void:
	player_id = str(config.get("player_id", "legacy_%d" % get_instance_id()))
	shirt_number = int(config.get("shirt_number", 10))
	display_name = str(config.get("name", "Player"))
	team_id = int(config.get("team_id", 0))
	attack_direction = int(config.get("attack_dir", 1 if team_id == 0 else -1))
	formation_slot = int(config.get("formation_slot", 0))
	is_user_controlled = bool(config.get("is_user", false))
	is_career_pro = bool(config.get("is_career_pro", is_user_controlled))
	is_goalkeeper = bool(config.get("is_gk", false))
	is_substitute = bool(config.get("is_substitute", false))
	role_tag = str(config.get("role", "MID"))
	position_code = str(config.get("position", role_tag))
	home_position = config.get("home_pos", PitchGeometry.CENTER_SPOT)
	facing_dir = Vector2(float(attack_direction), 0.0)

	pace_attr = clampi(int(config.get("pace", 60)), 25, 100)
	shooting_attr = clampi(int(config.get("shooting", 60)), 25, 100)
	passing_attr = clampi(int(config.get("passing", 60)), 25, 100)
	dribbling_attr = clampi(int(config.get("dribbling", 60)), 25, 100)
	first_touch_attr = clampi(int(config.get("first_touch", 58)), 25, 100)
	agility_attr = clampi(int(config.get("agility", 58)), 25, 100)
	strength_attr = clampi(int(config.get("strength", 55)), 25, 100)
	tackling_attr = clampi(int(config.get("tackling", 55)), 25, 100)
	marking_attr = clampi(int(config.get("marking", 55)), 25, 100)
	stamina_attr = clampi(int(config.get("stamina", 60)), 25, 100)
	composure_attr = clampi(int(config.get("composure", 55)), 25, 100)
	positioning_attr = clampi(int(config.get("positioning", 58)), 25, 100)
	reflexes_attr = clampi(int(config.get("reflexes", 55)), 25, 100)
	handling_attr = clampi(int(config.get("handling", 55)), 25, 100)

	movement.reset(Vector2(float(attack_direction), 0.0), 100.0)
	anim.reset(Vector2(float(attack_direction), 0.0), is_goalkeeper)
	global_position = home_position
	_apply_visuals()


func _ready() -> void:
	if _sprite != null:
		_base_sprite_pos = _sprite.position
	_apply_visuals()


func _apply_visuals() -> void:
	if _sprite != null:
		PlayerSpriteAnimator.bind_sprite(_sprite, is_goalkeeper, is_career_pro, team_id)
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)

	if _name_label != null:
		var short_label: String = display_name.split(" ")[0]
		if short_label.length() > 10:
			short_label = short_label.substr(0, 10)
		if is_user_controlled:
			_name_label.text = short_label
			_name_label.visible = true
			var col_ctrl: Color = Color(1.0, 0.88, 0.25) if is_career_pro else Color(0.45, 0.98, 0.84)
			_name_label.add_theme_color_override("font_color", col_ctrl)
		elif is_career_pro and not is_dismissed:
			_name_label.text = short_label + "*"
			_name_label.visible = true
			_name_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34, 0.82))
		else:
			_name_label.text = role_tag
			_name_label.visible = is_goalkeeper
			_name_label.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0, 0.8))
	queue_redraw()


func set_pass_target_highlight(active: bool) -> void:
	if is_pass_target_highlight != active:
		is_pass_target_highlight = active
		queue_redraw()


func trigger_switch_feedback(duration: float = 0.42) -> void:
	switch_feedback_timer = maxf(0.0, duration)
	queue_redraw()


func set_set_piece_aim(active: bool, aim_dir: Vector2) -> void:
	var changed: bool = (set_piece_aim_active != active)
	set_piece_aim_active = active
	if aim_dir.length_squared() > 0.001:
		var n: Vector2 = aim_dir.normalized()
		if set_piece_aim_dir.distance_squared_to(n) > 0.0004:
			changed = true
		set_piece_aim_dir = n
	if changed:
		queue_redraw()


func _draw() -> void:
	if is_user_controlled:
		# Crisp selection ring under user-controlled player (gold for Career Pro, cyan-mint for switched teammate)
		var ring_col: Color = Color(0.99, 0.84, 0.22, 0.92) if is_career_pro else Color(0.34, 0.96, 0.78, 0.94)
		if is_sliding:
			ring_col = Color(1.0, 0.42, 0.28, 0.96)
		elif match_stamina <= 24.0:
			ring_col = Color(0.98, 0.45, 0.32, 0.92)
		elif movement.state == PlayerMovementState.State.BRAKING:
			ring_col = Color(1.0, 0.62, 0.24, 0.94)
		elif movement.state == PlayerMovementState.State.TURNING:
			ring_col = Color(0.38, 0.88, 1.0, 0.94)
		draw_arc(Vector2(0, 10), 16.0, 0.0, TAU, 20, ring_col, 2.5)
		var dir_n: Vector2 = facing_dir.normalized()
		draw_line(dir_n * 14.0, dir_n * 24.0, ring_col, 2.5)
		# Overhead selection chevron triangle for crisp 16-bit readability in dense 11v11 play
		draw_colored_polygon(_user_chevron_poly, ring_col)
		if switch_feedback_timer > 0.0:
			var t_sw: float = clampf(switch_feedback_timer / 0.42, 0.0, 1.0)
			var pulse_r: float = lerpf(28.0, 17.0, t_sw)
			var pulse_col: Color = Color(1.0, 0.95, 0.48, t_sw * 0.90)
			draw_arc(Vector2(0, 10), pulse_r, 0.0, TAU, 22, pulse_col, 2.6)
		if set_piece_aim_active and set_piece_aim_dir.length_squared() > 0.01:
			var aim_n: Vector2 = set_piece_aim_dir.normalized()
			var aim_col: Color = Color(1.0, 0.92, 0.32, 0.95)
			var aim_start: Vector2 = aim_n * 22.0
			var aim_end: Vector2 = aim_n * 116.0
			draw_dashed_line(aim_start, aim_end, aim_col, 2.6, 8.0)
			var perp: Vector2 = Vector2(-aim_n.y, aim_n.x)
			_aim_head_pts[0] = aim_end + aim_n * 10.0
			_aim_head_pts[1] = aim_end - aim_n * 4.0 + perp * 6.5
			_aim_head_pts[2] = aim_end - aim_n * 4.0 - perp * 6.5
			draw_colored_polygon(_aim_head_pts, aim_col)
		if charge_display_ratio > 0.04:
			var charge_col: Color = Color(0.28, 0.94, 0.56, 0.95) if charge_display_ratio < 0.78 else Color(1.0, 0.36, 0.28, 0.96)
			draw_arc(Vector2(0, 10), 21.0, -PI * 0.5, -PI * 0.5 + TAU * charge_display_ratio, 20, charge_col, 3.0)
	elif is_career_pro and not is_dismissed:
		# Subtle Career Pro identity ring when user is controlling a teammate
		draw_arc(Vector2(0, 10), 15.0, 0.0, TAU, 18, Color(0.98, 0.82, 0.28, 0.58), 1.8)
		if is_pass_target_highlight:
			draw_arc(Vector2(0, 10), 19.0, 0.0, TAU, 18, Color(0.32, 0.95, 0.62, 0.85), 2.0)
	elif is_pass_target_highlight:
		draw_arc(Vector2(0, 10), 15.0, 0.0, TAU, 18, Color(0.32, 0.95, 0.62, 0.85), 2.0)

	if is_diving:
		var d_ang: float = dive_dir.angle()
		var d_col: Color = Color(0.28, 0.92, 1.0, 0.94) if dive_type == GoalkeeperAI.SaveAction.DIVE_HIGH else Color(1.0, 0.84, 0.25, 0.94)
		draw_arc(Vector2(0, 10), 24.0, d_ang - 0.95, d_ang + 0.95, 18, d_col, 3.4)
		draw_line(Vector2(0, 10) - dive_dir * 14.0, Vector2(0, 10) + dive_dir * 26.0, d_col, 2.8)
	elif is_sliding:
		var s_ang: float = slide_dir.angle()
		draw_arc(Vector2(0, 10), 22.0, s_ang - 0.85, s_ang + 0.85, 16, Color(1.0, 0.48, 0.25, 0.92), 3.2)
		draw_line(Vector2(0, 10) - slide_dir * 16.0, Vector2(0, 10) + slide_dir * 20.0, Color(1.0, 0.78, 0.35, 0.85), 2.5)
	elif tackle_lunge_timer > 0.0:
		draw_arc(Vector2(0, 10), 19.0, 0.0, TAU, 16, Color(1.0, 0.45, 0.35, 0.85), 2.2)

	if action_feedback_timer > 0.0:
		var fb_col: Color = Color(0.38, 0.94, 0.98, 0.88)
		if last_action_tag == "DUEL":
			fb_col = Color(1.0, 0.72, 0.26, 0.88)
		elif last_action_tag == "INTERCEPT" or last_action_tag == "GK_CATCH":
			fb_col = Color(0.34, 0.96, 0.62, 0.92)
		elif last_action_tag == "GK_PARRY":
			fb_col = Color(1.0, 0.76, 0.24, 0.94)
		elif last_action_tag == "GK_AERIAL":
			fb_col = Color(0.35, 0.86, 1.0, 0.94)
		elif last_action_tag == "CONTEST":
			fb_col = Color(0.95, 0.52, 0.98, 0.88)
		elif last_action_tag == "YELLOW_CARD":
			fb_col = Color(1.0, 0.86, 0.12, 0.96)
		elif last_action_tag == "RED_CARD":
			fb_col = Color(0.98, 0.20, 0.20, 0.96)
		draw_arc(Vector2(0, 10), 21.0, 0.0, TAU, 18, fb_col, 2.2)

	# Crisp 16-bit referee card indicator above player when booked or sent off
	if has_red_card:
		draw_rect(Rect2(10.0, -28.0, 7.0, 10.0), Color(0.95, 0.16, 0.16, 0.98), true)
		draw_rect(Rect2(10.0, -28.0, 7.0, 10.0), Color(0.1, 0.05, 0.05, 0.95), false, 1.0)
	elif yellow_cards_received > 0:
		draw_rect(Rect2(10.0, -28.0, 7.0, 10.0), Color(1.0, 0.86, 0.14, 0.98), true)
		draw_rect(Rect2(10.0, -28.0, 7.0, 10.0), Color(0.15, 0.12, 0.04, 0.95), false, 1.0)

	if is_shielding:
		var back_angle: float = (-facing_dir).angle()
		draw_arc(Vector2(0, 10), 19.0, back_angle - 0.95, back_angle + 0.95, 14, Color(0.35, 0.84, 1.0, 0.88), 2.6)


func step_movement(
	move_dir: Vector2,
	want_sprint: bool,
	has_ball: bool,
	delta: float,
	want_shield: bool = false
) -> void:
	if is_dismissed:
		velocity = Vector2.ZERO
		anim.step(delta, movement.state, Vector2.ZERO, movement.last_max_run_speed, facing_dir, false, is_goalkeeper, true, false, 0.0, false, 0, Vector2.ZERO, 0.0, gk_state_tag)
		return
	_has_ball_visual = has_ball
	if tackle_cooldown > 0.0:
		tackle_cooldown = maxf(0.0, tackle_cooldown - delta)
	if pickup_block_timer > 0.0:
		pickup_block_timer = maxf(0.0, pickup_block_timer - delta)
	if action_feedback_timer > 0.0:
		action_feedback_timer = maxf(0.0, action_feedback_timer - delta)
		if action_feedback_timer <= 0.0:
			queue_redraw()
	if switch_feedback_timer > 0.0:
		switch_feedback_timer = maxf(0.0, switch_feedback_timer - delta)
		queue_redraw()

	if dive_timer > 0.0:
		dive_timer = maxf(0.0, dive_timer - delta)
		is_diving = dive_timer > 0.0
		dive_speed = maxf(45.0, dive_speed - 640.0 * delta)
		velocity = dive_dir * dive_speed
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		if not is_diving:
			dive_reach_bonus = 0.0
			dive_height_bonus = 0.0
		_update_locomotion_visuals(delta)
		queue_redraw()
		return

	if dive_recovery_timer > 0.0:
		dive_recovery_timer = maxf(0.0, dive_recovery_timer - delta)
		dive_reach_bonus = 0.0
		dive_height_bonus = 0.0
		velocity = velocity.move_toward(Vector2.ZERO, 680.0 * delta)
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		_update_locomotion_visuals(delta)
		return

	if slide_timer > 0.0:
		slide_timer = maxf(0.0, slide_timer - delta)
		is_sliding = slide_timer > 0.0
		slide_speed = maxf(60.0, slide_speed - 560.0 * delta)
		velocity = slide_dir * slide_speed
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		_update_locomotion_visuals(delta)
		queue_redraw()
		return

	if slide_recovery_timer > 0.0:
		slide_recovery_timer = maxf(0.0, slide_recovery_timer - delta)
		velocity = velocity.move_toward(Vector2.ZERO, 620.0 * delta)
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		_update_locomotion_visuals(delta)
		return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		velocity = velocity.move_toward(Vector2.ZERO, 480.0 * delta)
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		_update_locomotion_visuals(delta)
		return

	if tackle_lunge_timer > 0.0:
		tackle_lunge_timer = maxf(0.0, tackle_lunge_timer - delta)
		velocity = tackle_lunge_dir * tackle_lunge_speed
		move_and_slide()
		_clamp_to_pitch()
		movement.sync_external_velocity(velocity)
		_update_locomotion_visuals(delta)
		queue_redraw()
		return

	movement.step(
		move_dir,
		want_sprint,
		has_ball,
		want_shield,
		pace_attr,
		agility_attr,
		strength_attr,
		stamina_attr,
		dribbling_attr,
		is_goalkeeper,
		delta
	)
	velocity = movement.velocity
	move_and_slide()
	_clamp_to_pitch()
	movement.sync_external_velocity(velocity)
	_update_locomotion_visuals(delta)


func _update_locomotion_visuals(delta: float) -> void:
	anim.step(
		delta,
		movement.state,
		velocity,
		movement.last_max_run_speed,
		facing_dir,
		_has_ball_visual,
		is_goalkeeper,
		is_dismissed,
		is_sliding,
		tackle_lunge_timer,
		is_diving,
		dive_type,
		dive_dir,
		dive_recovery_timer,
		gk_state_tag
	)
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)

	var need_redraw: bool = false
	if is_shielding != _last_drawn_shield:
		_last_drawn_shield = is_shielding
		need_redraw = true
	if is_user_controlled:
		var low_sta: bool = match_stamina <= 24.0
		if (
			movement.state != _last_drawn_state
			or low_sta != _last_drawn_low_sta
			or absf(charge_display_ratio - _last_drawn_charge) > 0.015
			or facing_dir.distance_squared_to(_last_drawn_facing) > 0.0025
		):
			_last_drawn_state = movement.state
			_last_drawn_low_sta = low_sta
			_last_drawn_charge = charge_display_ratio
			_last_drawn_facing = facing_dir
			need_redraw = true
	elif is_shielding and facing_dir.distance_squared_to(_last_drawn_facing) > 0.0025:
		_last_drawn_facing = facing_dir
		need_redraw = true
	else:
		_last_drawn_state = movement.state
	if need_redraw:
		queue_redraw()


func set_celebration_visual(state_id: int) -> void:
	if is_dismissed:
		return
	if state_id < 0:
		anim.clear_celebration()
	else:
		anim.set_celebration_state(state_id)
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)


func step_animation_only(delta: float) -> void:
	if is_dismissed:
		return
	_update_locomotion_visuals(delta)


func get_animation_state() -> int:
	return anim.current_state


func get_animation_state_name() -> String:
	return PlayerAnimationState.get_state_name(anim.current_state)


func get_last_movement_usec() -> int:
	return movement.last_step_usec


func _clamp_to_pitch() -> void:
	global_position = PitchGeometry.clamp_to_pitch(global_position, 12.0)


func try_pickup_ball(ball: MatchBall) -> bool:
	if ball == null or not ball.is_active or ball.is_goal_scored:
		return false
	var outcome: Dictionary = ball.try_interact_player(self)
	var act: String = str(outcome.get("action", "none"))
	return act == "trapped" or act == "gk_catch"


func find_best_pass_target(teammates: Array[MatchFootballer], aim_dir: Vector2) -> MatchFootballer:
	var desired_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.05 else facing_dir.normalized()
	var best_target: MatchFootballer = null
	var best_score: float = -9999.0

	for mate in teammates:
		if mate == self or not is_instance_valid(mate):
			continue
		var to_mate: Vector2 = mate.global_position - global_position
		var dist: float = to_mate.length()
		if dist < 24.0 or dist > 620.0:
			continue
		var align: float = desired_dir.dot(to_mate.normalized())
		var score: float = align * 2.2 - (dist / 520.0)
		if score > best_score:
			best_score = score
			best_target = mate
	return best_target


func _get_action_system() -> FootballActionSystem:
	if action_system == null:
		action_system = FootballActionSystem.new()
	return action_system


func trigger_action_feedback(tag: String, duration: float = 0.28) -> void:
	last_action_tag = tag
	action_feedback_timer = duration
	if tag == "INTERCEPT":
		anim.trigger_intercept()
	elif tag == "GK_CATCH" or tag == "GK_AERIAL":
		anim.trigger_gk_save(false, tag == "GK_AERIAL")
	elif tag == "GK_PARRY":
		anim.trigger_gk_save(true, false)
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)
	queue_redraw()


func apply_duel_impulse(push_vel: Vector2, recovery_stun: float, tag: String = "DUEL") -> void:
	velocity = push_vel
	movement.sync_external_velocity(velocity)
	if recovery_stun > 0.0:
		stun_timer = maxf(stun_timer, recovery_stun)
	trigger_action_feedback(tag, 0.32)


func start_gk_dive(
	dir: Vector2,
	speed: float,
	duration: float,
	recovery: float,
	save_action: int,
	reach_bonus: float = 18.0,
	height_bonus: float = 0.0
) -> bool:
	if is_diving or dive_timer > 0.0 or dive_recovery_timer > 0.0:
		return false
	var safe_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	is_diving = true
	dive_type = save_action
	dive_dir = safe_dir
	dive_speed = clampf(speed, 180.0, 620.0)
	dive_timer = clampf(duration, 0.14, 0.55)
	dive_recovery_timer = clampf(recovery, 0.18, 0.75)
	dive_reach_bonus = maxf(0.0, reach_bonus)
	dive_height_bonus = maxf(0.0, height_bonus)
	velocity = dive_dir * dive_speed
	movement.sync_external_velocity(velocity)
	_update_locomotion_visuals(0.0)
	trigger_action_feedback("GK_DIVE", dive_timer + 0.12)
	queue_redraw()
	return true


func perform_pass(
	ball: MatchBall,
	teammates: Array[MatchFootballer],
	aim_dir: Vector2,
	pass_type: int = -1,
	opponents: Array[MatchFootballer] = [],
	charge_ratio: float = 0.0,
	want_sprint: bool = false
) -> bool:
	if ball == null:
		return false

	var sys: FootballActionSystem = _get_action_system()
	var res: Dictionary = sys.execute_pass(
		self, ball, teammates, opponents, aim_dir, charge_ratio, want_sprint, pass_type
	)
	if not bool(res.get("ok", false)):
		if bool(res.get("request_pass", false)) and is_user_controlled:
			pass_requested.emit(self)
		return false

	var traj: Dictionary = res.get("trajectory", {}) as Dictionary
	var vel: Vector2 = traj.get("velocity", facing_dir * 420.0) as Vector2
	facing_dir = vel.normalized() if vel.length_squared() > 0.01 else facing_dir
	pickup_block_timer = 0.24
	var kick_t: int = int(traj.get("kick_type", BallTrajectory.KickType.GROUND_PASS))
	if is_goalkeeper:
		anim.trigger_gk_distribution()
	elif ball.height > 20.0:
		anim.trigger_header()
	else:
		anim.trigger_pass(kick_t)
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)
	MatchManager.record_pass(is_career_pro, false)
	AudioManager.play_sfx("pass")
	ball.apply_kick_result(traj, self)
	return true


func perform_shoot(
	ball: MatchBall,
	aim_dir: Vector2,
	shot_type: int = -1,
	opponents: Array[MatchFootballer] = [],
	charge_ratio: float = 0.25,
	want_sprint: bool = false,
	want_finesse: bool = false
) -> bool:
	if ball == null:
		return false

	var sys: FootballActionSystem = _get_action_system()
	var res: Dictionary = sys.execute_shoot(
		self, ball, opponents, aim_dir, charge_ratio, want_sprint, want_finesse, shot_type
	)
	if not bool(res.get("ok", false)):
		return false

	var traj: Dictionary = res.get("trajectory", {}) as Dictionary
	var vel: Vector2 = traj.get("velocity", Vector2(float(attack_direction), 0.0) * 650.0) as Vector2
	var kick_dir: Vector2 = vel.normalized() if vel.length_squared() > 0.01 else Vector2(float(attack_direction), 0.0)
	facing_dir = kick_dir
	pickup_block_timer = 0.24 if bool(res.get("is_first_time", false)) else 0.28

	var s_kick_t: int = int(traj.get("kick_type", BallTrajectory.KickType.NORMAL_SHOT))
	if ball.height > 22.0:
		anim.trigger_header()
	else:
		anim.trigger_shot(s_kick_t)
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)
	MatchManager.record_shot(is_career_pro, bool(res.get("on_target", false)))
	AudioManager.play_sfx("kick")
	ball.apply_kick_result(traj, self)
	return true


func perform_tackle(
	ball: MatchBall,
	_all_players: Array[MatchFootballer],
	is_slide: bool = false,
	slide_direction: Vector2 = Vector2.ZERO
) -> bool:
	if is_dismissed or ball == null or stun_timer > 0.0 or slide_timer > 0.0 or slide_recovery_timer > 0.0:
		return false

	var sys: FootballActionSystem = _get_action_system()
	var res: Dictionary
	if is_slide:
		res = sys.execute_sliding_tackle(self, ball, slide_direction)
	else:
		res = sys.execute_standing_tackle(self, ball)

	if not bool(res.get("ok", false)):
		# Report illegal challenge on ball-holding goalkeeper directly to Phase 7 FoulDetectionSystem
		if str(res.get("reason", "")) == "goalkeeper_protected":
			var gk_victim: MatchFootballer = ball.owner_player as MatchFootballer
			if gk_victim != null and is_instance_valid(gk_victim):
				tackle_evaluated.emit(self, gk_victim, res, is_slide)
		return false

	tackle_cooldown = float(res.get("cooldown", TACKLE_COOLDOWN_TIME))
	AudioManager.play_sfx("tackle")

	if is_slide:
		slide_dir = res.get("slide_dir", facing_dir) as Vector2
		facing_dir = slide_dir
		slide_speed = float(res.get("slide_speed", 335.0))
		slide_timer = float(res.get("slide_duration", 0.28))
		slide_recovery_timer = float(res.get("recovery_delay", 0.42))
		is_sliding = true
		anim.trigger_tackle(true)
		trigger_action_feedback("SLIDE", 0.35)
	else:
		tackle_lunge_dir = res.get("lunge_dir", facing_dir) as Vector2
		tackle_lunge_speed = float(res.get("lunge_speed", 240.0))
		tackle_lunge_timer = float(res.get("lunge_duration", 0.14))
		anim.trigger_tackle(false)
		trigger_action_feedback("TACKLE", 0.24)

	var outcome: String = str(res.get("outcome", "whiff"))
	var carrier: MatchFootballer = res.get("carrier", null) as MatchFootballer
	var carrier_stun: float = float(res.get("carrier_stun", 0.0))

	if carrier != null and is_instance_valid(carrier):
		tackle_evaluated.emit(self, carrier, res, is_slide)

	if outcome == "won_clean":
		if carrier != null and is_instance_valid(carrier):
			carrier.stun_timer = maxf(carrier.stun_timer, carrier_stun)
			carrier.pickup_block_timer = maxf(carrier.pickup_block_timer, 0.45)
		ball.set_owner_player(self, true)
		MatchManager.record_tackle(is_career_pro)
		return true
	elif outcome == "deflected_loose":
		if carrier != null and is_instance_valid(carrier):
			carrier.stun_timer = maxf(carrier.stun_timer, carrier_stun)
			carrier.pickup_block_timer = maxf(carrier.pickup_block_timer, 0.35)
		var deflect_vel: Vector2 = res.get("deflect_velocity", facing_dir * 220.0) as Vector2
		ball.release_owner()
		ball.physics.apply_impulse(deflect_vel, 35.0, Vector3.ZERO, 0.0, ball.config if ball.config != null else BallPhysicsConfig.new())
		ball.control.contest_lock_timer = 0.14
		MatchManager.record_tackle(is_career_pro)
		return true

	return false


func mark_dismissed() -> void:
	is_dismissed = true
	has_red_card = true
	is_user_controlled = false
	set_piece_aim_active = false
	switch_feedback_timer = 0.0
	velocity = Vector2.ZERO
	anim.step(0.0, movement.state, Vector2.ZERO, movement.last_max_run_speed, facing_dir, false, is_goalkeeper, true, false, 0.0, false, 0, Vector2.ZERO, 0.0, gk_state_tag)
	collision_layer = 0
	collision_mask = 0
	visible = false
	set_physics_process(false)
	queue_redraw()


func reset_to_home() -> void:
	if is_dismissed:
		return
	global_position = home_position
	velocity = Vector2.ZERO
	_has_ball_visual = false
	var next_stamina: float = minf(100.0, match_stamina + 25.0)
	movement.reset(Vector2(float(attack_direction), 0.0), next_stamina)
	anim.reset(Vector2(float(attack_direction), 0.0), is_goalkeeper)
	_stride_phase = 0.0
	if _sprite != null:
		PlayerSpriteAnimator.apply_controller_to_sprite(_sprite, _base_sprite_pos, anim)
	tackle_cooldown = 0.0
	tackle_lunge_timer = 0.0
	is_sliding = false
	slide_timer = 0.0
	slide_recovery_timer = 0.0
	is_diving = false
	dive_type = 0
	dive_dir = Vector2.ZERO
	dive_timer = 0.0
	dive_speed = 0.0
	dive_recovery_timer = 0.0
	dive_reach_bonus = 0.0
	dive_height_bonus = 0.0
	gk_state_tag = "POSITIONING"
	action_feedback_timer = 0.0
	switch_feedback_timer = 0.0
	set_piece_aim_active = false
	charge_display_ratio = 0.0
	stun_timer = 0.0
	pickup_block_timer = 0.0
	queue_redraw()
