class_name FootballActionConfig
extends Resource

## Centralized tunable configuration for Phase 4 Unified Football Action System.
## Shared identically by user-controlled and AI-controlled footballers.

# --- Cooldowns (seconds) ---
@export var pass_cooldown: float = 0.15
@export var shoot_cooldown: float = 0.24
@export var standing_tackle_cooldown: float = 0.78
@export var sliding_tackle_cooldown: float = 1.25
@export var shoulder_challenge_cooldown: float = 0.70
@export var interception_cooldown: float = 0.24

# --- Stamina Costs (0..100 scale) ---
@export var ground_pass_stamina_cost: float = 1.2
@export var driven_pass_stamina_cost: float = 2.0
@export var lofted_pass_stamina_cost: float = 2.6
@export var through_ball_stamina_cost: float = 2.2
@export var normal_shot_stamina_cost: float = 2.5
@export var power_shot_stamina_cost: float = 4.2
@export var finesse_shot_stamina_cost: float = 2.8
@export var standing_tackle_stamina_cost: float = 3.5
@export var sliding_tackle_stamina_cost: float = 7.5
@export var shoulder_challenge_stamina_cost: float = 4.0

# --- Charge Mechanics (Pass & Shot) ---
@export var max_charge_time: float = 0.85
@export var driven_pass_charge_threshold: float = 0.35
@export var lofted_pass_charge_threshold: float = 0.68
@export var power_shot_charge_threshold: float = 0.62
@export var min_charge_power_mult: float = 0.92
@export var max_charge_power_mult: float = 1.26
@export var overcharge_threshold: float = 0.78
@export var overcharge_spread_penalty: float = 1.48

# --- Skill, Body Orientation, Pressure & Weak Foot ---
@export var pressure_radius: float = 82.0
@export var max_pressure_penalty: float = 0.32
@export var body_misalignment_spread_penalty: float = 0.45
@export var body_misalignment_power_penalty: float = 0.14
@export var weak_foot_spread_penalty: float = 1.24
@export var weak_foot_power_penalty: float = 0.91
@export var one_touch_reach: float = 38.0
@export var one_touch_spread_penalty: float = 1.18
@export var high_speed_instability_penalty: float = 0.18

# --- Defending: Standing Tackle, Sliding Tackle, Interception ---
@export var standing_tackle_range: float = 42.0
@export var standing_tackle_arc_cos: float = 0.10
@export var standing_tackle_lunge_speed: float = 240.0
@export var standing_tackle_lunge_duration: float = 0.14
@export var sliding_tackle_range: float = 64.0
@export var sliding_tackle_speed: float = 335.0
@export var sliding_tackle_duration: float = 0.28
@export var sliding_tackle_recovery: float = 0.46
@export var interception_lane_width: float = 32.0
@export var interception_max_reach: float = 44.0
@export var interception_lookahead: float = 0.24
@export var interception_min_ball_speed: float = 180.0

# --- Physical Duels (Shoulder Challenge & Shielding Contest) ---
@export var shoulder_challenge_range: float = 36.0
@export var shielding_contest_range: float = 40.0
@export var duel_loser_stun_time: float = 0.34
@export var duel_winner_recovery_time: float = 0.12
@export var duel_push_velocity: float = 155.0

# --- Loose-Ball Contest ---
@export var loose_contest_reach: float = 32.0
@export var loose_contest_close_tie_margin: float = 0.08
@export var loose_contest_knock_speed: float = 175.0
