# BEYOND THE PITCH — Phase 0 Full Architecture Audit & 11v11 Migration Plan

**Date**: 2026-12-03  
**Engine**: Godot `4.4.1.stable.official.49a5bc7b6` (`GL Compatibility`, OpenGL 3.3.0)  
**Audit Scope**: Read-only baseline audit prior to the 11v11 Realism Overhaul (zero game code modified).

---

## 1. Existing Architecture Map

### High-Level Module & Scene Flow

```mermaid
flowchart LR
    subgraph Autoloads["Autoload Singletons (project.godot)"]
        AM[AudioManager]
        SM[SaveManager]
        CM[CareerManager]
        MM[MatchManager]
        GM[GameManager]
    end

    subgraph Scenes["Scene Graph"]
        MENU["scenes/main/main_menu.tscn"]
        CC["scenes/character/character_creation.tscn"]
        DASH["scenes/career/career_dashboard.tscn"]
        MATCH["scenes/match/football_match.tscn"]
        SUM["scenes/match/match_summary.tscn"]
    end

    subgraph MatchRuntime["FootballMatch Subtree (Current 5v5)"]
        MI[MatchInput]
        AI[MatchAIController]
        BALL[MatchBall]
        PL["PlayersLayer (10x MatchFootballer)"]
        HUD["HUDLayer + TouchControls"]
    end

    GM --> MENU
    GM --> CC
    GM --> DASH
    GM --> MATCH
    GM --> SUM
    CM --> SM
    MM --> CM
    MATCH --> MI
    MATCH --> AI
    MATCH --> BALL
    MATCH --> PL
    MATCH --> HUD
```

### Autoload Initialization Order (`project.godot`)
1. `AudioManager` (`res://scripts/autoload/audio_manager.gd`) — BGM + 6-channel SFX pool + `_exit_tree()` cleanup + Dummy driver guard.
2. `SaveManager` (`res://scripts/autoload/save_manager.gd`) — Versioned JSON persistence (`user://career_save.json` + `.bak` recovery).
3. `CareerManager` (`res://scripts/autoload/career_manager.gd`) — Owns active `PlayerData`, `clubs.json`, `training.json`, training/recovery rules, fixtures, and idempotent post-match progression.
4. `MatchManager` (`res://scripts/autoload/match_manager.gd`) — Match lifecycle enum, clock, scoreboard, personal match stats, reward trigger.
5. `GameManager` (`res://scripts/autoload/game_manager.gd`) — Scene navigation, `GameState` enum, runtime InputMap safety fallback.

---

## 2. Existing Gameplay System Inventory

| Category | File | Role & Current State |
| :--- | :--- | :--- |
| **Config & Export** | `project.godot`, `export_presets.cfg` | 1280×720 `canvas_items`, Nearest pixel filter, pixel snapping, GL Compatibility, Windows & Android presets (`tests/*` excluded). |
| **Data** | `data/clubs.json`, `data/training.json` | 8 clubs (ratings 58–74, colors, wages, stadiums), 6 training drills, 2 recovery options. No formations or squad roster data yet. |
| **Player & Stats** | `scripts/player/player_data.gd`, `resources/player/default_player.tres`, `scripts/match/match_stats.gd` | 17 attributes (`1..100`), 10 positions with OVR weights, XP/level-up, news log, single-match rating & reward calculation. |
| **UI & Career** | `scenes/main/main_menu.tscn`, `scenes/character/character_creation.tscn`, `scenes/career/career_dashboard.tscn`, `scenes/ui/attribute_bar.tscn` | Fully functional end-to-end career loop (New/Continue, Character Creation, Profile, 3×2 Training + Recovery, Matchday, News, Save). |
| **Match Engine (5v5)** | `scenes/match/football_match.tscn`, `scripts/match/football_match.gd`, `scenes/match/match_footballer.tscn`, `scripts/match/match_footballer.gd`, `scenes/match/match_ball.tscn`, `scripts/match/match_ball.gd`, `scripts/match/match_ai_controller.gd` | Hardcoded 5v5 entities on a single-screen 1080×560 pitch, 2D ground-only ball with lerp attachment, single-layer 7-state FSM AI. |
| **Input & Touch** | `scripts/match/match_input.gd`, `scenes/ui/touch_controls.tscn`, `scripts/ui/touch_controls.gd`, `scripts/ui/virtual_joystick.gd` | Shared input abstraction unifying keyboard (`WASD`, `SPACE`, `J`, `K`, `L`) and Android touch controls (joystick + 4 buttons). |
| **Match Summary** | `scenes/match/match_summary.tscn`, `scripts/match/match_summary.gd` | Score, rating, MOTM, stat breakdown, idempotent reward display, auto-save, return to dashboard. |
| **Tests** | `tests/test_runner.gd`, `tests/runtime_e2e_qa.tscn`, `tests/runtime_e2e_qa.gd` | 26 headless unit assertions + 50 live windowed OpenGL E2E assertions + 9 automated screenshots. |

