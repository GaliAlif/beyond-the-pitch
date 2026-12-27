# BEYOND THE PITCH — 11v11 Realism Overhaul Implementation Roadmap

This roadmap defines the strictly incremental, verified execution order from **Phase 1** through **Phase 12**. Every phase ends with automated test execution, live Godot 4.4.1 verification, and zero-regression sign-off before advancing.

---

## Phase-by-Phase Checklist

### Phase 0 — Full Architecture Audit ✅
- [x] Inspect `project.godot`, all 5 autoloads, match scripts/scenes, `PlayerData`, `MatchStats`, `TouchControls`, `export_presets.cfg`, and existing tests.
- [x] Run baseline unit suite (`26/26`), live E2E suite (`50/50`), and 5v5 FPS/memory probe (`29.8 FPS` VSync / `773.2 FPS` uncapped, `1.93 ms` physics, `29.39 MB` RAM).
- [x] Document architecture, technical debt, risks, and migration plan in `docs/REALISM_OVERHAUL_AUDIT.md`.

### Phase 1 — 11v11 Match Foundation ✅
- [x] Create `scripts/match/pitch_geometry.gd` (`PitchGeometry` single source of truth for world-space `2200×1360` pitch, boxes, goals, normalized↔world transforms, attacking direction mirroring).
- [x] Create `data/formations.json` & `scripts/match/formation_data.gd` with `4-3-3`, `4-4-2`, and `4-2-3-1` (11 slots each, role IDs, tactical lines, attack/defense phase offsets).
- [x] Create `scripts/match/team_roster.gd` (`TeamRoster` / `RosterEntry`): 11 starters + bench substitution architecture, unique player IDs, positional attribute archetypes, career pro injection.
- [x] Upgrade pitch visual renderer + smooth `Camera2D` (follow ball/user + pitch clamp + wide-view toggle) + compact HUD minimap radar.
- [x] Refactor `football_match.gd` to spawn 22 players via `TeamRoster` & `FormationData` (no hardcoded player coordinates).
- [x] **Gate**: Roster/Formation/PitchGeometry unit tests (`tests/unit/test_phase1_foundation.gd`: 50/50 passed), live 11v11 runtime QA (`tests/runtime/test_phase1_11v11_qa.tscn`: 35/35 passed), baseline unit tests (26/26 passed), full E2E regression (50/50 passed), 7 visual screenshots verified, 0 exit leaks.

### Phase 2 — Advanced Ball Physics ✅
- [x] Implement modular `scripts/match/ball/` package (`BallPhysicsConfig`, `BallPhysicsComponent`, `BallTrajectory`, `BallControlSystem`, `BallInteractionSystem`).
- [x] Upgrade `scripts/match/match_ball.gd` to independent 2.5D ball simulation (`position`, `velocity`, `acceleration`, `height`/`vz`, gravity, grass friction, rolling/air drag, ground bounce, topspin/backspin/sidespin Magnus curves, goalpost/crossbar deflection, player body rebound, 2.5D shadow/altitude visuals).
- [x] Remove permanent ball attachment; implement discrete dribbling touches, ball trapping, first-touch quality (scaled by real `PlayerData` attributes), all 4 pass types, all 4 shot types, GK catch/parry, and loose-ball recovery with strict single-owner validation.
- [x] **Gate**: 18-category ball physics unit suite (`tests/unit/test_phase2_ball_physics.gd`: 37/37 passed), live visual QA (`tests/runtime/test_phase2_ball_qa.tscn`: 9/9 passed, 8 screenshots verified, ball step `29.9–38.9 µs`), plus all regression suites (26 + 50 + 35 + 50 = 161/161 passed) and 0 shutdown leaks.

### Phase 3 — Realistic Responsive Player Movement ✅
- [x] Implement modular `scripts/match/movement/` package (`MovementConfig`, `PlayerMovementState`, `PlayerStaminaComponent`, `PlayerMovementResolver`, `PlayerMovementComponent`) shared across all 22 user and AI footballers.
- [x] Implement acceleration curves (standing/jogging/sprinting + speed-dependent falloff), natural deceleration vs. active braking, momentum preservation, speed-dependent angular rotation & turning radius, sharp-turn momentum loss & ball separation integration, shielding mobility & tackle resistance, and stamina/fatigue hysteresis (never drains while stationary).
- [x] Wire real `PlayerData` attributes (`pace`, `agility`, `strength`, `stamina`, `dribbling`) cleanly while keeping low-rated youth players responsive.
- [x] **Gate**: 20-category movement unit suite (`tests/unit/test_phase3_movement.gd`: 47/47 passed), live visual QA & 22-player benchmark (`tests/runtime/test_phase3_movement_qa.tscn`: 24/24 passed, 9 screenshots verified, 22-player movement step `472.0 µs` avg), plus full regression suite (276/276 total assertions passing, 0 errors/warnings/leaks).

