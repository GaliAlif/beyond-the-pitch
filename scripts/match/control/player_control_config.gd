class_name PlayerControlConfig
extends Resource

## Tunable configuration for Phase 8 Unified Player Control & Switching.
## Pure data resource; safe for headless unit tests and runtime tuning.

@export var manual_switch_cooldown: float = 0.16
@export var auto_switch_cooldown: float = 0.55
@export var pass_auto_switch_cooldown: float = 0.30

# Hysteresis prevents rapid back-and-forth thrashing during automatic defensive switches
@export var auto_switch_hysteresis_dist: float = 68.0
@export var auto_switch_hysteresis_score: float = 0.22

# Directional manual switch scoring
@export var directional_cone_min_dot: float = 0.22
@export var directional_max_distance: float = 680.0
@export var directional_angle_weight: float = 2.6
@export var directional_distance_weight: float = 1.0
@export var directional_ball_bias_weight: float = 0.45

# Automatic pass-receiver switch scoring
@export var pass_receiver_min_dot: float = 0.38
@export var pass_receiver_max_distance: float = 760.0

# Automatic defensive / loose-ball contest selection
@export var defensive_ball_lead_time: float = 0.28
@export var defensive_urgency_radius: float = 360.0
@export var goal_side_bonus: float = 0.26

# Goalkeeper switching policies
@export var allow_auto_switch_to_gk: bool = false
@export var allow_manual_switch_to_gk: bool = true
@export var gk_manual_box_radius: float = 240.0

# Set-piece interactive aiming & visual feedback
@export var set_piece_aim_turn_speed: float = 2.4
@export var penalty_max_aim_angle_deg: float = 32.0
@export var switch_feedback_duration: float = 0.42