---

## 3. Existing Player Spawning Mechanism

Located in `scripts/match/football_match.gd` (`_spawn_teams()`, lines 88–195):
- **Hardcoded 5-slot arrays**: `home_slots` (`GK`, 2× `DEF`, `MID`, `FWD`) and `away_slots` (`GK`, `LB`, `RB`, `CM`, `ST`) use literal viewport pixel coordinates (`Vector2(142, 376)` .. `Vector2(1138, 376)`).
- **Single-player slot mapping**: `_position_to_slot_index(pos)` collapses 10 career positions into 5 integer indices (`0..4`).
- **Uniform AI stats**: Non-user teammates all receive identical flat `home_rating` attributes; all opponents receive flat `away_rating - 2` .. `away_rating + 2`. There are no distinct squad rosters, jersey numbers, player IDs, positional attribute archetypes, formation resources, or bench/substitution slots.
- **Fixed attack direction**: `team_id == 0` always attacks right (`+X`); `team_id == 1` always attacks left (`-X`). There is no configurable attacking direction or halftime side-swap.

---

## 4. Existing Ball Ownership & Physics Implementation

Located in `scripts/match/match_ball.gd` (203 lines) and `scripts/match/match_footballer.gd`:
- **2D ground-only kinematics**: `MatchBall` extends `Node2D` with `velocity: Vector2` and linear deceleration (`GRASS_FRICTION = 310.0 px/s²`). There is no vertical axis (`height` / `vz` / gravity), no lofted flight, no ground bounce, no spin/curve, and no goalpost/crossbar deflection geometry.
- **Sticky ownership**: When `owner_player != null`, `_physics_process()` lerps the ball toward `owner_player.global_position + facing * 17.0` (`delta * 26.0`) and copies `owner_player.velocity`. The ball is effectively attached to the carrier rather than pushed by discrete dribbling touches, trapping, or first-touch error.
- **Boundary handling**: Touchlines and non-goal endlines perform elastic reflections (`BOUNCE_DAMPING = 0.68`) instead of triggering out-of-play rules (throw-ins, corners, goal kicks).
- **Ownership & event hooks**: `set_owner_player()` tracks `last_touch_player`, `previous_touch_player` (for assists), `pending_pass_sender` (for completed pass stats), and `last_kick_was_shot` (for GK save stats), plus `steal_lock_timer` (`0.22s` on pickup, `0.14s` on kick).
- **Collision model**: Ball has no physics collider or player-body deflection; interactions occur exclusively via distance checks (`PICKUP_RADIUS = 23.0`, `TACKLE_RADIUS = 34.0`).

---

## 5. Existing AI Architecture