### Phase 4 — Unified Football Action System ✅
- [x] Implement modular `scripts/match/actions/` package (`FootballActionConfig`, `PassingSystem`, `ShootingSystem`, `DefendingSystem`, `InterceptionSystem`, `PhysicalDuelSystem`, `BallContestSystem`, `FootballActionSystem`) shared identically by user and all 21 AI footballers.
- [x] Integrate Ground, Driven, Lofted, Through Ball, and One-Touch passing; Normal, Power, Finesse, Charged (with bounded power-vs-accuracy trade-off), and First-Time shooting; Standing & Sliding tackles; Passing-lane Interceptions; multi-attribute Shoulder Challenges & Shielding Contests; and arrival-time Loose-Ball Contests using strictly real `PlayerData` attributes.
- [x] **Gate**: 25-category unit suite (`tests/unit/test_phase4_football_actions.gd`: 47/47 passed), live visual QA & 22-player benchmark (`tests/runtime/test_phase4_actions_qa.tscn`: 23/23 passed, 10 screenshots verified, `FootballActionSystem` step `142.5 µs` avg), plus full regression suite (346/346 total assertions passing, 0 errors/warnings/leaks).

### Phase 5 — Two-Layer 11v11 Tactical AI ✅
- [x] Create `scripts/match/ai/tactical_ai_config.gd` (`TacticalAIConfig`) & `scripts/match/ai/team_tactical_ai.gd` (Layer A, 5 Hz update): all 9 team tactical states (`ATTACKING`, `BUILD_UP`, `FINAL_THIRD`, `DEFENSIVE_TRANSITION`, `DEFENDING`, `HIGH_PRESS`, `MID_BLOCK`, `LOW_BLOCK`, `COUNTER_ATTACK`), dynamic defensive line, compactness, width, depth, pass-in-flight continuity, coordinated pressing (strict max 1–2 pressers), and opponent-first marking.
- [x] Refactor `scripts/match/match_ai_controller.gd` + create `scripts/match/ai/individual_ai.gd` (Layer B, 10 Hz tactical eval + 60 Hz Phase 3 steering & Phase 4 actions): role-aware positioning (`CB`/`FB`/`CDM`/`CM`/`CAM`/`WINGER`/`STRIKER`), overlapping/underlapping runs, through-ball & far-post runs, cover-shadow pressing, passing-lane interception & coverage, goal-side marking, defensive recovery, and anti-clumping.
- [x] **Gate**: 24-category tactical AI unit suite (`tests/unit/test_phase5_tactical_ai.gd`: 42/42 passed), live visual QA & 300-frame 22-player benchmark (`tests/runtime/test_phase5_tactical_ai_qa.tscn`: 23/23 passed, 10 screenshots verified, Layer A `739.0 µs`, Layer B `502.5 µs`, Total AI `1467.6 µs`), plus full 12-suite regression (411/411 total assertions passing, 0 errors/warnings/leaks).

### Phase 6 — Specialized Goalkeeper AI ✅
- [x] Create `scripts/match/ai/goalkeeper_ai_config.gd` (`GoalkeeperAIConfig`) & `scripts/match/ai/goalkeeper_ai.gd` (`GoalkeeperAI`): goal-angle bisection positioning with boundary clamps & anti-oscillation, 2.5D trajectory prediction reusing `BallTrajectory.predict_intercept_at_x()`, bounded reaction delay, committed diving (`STANDING_SAVE`, `AERIAL_CATCH`, `DIVE_LEFT`, `DIVE_RIGHT`, `DIVE_LOW`, `DIVE_HIGH`) with recovery delay, catch vs. safe-zone outward parry vs. emergency deflection, post-parry rebound recovery with defender yield coordination, and tactical short/medium/long distribution (`BUILD_UP`, `COUNTER_ATTACK`, `ATTACKING`).
- [x] Wire real `PlayerData` attributes (`reflexes`, `handling`, `positioning`, `agility`, `composure`, `decisions`) cleanly with zero schema changes.
- [x] **Gate**: 22-category goalkeeper unit suite (`tests/unit/test_phase6_goalkeeper_ai.gd`: 36/36 passed), live visual QA & 300-frame 22-player benchmark (`tests/runtime/test_phase6_goalkeeper_qa.tscn`: 23/23 passed, 10 screenshots visually inspected, `GoalkeeperAI` `96.5 µs` avg for both GKs), plus full 14-suite regression (`470/470` total assertions passing, 0 errors/warnings/leaks).

