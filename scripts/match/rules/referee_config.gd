class_name RefereeConfig
extends Resource

## Centralized tunable parameters for Phase 7 Modular Referee & Match Rules System.
## Bounded, deterministic thresholds for foul evaluation, cards, advantage, offside,
## and legal set-piece restart spacing.

# Referee timing & advantage
@export var decision_delay_seconds: float = 0.14         # Brief human referee reaction delay before whistle
@export var advantage_window_seconds: float = 1.65       # Max window to evaluate whether advantage materializes
@export var advantage_min_gain_distance: float = 105.0   # Forward gain confirming advantage succeeded
@export var stoppage_banner_duration: float = 1.15       # Display duration for stoppage/card announcements
@export var restart_setup_duration: float = 0.85         # Brief legal set-piece hold before restart execution
@export var half_time_duration: float = 1.60             # Half-time pause before second-half kickoff

# Foul & disciplinary thresholds (bounded, fair, deterministic)
@export var standing_foul_intensity_threshold: float = 0.56
@export var sliding_foul_intensity_threshold: float = 0.44
@export var yellow_card_severity_threshold: float = 0.62
@export var direct_red_severity_threshold: float = 0.88
@export var dangerous_speed_threshold: float = 285.0     # High-speed lunge/slide threshold
@export var from_behind_cos_threshold: float = 0.42      # Alignment confirming challenge from behind
@export var gk_illegal_contact_radius: float = 34.0      # Protected space around ball-holding goalkeeper

# Offside thresholds (FIFA Law 11)
@export var offside_tolerance_units: float = 4.0         # Level-with-second-last-defender tolerance (onside)
@export var offside_active_touch_radius: float = 38.0    # Direct play / attempt to play ball radius
@export var offside_interference_radius: float = 44.0    # Interfering directly with opponent/GK play

# Set-piece legal distances (world units on 2200x1360 pitch)
@export var kickoff_opponent_radius: float = 177.0       # Center circle (165) + 12 clearance
@export var free_kick_wall_distance: float = 148.0       # ~9.15m legal wall stand-off
@export var corner_opponent_min_dist: float = 148.0      # Legal corner stand-off
@export var throw_in_opponent_min_dist: float = 64.0     # Legal throw-in stand-off (~2m+ scaled)
@export var penalty_box_clearance_margin: float = 18.0   # Clearance outside penalty box for non-takers
@export var direct_fk_wall_max_goal_dist: float = 780.0  # Max goal distance to build a defensive wall