Located in `scripts/match/match_ai_controller.gd` (334 lines):
- **Single-layer flat FSM**: `enum AIState { IDLE, SUPPORT, CHASE_BALL, DRIBBLE_ATTACK, PASS_OR_SHOOT, DEFEND_GOAL, GOALKEEPER }`.
- **Every-physics-tick execution**: `step_all()` iterates all players on every 60 Hz physics frame, rebuilding `team_0` and `team_1` arrays each tick and running `O(N)` neighbor loops (`_nearest_opponent_distance`, `_compute_separation`, `_find_nearest_ai_outfielder`) per player — total `O(N²)` per physics step (negligible at `N = 10`, but wasteful at `N = 22` without spatial caching and staggered tactical intervals).
- **No team tactical layer**: There is no team state (`ATTACKING`, `DEFENDING`, `TRANSITION_ATTACK`, `TRANSITION_DEFENSE`, `PRESSING`, `SET_PIECE`), no dynamic defensive line height, no offside trap, no compactness/width control, and no coordinated pressing triggers or overlapping runs.
- **Single chaser rule**: Only 1 nearest outfielder per team enters `CHASE_BALL`, which prevents full-team swarming, but lacks secondary cover/marking assignments and contextual pressing traps.
- **Simplified Goalkeeper**: `_run_goalkeeper()` tracks predicted ball Y along `line_x = own_goal.x ± 32` and rushes loose balls within `145 px`. Save outcomes are resolved as a single `randf()` check inside `MatchFootballer.try_pickup_ball()` with no reaction delay, dive animation/velocity commitment, parry direction, or rebound spill.

---

## 6. Existing Match State Machine

Located in `scripts/autoload/match_manager.gd` and `scripts/match/football_match.gd`:
- `MatchManager.MatchState`: `IDLE`, `KICKOFF`, `PLAYING`, `GOAL_CELEBRATION`, `PAUSED`, `FULL_TIME`.
- **Orchestration coupling**: `FootballMatch` drives timed banner transitions locally via `_phase_timer: float` and `_pending_full_time_transition: bool`, while `MatchManager` holds the authoritative `state` enum and `elapsed_seconds`.
- **Missing match states**: No `HALF_TIME` (no 1st/2nd half split), no `SET_PIECE` states (`THROW_IN`, `CORNER`, `GOAL_KICK`, `FREE_KICK`, `PENALTY`), no `FOUL` / `OFFSIDE` / `SUBSTITUTION` pause states, and no referee event log.

---

## 7. Existing Input Architecture

Located in `scripts/match/match_input.gd`, `scripts/ui/touch_controls.gd`, `scripts/ui/virtual_joystick.gd`, and `project.godot`:
- **Strength**: Clean shared abstraction (`MatchInput`) cleanly decouples gameplay from PC keyboard vs. Android touch.
- **Current inputs**:
  - Movement: `move_left/right/up/down` (WASD + Arrows) / `VirtualJoystick` (`InputEventScreenTouch` + `InputEventScreenDrag`).
  - Actions: `action_shoot` (`SPACE`), `action_pass` (`J`), `action_sprint` (`K`), `action_tackle` (`L`), `ui_pause` (`ESC`).
  - One-shot action buffer: `ACTION_BUFFER_TIME = 0.14s`.
- **Gaps for 11v11 Realism**:
  - No `action_switch_player` (`Q` / `Tab` on PC, `SWITCH` button on Android).
  - No hold/charge duration tracking (needed for short vs. long/lofted pass, normal vs. power shot, through ball, finesse modifier, standing vs. sliding tackle, ball shielding).
  - No automatic or manual player switching (currently permanently locked to `_user_player`).

---

## 8. Existing Save Data Dependencies