### Phase 7 — Modular Referee & Match Rules System ✅
- [x] Create modular `scripts/match/rules/` package (`RefereeConfig`, `MatchRulesSystem`, `FoulDetectionSystem`, `OffsideSystem`, `RefereeSystem`, `SetPieceSystem`, `MatchRestartController`) implementing all 11 explicit match flow states (`KICKOFF`, `LIVE`, `STOPPAGE`, `FOUL`, `FREE_KICK`, `PENALTY`, `THROW_IN`, `CORNER`, `GOAL_KICK`, `HALF_TIME`, `FULL_TIME`) with legal transition validation and stoppage live-action blocking.
- [x] Implement deterministic foul detection, bounded referee decision delay, advantage rule & recall, yellow / 2nd-yellow / direct-red cards, active-roster player dismissal (preserving career `PlayerData` & `save_version = 1`), Law 11 kick-frame offside snapshot + active involvement (with level-defender & halfway-line edge cases), all 7 legal match restarts, TeamTacticalAI set-piece/10-man adaptation, and GoalkeeperAI stoppage pause + penalty goal-line locking.
- [x] Expand `MatchManager.MatchState` cleanly with `HALF_TIME` and `SET_PIECE` while preserving `FULL_TIME` and reward idempotency.
- [x] **Gate**: 25-category unit suite (`tests/unit/test_phase7_referee_rules.gd`: 40/40 passed), live visual QA & 300-frame benchmark (`tests/runtime/test_phase7_referee_qa.tscn`: 23/23 passed, 10 screenshots visually inspected, Referee/Offside step `13.4 µs` avg), plus full 16-suite regression (`533/533` total assertions passing, 0 errors/warnings/leaks).

### Phase 8 — Unified Player Control & Switching ✅
- [x] Create modular `scripts/match/control/` package (`PlayerControlConfig`, `PlayerSelectionSystem`, `PlayerSwitchingSystem`, `PlayerControlResolver`, `PlayerControlManager`) plus `PlayerControlHUD` (`scripts/ui/player_control_hud.gd`) with cached eligible-player lookup, strict mutual exclusion (`count_user_controlled <= 1`), and seamless AI ↔ User handoff.
- [x] Upgrade `MatchInput` with `action_switch_player` (`Q`/`Tab` + Android `SwitchMargin/SwitchBtn`) while preserving all existing PC & Android bindings and action/charge buffers.
- [x] Implement manual nearest/directional switching, smart automatic switching (pass reception, possession change, defensive contest) with cooldown, hysteresis, active-steering anti-yank guard, and GK auto-switch policy preserving `GoalkeeperAI` saves & distribution.
- [x] Handle Career Pro red-card dismissal handoff to eligible teammates, clean Spectator / Match-Watch Mode when zero eligible teammates remain, and interactive set-piece taker cycling & Free-Kick / Penalty aiming reticles.
- [x] **Gate**: 20-category unit suite (`tests/unit/test_phase8_player_control.gd`: 55/55 passed), live visual QA & 300-frame 11v11 benchmark (`tests/runtime/test_phase8_control_qa.tscn`: 25/25 passed, 10 screenshots visually inspected, `PlayerControlManager` `65.4 µs` avg), plus full 18-suite regression (`615/615` total assertions passing, 0 errors/warnings/leaks).

