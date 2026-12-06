# BEYOND THE PITCH — Realism Overhaul QA Report

**Current Milestone**: Phase 12 — Transfer Market, Contracts & Squad Management (**OFFICIALLY APPROVED** — 2026-12-06)  
**Engine**: Godot `4.4.1.stable.official.49a5bc7b6` (`GL Compatibility`, OpenGL 3.3.0, Intel UHD Graphics)

---

## 0. Phase 12 Final QA Gate & Complete Regression Results (Latest)

| # | Test Suite | Scope | Result | Runtime Logs |
|---:| :--- | :--- | :--- | :--- |
| 1 | `tests/unit/test_phase12_management.gd` | Deterministic 8-club / 128-player Transfer Market, Contracts, Multi-Stage Permanent Negotiations, Squad Management & Active-Match Lock, JSON round-trip & interrupted negotiation recovery | **106 / 106 PASSED** | 0 errors, 0 warnings |
| 2 | `tests/runtime/test_phase12_management_qa.tscn` | Live OpenGL `CareerDashboard` 4-tab UI flow (4 screenshots), disk save/reload, legacy v1 save loading, `save_version = 99` rejection, `.bak` recovery, cross-reload `transaction_id` idempotency, live active-match lock | **48 / 48 PASSED** | 0 errors, 0 warnings |
| 3–14 | All 12 Prior Headless Unit Suites (`test_runner.gd`, Phases 1–11) | Complete headless unit regression across Foundation, Ball Physics, Movement, Actions, Tactical AI, Goalkeeper AI, Referee/Rules, Control/Switching, Animation, Career Integration, and Phase 11 Perf Guards | **513 / 513 PASSED** | 0 errors, 0 warnings |
| 15–26 | All 12 Prior Live OpenGL Runtime Suites (`runtime_e2e_qa`, Phases 1–11) | Live E2E (`50/50`), Phase 1 (`35/35`), Phase 2 (`9/9`), Phase 3 (`24/24`), Phase 4 (`23/23`), Phase 5 (`23/23`), Phase 6 (`23/23`), Phase 7 (`23/23`), Phase 8 (`25/25`), Phase 9 (`23/23`), Phase 10 (`19/19`), Phase 11 Perf Regression (`22/22`, `469.5 FPS` uncapped on battery, `objs=344.7`, `AI=2481µs`, `Pres=28µs`, `HUD=25µs`, `mem_delta=0.00MB`, `orphans=0`) | **299 / 299 PASSED** | 0 errors, 0 warnings |
| — | Main Scene Shutdown (`--verbose --quit-after 15`, Default & Dummy Audio) | Startup & clean resource shutdown | **PASSED (`EXIT=0`)** | 0 leaked ObjectDB, 0 RIDs, 0 orphans |
| — | Static Validator (`113` `.gd`, `5` autoloads, `24` PNGs, `8` WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

- **Exact Grand Total Automated Assertions Passing**: **966 / 966** (**26 / 26 suites**: `619` headless unit assertions across 13 suites + `347` live OpenGL runtime assertions across 13 suites; `0` failed, `0` errors, `0` warnings, `0` shutdown leaks).
- **Final QA Gate Fixes Applied**: Hardened pre-mutation contract term validation inside `TransferNegotiationSystem.complete_transfer()` (strict atomicity) and resolved test-harness setup-isolation / uncapped VSync sampling in `test_phase3`, `test_phase4`, `test_phase8`, `test_phase9`, `test_phase11_perf_regression`, and `runtime_e2e_qa` without weakening any assertion or modifying any Phase 1–11 gameplay script. Full forensic breakdown in `docs/PHASE12_QA_REPORT.md` and `docs/PHASE12_SAVE_COMPATIBILITY.md`.

---

## 0. Phase 11 Test, Profiling & Regression Results (Historical)

| # | Test Suite | Scope | Result | Runtime Logs |
|---:| :--- | :--- | :--- | :--- |
| 1 | `tests/unit/test_phase11_perf_guards.gd` | GK 20 Hz cadence & shot wake-up, AI buffer reuse & attr cache, FootballActionSystem cooldown short-circuit, InterceptionSystem spatial culling, BallPresentationController ellipse buffer reuse, HUD/Referee dirty flags, PitchRenderer baked stands, CareerSync & serialization budgets | **32 / 32 PASSED** | 0 errors, 0 warnings |
| 2 | `tests/performance/test_phase11_perf_regression.tscn` | Live OpenGL 60+ FPS render budget, baked render-object ceiling (`<= 600`), GK cadence ceiling, AI/Ball/Actions/Referee/Presentation/HUD microsecond ceilings, Save/Load budgets, multi-cycle reload zero-leak & zero-orphan stability | **22 / 22 PASSED** | 0 errors, 0 warnings |
| 3 | `tests/unit/test_phase10_career_integration.gd` | Phase 10 career integration & `save_version = 1` unit suite (regression) | **39 / 39 PASSED** | 0 errors, 0 warnings |
| 4 | `tests/runtime/test_phase10_career_qa.tscn` | Live Phase 10 career loop, MatchSummary & reload idempotency QA (regression) | **19 / 19 PASSED** | 0 errors, 0 warnings |
| 5 | `tests/unit/test_phase9_animation.gd` | Phase 9 animation & presentation unit suite (regression) | **62 / 62 PASSED** | 0 errors, 0 warnings |
| 6 | `tests/runtime/test_phase9_presentation_qa.tscn` | Live Phase 9 animation, GK, referee & celebration QA (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 7 | `tests/unit/test_phase8_player_control.gd` | All 20 Phase 8 control & switching categories (regression) | **55 / 55 PASSED** | 0 errors, 0 warnings |
| 8 | `tests/runtime/test_phase8_control_qa.tscn` | Live Phase 8 switching, Career Pro dismissal, Spectator Mode, set-piece aiming (regression) | **25 / 25 PASSED** | 0 errors, 0 warnings |
| 9 | `tests/unit/test_phase7_referee_rules.gd` | All 25 Phase 7 referee & match-rules categories (regression) | **40 / 40 PASSED** | 0 errors, 0 warnings |
| 10 | `tests/runtime/test_phase7_referee_qa.tscn` | Live Phase 7 stoppages, cards, dismissals, offside & 7 restarts (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 11 | `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 Phase 6 goalkeeper AI categories (regression) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| 12 | `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live Phase 6 goalkeeper positioning, dives, parries & counter-attack distribution (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 13 | `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| 14 | `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 15 | `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 16 | `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 17 | `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 18 | `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| 19 | `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| 20 | `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| 21 | `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| 22 | `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| 23 | `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| 24 | `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load → Resize (live OpenGL regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| — | Main Scene Shutdown (`--verbose --quit-after 15`, Dummy & Default Audio) | Startup & clean resource shutdown | **PASSED (exit 0)** | 0 leaked ObjectDB, 0 orphans |
| — | Static Validator (98 `.gd`, 5 autoloads, 24 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Exact Grand Total Automated Assertions Passing**: **812 / 812** (`513` unit assertions across 12 suites + `299` live OpenGL runtime assertions across 12 suites; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 11 Measured Before vs. After Highlights (Desktop `GL Compatibility` — Scenarios D, E & H)
- **Canvas Render Objects (Scenario D / E):** `1,195.2 → 339.1` (**`-71.6%`**) / `1,209.2 → 352.0` (**`-70.9%`**)
- **Live HUD Update (`_update_live_player_hud`, D / E):** `253.1 → 33.4 µs` (**`-86.8%`**) / `258.5 → 27.2 µs` (**`-89.5%`**)
- **Presentation + Referee (`MatchPresentationManager`, D / E):** `101.2 → 21.8 µs` (**`-78.5%`**) / `103.8 → 43.6 µs` (**`-58.0%`**)
- **GoalkeeperAI (D / E):** `89.7 → 56.9 µs` (**`-36.6%`**), updates `423 → 250` (**`-40.9%`**, exact ~20.8 Hz/GK) / `104.7 → 74.5 µs` (**`-28.8%`**)
- **TeamTacticalAI Layer A (D / E):** `571.9 → 400.2 µs` (**`-30.0%`**) / `553.7 → 424.1 µs` (**`-23.4%`**)
- **MatchAIController Max Spike (D / E):** `5,720 → 4,472 µs` (**`-21.8%`**) / `5,274 → 3,933 µs` (**`-25.4%`**)
- **FootballActionSystem (High-Intensity E):** `132.0 → 87.9 µs` (**`-33.4%`**)
- **Engine Physics Process Avg / Max (D):** `6.60 → 5.24 ms` (**`-20.6%`**) / `9.30 → 7.42 ms` (**`-20.2%`**)
- **Long-Session Stability (H — 900 frames, 3 match reloads):** `0.00 MB` RAM growth (`55.32 MB` flat), `0` node growth (`161`), `0` ObjectDB growth (`2,016`), `0` orphan nodes, `-0.04 ms` frame drift.
- **Regression Caught & Fixed During Phase 11 QA:** Initial `0.08 s` possession-flip debounce delayed back-to-back team turnovers in Phase 6 Scenario 9 (`GK COUNTER_ATTACK` distribution). Replaced with `_last_possessing_team` tracking, preserving instant genuine turnover response while still filtering same-team loose-ball bounces (`Phase 6: 23/23`, `Phase 5: 23/23`).
- **Android Validation Status:** No physical Android device or `adb` binary available on this workstation; results above are Windows Desktop `GL Compatibility` simulation. See `docs/PHASE11_ANDROID_PROFILING.md` for static mobile readiness audit and on-device checklist.

---

## 0. Phase 10 Test & Benchmark Results (Historical)

| # | Test Suite | Scope | Result | Runtime Logs |
|---:| :--- | :--- | :--- | :--- |
| 1 | `tests/unit/test_phase10_career_integration.gd` | Transparent rating scenarios (ST/CB/CM/GK/red-card/cameo/spam-guard), match sync (starts/subs/minutes/all stats), bounded development (XP, potential cap, fatigue/energy, form/morale), progression (confidence, reputation, squad status, club objective, milestones), persistent duplicate-reward prevention across save/load, legacy & new `save_version = 1` compatibility, corrupt/future save rejection, sync/save/load perf | **39 / 39 PASSED** | 0 errors, 0 warnings |
| 2 | `tests/runtime/test_phase10_career_qa.tscn` | Live Career → Training → 11v11 Match (Career Pro stat attribution isolation, interception, foul/card, goals) → MatchSummary → Auto-Save & Disk Reload Duplicate Prevention → CareerDashboard Profile & Milestones News (4 screenshots) | **19 / 19 PASSED** | 0 errors, 0 warnings |
| 3 | `tests/unit/test_phase9_animation.gd` | Phase 9 animation & presentation unit suite (regression) | **62 / 62 PASSED** | 0 errors, 0 warnings |
| 4 | `tests/runtime/test_phase9_presentation_qa.tscn` | Live Phase 9 animation, GK, referee & celebration QA (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 5 | `tests/unit/test_phase8_player_control.gd` | All 20 Phase 8 control & switching categories (regression) | **55 / 55 PASSED** | 0 errors, 0 warnings |
| 6 | `tests/runtime/test_phase8_control_qa.tscn` | Live Phase 8 switching, Career Pro dismissal, Spectator Mode, set-piece aiming (regression) | **25 / 25 PASSED** | 0 errors, 0 warnings |
| 7 | `tests/unit/test_phase7_referee_rules.gd` | All 25 Phase 7 referee & match-rules categories (regression) | **40 / 40 PASSED** | 0 errors, 0 warnings |
| 8 | `tests/runtime/test_phase7_referee_qa.tscn` | Live Phase 7 stoppages, cards, dismissals, offside & 7 restarts (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 9 | `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 Phase 6 goalkeeper AI categories (regression) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| 10 | `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live Phase 6 goalkeeper positioning, dives, parries & distribution (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 11 | `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| 12 | `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 13 | `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 14 | `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 15 | `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 16 | `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| 17 | `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| 18 | `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| 19 | `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| 20 | `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| 21 | `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| 22 | `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load → Resize (live OpenGL regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| — | Main Scene Shutdown (`--verbose --quit-after 10`) | Startup & clean resource shutdown | **PASSED (exit 0)** | 0 leaked ObjectDB, 0 orphans |
| — | Static Validator (95 `.gd`, 5 autoloads, 24 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Exact Grand Total Automated Assertions Passing**: **758 / 758** (`481` unit assertions across 11 suites + `277` live OpenGL runtime assertions across 11 suites; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 10 Performance & Save/Load Benchmarks
| Metric | Headless Unit Benchmark | Live OpenGL Career Loop | Status |
| :--- | :---: | :---: | :--- |
| **Match-End Sync (`CareerMatchSync.sync_match_to_career`)** | **73.6 µs avg** (50 runs) | **812 µs** (first live sync; `5.03 ms` incl. JSON disk auto-save) | Instant (< 1 ms compute) |
| **Save to Disk (`SaveManager.save_career`)** | **1.09 ms** | Included in `5.03 ms` post-match auto-save | Fast & atomic with `.bak` |
| **Load from Disk (`SaveManager.load_career`)** | **19.12 ms** (cold) | **2.21 ms** (warm) / **12.11 ms** (cold) | Responsive |
| **Static Memory Peak (Full Career + 11v11 Match + Summary)** | N/A | **70.12 MB** | Clean |
| **Main Scene Shutdown (`--verbose --quit-after 10`)** | N/A | **0 leaked ObjectDB, 0 orphans** | Clean |

### Save System Compatibility Results (`save_version = 1`)
- **Preserved `SaveManager.SAVE_VERSION = 1`**: Zero breaking schema bump required.
- **Legacy pre-Phase-10 v1 saves**: Tested loading JSON missing all Phase 10 fields; preserves 100% of existing identity/attributes/stats and infers deterministic defaults (`starts = matches_played`, `minutes_played = matches_played * 90`, `potential = 84`, `squad_status = "Youth Prospect"`, empty `applied_match_ids` / `unlocked_milestones`, auto-initialized season `club_objective`).
- **New Phase 10 v1 saves**: Full round-trip verified for all 19 new progression, stats, idempotency, objective, and milestone fields.
- **Persistent Duplicate-Reward Prevention**: Verified both on repeat callbacks AND after full disk save + reload + replay of a fresh `MatchStats` instance bearing the same `match_id`.
- **Corrupt / Future-Version Saves**: Verified graceful rejection of invalid JSON and `save_version = 99`, with `.bak` recovery intact.

### Verified Phase 10 Visual QA Screenshots (`phase10_screenshots/`, `1280×720`)
1. `01_dashboard_pre_match.png` — Pre-match CareerDashboard displaying `POT`, `FORM`, `MORALE`, `CONF`, `REP`, `Rotation` squad role, and active Season Club Objective (`0/4`).
2. `02_match_summary_phase10.png` — Post-match `MatchSummary` displaying `★ MAN OF THE MATCH! (STARTER • 90') 9.5 / 10.0`, complete stats (interceptions, fouls, cards), `MATCH GROWTH: +1 Shooting, +1 Composure`, level up, and 5 unlocked career milestones.
3. `03_dashboard_post_match_profile.png` — Post-match `CareerDashboard` reflecting updated `OVR 60 → 61`, `LV.1 → LV.3`, `Shooting 64 → 67`, `CONF 55% → 67%`, `REP 15 → 27`, `CLUB OBJECTIVE (2/4)`, and `MILESTONES: 5`.
4. `04_dashboard_milestones_news.png` — `Career News & Headlines` tab populated with the match report and all unlocked milestone cards.

### Known Limitations
- Multi-club transfer negotiations, contract renewal length/clauses, and bench-to-pitch live mid-match substitution cutscenes are intentionally outside this vertical slice (focused on persistent Career Pro match sync, development, progression, objectives, and milestones; `started_match` / `sub_appearances` infrastructure is ready for future expansion).
- Desktop OpenGL simulation does not constitute physical Android hardware performance validation (scheduled for Phase 11/12).

---

## 0. Phase 9 Test & Benchmark Results (Historical)

| # | Test Suite | Scope | Result | Runtime Logs |
|---:| :--- | :--- | :--- | :--- |
| 1 | `tests/unit/test_phase9_animation.gd` | Animation init, 4-sheet shared texture cache across 22 players, NEAREST pixel filter, idle/walk/jog/run/sprint/brake/turn/shield/dribble, directional & stride continuity, pass/shot/tackle/intercept/header sync, GK ready/lateral/anticipate/dives/catch/parry/recovery/distribution, ball shadow separation & FX, referee whistle/foul/advantage/cards, goal celebrations & return to play, dismissed/spectator/set-piece guards, 22-player budget | **62 / 62 PASSED** | 0 errors, 0 warnings |
| 2 | `tests/runtime/test_phase9_presentation_qa.tscn` | Live idle, sprint, sprint→brake, dribbling, passing + kick FX, shooting + trail, sliding tackle, GK high dive, GK catch, referee yellow card, goal celebration (scorer + gathering teammates + conceding GK + referee) & kickoff return, set-piece/dismissed/spectator compatibility, 300-frame 11v11 benchmark (10 screenshots + 3 multi-frame motion strips/GIFs) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 3 | `tests/unit/test_phase8_player_control.gd` | All 20 Phase 8 control & switching categories (regression) | **55 / 55 PASSED** | 0 errors, 0 warnings |
| 4 | `tests/runtime/test_phase8_control_qa.tscn` | Live Phase 8 switching, Career Pro dismissal, Spectator Mode, set-piece aiming (regression) | **25 / 25 PASSED** | 0 errors, 0 warnings |
| 5 | `tests/unit/test_phase7_referee_rules.gd` | All 25 Phase 7 referee & match-rules categories (regression) | **40 / 40 PASSED** | 0 errors, 0 warnings |
| 6 | `tests/runtime/test_phase7_referee_qa.tscn` | Live Phase 7 stoppages, cards, dismissals, offside & 7 restarts (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 7 | `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 Phase 6 goalkeeper AI categories (regression) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| 8 | `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live Phase 6 goalkeeper positioning, dives, parries & distribution (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 9 | `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| 10 | `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 11 | `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 12 | `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| 13 | `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| 14 | `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| 15 | `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| 16 | `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| 17 | `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| 18 | `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| 19 | `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| 20 | `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load → Resize (live OpenGL regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| — | Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & resource cleanup | **PASSED (exit 0)** | 0 leaked ObjectDB, 0 orphans |
| — | Static Validator (89 `.gd`, 5 autoloads, 24 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Exact Grand Total Automated Assertions Passing**: **700 / 700** (`442` unit assertions across 10 suites + `258` live OpenGL runtime assertions across 10 suites; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 9 22-Player Animation & Presentation Performance Benchmark
| Metric | Headless Unit (120 frames) | Live 11v11 OpenGL (300 frames, `--disable-vsync`) | Budget / Status |
| :--- | :---: | :---: | :--- |
| **22-Player `PlayerAnimationController` Step (Total)** | **183.2 µs avg** (`0.183 ms`, ~`8.3 µs`/player) | Included inside 60 Hz match loop | **~1.1%** of 16.67 ms 60 Hz frame |
| **MatchPresentationManager + Referee Step** | N/A | **121.9 µs avg** (`0.122 ms`, max `783 µs`) | **< 0.75%** of 60 Hz frame |
| Total AI Controller (`MatchAIController.step_all`) | N/A | **2002.8 µs avg** (`2.003 ms`) | Well within 60 Hz budget |
| 300-Frame Live Wall Time | N/A | **4997.3 ms** (`60.0 Hz` locked physics loop) | 60 Hz target maintained |
| Shared Sprite Sheet VRAM Cache | **4** player sheets (`+1` referee sheet = `5` total) | **5** shared textures for 22 players + referee | Zero per-player duplication |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 9 QA
1. **Walk-to-Accelerate state threshold**: Initial `accel_threshold_per_sec` classified gentle `WALKING` acceleration as fast-stride `ACCELERATE`. Restricted `ACCELERATE` strictly to explosive `RUNNING` takeoff (`speed > 95`), ensuring `IDLE → WALK → JOG → RUN → SPRINT` progression looks smooth and natural.
2. **Zero-latency Goalkeeper dive synchronization**: Live QA caught a 1-frame delay between `MatchFootballer.start_gk_dive()` and `PlayerAnimationController` switching to `GK_DIVE_HIGH`. Added immediate `_update_locomotion_visuals(0.0)` inside `start_gk_dive()` for 0-frame dive visual sync.
3. **Career Pro auto-possession priority**: Full regression sweep caught `distant_pickup` blocking immediate auto-possession switch when Career Pro acquired possession far from a previously controlled teammate (`runtime_e2e_qa` & `test_phase4_actions_qa`). Prioritized `is_career_pro == true` on possession acquisition, restoring `50/50` E2E, `23/23` Phase 4, and `24/24` Phase 3 simultaneously.

### Verified Phase 9 Visual QA Screenshots & Motion Clips (`phase9_screenshots/`)
1. `01_idle_player.png` — Stationary Career Pro in `IDLE` stance with on-pitch referee blowing `KICK OFF` whistle.
2. `02_sprinting_player.png` — High-tempo forward-leaning `SPRINT` stride across live players (`fps = 21.5`).
3. `03_dribbling.png` — Close-control `DRIBBLE` animation with tight ball pocket and pass-target highlight.
4. `04_passing.png` — Synchronized `PASS_GROUND` follow-through with cyan `kick_impact` shockwave.
5. `05_shooting.png` — Synchronized `SHOT_POWER` strike with golden impact burst and motion trail.
6. `06_sliding_tackle.png` — Horizontal turf-sweeping `TACKLE_SLIDING` animation frame.
7. `07_goalkeeper_dive.png` — Airborne `GK_DIVE_HIGH` corner dive with outstretched mint gloves and separated aerial ball shadow.
8. `08_goalkeeper_save.png` — Two-handed chest-hug `GK_CATCH` save pose with emerald feedback ring.
9. `09_referee_card.png` — On-pitch 16-bit referee raising bright Yellow Card (`YC Arif`) beside booked defender.
10. `10_goal_celebration.png` — Contextual Goal Celebration: scorer jumping with arms raised (`CELEBRATE_SCORER`), teammates rushing in (`CELEBRATE_TEAMMATE`), conceding GK hunched (`GK_CONCEDED_REACTION`), and referee signaling `GOAL!`.
11. **Motion Filmstrips & Animated GIFs (`phase9_screenshots/clips/`)**: `strip_sprint_brake.png` / `clip_sprint_brake.gif`, `strip_gk_dive.png` / `clip_gk_dive.gif`, and `strip_goal_celeb.png` / `clip_goal_celeb.gif` inspected frame-by-frame to validate stride transitions, dive arc timing, and celebration motion.

### Known Limitations
- The 5 multi-frame 16-bit sprite sheets (`assets/sprites/sheets/sheet_*.png`) are **original coherent placeholder pixel-art sheets** matching the project's `32×32` 2×2-block style and palette; dedicated hand-pixeled final character art (e.g., 4/8 distinct cardinal facing drawings instead of horizontal flip + octant cues, plus bespoke stadium crowd/net ripple art) can drop directly into the same `12×4` / `8×1` sheet layout without code changes.
- Android `GL Compatibility` + `TEXTURE_FILTER_NEAREST` rendering and touch layouts were verified on desktop OpenGL simulation; physical Android device performance remains to be profiled on-device (Phase 11/12).

---

## 0. Phase 8 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase8_player_control.gd` | All 20 Phase 8 categories (initial Career Pro & fallback selection, manual nearest & directional switching, auto pass-receiver / possession / defensive switching, manual & auto cooldowns, hysteresis anti-thrashing, dismissed/substitute/null/freed exclusion, GK eligibility policy, AI↔User handoff & strict mutual exclusion, Career Pro red-card handoff & Spectator Mode, set-piece switching restrictions / penalty taker cycling / free-kick aiming, PC & Android input regressions, eligible-player cache warmth & budget) | **55 / 55 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase8_control_qa.tscn` | Live initial Career Pro HUD, manual nearest switch, directional switch, auto pass-receiver switch, auto defensive switch, free-kick interactive aiming reticle & execution, penalty taker cycling & aiming, Android TouchControls `SWITCH` button simulation, Career Pro red-card dismissal handoff, Spectator Mode (0 eligible players), and 300-frame 11v11 benchmark (10 screenshots) | **25 / 25 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase7_referee_rules.gd` | All 25 Phase 7 referee & match-rules categories (regression) | **40 / 40 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase7_referee_qa.tscn` | Live Phase 7 stoppages, cards, dismissals, offside & 7 restarts (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 Phase 6 goalkeeper AI categories (regression) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live Phase 6 goalkeeper positioning, dives, parries & distribution (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match (WASD + Android Touch) → Summary → Idempotent Rewards → Save/Load → Resize (live OpenGL regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaked ObjectDB, 0 orphans |
| Static Validator (80 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **615 / 615** (`380` unit assertions across 9 suites + `235` live OpenGL assertions across 9 suites; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 8 11v11 Control & Switching Performance Benchmark
| Metric | Headless Unit (120 frames) | Live 11v11 OpenGL (300 frames, `--disable-vsync`) | Budget / Status |
| :--- | :---: | :---: | :--- |
| **PlayerControlManager Step (`step_live`)** | **19.6 µs avg** (`0.020 ms`) | **65.4 µs avg** (`0.065 ms`, max `1027 µs`) | **< 0.40%** of 16.67 ms 60 Hz frame |
| Total AI Controller (`MatchAIController.step_all`) | N/A | **1324.4 µs avg** (`1.324 ms`) | **< 8.0%** of 60 Hz frame |
| 300-Frame Live Wall Time | N/A | **4939.7 ms** (~`60.7 Hz` physics loop) | Locked 60 Hz stability |
| Eligible-Player Cache Rebuilds (steady state) | **0** rebuilds over 120 frames | Cached with dirty/dismissal invalidation | Zero per-frame heap churn |
| Mutual Exclusion Invariant (`count_user_controlled <= 1`) | 100% | **300 / 300 frames** | Strictly enforced |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

> **Android Testing Scope Note**: Android touch ergonomics (`TouchControls`, `VirtualJoystick`, and `SwitchBtn` wired to shared `MatchInput`) were verified via desktop touch-input simulation and layout inspection at 16:9 and 20:9 aspect ratios. Physical Android hardware device performance has **not** yet been benchmarked on-device.

### Issues Found & Fixed During Phase 8 QA
1. **Freed object casting guard in GDScript 4.4**: Unit Test 8 caught `Trying to cast a freed object` when casting `item as Node` before calling `is_instance_valid(item)`. Updated `PlayerSelectionSystem` and `PlayerControlResolver` to check `is_instance_valid(item) and (item is Node)` prior to casting.
2. **Goalkeeper auto-switch vs. `GoalkeeperAI` distribution**: Phase 6 Live QA Scenarios 8–9 caught automatic possession switching pulling control onto the goalkeeper and pausing `GoalkeeperAI` short/long distribution. Updated `is_gk_selectable()` and `evaluate_auto_switch()` to enforce `allow_auto_switch_to_gk = false` by default (leaving GK saves and distribution under `GoalkeeperAI` while allowing explicit manual switching to a ball-holding GK or fallback when no outfielders remain), restoring `23/23` Phase 6 Live QA.
3. **Active user steering anti-yank protection**: Phase 3 Live QA caught automatic switching pulling control off a sprinting player during braking/turning drills when off-screen players contested a distant ball. Tightened `user_steering_guard` in `PlayerSwitchingSystem` so manual steering is never hijacked mid-motion, restoring `24/24` Phase 3 Live QA and improving real gameplay feel.
4. **Free-kick aiming reticle visibility**: Visual QA inspection of `06_free_kick_aim_reticle.png` revealed the centered `FREE KICK!` banner overlapping the aiming arrow. Updated `FootballMatch` to dismiss `_banner_panel` automatically once the user actively steers the set-piece aiming vector.

### Verified Phase 8 Visual QA Screenshots (`phase8_screenshots/`, `1280×720`)
1. `01_initial_career_pro_hud.png` — Initial Career Pro (`[PRO] Bima Pratama #9 [ST]`) with golden ring, overhead chevron, and top-left `PlayerControlHUD`.
2. `02_manual_nearest_switch.png` — Manual nearest switch to `[TM] Rizky Mahendra #7 [CM]` with expanding golden pulse while retaining `Bima*` Career Pro marker.
3. `03_directional_switch.png` — Directional UP switch selecting `[TM] Rama Wijaya #3 [LB]` above center circle.
4. `04_auto_pass_receiver_switch.png` — Automatic pass-receiver switch handing control to `[TM] Naufal Hidayat #11 [LW]` while pass is in flight.
5. `05_auto_defensive_switch.png` — Automatic defensive switch handing control to goal-side defender `[TM] Bayu Santoso #4 [CB]`.
6. `06_free_kick_aim_reticle.png` — Unobstructed Direct Free Kick interactive dashed aiming arrow past the 2-man wall.
7. `07_penalty_taker_and_aim.png` — Penalty Kick taker cycling (`Naufal Hidayat`) and top-corner interactive aiming arrow.
8. `08_touch_controls_switch_btn.png` — Android `TouchControls` overlay with accessible purple `SWITCH` button above the 2×2 action grid.
9. `09_career_pro_red_card_handoff.png` — Career Pro dismissed; control automatically transferred to `[TM] Naufal Hidayat #11 [LW]` with zero replacement spawned.
10. `10_spectator_mode_match_watch.png` — All home players dismissed; crimson `SPECTATOR MODE` HUD pill active with `MatchCamera` smoothly tracking live ball play.

---

## 0. Phase 7 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase7_referee_rules.gd` | All 25 referee & match-rules categories (state init, legal/illegal transitions, whistle/stoppage, tackle foul & GK illegal contact & honest handball check, dangerous tackle, advantage play/recall, yellow/2nd-yellow/direct-red cards, dismissal & 10-man adaptation, offside position/active involvement/level defender/halfway line, kickoff/throw-in/corner/goal-kick/direct-FK/indirect-FK/penalty setups, set-piece formations, GK set-piece integration, return to LIVE, full 11v11 regression) | **40 / 40 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase7_referee_qa.tscn` | Live referee stoppage, yellow card, red card & dismissal (11v10), offside decision, corner setup, 4-man direct free-kick wall, throw-in setup, goal-kick setup, penalty setup, full match restart + 300-frame benchmark (10 screenshots) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 Phase 6 goalkeeper AI categories (regression) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live Phase 6 goalkeeper positioning, dives, parries & distribution (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load (headless regression) | **48 / 48 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (72 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **533 / 533** (`40 + 23 + 36 + 23 + 42 + 23 + 47 + 23 + 47 + 24 + 37 + 9 + 50 + 35 + 26 + 48 = 533`; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 7 22-Player Referee & Match Rules Performance Benchmark
| Metric | Phase 6 (+ Specialized GK AI) | Phase 7 (+ Referee, Offside & Match Rules) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Render FPS (`--disable-vsync`, 22 players) | 366.8 – 659.1 FPS | **415.2 – 559.7 FPS** (`60.0 Hz` locked physics tick loop) | Target: ≥ 60 FPS Windows (6×+ headroom) |
| **Referee & Offside Step (`_step_referee_and_offside`)** | N/A | **13.4 µs avg** (`0.013 ms`, max `157 µs`) | **< 0.09%** of 60 Hz budget |
| GoalkeeperAI (Both GKs, 20 Hz) | 96.5 µs avg | **111.1 µs avg** (`0.111 ms`) | **< 0.7%** of 60 Hz budget |
| Total AI Controller (`MatchAIController.step_all`) | 1643.7 µs avg | **1620.8 µs avg** (`1.621 ms/frame`) | **< 10%** of 16.67 ms 60 Hz frame |
| 22-Player Movement Step (`PlayerMovementComponent`) | 439.0 µs avg | **447.3 µs avg** (`0.447 ms`) | **< 2.7%** of 60 Hz budget |
| FootballActionSystem Step (`step_match_actions`) | 119.2 µs avg | **101.4 µs avg** (`0.101 ms`) | **< 0.65%** of 60 Hz budget |
| Ball Physics Step (`BallPhysicsComponent.step`) | 23.4 µs avg | **26.5 µs avg** (`0.027 ms`) | **< 0.16%** of 60 Hz budget |
| Static Memory Peak | 46.00 MB | **46.97 MB** | Clean (+0.97 MB) |
| Peak Scene Nodes | 154 | **154** (`151` in `FootballMatch`) | +0 extra match nodes |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 7 QA
1. **Foul intensity calibration**: Initial sliding-foul intensity summed to `0.96` on moderate diagonal slides, escalating non-dangerous challenges into direct red cards and skipping Advantage. Calibrated intensity weights and capped non-dangerous intensity at `0.86` (below `direct_red_severity_threshold = 0.88`) so only genuinely dangerous challenges trigger direct reds while moderate fouls allow realistic yellow cards and Advantage play.
2. **External `MatchManager.PLAYING` vs `MatchRestartController` synchronization**: Phase 6 live QA caught a case where an external `MatchManager.set_state(PLAYING)` transition left `_restart_controller.is_waiting_restart == true`. Scoped restart stepping strictly to `MatchManager.MatchState.SET_PIECE` and auto-cleared stale restart state on external `PLAYING` entry, restoring `23/23` Phase 6 live QA with zero test changes.
3. **Phase 4 live QA isolation**: Scenario 7's sliding-tackle-from-behind rightly caused Phase 7's referee to send off Bima Pratama 9 frames later before Scenario 10 ran. Cleared the staged Scenario 7 pending foul at Scenario 8's reset block in `test_phase4_actions_qa.gd`, restoring `23/23` Phase 4 live QA cleanly.

### Verified Phase 7 Visual QA Screenshots (`phase7_screenshots/`, `1280×720`)
1. `01_referee_stoppage.png` — Standard foul whistle stoppage (`FOUL — FREE KICK`, live actions paused).
2. `02_yellow_card.png` — Reckless tackle yellow card (`YELLOW CARD!`, defender booked).
3. `03_red_card_dismissal.png` — Direct red card dismissal (`RED CARD! DISMISSED`, Away reduced to 10 players, 21 active on pitch & minimap).
4. `04_offside_decision.png` — Live offside active-involvement call (`OFFSIDE!`, Indirect Free Kick).
5. `05_corner_setup.png` — Corner setup with attacking box targets & defensive marking block.
6. `06_free_kick_wall.png` — Direct free-kick setup with 4-man wall at legal 9.15m stand-off & far-post GK cover.
7. `07_throw_in_setup.png` — Touchline throw-in setup with short support teammates & legal defender spacing.
8. `08_goal_kick_setup.png` — Goal-kick setup with split CB build-up & all opponents strictly outside penalty area.
9. `09_penalty_setup.png` — Penalty setup with ball on spot, GK locked on goal line (`PENALTY_SET`), all other players outside box.
10. `10_full_match_restart.png` — Full match restart back into live 11v10 gameplay with persistent yellow card badge & 0 orphans.

### Known Limitations (Deferred to Subsequent Phases)
- Handball is intentionally unsupported (`FoulDetectionSystem.evaluate_handball()` returns `supported: false`) because the 2D top-down capsule model does not represent separate hand/arm colliders.
- Interactive set-piece aim reticle / user set-piece taker switching UI belongs to **Phase 8 (Unified Player Control & Switching)**.
- Animated referee sprite & whistle/card animation cut-ins belong to **Phase 9 (16-Bit Animation & Match Presentation)**.
- Persisting per-match `yellow_cards` / `red_cards` career counters into `MatchStats` & `MatchSummary` belongs to **Phase 10 (Career System Integration)**.

---

## Phase 6 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase6_goalkeeper_ai.gd` | All 22 goalkeeper AI categories (initialization, goal-line/penalty bounds, angle bisection, lateral movement & anti-oscillation, ground/aerial/off-target prediction, reaction delay, reflexes & agility influence, dive direction/commitment/reach, catch vs parry, safe-zone parrying, rebound recovery, short/medium/long distribution, tactical integration, numerical stability, consecutive shots, 11v11 compatibility) | **36 / 36 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase6_goalkeeper_qa.tscn` | Live default positioning, lateral repositioning, low dive, high dive, aerial catch, controlled safe-zone parry, rebound recovery, short distribution, long distribution, full 11v11 300-frame benchmark (10 screenshots) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase5_tactical_ai.gd` | All 24 Phase 5 tactical AI categories (regression) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live Phase 5 formations, pressing, transitions & benchmark (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load (headless regression) | **48 / 48 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (63 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **470 / 470** (`36 + 23 + 42 + 23 + 47 + 23 + 47 + 24 + 37 + 9 + 50 + 35 + 26 + 48 = 470`; 0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 6 22-Player Goalkeeper AI Performance Benchmark
| Metric | Phase 5 (Outfield Tactical AI) | Phase 6 (+ Specialized Goalkeeper AI) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Render FPS (`--disable-vsync`, 22 players) | 363.9 – 413.3 FPS | **366.8 – 659.1 FPS** (`60.6 Hz` locked physics tick loop) | Target: ≥ 60 FPS Windows (6×+ headroom) |
| **GoalkeeperAI (Both GKs, independent 20 Hz)** | N/A | **96.5 µs avg** (`0.097 ms`, max `439 µs`; 364 updates / 300f) | **< 0.6%** of 60 Hz budget |
| Layer A — `TeamTacticalAI` (5 Hz) | 739.0 µs avg | **641.4 µs avg** (`0.641 ms` / update) | Well within budget |
| Layer B — `IndividualAI` (10 Hz) | 502.5 µs avg | **578.8 µs avg** (`0.579 ms` / update) | Well within budget |
| Total AI Controller (`MatchAIController.step_all`) | 1467.6 µs avg | **1643.7 µs avg** (`1.644 ms/frame`, max `5856 µs`) | **< 10%** of 16.67 ms 60 Hz budget |
| 22-Player Movement Step (`PlayerMovementComponent`) | 471.2 µs avg | **439.0 µs avg** (`0.439 ms`) | **< 2.7%** of 60 Hz budget |
| FootballActionSystem Step (`step_match_actions`) | 137.9 µs avg | **119.2 µs avg** (`0.119 ms`) | **< 0.75%** of 60 Hz budget |
| Ball Physics Step (`BallPhysicsComponent.step`) | 25.3 µs avg | **23.4 µs avg** (`0.023 ms`) | **< 0.15%** of 60 Hz budget |
| Static Memory Peak | 41.61 MB | **46.00 MB** | Clean |
| Peak Scene Nodes | 154 | **154** (`151` in `FootballMatch`) | +0 extra match nodes |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 6 QA
1. **Safe-zone parry reflection vector**: Using `apply_deflection()` with a wide near-vertical parry normal reflected high negative X-velocity slightly backward (`vx = -175`). Replaced with direct safe-zone outward `apply_impulse(parry_dir * parry_spd, ...)` so parries always travel cleanly outward and wide (`v = (97, 391)`).
2. **Goalkeeper ball-holding protection & release-space screening**: Visual inspection of Scenario 9 revealed an opposing striker walking 18 px in front of the ball-holding GK and chest-blocking the long punt. Added realistic GK ball-hold tackle/duel protection in `FootballActionSystem` and `GK_SCREEN_PRESS` stand-off in `IndividualAI`, plus extended GK pass-target scan range (`1150.0` units) for authentic long `LOFTED_PASS` distribution (`h = 80.3`).
3. **Point-blank reaction-delay bypass**: Full E2E regression caught a condition (`if _reaction_timer > 0.0 and pred_t > 0.08`) that bypassed human reaction delay on point-blank shots, letting an out-of-position GK save a close finish from the opposite post. Enforcing `_reaction_timer` strictly and balancing `dive_contact_reach_bonus` (`10.0`) / `base_dive_speed` (`335.0`) restored realistic scoring & `48/48` E2E pass rate.

### Verified Phase 6 Visual QA Screenshots (`phase6_screenshots/`, `1280×720`)
1. `01_gk_default_positioning.png` — Centered angle-bisection stance in six-yard box (`POSITIONING`).
2. `02_gk_lateral_repositioning.png` — Smooth shift toward near-post angle bisector (`y = 735`).
3. `03_gk_low_diving_save.png` — Committed low corner dive (`DIVE_LOW`) with golden dive sweep arc.
4. `04_gk_high_diving_save.png` — Committed elevated dive (`DIVE_HIGH`, `h = 42`) with cyan aerial reach arc.
5. `05_gk_aerial_catch.png` — Clean high claim with sky-blue `GK_AERIAL` ring.
6. `06_gk_controlled_parry.png` — Controlled wide outward parry (`v = (97, 391)`) away from center box & striker.
7. `07_gk_rebound_recovery.png` — Active post-parry loose-ball tracking (`REBOUND_CLAIM`).
8. `08_gk_short_distribution.png` — Crisp `BUILD_UP` short ground pass to open defender.
9. `09_gk_long_distribution.png` — High `COUNTER_ATTACK` lofted kick (`h = 80`) clearing screening forward upfield.
10. `10_full_11v11_gameplay.png` — Full 11v11 simulation with both GKs tracking independently across pitch.

### Known Limitations (Deferred to Subsequent Phases)
- Dedicated throw distribution action does not exist in Phase 4 `FootballActionSystem`; short distribution uses crisp `GROUND_PASS` roll-outs.
- Set-piece goalkeeper positioning (corners, free kicks, penalty kicks, goal-kick restarts) depends on **Phase 7 (Modular Referee & Match Rules System)**.
- Multi-frame pixel dive/catch/parry sprite animations are deferred to **Phase 9 (16-Bit Animation & Match Presentation)**.

---

## Phase 5 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase5_tactical_ai.gd` | All 24 tactical AI categories (9 tactical states, `4-3-3`/`4-4-2`/`4-2-3-1` shapes, dynamic defensive line/width/compactness, coordinated pressing cap <= 2, beaten-presser fallback, lane cover, stamina-gated pressing, pass-in-flight possession continuity, CB/FB/CDM/CM/CAM/Winger/Striker role behaviors, anti-clumping, attribute scaling, exact 5 Hz / 10 Hz cadences, determinism, NaN/Inf stability) | **42 / 42 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase5_tactical_ai_qa.tscn` | Live `4-3-3` Attacking/Defensive, `4-4-2` Block, `4-2-3-1` Attacking, Coordinated Pressing (`<= 2`), Passing-Lane Coverage, Overlapping Fullback, Counter-Attack, Defensive Transition, Full 11v11 300-frame benchmark (10 screenshots) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase4_football_actions.gd` | All 25 Phase 4 football action categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase4_actions_qa.tscn` | Live Phase 4 passing, shooting, tackles, interceptions, duels & contests (regression) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load (headless regression) | **48 / 48 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (59 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **411 / 411** (0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 5 22-Player Tactical AI Performance Benchmark
| Metric | Phase 4 (Single-Layer AI) | Phase 5 (Two-Layer 5 Hz / 10 Hz Tactical AI) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Render FPS (`--disable-vsync`, 22 players) | 307.6 – 611.6 FPS | **363.9 – 413.3 FPS** (`60.6 Hz` locked physics tick loop) | Target: ≥ 60 FPS Windows (6×+ headroom) |
| **Layer A — `TeamTacticalAI` (5 Hz)** | N/A | **739.0 µs avg** (`0.739 ms` per 5 Hz update; 83 updates / 300 frames) | **< 4.5%** of 60 Hz frame on update ticks (~0.9% amortized) |
| **Layer B — `IndividualAI` (10 Hz)** | N/A | **502.5 µs avg** (`0.503 ms` per 10 Hz update; 103 updates / 300 frames) | **< 3.0%** of 60 Hz frame on update ticks (~1.0% amortized) |
| **Total AI Controller (`MatchAIController.step_all`)** | 1314.9 µs avg | **1467.6 µs avg** (`1.468 ms/frame`, max `4615 µs`) | Well within 60 Hz (`16.67 ms`) budget |
| 22-Player Movement Step (`PlayerMovementComponent`) | 470.9 µs avg | **471.2 µs avg** (`0.471 ms`) | **< 2.9%** of 60 Hz budget |
| FootballActionSystem Step (`step_match_actions`) | 142.5 µs avg | **137.9 µs avg** (`0.138 ms`) | **< 0.85%** of 60 Hz budget |
| Ball Physics Step (`BallPhysicsComponent.step`) | 27.3 µs avg | **25.3 µs avg** (`0.025 ms`) | **< 0.16%** of 60 Hz budget |
| Max Simultaneous Primary Pressers (300 frames) | Unbounded | **2** (strictly capped `<= 2`) | Zero 22-player swarm |
| Static Memory Peak | 40.48 MB | **41.61 MB** | Clean (+1.13 MB) |
| Peak Scene Nodes | 154 | **154** (`151` in `FootballMatch`) | +0 extra match nodes |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 5 QA
1. **Mid-pass false `DEFENSIVE_TRANSITION`**: When a team passed between teammates, `ball.owner_player` temporarily became `null` while the pass flew, causing Layer A to misclassify possession loss. Fixed by passing `pending_pass_sender` into `TeamTacticalAI.update()` so passes in flight preserve team possession (`HIGH_PRESS` and `COUNTER_ATTACK` stay stable across live passing sequences).
2. **Opponent-first marking & CB goal-side clamping**: Greedy defender-first assignment allowed a fullback (`LB`) to claim a striker standing directly in front of `LCB`. Switched to opponent-first nearest-defender matching and clamped CB marking goal-side of `defensive_line_world_x`.
3. **Exact 5 Hz / 10 Hz float cadence**: Fixed IEEE-754 accumulator drift (`12 * (1/60) = 0.19999999999999998 < 0.20`) in `MatchAIController` with `- 0.0001` epsilon and remainder subtraction.
4. **Anti-clumping determinism & NaN sanitization**: Replaced arbitrary fallback separation angles with deterministic opposite-vector separation (`p.global_position - mate.global_position`) and sanitized `ball_vel` / `target_pos` against NaN/Inf.
5. **Regression scenario staging isolation**: Updated `test_phase2_ball_qa.gd` (cleared bounce lane of Phase 5 wide wingers) and `test_phase4_actions_qa.gd` (reset tactical cache and applied side-by-side user movement input in Scenario 9) so isolated physics/action tests remain deterministic alongside active Phase 5 AI.

### Verified Phase 5 Visual QA Screenshots (`phase5_screenshots/`, `1280×720`)
1. `01_433_attacking_shape.png` — `4-3-3` attacking structure (`Home: ATTACKING | DefLine: 41% | Width: 1.14`).
2. `02_433_defensive_shape.png` — `4-3-3` compact defensive shape (`Pressers: 1`).
3. `03_442_defensive_block.png` — `4-4-2` defensive block displaying two crisp banks of four (`Pressers: 1`).
4. `04_4231_attacking_shape.png` — `4-2-3-1` attacking structure with clear double pivot, three AMs, and central striker (`Width: 1.14 | Depth: 1.10`).
5. `05_coordinated_pressing.png` — `HIGH_PRESS` strictly capped at `Pressers: 2` with supporting passing-lane cover.
6. `06_passing_lane_coverage.png` — Defenders stepping into active passing-lane shadow corridors.
7. `07_overlapping_fullback.png` — Overlapping left-back surge (`LB Behavior: OVERLAP_RUN | Wide Flank Surge`).
8. `08_counter_attack.png` — Direct forward vertical surge (`Home: COUNTER_ATTACK | Depth: 1.24`).
9. `09_defensive_transition.png` — Immediate defensive recovery shift (`Home: DEFENSIVE_TRANSITION`).
10. `10_full_11v11_simulation.png` — 300-frame live 11v11 tactical simulation (`MaxPressers: 2`, `0` orphans).

### Known Limitations (Deferred to Subsequent Phases)
- Goalkeeper AI (`_run_goalkeeper()`) intentionally remains unchanged; specialized shot-trajectory prediction, angle bisection, dive reach, and safe-zone distribution belong to **Phase 6 (Specialized Goalkeeper AI)**.
- Set-piece tactical structures (corner, free kick, throw-in, goal kick, offside trap coordination) depend on match restart states and are deferred to **Phase 7 (Modular Referee & Match Rules System)**.
- User player-switching & manual team-mentality shortcuts belong to **Phase 8 (Unified Player Control & Switching)**.

---

## Phase 4 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase4_football_actions.gd` | All 25 football action categories (ground/driven/lofted/through/one-touch pass, normal/power/finesse/charged/first-time shot, preferred foot, body orientation, standing & sliding tackles, interceptions, shoulder challenges, shielding contests, loose-ball contests, stamina, AI/user parity, cooldowns/validation, possession consistency, determinism, numerical stability) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase4_actions_qa.tscn` | Live Ground Pass, Through Ball, Lofted Pass, Charged Power Shot, Finesse Shot, Standing Tackle, Sliding Tackle, Interception, Shoulder Challenge, Loose-Ball Contest + 300-frame 22-player benchmark (10 screenshots) | **23 / 23 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase3_movement.gd` | All 20 Phase 3 locomotion categories (regression) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live Phase 3 locomotion & 22-player benchmark (regression) | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 2.5D ball physics & GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData`, `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera, Minimap (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load (headless regression) | **48 / 48 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (54 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **346 / 346** (0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 4 22-Player Performance Benchmark
| Metric | Phase 3 (Locomotion) | Phase 4 (Unified Actions + Locomotion + Ball Physics) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Render FPS (`--disable-vsync`, 22 players) | 307.4 – 759.6 FPS | **307.6 – 611.6 FPS** (`60.8 Hz` locked physics tick loop) | Target: ≥ 60 FPS Windows (5×+ headroom) |
| **FootballActionSystem Step (`step_match_actions`)** | N/A | **142.5 µs avg** (`0.143 ms`, max `925 µs`) | **< 0.9%** of 60 Hz budget |
| AI Controller Step (`MatchAIController.step_all`) | 1337.2 µs avg | **1314.9 µs avg** (`1.315 ms`) | Well within 60 Hz budget |
| 22-Player Movement Step (`PlayerMovementComponent`) | 472.0 µs avg | **470.9 µs avg** (`0.471 ms`) | **< 2.9%** of 60 Hz budget |
| Ball Physics Step (`BallPhysicsComponent.step`) | 25.6 µs avg | **27.3 µs avg** (`0.027 ms`) | **< 0.17%** of 60 Hz budget |
| Static Memory Peak | 36.99 MB | **40.48 MB** | Clean |
| Peak Scene Nodes | 154 | **154** (`151` in `FootballMatch`) | +0 extra match nodes |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 4 QA
1. **Pass cooldown vs. rapid sequential passing**: Initial `pass_cooldown = 0.22s` blocked rapid 10-frame one-two pass sequences in `test_phase2_ball_qa.tscn`. Tuning `pass_cooldown = 0.15s` (9 frames) kept spam-protection intact while improving rapid combination playfeel and restoring `9/9` Phase 2 live QA pass rate.
2. **50/50 loose-ball ricochet feedback**: Added `contestant_a` to `BallContestSystem` ricochet payloads so both colliding players receive matched stun recovery and visual `CONTEST` ring feedback.

### Verified Phase 4 Visual QA Screenshots (`phase4_screenshots/`, `1280×720`)
1. `01_ground_pass.png` — Flat crisp ground pass along turf (`v = 450`, `h = 0.0`).
2. `02_through_ball.png` — Through ball led into open space ahead of sprinting runner (`v = 550`).
3. `03_lofted_pass.png` — High-charge lofted pass arcing cleanly over defender (`h = 89`, white aerial halo + turf shadow).
4. `04_charged_shot.png` — High-power charged shot streaking toward goal (`v = 1028`, golden trail).
5. `05_finesse_shot.png` — Curving finesse shot with visible sidespin trail (`spin.y = 0.83`) bending around keeper.
6. `06_standing_tackle.png` — Short-range controlled standing tackle lunge on ball carrier.
7. `07_sliding_tackle.png` — Committed sliding tackle with extended forward sweep arc, tilted sprite, and live `T:1` HUD increment.
8. `08_interception.png` — Passing-lane interception cutting out opponent pass with green `INTERCEPT` ring.
9. `09_shoulder_challenge.png` — Side-by-side shoulder challenge physical duel at speed.
10. `10_loose_ball_contest.png` — Live loose-ball contest resolving into a 50/50 ricochet with purple `CONTEST` ring.

### Known Limitations (Deferred to Subsequent Phases)
- Foul/free-kick/card decisions from `DefendingSystem`'s `foul_risk` metadata are intentionally deferred to **Phase 7 (Modular Referee & Match Rules System)**.
- Dedicated Shield / Finesse / Switch Player buttons and on-HUD charge bar polish are deferred to **Phase 8 (Unified Player Control & Switching)**; all action APIs and contextual PC/Android mappings are live now.
- Multi-frame tackle/kick/duel sprite animations are deferred to **Phase 9 (16-Bit Animation & Match Presentation)**.

---

## 1. Phase 3 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase3_movement.gd` | All 20 locomotion categories (acceleration, max speed, natural deceleration, active braking, momentum preservation, turning responsiveness, turning radius, sprint acceleration, stamina drain, stationary/moving recovery, fatigue, real `PlayerData` scaling, dribbling, sharp-turn ball separation, shielding, AI/user parity, numerical stability, determinism, boundaries) | **47 / 47 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase3_movement_qa.tscn` | Live standing→jogging, jogging→sprinting, sprint braking, sharp cuts, running/sprint dribbling, shielding, low-stamina slowdown, 21 AI locomotion, 22-player 300-frame benchmark + 9 screenshots | **24 / 24 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 Phase 2 ball physics categories (regression) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Phase 2 ball physics + GK interaction (regression) | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData` (3 formations), `TeamRoster` (regression) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera modes/bounds, Minimap 22 players (regression) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` (regression) | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match (WASD + Android Touch + Possession + Pass + Shoot + Goal) → Summary → Idempotent Rewards → Save/Load (headless regression) | **48 / 48 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (44 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **276 / 276** (0 failed, 0 errors, 0 warnings, 0 shutdown leaks).

### Phase 3 22-Player Locomotion Performance Benchmark
| Metric | Phase 2 (11v11 + Ball Physics) | Phase 3 (11v11 + Ball Physics + Modular Locomotion) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Render FPS (`--disable-vsync`, 22 players) | 379.9 – 501.2 FPS | **307.4 – 759.6 FPS** (`60.7 Hz` locked physics tick loop) | Target: ≥ 60 FPS Windows (5×+ headroom) |
| **22-Player Movement Step (Total / Per Player)** | N/A | **472.0 µs avg** (`0.472 ms` total, ~`21.5 µs`/player; max `1325 µs`) | **< 2.9%** of 60 Hz budget |
| AI Controller Step Time (`MatchAIController.step_all`) | N/A | **1337.2 µs avg** (`1.337 ms`) | Well within 60 Hz budget |
| Ball Physics Step Time (`BallPhysicsComponent.step`) | 29.9 – 38.9 µs avg | **20.3 – 25.6 µs avg** (`0.020–0.026 ms`) | **< 0.16%** of 60 Hz budget |
| Static Memory Peak | 35.36 MB | **36.99 MB** | +1.63 MB, clean |
| Peak Scene Nodes | 151 | **154** | +0 nodes in `FootballMatch` (+3 QA overlay nodes) |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Issues Found & Fixed During Phase 3 QA
1. **GDScript `bool(null)` runtime error on minimal Phase 2 mock nodes**: Caught by running `test_phase2_ball_physics.gd` regression. Fixed in `BallControlSystem.step_controlled_dribble()` by checking `Variant` values (`== true` / `!= null`) before casting optional Phase 3 locomotion telemetry fields.
2. **Exhausted sprint re-entry bounce**: Caught by live `test_phase3_movement_qa.tscn` Screenshot 7 — an exhausted player running at full stick recovered past `12.0` stamina in 0.25s and stuttered back into `SPRINTING`. Fixed by introducing `exhausted_recover_stamina = 20.0` hysteresis and gentler `0.55×` moving recovery while exhausted.
3. **Standstill first-step burst responsiveness**: `runtime_e2e_qa.tscn` flagged `dx = 11.5` vs `> 12.0` over 10 ticks from standstill; tuning `accel_from_standing` from `780.0` to `890.0` improved both first-step game feel and E2E responsiveness (`dx = 12.4`).

### Verified Phase 3 Visual QA Screenshots (`phase3_screenshots/`, `1280×720`)
1. `01_standing_to_jogging.png` — Smooth standing→jogging acceleration (`State: JOGGING`, `Speed: 136`, `Stamina: 100%`).
2. `02_jogging_to_sprinting.png` — Full sprint ramp with forward lean and active HUD stamina drain (`State: SPRINTING`, `Speed: 290`, `Stamina: 88%`).
3. `03_sprint_braking.png` — Active braking with planted backward lean and orange `BRAKING` ring (`State: BRAKING`, `Speed: 271`).
4. `04_sharp_directional_changes.png` — High-speed 90° directional cut showing cyan `TURNING` ring and curved turning arc (`State: TURNING`, `Speed: 287`).
5. `05_dribbling_running.png` — Controlled running dribble with tight discrete ball pocket (`Ball Gap: 20.9`) and pass-target highlight.
6. `06_dribbling_sprinting.png` — Sprint dribbling with longer knock-on touch lead (`Speed: 270`, `Ball Gap: 26.8`).
7. `07_low_stamina_movement.png` — Exhausted low-stamina movement with red HUD `STA` bar (`13%`), red player ring, and visibly reduced top speed (`Speed: 179`).
8. `08_ai_player_movement.png` — All 21 AI players actively locomoting via shared `PlayerMovementComponent` (`21/21 moving`, `0 OOB`).
9. `09_22_player_match_simulation.png` — Full 11v11 live match simulation in `CAM: WIDE` with tactical minimap tracking all 22 players and ball.

### Known Limitations (Deferred to Subsequent Phases)
- Full 16-bit multi-frame directional sprite animations (`player_animator.gd`) are intentionally deferred to **Phase 9 (16-Bit Animation & Match Presentation)**; Phase 3 provides clean facing sync and lightweight procedural locomotion readability cues only.
- Defensive jockeying, shoulder challenges, and sliding/standing tackle differentiation belong to **Phase 4 (Unified Football Action System)**.
- Dedicated Shield / Switch Player buttons and charge-bar HUD ergonomics belong to **Phase 8 (Unified Player Control & Switching)**; currently shielding is cleanly accessible by holding `L` (PC) or `Tackle` (Android) while holding possession.

---

## 1. Phase 2 Test & Benchmark Results (Historical)

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_phase2_ball_physics.gd` | All 18 ball physics categories (velocity, friction, stop, collisions, aerial, gravity, bounce, spin, ground/through/driven/lofted passes, 4 shot types, first touch, trapping, independent dribble, loose ball, boundaries/crossbar, stability, determinism) | **37 / 37 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase2_ball_qa.tscn` | Live Ground Pass, Through Ball, Lofted Pass, Finesse Shot, Bounce, First Touch, Loose-Ball Recovery, Goalkeeper Catch/Parry + 22-player perf benchmark | **9 / 9 PASSED** | 0 errors, 0 warnings |
| `tests/test_runner.gd` | Baseline Career, `PlayerData`, `MatchStats`, `SaveManager` v1, `MatchInput` | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData` (3 formations), `TeamRoster` (11+5) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 11v11 Spawning, Camera modes/bounds, Minimap 22 players | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` | Full Career → Training → 11v11 Match → Summary → Idempotent Rewards → Save/Load → Resize | **50 / 50 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown (`--verbose --quit-after 5`) | Autoload & audio resource cleanup | **PASSED (exit 0)** | 0 leaks |
| Static Validator (37 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | Syntax, `@onready`, `.tscn`, JSON cross-check | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **207 / 207**.

### Phase 2 22-Player Ball Physics Performance Benchmark
| Metric | Phase 1 (11v11) | Phase 2 (11v11 + 2.5D Ball Physics) | Budget / Status |
| :--- | :---: | :---: | :--- |
| Uncapped Wall FPS (`--disable-vsync`, 22 players) | 429.4 FPS | **379.9 – 501.2 FPS** | Target: ≥ 60 FPS Windows (6×+ headroom) |
| Total Physics Frame Time (VSync / Uncapped) | 3.16 ms avg / 4.66 ms max | **4.20 ms avg / 4.98 ms max** (VSync), **7.66 ms** (uncapped) | Well within 16.6 ms 60 Hz budget |
| **Ball Physics Step Time (`BallPhysicsComponent.step`)** | N/A | **29.9 – 38.9 µs avg** (`0.03–0.04 ms`, max `60 µs`) | **< 0.25%** of a 60 Hz frame |
| Static Memory Peak | 30.88 MB | **35.36 MB** | Clean |
| Peak Scene Nodes | 151 | **151** | +0 extra nodes |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

### Key Phase 2 Physics Parameters (`BallPhysicsConfig`)
- `gravity = 980.0`, `ground_friction = 260.0`, `rolling_drag = 0.48`, `air_drag = 0.16`, `stop_speed_threshold = 8.5`.
- `bounce_restitution = 0.56`, `bounce_horizontal_retention = 0.87`, `min_bounce_vz = 62.0`, `goalpost_restitution = 0.78`, `crossbar_height = 68.0`.
- `sidespin_magnus_accel = 240.0`, `topspin_gravity_factor = 165.0`, `backspin_lift_factor = 130.0`, `spin_bounce_forward_factor = 52.0`.
- `dribble_touch_interval = 0.16s`, `dribble_lead_distance = 19.0`, `dribble_max_control_distance = 38.0`, `trap_max_height = 44.0`, `gk_reach_height = 70.0`.

### Verified Phase 2 Visual QA Screenshots (`phase2_screenshots/`, `1280×720`)
1. `01_ground_pass.png` — Crisp low ground pass with flat velocity trail.
2. `02_through_ball.png` — Through ball led into open space ahead of runner.
3. `03_lofted_pass.png` — High aerial lofted pass (`height = 112.2`) showing 2.5D altitude offset, enlarged ball scale, aerial white halo, and separated turf shadow clearing defender overhead.
4. `04_shot_finesse.png` — Curving finesse shot with golden-orange trail bending toward the top corner.
5. `05_ball_bounce.png` — Post-bounce aerial rebound (`h = 21.5`, `bounces = 1`) cleanly readable over turf.
6. `06_first_touch_trap.png` — First-touch trap settling incoming pass cleanly with live teammate pass-target ring.
7. `07_loose_ball_recovery.png` — Contested loose ball in midfield between user and opponent.
8. `08_goalkeeper_interaction.png` — Goalkeeper parrying live shot outward from the 6-yard box.

### Known Limitations (Deferred to Subsequent Phases)
- Direct manual triggers for `LOFTED_PASS`, `DRIVEN_PASS`, and `FINESSE_SHOT` via dedicated input charge/modifiers are deferred to **Phase 4 (Football Action System)** & **Phase 8 (Player Control)**; currently all 8 kick types are fully implemented in `BallTrajectory` & `MatchFootballer`, with standard `PASS`/`SHOOT`, sprint-modified `THROUGH_BALL`/`POWER_SHOT`, and automatic `FIRST_TIME_SHOT` active on existing PC/Android controls.
- Out-of-bounds boundaries still bounce until **Phase 7 (Match Rules & RefereeSystem)** replaces bounces with throw-ins, corners, and goal kicks.

---

## 1. Phase 1 Test Results Summary

| Test Suite | Scope | Result | Runtime Logs |
| :--- | :--- | :--- | :--- |
| `tests/test_runner.gd` (Baseline Regression) | `PlayerData`, `MatchStats`, `SaveManager`, `MatchInput` | **26 / 26 PASSED** | 0 errors, 0 warnings |
| `tests/unit/test_phase1_foundation.gd` | `PitchGeometry`, `FormationData` (3 formations + invalid rejection), `TeamRoster` (11+5, unique IDs, subs) | **50 / 50 PASSED** | 0 errors, 0 warnings |
| `tests/runtime/test_phase1_11v11_qa.tscn` | 22-player spawning (`4-3-3`, `4-4-2`, `4-2-3-1`), `MatchCamera` (`STANDARD`/`WIDE`/edge clamp), `TacticalMinimap` (22 dots + ball + user) | **35 / 35 PASSED** | 0 errors, 0 warnings |
| `tests/runtime_e2e_qa.tscn` (Full E2E Regression) | MainMenu → CharCreation → Dashboard → Training/Recovery → 11v11 Match (WASD + Android Touch + Possession + Pass + Shoot + Goal + Timer) → MatchSummary → Idempotent Rewards → Save/Load → Resize | **50 / 50 PASSED** | 0 errors, 0 warnings |
| Main Scene Shutdown Leak Check (`--verbose --quit-after 5`) | Autoload lifecycle & audio cleanup | **PASSED (exit 0)** | 0 leaked ObjectDB, 0 leaked resources |
| Static Validator (30 `.gd`, 5 autoloads, 19 PNGs, 8 WAVs) | GDScript syntax, `@onready` paths, `.tscn` integrity, JSON schemas | **0 errors, 0 warnings** | Clean |

**Total Automated Assertions Passing**: **161 / 161** (`26 + 50 + 35 + 50`).

---

## 2. Performance Measurements (5v5 Baseline vs. Phase 1 11v11)

| Metric | Phase 0 Baseline (5v5 — 10 Players) | Phase 1 (11v11 — 22 Players) | Target / Delta |
| :--- | :---: | :---: | :--- |
| Uncapped Wall FPS (`--disable-vsync`) | 773.2 FPS | **429.4 FPS** | Target: ≥ 60 FPS Windows (7× headroom) |
| VSync Windowed Wall FPS (30 Hz laptop cap) | 29.8 FPS | **27.4 FPS** | Display-throttled; physics budget well under 16.6 ms |
| Physics Frame Time (avg / max) | 0.76–1.93 ms / 2.60 ms | **2.91–3.16 ms / 4.66 ms** | +1.2 ms for +12 players (still < 28% of 60 Hz budget) |
| Static Memory Peak | 29.39 MB | **30.88 MB** | +1.49 MB (+5%) |
| Peak Scene Node Count | 99 | **151** | +52 nodes (12 extra players + camera + minimap) |
| Orphan Nodes / Shutdown Leaks | 0 / 0 | **0 / 0** | Clean |

---

## 3. Architecture & Data Structures Introduced

### `PitchGeometry` (`2200×1360` World Space)
- `PITCH_RECT = Rect2(140, 120, 2200, 1360)` (aspect ratio `1.6176`), `WORLD_RECT = Rect2(0, 0, 2480, 1600)`.
- `LEFT_PENALTY_RECT` / `RIGHT_PENALTY_RECT` (`340×720`), `LEFT_GOAL_AREA_RECT` / `RIGHT_GOAL_AREA_RECT` (`116×340`), `GOAL_WIDTH = 176.0`, `GOAL_DEPTH = 52.0`.
- `normalized_to_world(norm_pos, attack_dir)` mirrors both X and Y when `attack_dir == -1` so fullbacks and wingers keep authentic left/right flank alignment.

### `data/formations.json` Schema
- Root: `{ "schema_version": 1, "formations": [ ... ] }`.
- Supported IDs: `4-3-3`, `4-4-2`, `4-2-3-1`.
- Each formation defines 11 validated slots: `{ slot_index, slot_id, role, position, line, is_goalkeeper, x, y }`.

### `TeamRoster` & `RosterEntry`
- Separates match entity identity (`player_id`, `team_id`, `shirt_number`, `formation_slot`, `is_starter`, `is_substitute`, `is_goalkeeper`, `is_career_pro`) from `PlayerData` reference.
- Guarantees 11 starters, 1 active GK, unique `player_id`s and shirt numbers, and configurable bench substitutes that are never spawned as active pitch entities.

---

## 4. Visual QA Findings & Screenshots

### Issues Found & Fixed During Visual QA
1. **Pre-kickoff HUD sync**: During initial screenshot capture, `StaminaBar` appeared untinted white before `PLAYING` began, and `CAM: STD` / `[4-3-3]` did not refresh on programmatic `set_mode()` or `apply_formations()`. Fixed by connecting `MatchCamera.mode_changed` and calling `_update_live_player_hud()` in `_ready()` and `apply_formations()`.

### Verified Phase 1 Screenshots (`phase1_screenshots/`, `1280×720`)
1. `01_kickoff_433.png` — Full 11v11 kickoff in `4-3-3`, zero overlapping players, clear 4-3-3 shape on pitch & minimap.
2. `02_kickoff_442.png` — Full 11v11 kickoff in `4-4-2`, HUD displays `[4-4-2]` and `CAM: WIDE`, dual-striker & 2×4 banks clearly spaced.
3. `03_kickoff_4231.png` — Full 11v11 kickoff in `4-2-3-1`, HUD displays `[4-2-3-1]`, double pivot + 3 attacking mids + lone striker cleanly positioned.
4. `04_camera_standard.png` — Standard `0.92` zoom broadcast camera showing crisp 16-bit sprites, golden user ring, and generous passing lanes.
5. `05_camera_wide.png` — Wide `0.52` zoom tactical view clamped cleanly inside `WORLD_RECT` with zero black void.
6. `06_minimap_and_touch.png` — Bottom-left `VirtualJoystick`, bottom-center `TacticalMinimap` (all 22 players + ball), bottom-right 4-button `TouchControls` with zero HUD overlap.
7. `07_match_hud_22_players.png` — Live 22-player match at `06'` with full top scoreboard, formation/stats bar, stamina bar, and synced radar.

---

## 5. Known Limitations (Intentionally Deferred to Phases 2–12)
- Ball still uses Phase 0/1 2D ground physics and lerp carrier follow (Phase 2 upgrades to independent 2.5D ball physics, height/loft, trapping, and discrete dribble touches).
- Movement uses existing single-curve locomotion (Phase 3 introduces full momentum, turning radius, agility, balance, and fatigue physics).
- AI uses the existing single-layer FSM scaled to `PitchGeometry` (Phases 5 & 6 introduce Two-Layer Team+Individual Tactical AI and specialized Goalkeeper AI).
- Touchlines/endlines still bounce instead of triggering throw-ins/corners/goal kicks/offside (Phase 7 introduces `RefereeSystem`).
- No manual/automatic player switching yet (Phase 8).
- Formation selection UI in Career Matchday will be surfaced once tactical systems expand; currently defaults to `4-3-3` vs `4-4-2` and supports programmatic switching via `apply_formations()`.