Located in `scripts/autoload/save_manager.gd`, `scripts/player/player_data.gd`, and `scripts/autoload/career_manager.gd`:
- **Format**: JSON at `user://career_save.json` (plus backup `user://career_save.bak`), `SAVE_VERSION = 1`.
- **Top-level schema**: `{ save_version, game, saved_at_unix, player }`.
- **Player schema**: `{ identity, progression, attributes (17 keys), stats (13 keys), news_feed }`.
- **Strict compatibility invariants to preserve**:
  1. `PlayerData.from_dict()` MUST continue loading `save_version = 1` files seamlessly by defaulting any newly added career stats (`interceptions`, `distance_covered`, `saves`, `yellow_cards`, `red_cards`, preferred formation, etc.) to `0` / safe defaults.
  2. `SaveManager` must keep accepting `save_version <= SAVE_VERSION` and reject only `save_version > SAVE_VERSION`.
  3. `CareerManager.apply_match_result(stats)` idempotency (`stats.rewards_applied` + `_applied_match_ids`) MUST remain strictly enforced.
  4. Existing `clubs.json` and `training.json` fields must remain backward-compatible (additive fields only, such as optional `default_formation` / `tactical_style` on clubs).

---

## 9. Existing Technical Debt

1. **Viewport-Locked Pitch Coordinates**: `MatchBall.PITCH_RECT = Rect2(100, 96, 1080, 560)` hardcodes pitch geometry inside `MatchBall` and couples gameplay coordinates directly to the `1280x720` screen size. All entities, AI, and rules depend on `MatchBall.PITCH_RECT`.
2. **Monolithic `MatchFootballer` Action Logic**: Movement, pickup, passing, shooting, tackling, and visual drawing all live in one 333-line `MatchFootballer` script, which will bloat quickly when adding 5 pass types, 5 shot types, 6 defensive actions, stamina/fatigue/balance physics, and animation states.
3. **Permanent Ball Attachment**: Ball ownership bypasses physical dribbling touches and first-touch control, making attributes like `first_touch`, `agility`, `strength`, and `balance` underutilized.
4. **No Spatial Pitch Service**: Goal coordinates, penalty boxes, 6-yard boxes, touchlines, corners, and halfway line are either magic numbers or absent (no penalty-box `Rect2` constants in code).
5. **Unbatched `O(N²)` AI Per Physics Frame**: `MatchAIController` allocates fresh `team_0` / `team_1` arrays every physics tick and computes distances against every player 60 times/second.
6. **Hardcoded 5v5 Team Spawning & Test Coupling**: `tests/runtime_e2e_qa.gd` asserts `players_layer.get_child_count() == 10` (5v5); migrating to 11v11 requires updating runtime E2E assertions cleanly alongside new modular unit/integration/runtime/performance tests while preserving backward-compatible unit tests.
7. **Unused Career Attributes in Match Simulation**: `PlayerData` defines 17 attributes, but `MatchFootballer` currently only wires 8 (`pace`, `shooting`, `passing`, `dribbling`, `tackling`, `stamina`, `composure`, `reflexes`). The remaining 9 (`strength`, `agility`, `first_touch`, `vision`, `decisions`, `positioning`, `marking`, `interceptions`, `handling`) have zero match effect!
8. **Static Single-Frame Sprites**: No animated idle/run/sprint/turn/pass/shoot/tackle/dive/celebrate states; only horizontal flip (`flip_h`).
9. **No Referee / Rules Engine**: No throw-ins, corners, goal kicks, offside evaluation, fouls, free kicks, penalties, or cards.
10. **No Player Switching**: User is locked to one footballer; in 11v11 career/team play, switching (auto on possession/loose ball + manual trigger) is essential for responsive control when out of possession or in full-team mode (with a clean Career "Lock to Pro" vs "Team Control / Switch" option if needed, while fulfilling manual & auto switching requirements).
11. **Single-Track Audio**: Only `bgm_menu.wav` and 7 basic SFX exist; no crowd ambience, post hit, referee double-whistle, or crowd roar on shots/saves.
12. **Flat Test Layout**: All tests live in `tests/` root (`test_runner.gd`, `runtime_e2e_qa.gd`) rather than `tests/unit/`, `tests/integration/`, `tests/runtime/`, `tests/performance/`.

---

## 10. Baseline Measurements (Measured Pre-Overhaul — 2026-12-03)

