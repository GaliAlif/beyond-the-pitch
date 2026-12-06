# BEYOND THE PITCH

> *Every Legend Starts Somewhere.*

A 16-bit top-down **11v11 football career simulation RPG** built with **Godot 4.4.1** (`GL Compatibility`) and **typed GDScript** targeting **Windows PC** and **Android** (landscape).

**Current Approved Checkpoint:** **Phases 1–12 Officially Approved** (`26/26` automated test suites, `966/966` assertions, `0` errors, `0` warnings, `0` shutdown leaks, `SaveManager.SAVE_VERSION = 1`).

---

## Implemented Systems (Approved Phases 1–12)

- **Main Menu & Character Creation**: New Career, Continue Career (save summary preview), custom name/age/nationality, all 10 positions (`ST`, `LW`, `RW`, `CAM`, `CM`, `CDM`, `CB`, `LB`, `RB`, `GK`), preferred foot, and position-weighted Overall Rating (OVR).
- **11v11 Match Engine (`2200×1360` World Pitch)**: `PitchGeometry`, `FormationData` (`4-3-3`, `4-4-2`, `4-2-3-1`), `TeamRoster`, smooth clamped `Camera2D` (Standard & Wide view), and `TacticalMinimap`.
- **Advanced 2.5D Ball Physics**: Independent gravity, turf friction, Magnus spin curves, ground bounces, goalpost/crossbar deflections, first-touch trapping, and discrete dribbling touches.
- **Realistic Responsive Player Movement**: Shared `PlayerMovementComponent` across all 22 players with acceleration curves, braking, speed-dependent turning radius, shielding, and stamina/fatigue hysteresis.
- **Unified Football Action System**: Ground/Driven/Lofted/Through/One-Touch passes, Normal/Power/Finesse/Charged/First-Time shots, Standing & Sliding tackles, Passing-lane interceptions, Shoulder challenges, and Loose-ball contests.
- **Two-Layer Tactical AI & Specialized Goalkeeper AI**: 9 team tactical states (`Layer A`), role-aware individual AI (`Layer B`), and dedicated `GoalkeeperAI` (angle bisection, 2.5D trajectory interception, diving/parrying, rebound recovery, tactical distribution).
- **Modular Referee & Match Rules**: 11 explicit match flow states, deterministic foul/card detection (yellow, 2nd-yellow, direct red, dismissals), FIFA Law 11 offside tracking, advantage rule, and all 7 legal set-piece restarts.
- **Unified Player Control & Switching**: Manual nearest/directional switching (`Q`/`Tab` + Android `SWITCH` button), smart auto-switching, interactive set-piece aiming, and Spectator Mode on red-card dismissal.
- **16-Bit Animation & Match Presentation**: Shared `TEXTURE_FILTER_NEAREST` sprite sheets across 22 players + on-pitch referee, ball FX trails/impacts, and contextual goal celebrations.
- **Career Integration & Club Management**: Match ratings (`MatchRatingSystem`), potential-capped development, manager confidence/reputation/objectives/milestones, persistent idempotent match rewards, **Transfer Market** (`8 clubs × 16 players = 128` deterministic listings), **Contract Management**, **Multi-Stage Permanent Negotiations** (`transaction_id`-idempotent), and **Squad Management** inside `CareerDashboard`.
- **Versioned JSON Persistence (`SAVE_VERSION = 1`)**: Saves to `user://career_save.json` with automatic `.bak` backup recovery, legacy v1 compatibility, and future-version rejection.

---

## Running & Testing in Godot 4.4.1

1. Open **Godot 4.4.1** and load `project.godot`.
2. Press **F5** to launch from `res://scenes/main/main_menu.tscn`.
3. Run baseline or Phase 12 headless tests:
   ```powershell
   godot --headless --path . --script res://tests/test_runner.gd
   godot --headless --path . --script res://tests/unit/test_phase12_management.gd
   ```
4. See [docs/REALISM_OVERHAUL_QA_REPORT.md](docs/REALISM_OVERHAUL_QA_REPORT.md) and [docs/PROJECT_HEALTH_AUDIT_PHASE12.md](docs/PROJECT_HEALTH_AUDIT_PHASE12.md) for the complete 26-suite verification catalog and architecture audit.