### Phase 9 — 16-Bit Animation & Match Presentation ✅
- [x] Create modular `scripts/match/animation/` package (`PlayerAnimationConfig`, `PlayerAnimationState`, `PlayerAnimationController`, `PlayerSpriteAnimator`, `BallPresentationController`, `RefereeAnimationController`, `MatchPresentationManager`) strictly decoupled from physics/rules authority.
- [x] Author original coherent 16-bit placeholder sprite sheets (`assets/sprites/sheets/sheet_{user,home,away,gk,referee}.png`, shared across all 22 players + referee with `TEXTURE_FILTER_NEAREST`) covering full locomotion, football actions, goalkeeper specialist poses, referee signals, and contextual goal celebrations.
- [x] Enhance ball presentation (rotation, aerial shadow separation, kick/bounce/post/goal impact bursts, power/finesse shot trails) and contextual goal celebrations (scorer, gathering teammates, conceding GK reaction, clean return to kickoff formation).
- [x] **Gate**: Phase 9 unit suite (`tests/unit/test_phase9_animation.gd`: 62/62 passed), live visual & multi-frame motion QA + 300-frame benchmark (`tests/runtime/test_phase9_presentation_qa.tscn`: 23/23 passed, 10 screenshots + 3 multi-frame motion filmstrips/GIFs visually verified, `MatchPresentationManager` `121.9 µs` avg), plus full 20-suite regression (`700/700` total assertions passing, 0 errors/warnings/leaks).

### Phase 10 — Career System Integration ✅
- [x] Create modular `scripts/career/` integration systems (`MatchRatingSystem`, `PlayerDevelopmentSystem`, `CareerProgressionSystem`, `CareerMatchSync`) maintaining single authoritative career data ownership and strict separation of concerns.
- [x] Expand `PlayerData`, `MatchStats`, `MatchManager`, `CareerManager`, `MatchFootballer`, `MatchBall`, and `FootballMatch` for Career Pro stat isolation (`is_career_pro`), Starting XI / sub appearances, live `minutes_played` (respecting dismissals), `shots_on_target`, `interceptions`, `saves`, `clean_sheets`, `fouls_committed`, `yellow_cards`, `red_cards`, `potential` cap, `form`, `morale`, `squad_status`, `manager_confidence`, `reputation`, season `club_objective`, `unlocked_milestones`, and persisted `applied_match_ids` across reloads — preserving `save_version = 1` backward compatibility.
- [x] Integrate full match summary feedback, match attribute gains, progression metrics, club objectives, and milestone notifications cleanly into `MatchSummary` and `CareerDashboard`.
- [x] **Gate**: Phase 10 unit suite (`tests/unit/test_phase10_career_integration.gd`: 39/39 passed), live integration & UI visual QA (`tests/runtime/test_phase10_career_qa.tscn`: 19/19 passed, 4 UI screenshots visually verified, `CareerMatchSync` `73.6 µs` avg, Save `1.09 ms`), plus full 22-suite regression (`758/758` total assertions passing, 0 errors/warnings/leaks).

### Phase 11 — Profiling & Performance Optimization ✅
- [x] Build & run full 8-scenario profiling harness (`tests/performance/test_phase11_profiler.tscn`, Scenarios A–H: Main Menu, Career Dashboard, Match Init, Full 11v11 Match, High-Intensity Gameplay, Match Summary & Career Sync, Save/Load, and Long-Session 900-frame / 3-reload leak check) and document baseline in `docs/PHASE11_PERFORMANCE_BASELINE.md`.
- [x] Implement evidence-backed optimizations across AI/GK scheduling (`GoalkeeperAI` 60 Hz runaway fix + staggered Home/Away Layer A/B + genuine turnover tracking), dirty-flagged HUD/ControlHUD/Referee/Sprite updates (`HUD -86.8%`, `Presentation -78.5%`), baked `PitchRenderer` pixel stands (`Render Objects -71.6%`), draw buffer reuse, and action spatial culling (`Actions -33.4%` high-intensity).
- [x] Author Android profiling readiness audit & physical device checklist (`docs/PHASE11_ANDROID_PROFILING.md`) and optimization report (`docs/PHASE11_OPTIMIZATION_REPORT.md`).
- [x] **Gate**: Phase 11 headless performance guards (`tests/unit/test_phase11_perf_guards.gd`: 32/32 passed), live OpenGL performance & long-session regression suite (`tests/performance/test_phase11_perf_regression.tscn`: 22/22 passed), plus full 24-suite regression (`812/812` total assertions passing, `0` errors, `0` warnings, `0` shutdown leaks, `0.00 MB` long-session memory growth).