### Test Baseline
- **Headless Unit Tests (`tests/test_runner.gd`)**: **26 passed, 0 failed** (exit code `0`).
- **Live Runtime E2E (`tests/runtime_e2e_qa.tscn`, OpenGL 3.3 Compatibility)**: **50 passed, 0 failed** (exit code `0`).
- **Headless Main Scene Boot (`--verbose --quit-after 5`)**: **0 errors, 0 warnings, 0 leaked ObjectDB instances, 0 resources in use at exit**.

### 5v5 Performance Baseline (`baseline_perf_probe.gd`, 180-frame live window sample)
| Metric | Default VSync (Windowed) | Uncapped (`--disable-vsync`) |
| :--- | :--- | :--- |
| Active Footballers | 10 (5v5) | 10 (5v5) |
| Wall FPS (180 frames) | **29.8 FPS** (30 Hz display power VSync) | **773.2 FPS** (0.23s for 180 frames) |
| Physics Frame Time | **1.927 ms avg** (`2.603 ms` max) | **0.760 ms avg** |
| Static Memory Peak | **29.39 MB** | **29.39 MB** |
| Peak Scene Nodes | **99** | **99** |
| Peak Engine Objects | **1,572** | **1,572** |
| Orphan Nodes | **0** | **0** |

### Existing Baseline Screenshots (`qa_screenshots/`)
All 9 baseline screenshots captured at `1280×720` (`err=0`):
1. `01_main_menu.png` — Main Menu
2. `02_character_creation.png` — Character Creation
3. `03_career_dashboard_profile.png` — Career Dashboard Profile
4. `04_career_training.png` — Training Ground (3×2 grid + Recovery)
5. `05_career_matchday.png` — Matchday Fixture Preview
6. `06_match_gameplay.png` — 5v5 Top-Down Match Gameplay
7. `07_match_touch_controls.png` — 5v5 Match + Android Touch Controls
8. `08_match_goal_banner.png` — Goal Celebration Banner (`GYF 1 - 0 PBU`)
9. `09_match_summary.png` — Post-Match Summary & Rewards

---

## 11. Risk Assessment & Safe Migration Plan (5v5 → 11v11)

### High-Risk Migration Areas & Mitigations

| Risk | Severity | Impact | Mitigation Strategy |
| :--- | :---: | :--- | :--- |
| **Pitch Space Crowding (22 players in 1080×560)** | **Critical** | 22× `32x32` sprites on a single static `1080x560` screen causes severe visual overlap, cramped passing lanes, and broken offside spacing. | Introduce a dedicated **`PitchGeometry`** resource + **World-Space Pitch (`2200×1360` world units, ~105m×68m proportion)** rendered with crisp 16-bit tiled/procedural pitch canvas, a smooth **Broadcast `Camera2D`** following the ball/user with look-ahead & pitch-edge clamping (plus wide-cam toggle), and a compact **HUD Tactical Minimap** showing all 22 dots + ball! |
| **Ball Physics Decoupling Regressions** | **High** | Moving from sticky lerp ownership to independent physics + dribbling touches can cause players to lose the ball constantly or get stuck oscillating on loose balls. | Keep `MatchBall` API backward-compatible (`owner_player`, `velocity`, `kick`, `reset_to_center`, `goal_entered`) while adding height `z`/`vz`, bounce, trapping, first-touch error, and discrete dribble-touch impulses with clear hysteresis (`control_radius`, `touch_cooldown`, `contest_lock`). |
| **AI CPU Spike at 22 Players (`O(N²)` = 484 pairs/tick)** | **High** | Running full tactical queries every 60 Hz frame could hurt Android 30–60 FPS targets. | Implement **Two-Layer AI**: Layer A (`TeamTacticalAI`) updates at **5 Hz (0.2s)**; Layer B (`IndividualAI`) caches role targets/marks at **10 Hz (0.1s)** and runs lightweight steering at 60 Hz using pre-allocated buffers (zero per-frame array churn). |
| **Offside & Set-Piece Softlocks** | **High** | Incorrect offside timing or unresolvable throw-in/corner/free-kick restarts can freeze a match permanently. | Evaluate offside **exclusively at the exact kick frame** via a pure testable `OffsideEvaluator` (recording `last_pass_offside_candidates`), enforce strict set-piece auto-kick timeout fallbacks (`3.5s` for AI, optional auto-resume safeguard), and unit-test every rule independently. |
| **Career / Save Compatibility Breakage** | **High** | Changing `PlayerData`, `MatchStats`, or `CareerManager` could corrupt existing `save_version = 1` saves or break idempotent rewards. | Only **add** fields with safe defaults; keep `SAVE_VERSION = 1` (or bump to `2` with transparent `v1 -> v2` migration in `SaveManager`); verify `v1` save fixture loads cleanly in automated tests after every phase. |
| **HUD / Touch Controls Clutter on Android** | **Medium** | Adding `SWITCH` button, pass/shot charge gauge, and minimap could crowd small mobile viewports. | Keep `TouchControls` cleanly anchored in bottom corners (`mouse_filter = 2`), add compact 5th button (`SWITCH`) cleanly positioned above the 2×2 action grid, and test both `1280×720` (16:9) and `1000×450` (20:9) viewports. |
| **Player Switching vs. Career RPG Identity** | **Medium** | Career RPG tracks the created player's personal stats (`goals`, `assists`, `passes`, `tackles`), while Phase 8 requires manual/auto player switching. | Clearly distinguish `is_career_pro: bool` (the user's created career character, whose stats feed `CareerManager`) from `is_user_controlled: bool` (whichever teammate the user is currently piloting via auto/manual switch), with a distinct visual indicator on both! |

