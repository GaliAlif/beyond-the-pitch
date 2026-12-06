class_name TacticalAIConfig
extends Resource

## Centralized tunable parameters for Phase 5 Two-Layer 11v11 Tactical AI.
## Layer A (TeamTacticalAI) updates at ~5 Hz; Layer B (IndividualAI) updates at ~10 Hz;
## steering and action execution remain at match physics frequency via Phases 3 & 4.

# --- Update Scheduling ---
@export var team_update_interval: float = 0.20        # 5 Hz
@export var individual_update_interval: float = 0.10  # 10 Hz

# --- Pressing Coordination ---
@export var max_primary_pressers: int = 2
@export var max_lane_cover_players: int = 2
@export var min_stamina_for_high_press: float = 42.0
@export var min_player_stamina_to_press: float = 22.0
@export var failed_press_behind_margin: float = 75.0
@export var press_trigger_pressure_dist: float = 260.0

# --- Tactical State Zone Thresholds (normalized attacking progress 0..1) ---
@export var build_up_max_x: float = 0.36
@export var final_third_min_x: float = 0.68
@export var high_press_min_x: float = 0.62
@export var low_block_max_x: float = 0.32
@export var transition_window_seconds: float = 2.4
@export var counter_attack_window_seconds: float = 3.2

# --- Dynamic Defensive Line (normalized attacking X 0..1) ---
@export var low_block_line_x: float = 0.16
@export var mid_block_line_x: float = 0.28
@export var high_press_line_x: float = 0.43
@export var build_up_line_x: float = 0.20
@export var attacking_line_x: float = 0.38
@export var final_third_line_x: float = 0.48
@export var counter_attack_line_x: float = 0.30

# --- Anti-Clumping & Spatial Awareness ---
@export var min_teammate_separation: float = 92.0
@export var support_ideal_min_dist: float = 135.0
@export var support_ideal_max_dist: float = 310.0
@export var separation_push_strength: float = 72.0
@export var marking_goal_side_offset: float = 32.0
@export var cover_shadow_offset: float = 34.0
@export var overlap_forward_offset: float = 195.0
@export var underlap_forward_offset: float = 165.0

# --- Action Decision Ranges ---
@export var ai_shoot_range: float = 305.0
@export var ai_pass_pressure_dist: float = 82.0
@export var ai_standing_tackle_range: float = 40.0
@export var ai_sliding_tackle_min_range: float = 42.0
@export var ai_sliding_tackle_max_range: float = 60.0
@export var ai_action_cooldown: float = 0.50