### Phase 12 — Transfer Market, Contracts & Squad Management ✅ APPROVED
- [x] Build single authoritative deterministic repository (`TransferMarketRepository`, `TransferPlayerListing`, `TransferMarketFilter`, `TransferMarketSystem`) wrapping canonical `PlayerData` across all 8 clubs (`128` players) with O(1)-invalidated filter caching and zero random market regeneration.
- [x] Implement `ContractData` & `ContractManagementSystem` (`ACTIVE`/`EXPIRING`/`EXPIRED`/`NEGOTIATING`/`TERMINATED`, validation, single-active-contract guard, renewal proposals, wage budget checks, release clauses, expiring alerts).
- [x] Implement `TransferOfferData` & `TransferNegotiationSystem` (multi-stage permanent transfers: deterministic club asking price, counter-offers, revised bids, withdrawals, Stage 2 player contract negotiation, Stage 3 atomic `transaction_id`-idempotent transfer settlement with pre-mutation contract term validation).
- [x] Implement `SquadManagementSystem` (complete squad overview, Starting XI vs subs, position depth/shortages, 6 squad roles, youth promotion, transfer listing, registration/removal with duplicate/two-club prevention, active-match mutation lock).
- [x] Integrate cleanly with `SaveManager` (preserving `SAVE_VERSION = 1` via optional root `"club_management"` block + legacy v1 compatibility) and `CareerManager`, and build 4 cohesive dark management UI panels (`TransferMarketView`, `NegotiationsView`, `ContractsView`, `SquadManagementView`) inside `CareerDashboard` with zero per-frame match overhead.
- [x] **Official Approval Gate (2026-12-06)**: **26 / 26 suites passing — `966 / 966` assertions** (`13/13` headless unit suites `619/619` incl. Phase 12 `106/106` + `13/13` live OpenGL suites `347/347` incl. Phase 12 `48/48` and Phase 11 live perf `22/22` @ `469.5 FPS` uncapped), static validator (`113` GDScripts, `0` errors / `0` warnings), `0` shutdown leaks / `0` orphans / `0` leaked RIDs, `SaveManager.SAVE_VERSION = 1` preserved, and complete Phase 12 documentation (`PHASE12_{ARCHITECTURE,TRANSFER_MARKET,CONTRACTS,NEGOTIATION_SYSTEM,SAVE_COMPATIBILITY,QA_REPORT}.md` + `PROJECT_HEALTH_AUDIT_PHASE12.md`).

### Phase 13 — Career World & Competition Engine (`DESIGN COMPLETE — AWAITING USER APPROVAL`)
- [x] **Milestone 13.0 — Architecture & Data Audit**: Completed deep source audit against Git checkpoint `main @ d1c5ba4` and authored complete Phase 13 design suite (`docs/PHASE13_ARCHITECTURE_BLUEPRINT.md`, `docs/PHASE13_IMPLEMENTATION_ROADMAP.md`, `docs/PHASE13_DATA_CONTRACTS.md`, `docs/PHASE13_QA_STRATEGY.md`, `docs/PHASE13_SAVE_COMPATIBILITY_DESIGN.md`).
- [ ] **Milestone 13.1 — Squad-to-Match Bridge** (`SquadMatchBridge` bridging managed Starting XI & subs into `TeamRoster` / `FootballMatch`).
- [ ] **Milestone 13.2 — Competition Domain Core** (`CompetitionData`, `SeasonData`, `FixtureData`, `MatchResultData`, `LeagueTableData`, `CompetitionRepository`).
- [ ] **Milestone 13.3 — Fixture Generator & Season Calendar** (deterministic Circle-Method round-robin scheduler with even & odd/BYE handling).
- [ ] **Milestone 13.4 — League Standings Engine** (`StandingsSystem` with `3*W + D`, configurable tie-breakers, and O(1) cache).
- [ ] **Milestone 13.5 — Match Result Synchronization & Save v1** (`CompetitionResultSync`, `CompetitionManager`, idempotent home/away sync, optional `"competitions"` under `SAVE_VERSION = 1`).
- [ ] **Milestone 13.6 — Season Progression & Career UI** (`CompetitionsView` in `CareerDashboard`, season completion & rollover, full visual & regression QA).

*Status: `DESIGN COMPLETE — AWAITING USER APPROVAL`. No Phase 13 implementation files created.*