### Architectural Boundary Decisions
1. **Pitch Coordinate Authority (`scripts/match/pitch_geometry.gd`)**: Single source of truth for pitch rect, goal mouths, penalty areas, 6-yard boxes, center spot, corner arcs, halfway line, and normalized `(0..1, 0..1)` ↔ world-space coordinate conversion (mirrorable for attacking left vs. right!).
2. **Data-Driven Formations (`data/formations.json` + `scripts/match/formation_data.gd`)**: Defines `4-3-3`, `4-4-2`, and `4-2-3-1` in normalized pitch coordinates `[0..1, 0..1]` with explicit role codes (`GK`, `LB`, `LCB`, `RCB`, `RB`, `CDM`, `LCM`, `RCM`, `CAM`, `LW`, `RW`, `ST`, `LST`, `RST`), tactical lines, and phase offsets (attacking/defending/pressing shifts).
3. **Componentized Match Entities**:
   - `MatchTeamRoster` / `MatchPlayerConfig`: Builds deterministic 11-man lineups + 5 bench subs per team with unique `player_id`, jersey number, role-appropriate 17 attributes, and career-pro slot injection.
   - `PlayerMovementComponent`: Pure locomotion physics (acceleration, deceleration, sprint, turning speed/radius, momentum, stamina, fatigue, balance, agility, collision avoidance).
   - `FootballActionSystem`: Unified passing (5 types), shooting (5 types), and defensive actions (6 types) driven by all 17 attributes, pressure, orientation, and distance.
   - `TeamTacticalAI` (Layer A) + `IndividualPlayerAI` (Layer B) + `GoalkeeperAI` (dedicated GK controller).
   - `RefereeSystem`: Modular rules engine (`Goal`, `Kickoff`, `Goal Kick`, `Corner`, `Throw-In`, `Offside`, `Foul`, `Free Kick`, `Penalty`, `Cards`).
   - `PlayerAnimationController`: Procedural 16-bit pixel animation states (idle, run, sprint, turn, pass, shoot, tackle, GK dive, goal celebration) strictly driven by authoritative gameplay state.

---

## 12. Phase 0 Sign-Off

Phase 0 audit is complete. All existing tests pass (26/26 unit, 50/50 E2E), baseline performance is recorded, high-risk dependencies are mapped, and the phased migration roadmap is documented in `docs/REALISM_OVERHAUL_ROADMAP.md`. Ready to proceed sequentially starting with **Phase 1 — 11v11 Match Foundation**.
