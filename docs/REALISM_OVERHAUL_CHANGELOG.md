# BEYOND THE PITCH — Realism Overhaul Changelog

---

## Phase 12 — Transfer Market, Contracts & Squad Management (2026-12-06 — OFFICIALLY APPROVED)

### Final QA Gate & Checkpoint Hardening
- `scripts/career/negotiation/transfer_negotiation_system.gd` — Added pre-mutation contract term validation guard (`fee > 0`, `proposed_wage > 0`, `duration_seasons in 1..5`, `release_clause >= 0`, `signing_bonus >= 0`) inside `complete_transfer()` before recording `tx_id` or mutating budgets/registration for airtight atomicity.
- `tests/runtime/{test_phase3_movement_qa,test_phase4_actions_qa,test_phase8_control_qa,test_phase9_presentation_qa}.gd`, `tests/runtime_e2e_qa.gd`, & `tests/performance/test_phase11_perf_regression.gd` — Applied surgical test-harness setup-isolation & uncapped VSync sampling fixes (zero weakened assertions, zero gameplay script edits), achieving an unbroken **26/26 suite (`966/966` assertions)** pass.
- `docs/PROJECT_HEALTH_AUDIT_PHASE12.md` & `README.md` — Added Phase 12 checkpoint health audit and updated project overview to reflect approved Phases 1–12.

### New Files
- `scripts/career/transfer/transfer_player_listing.gd` (`TransferPlayerListing`) — Wraps canonical `PlayerData` with club registration, `Availability` (`AVAILABLE`, `LISTED`, `NOT_FOR_SALE`, `UNAVAILABLE`), `SquadRole` (`KEY_PLAYER` through `YOUTH_PROSPECT`), deterministic `compute_market_value()` and `compute_fair_weekly_wage()`, validation, and serialization (linking Career Pro directly to `CareerManager.player` with zero duplication).
- `scripts/career/transfer/transfer_market_filter.gd` (`TransferMarketFilter`) — Multi-criteria search, exact position / position-group (`GK`/`DEF`/`MID`/`FWD`), age, OVR, value, listed/available, club filter, and deterministic sorting (`rating`, `age`, `value`, `potential`) with O(1) cache key generation.
- `scripts/career/transfer/transfer_market_repository.gd` (`TransferMarketRepository`) — Single authoritative deterministic database seeding 8 clubs × 16 players = 128 listings from `data/clubs.json`, club transfer/wage budgets & financial health, active/expiring contracts, offers, histories, `processed_tx_ids` idempotency store, and `version_counter` cache invalidation.
- `scripts/career/transfer/transfer_market_system.gd` (`TransferMarketSystem`) — Cached market browsing (`browse_players`) and complete player profile snapshots (`get_player_profile`).
- `scripts/career/contracts/contract_data.gd` (`ContractData`) & `scripts/career/contracts/contract_management_system.gd` (`ContractManagementSystem`) — Full contract lifecycle (`ACTIVE`, `EXPIRING`, `EXPIRED`, `NEGOTIATING`, `TERMINATED`), validation, single-active-contract enforcement, deterministic renewal evaluation, wage budget & signing bonus validation, release clause updates, and expiring-contract alerts.
- `scripts/career/negotiation/transfer_offer_data.gd` (`TransferOfferData`) & `scripts/career/negotiation/transfer_negotiation_system.gd` (`TransferNegotiationSystem`) — Multi-stage permanent transfer workflow (Stage 1 deterministic club asking price, `ACCEPTED`/`COUNTER_OFFER`/`REJECTED`, revised bids, counter acceptance, withdrawal; Stage 2 player personal contract negotiation; Stage 3 atomic, `transaction_id`-idempotent transfer settlement updating both clubs' finances, contracts, and squad registrations).
- `scripts/career/squad/squad_management_system.gd` (`SquadManagementSystem`) — Complete squad overview, Starting XI vs substitutes calculation, position depth & shortage diagnostics, squad role assignment, youth promotion, transfer-listing toggle, signing registration & removal (with duplicate/two-club prevention), and strict active-match mutation locking.
- `scripts/career/ui/transfer_market_view.gd` (`TransferMarketView`), `scripts/career/ui/negotiations_view.gd` (`NegotiationsView`), `scripts/career/ui/contracts_view.gd` (`ContractsView`), & `scripts/career/ui/squad_management_view.gd` (`SquadManagementView`) — Four cohesive dark football management UI views (on-demand refresh only, zero per-frame polling, zero placeholder buttons).
- `tests/unit/test_phase12_management.gd` — 106-assertion headless unit suite covering Transfer Market, Contracts, Multi-Stage Negotiations, Squad Management, Finances, Active-Match Lock, and JSON Serialization / Idempotency.
- `tests/runtime/test_phase12_management_qa.tscn` & `tests/runtime/test_phase12_management_qa.gd` — 48-assertion live OpenGL E2E & Visual QA suite verifying all 4 management UI views (4 screenshots), full disk save/load, legacy v1 compatibility, `.bak` backup recovery, future version rejection, and live active-match locking.
- `docs/PHASE12_ARCHITECTURE.md`, `docs/PHASE12_TRANSFER_MARKET.md`, `docs/PHASE12_CONTRACTS.md`, `docs/PHASE12_NEGOTIATION_SYSTEM.md`, `docs/PHASE12_SAVE_COMPATIBILITY.md`, & `docs/PHASE12_QA_REPORT.md`.

### Modified Files
- `scripts/autoload/save_manager.gd` — Preserved `SAVE_VERSION = 1` and all existing caller signatures while adding optional root `"club_management"` persistence and backward-compatible loading (`club_management: {}` on legacy pre-Phase-12 saves).
- `scripts/autoload/career_manager.gd` — Mounted `management_repo` and `transfer_market`, added deterministic legacy-save initialization, post-match contract expiration refresh & Career News alerts, active-match safety lock (`is_match_active()`), and complete transfer/contract/negotiation/squad facade APIs.
- `scenes/career/career_dashboard.tscn` & `scripts/career/career_dashboard.gd` — Added `CLUB MANAGEMENT` sidebar section (`TransfersBtn`, `NegotiationsBtn`, `ContractsBtn`, `SquadBtn` with live open-offer & expiring-contract badges) and mounted the 4 on-demand views inside `ContentStack` while preserving every existing Phase 1–10 node path.

### Preserved Systems
- `SaveManager.SAVE_VERSION = 1`, `PlayerData` schema, match reward idempotency, all Phase 1–11 11v11 gameplay/physics/AI/GK/referee/control/animation/career systems, and Phase 11 match performance budgets preserved with zero per-frame match overhead.

---

## Phase 11 — Profiling & Performance Optimization (2026-12-06)

### New Files
- `tests/performance/test_phase11_profiler.tscn` & `tests/performance/test_phase11_profiler.gd` — Full live OpenGL (`GL Compatibility`) performance profiling harness measuring Scenarios A–H (Main Menu idle, Career Dashboard, Match Init, Full 11v11 Match, High-Intensity Gameplay, Match Summary & Career Sync, Save/Load, and Long-Session 900-frame / 3-reload memory & stability test) and exporting structured JSON reports.
- `tests/unit/test_phase11_perf_guards.gd` — 32-assertion headless unit regression guard verifying GoalkeeperAI 20 Hz cadence & shot-threat wake-up, AI buffer reuse & attribute fast paths, FootballActionSystem active cooldown tracking, InterceptionSystem spatial culling, BallPresentationController buffer reuse, HUD/Referee dirty-flagging, PitchRenderer baked stands, and CareerMatchSync / serialization budgets.
- `tests/performance/test_phase11_perf_regression.tscn` & `tests/performance/test_phase11_perf_regression.gd` — 22-assertion live OpenGL performance & long-session stability regression suite enforcing render FPS, baked render-object ceiling, GK cadence, subsystem microsecond budgets, and multi-reload zero-leak stability.
- `docs/PHASE11_PERFORMANCE_BASELINE.md`, `docs/PHASE11_OPTIMIZATION_REPORT.md`, & `docs/PHASE11_ANDROID_PROFILING.md` — Baseline profiling report, before/after optimization report, and Android readiness audit + on-device profiling checklist.

### Modified Files (Evidence-Backed Optimizations)
- `scripts/match/ai/goalkeeper_ai.gd` — Fixed `_decision_accum = 99.0` 60 Hz runaway bug (restoring exact ~20 Hz cadence with immediate shot-threat & reaction-completion wake-up) and added per-GK cached attribute lookup after the decision gate (`-40.9%` GK updates, `-36.6%` GK CPU).
- `scripts/match/match_ai_controller.gd` — Staggered Home/Away Layer A & Layer B scheduled ticks across alternating frames to cut peak AI spikes (`-21.8%` to `-25.4%`), tracked `_last_possessing_team` so same-team loose-ball bounces never spam Layer A while genuine turnovers trigger instantaneously, and spatially culled `p.try_pickup_ball(ball)` to loose balls within `48 px`.
- `scripts/match/ai/team_tactical_ai.gd`, `scripts/match/ai/individual_ai.gd`, & `scripts/match/match_footballer.gd` — Reused scratch buffers (`_presser_candidates`, `_assigned_defs`, `_back_xs_buf`), replaced inner-loop `distance_to()` with `distance_squared_to()`, added `marking_attr`, prioritized direct `*_attr` reads, reused static/member `PackedVector2Array` draw polygons, and dirty-gated player `queue_redraw()`.
- `scripts/match/football_match.gd` & `scripts/ui/player_control_hud.gd` — Added dirty-flag tracking for match stats text, stamina bar/tier, and `PlayerControlHUD` state, cutting `_update_live_player_hud()` by `-86.8%` to `-89.5%`.
- `scripts/match/animation/referee_animation_controller.gd` & `scripts/match/animation/player_sprite_animator.gd` — Dirty-flagged referee sprite/label/theme-override updates & redraws and guarded 22-player `Sprite2D` property writes (`-78.5%` presentation overhead in standard play).
- `scripts/match/pitch_renderer.gd` — Baked ~840 static pixel-art crowd `draw_rect()` calls into 2 shared half-resolution `ImageTexture` strips (`TEXTURE_FILTER_NEAREST`), cutting match canvas render objects by `-71.6%` (`1,195 → 339`) with pixel-identical retro visuals.
- `scripts/match/animation/ball_presentation_controller.gd`, `scripts/match/match_ball.gd`, & `scripts/ui/tactical_minimap.gd` — Precomputed static 14-point unit ellipse table + reused `_shadow_pts`, dirty-gated `MatchBall` redraws, and tuned `TacticalMinimap` refresh to `20 Hz`.
- `scripts/match/actions/football_action_system.gd`, `scripts/match/actions/interception_system.gd`, `scripts/match/actions/ball_contest_system.gd`, & `scripts/match/ball/ball_interaction_system.gd` — Added spatial culling before `extract_player_attrs()` in `InterceptionSystem`, tracked `_active_cooldown_count` to eliminate idle `.keys()` array allocations, and shared read-only `"none"` result constants (`-33.4%` action step under high intensity).

### Preserved Systems
- All Phase 0–10 gameplay, physics, AI, GK distribution, referee/rules, control/switching, animation/presentation, career progression, `SaveManager.SAVE_VERSION = 1`, PC/Android controls, and all 22 prior automated test suites preserved with zero regressions.

---

## Phase 10 — Career System Integration (2026-12-06)

### New Files
- `scripts/career/match_rating_system.gd` (`MatchRatingSystem`) — Pure, transparent, position-aware match rating calculator (`FWD`, `MID`, `DEF`, `GK`) evaluating goals, assists, shooting efficiency (with off-target spam guard), passing volume & accuracy, tackles & interceptions, goalkeeper saves & clean sheets, discipline/mistakes (fouls, yellow/red cards, dismissal), cameo minutes dampening, and team result, returning both final rating (`3.5–10.0`) and itemized breakdown.
- `scripts/career/player_development_system.gd` (`PlayerDevelopmentSystem`) — Bounded player progression system computing post-match XP, wages/bonuses, stamina-mitigated energy/fatigue scaled by actual minutes played, form/morale deltas, and position-specific match attribute growth (capped at 1–2 gains per match and strictly bounded by `player.potential` and `MAX_ATTR`).
- `scripts/career/career_progression_system.gd` (`CareerProgressionSystem`) — Vertical-slice career progression managing `manager_confidence` (`0–100`), `reputation` (`0–100`), 5-tier `squad_status` hierarchy (`Youth Prospect` → `Rotation` → `First Team Regular` → `Key Starter` → `Club Star`), position-tailored season `club_objective` tracking with completion rewards, and idempotent career milestone unlocks (`first_appearance`, `first_goal`, `first_assist`, `first_motm`, `first_clean_sheet`, `five_goals`, `ten_appearances`, `masterclass_9`, `starting_xi_earned`, season objective).
- `scripts/career/career_match_sync.gd` (`CareerMatchSync`) — Single authoritative post-match synchronization pipeline enforcing persistent idempotent reward processing (`stats.rewards_applied` + `player.applied_match_ids`), unifying rating, development, full stat accumulation, career progression, calendar rollover, and microsecond timing (`last_sync_usec`).
- `tests/unit/test_phase10_career_integration.gd` — Dedicated 7-section, 39-assertion headless unit test suite covering all rating scenarios, starts/subs/minutes/stat sync, bounded development & potential caps, progression/objectives/milestones, persistent duplicate-reward prevention across reload, legacy & new `save_version = 1` compatibility, and sync/save/load benchmarks.
- `tests/runtime/test_phase10_career_qa.tscn` & `tests/runtime/test_phase10_career_qa.gd` — Live OpenGL end-to-end career integration & UI QA harness verifying pre-match dashboard, training, live 11v11 Career Pro attribution isolation, MatchSummary, reload duplicate-reward prevention, post-match dashboard, and milestones news (4 screenshots).

### Modified Files
- `scripts/player/player_data.gd` — Added backward-compatible `save_version = 1` career progression & stats fields (`potential`, `form`, `morale`, `squad_status`, `manager_confidence`, `reputation`, `starts`, `sub_appearances`, `minutes_played`, `shots_on_target`, `career_interceptions`, `saves`, `clean_sheets`, `fouls_committed`, `yellow_cards`, `red_cards`, `applied_match_ids`, `unlocked_milestones`, `club_objective`) with deterministic legacy v1 defaults in `from_dict()`.
- `scripts/match/match_stats.gd` — Added `started_match`, `minutes_played`, `interceptions`, `fouls_committed`, `yellow_cards`, `red_cards`, `was_dismissed`, `dismissed_minute`, `mistakes`, `clean_sheet`, `rating_breakdown`, `attribute_gains`, `form/morale/confidence/reputation` deltas, and `milestones_unlocked`; unified `calculate_rating()` onto `MatchRatingSystem`.
- `scripts/autoload/match_manager.gd` — Added live `minutes_played` tracking (stopping on Career Pro dismissal), `record_interception()`, `record_foul()`, `set_career_pro_appearance()`, and clean-sheet finalization in `finish_match()`.
- `scripts/autoload/career_manager.gd` — Wired `CareerMatchSync`, `PlayerDevelopmentSystem` (potential-bounded training), `CareerProgressionSystem`, persistent `_applied_match_ids` restoration on `load_saved_career()`, and milestone/squad-role career news generation.
- `scripts/match/match_footballer.gd`, `scripts/match/match_ball.gd`, & `scripts/match/football_match.gd` — Isolated Career Pro individual stat attribution (`is_career_pro`) so switched teammates never double-count or bleed stats into the Career Pro; wired Career Pro Starting XI appearance, interceptions, fouls, and cards into `MatchManager`.
- `scripts/match/match_summary.gd`, `scenes/match/match_summary.tscn`, & `scripts/career/career_dashboard.gd` — Integrated Starter/Sub & minutes, interceptions, fouls, cards, clean sheets, match attribute growth, form/morale/confidence/reputation, squad role, potential, season club objective progress, and unlocked milestone notifications into the existing retro UI.

### Preserved Systems
- `SaveManager.SAVE_VERSION = 1` preserved with 100% backward compatibility for pre-Phase-10 saves; all Phase 0–9 gameplay, physics, AI, rules, control, animation, and baseline tests passed with zero regressions.

---

## Phase 9 — 16-Bit Animation & Match Presentation (2026-12-05)

### New Files
- `scripts/match/animation/player_animation_config.gd` (`PlayerAnimationConfig`) — Tunable animation `Resource` defining locomotion FPS curves, speed-scale clamps, synchronized action follow-through durations, and anti-jitter locomotion dwell.
- `scripts/match/animation/player_animation_state.gd` (`PlayerAnimationState`) — Complete visual animation state enumeration (10 locomotion states, 13 football action states, 12 specialist GK states, 3 celebration/reaction states, and `DISMISSED`) mapped to preallocated `PackedInt32Array` frame sequences (zero per-frame heap allocations).
- `scripts/match/animation/player_animation_controller.gd` (`PlayerAnimationController`) — Pure, deterministic, autoload-free animation state machine reading gameplay telemetry (movement, actions, GK AI, dismissal, celebrations) with speed-scaled playback, stride-cursor continuity (no abrupt resets), 8-way directional facing & horizontal flip, and visual-only sprite squash/stretch/jump juice. Strictly zero authority over physics, collisions, or rules.
- `scripts/match/animation/player_sprite_animator.gd` (`PlayerSpriteAnimator`) — Static shared `Texture2D` sheet cache loading only 5 textures total across all 22 players + referee (`TEXTURE_FILTER_NEAREST`, `12×4` player grid, `8×1` referee grid) with fallback to legacy static sprites.
- `scripts/match/animation/ball_presentation_controller.gd` (`BallPresentationController`) — Decoupled visual presentation for `MatchBall`: spin/roll rotation, 2.5D altitude lift & scale, aerial shadow separation, color-coded kick impact shockwaves, turf bounce dust rings, metallic post/crossbar hit sparks, goal-net impact bursts, and subtle power/finesse shot motion trails.
- `scripts/match/animation/referee_animation_controller.gd` (`RefereeAnimationController`) — Expressive non-colliding 16-bit on-pitch referee visual node tracking midfield parallel to play and rendering whistle waves, foul directional point, both-arms advantage signal, raised yellow card, raised red card, and match lifecycle signals.
- `scripts/match/animation/match_presentation_manager.gd` (`MatchPresentationManager`) — Coordinates contextual goal celebrations (individual scorer jump/fist-pump, up to 3 nearest teammates jogging in to gather and celebrate, conceding goalkeeper hands-on-hips reaction, guaranteed reset to kickoff formation without blocking `MatchManager`), event screen flashes, referee visual signals, and microsecond timing (`last_step_usec`).
- `tests/unit/test_phase9_animation.gd` — Dedicated 10-section, 62-assertion headless unit test suite covering initialization, shared textures, locomotion, directional/stride continuity, action/GK/ball/referee/celebration synchronization, dismissed/spectator/set-piece guards, and 22-player budget.
- `tests/runtime/test_phase9_presentation_qa.tscn` & `tests/runtime/test_phase9_presentation_qa.gd` — Live OpenGL visual & multi-frame motion QA harness + 300-frame 11v11 benchmark capturing all 10 required screenshots and 3 multi-frame motion bursts (`sprint_brake`, `gk_dive`, `goal_celeb`).

### New Placeholder Art Assets (Original Coherent 16-Bit Pixel Sheets)
- `assets/sprites/sheets/sheet_user.png` (`384×128`, `12×4` @ `32×32`, **original placeholder art** — Career Pro crimson/white kit + golden headband across all 48 locomotion/action/celebration frames).
- `assets/sprites/sheets/sheet_home.png` (`384×128`, `12×4` @ `32×32`, **original placeholder art** — Home team crimson/white kit).
- `assets/sprites/sheets/sheet_away.png` (`384×128`, `12×4` @ `32×32`, **original placeholder art** — Away team royal blue/gold kit).
- `assets/sprites/sheets/sheet_gk.png` (`384×128`, `12×4` @ `32×32`, **original placeholder art** — Goalkeeper amber/gold kit + high-contrast mint-emerald padded gloves).
- `assets/sprites/sheets/sheet_referee.png` (`256×32`, `8×1` @ `32×32`, **original placeholder art** — On-pitch referee charcoal/black kit with whistle, foul point, advantage, yellow card, red card, and goal/full-time frames).
- All 4 original static single-frame sprites (`player_user.png`, `player_home.png`, `player_away.png`, `player_gk.png`) and `football.png` were preserved untouched.

### Modified Files
- `scripts/match/match_footballer.gd` — Integrated `PlayerAnimationController` and `PlayerSpriteAnimator`, synchronized pass/shot/header/tackle/intercept/GK-dive (0-frame latency)/GK-save/GK-distribution triggers to actual gameplay execution events, added celebration visual hooks, and halted animation cleanly on `mark_dismissed()`.
- `scripts/match/match_ball.gd` — Delegated visual rotation, shadow separation, trails, and kick/bounce/post/goal impact bursts to `BallPresentationController` while leaving Phase 2 `BallPhysicsComponent` untouched.
- `scripts/match/football_match.gd` — Mounted `RefereeAnimationController` (outside `PlayersLayer` to preserve exact 22-child count), `MatchPresentationManager`, and non-blocking `PresentationFlashRect`; routed kickoff, goal celebration, half-time, full-time, restart, foul/card, advantage, and dismissal events cleanly.
- `scripts/match/control/player_switching_system.gd` — Prioritized Career Pro possession acquisition over the distant off-screen steering guard so Career Pro receives immediate control upon gaining possession.

### Preserved Systems
- All Phase 0–8 gameplay, physics, locomotion, actions, tactical AI, goalkeeper AI, referee/offside rules, unified player control, `PlayerData` schema, `SaveManager` (`save_version = 1`), Career, Training, `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 8 — Unified Player Control & Switching (2026-12-04)

### New Files
- `scripts/match/control/player_control_config.gd` (`PlayerControlConfig`) — Centralized `Resource` storing manual/auto switch cooldowns, defensive hysteresis distance & score margins, directional switching cone & distance weights, pass-receiver alignment thresholds, goalkeeper switching policy (`allow_auto_switch_to_gk = false` default to preserve `GoalkeeperAI` saves & distribution; `allow_manual_switch_to_gk = true`), set-piece aiming turn speed, and switch-pulse feedback duration.
- `scripts/match/control/player_selection_system.gd` (`PlayerSelectionSystem`) — Cached eligible-player selection engine (excludes null/freed nodes safely via `is_instance_valid()` before casting, substitutes, and dismissed players; enforces goalkeeper eligibility rules) supporting initial Career Pro selection with outfield fallback, nearest-to-ball selection, directional input cone selection, pass-receiver selection, goal-side defensive contest evaluation, and deterministic set-piece taker cycling.
- `scripts/match/control/player_switching_system.gd` (`PlayerSwitchingSystem`) — Coordinates manual switching (directional when stick/keys held, nearest-to-ball otherwise) and automatic switching (pass-receiver handoff, teammate possession acquisition, defensive ball-contesting) with explicit cooldown timers, hysteresis anti-thrashing guards, active-steering anti-yank protection, and stoppage restrictions.
- `scripts/match/control/player_control_resolver.gd` (`PlayerControlResolver`) — Atomic AI ↔ User control handoff enforcing strict mutual exclusion (`count_user_controlled <= 1`), preserving locomotion velocity & position without teleports, and notifying `MatchAIController.notify_control_handoff()` to eliminate dual AI+user command conflicts.
- `scripts/match/control/player_control_manager.gd` (`PlayerControlManager`) — Single authoritative coordinator for live control, Career Pro red-card dismissal handoff (auto-switches to best eligible teammate or transitions cleanly into Spectator / Match-Watch Mode when zero eligible teammates remain, without altering `PlayerData` or spawning replacements), interactive set-piece taker cycling & aiming, HUD state snapshot, and microsecond performance profiling (`last_step_usec`).
- `scripts/ui/player_control_hud.gd` (`PlayerControlHUD`) — Crisp 16-bit retro top-left HUD pill displaying controlled player name, shirt number, position code, Career Pro (`[PRO]`) vs. Teammate (`[TM]`) vs. Goalkeeper (`[GK]`) badges, subtle switch flash, active set-piece aim hints, and prominent crimson `SPECTATOR MODE` watch indicator.
- `tests/unit/test_phase8_player_control.gd` — Dedicated 14-section, 55-assertion headless unit test suite covering all 20 Phase 8 requirements with strict zero-leak cleanup.
- `tests/runtime/test_phase8_control_qa.tscn` & `tests/runtime/test_phase8_control_qa.gd` — Live OpenGL Phase 8 visual QA harness + 300-frame 11v11 benchmark capturing 10 screenshots across manual/directional/auto switches, set-piece aiming, TouchControls `SWITCH`, Career Pro red-card handoff, and Spectator Mode.

### Modified Files
- `project.godot` — Added `action_switch_player` bound to `Q` and `Tab` with zero conflicts against existing PC controls.
- `scripts/match/match_input.gd` — Added `_switch_buffer`, `action_switch_player` polling, `trigger_virtual_switch()`, `consume_switch()`, and `clear_buffers()` reset while preserving all existing PC & Android action buffers.
- `scenes/ui/touch_controls.tscn` & `scripts/ui/touch_controls.gd` — Added ergonomic `SwitchMargin/SwitchBtn` (`SWITCH`) anchored cleanly above the 2×2 action grid without altering existing `$LeftMargin/VirtualJoystick` or `$RightMargin/ActionGrid/*` node paths.
- `scripts/match/ai/individual_ai.gd` & `scripts/match/match_ai_controller.gd` — Added `IndividualAI.clear_intent()` and `MatchAIController.notify_control_handoff()` to clear stale intents on newly user-controlled players and immediately refresh role-aware AI on released players.
- `scripts/match/match_footballer.gd` — Added switch-feedback pulse ring, overhead selection chevron, distinct Career Pro vs. switched teammate ring/name styling, persistent subtle Career Pro identity marker when AI-controlled, and interactive dashed set-piece aiming reticle.
- `scripts/match/rules/match_restart_controller.gd` — Added `get_active_awarded_team()`, `get_active_aim_dir()`, `set_active_aim_dir()`, and legal taker-swapping `set_active_taker()`.
- `scenes/match/football_match.tscn` & `scripts/match/football_match.gd` — Mounted `PlayerControlHUD`, updated Pause overlay control hints (`Q/Tab: Switch`), connected `pass_requested` across all home starters, integrated `PlayerControlManager` into live play, pass launches, red-card dismissals, Spectator Mode camera tracking, and interactive Free-Kick / Penalty aiming (automatically clearing center banner once aiming begins).

### Preserved Systems
- All Phase 0–7 systems, `PlayerData` schema, `SaveManager` (`save_version = 1`), Career, Training, `MatchStats`, `MatchSummary`, `GoalkeeperAI` distribution, and existing PC/Android controls remained 100% functional with zero regressions.

---

## Phase 7 — Modular Referee & Match Rules System (2026-12-04)

### New Files
- `scripts/match/rules/referee_config.gd` (`RefereeConfig`) — Centralized `Resource` holding bounded, deterministic thresholds for decision delay, advantage window & gain, foul/card severities, dangerous-tackle speed/angle limits, offside tolerance/involvement radii, and official set-piece legal stand-off distances.
- `scripts/match/rules/match_rules_system.gd` (`MatchRulesSystem`) — Authoritative 11-state match flow state machine (`KICKOFF`, `LIVE`, `STOPPAGE`, `FOUL`, `FREE_KICK`, `PENALTY`, `THROW_IN`, `CORNER`, `GOAL_KICK`, `HALF_TIME`, `FULL_TIME`) with explicit legal transition validation, stoppage live-action guards, penalty-area check, and boundary out-of-play classification (`throw_in`, `corner`, `goal_kick`).
- `scripts/match/rules/foul_detection_system.gd` (`FoulDetectionSystem`) — Deterministic tackle/slide/velocity/contact-intensity/ball-first-vs-player-first/dangerous-challenge/illegal-GK-contact evaluator using real `DefendingSystem`, `MatchFootballer`, and `MatchBall` data; explicitly marks handball unsupported without fabricating missing hand colliders.
- `scripts/match/rules/offside_system.gd` (`OffsideSystem`) — Authentic FIFA Law 11 offside evaluator capturing attacking positions at kick frame, computing second-last opponent with zero heap allocations, enforcing opponent-half and level-defender tolerance rules, ignoring passive offside positions, and calling offside only upon active touch/interference.
- `scripts/match/rules/referee_system.gd` (`RefereeSystem`) — Referee decision delay, advantage play & possession-loss recall, whistle/stoppage telemetry, yellow card, automatic second-yellow → red card, direct red card, and active-roster player dismissal preserving career `PlayerData` and `SaveManager` v1 intact.
- `scripts/match/rules/set_piece_system.gd` (`SetPieceSystem`) — Legal ball/taker/player layout builder for all 7 restarts (Kickoff, Throw-In, Goal Kick, Corner Kick, Direct Free Kick with 2–4 man wall, Indirect Free Kick, Penalty Kick with GK on goal line & box cleared), adapting cleanly to reduced dismissed rosters.
- `scripts/match/rules/match_restart_controller.gd` (`MatchRestartController`) — Single controlled stoppage → legal setup → restart execution → `LIVE` pathway reusing Phase 4 `FootballActionSystem` kick/pass APIs and tracking indirect free-kick second-touch requirements.
- `tests/unit/test_phase7_referee_rules.gd` — Dedicated 25-category, 40-assertion headless unit test suite.
- `tests/runtime/test_phase7_referee_qa.tscn` & `tests/runtime/test_phase7_referee_qa.gd` — Live OpenGL Phase 7 visual QA harness + 300-frame benchmark capturing all 10 required screenshots.

### Modified Files
- `scripts/autoload/match_manager.gd` — Added `HALF_TIME` and `SET_PIECE` to `MatchState` plus `half_time_reached` signal while preserving `FULL_TIME` priority and reward idempotency.
- `scripts/match/ball/ball_physics_component.gd` & `scripts/match/match_ball.gd` — Added `boundary_side`/`boundary_pos` metadata plus `ball_out_of_play` and `pass_launched` signals while preserving exact Phase 2 rebound physics.
- `scripts/match/match_footballer.gd` & `scripts/ui/tactical_minimap.gd` — Added `tackle_evaluated` signal, `is_dismissed`/`mark_dismissed()`, yellow/red card badges, and minimap exclusion for dismissed players.
- `scripts/match/ai/team_tactical_ai.gd`, `scripts/match/ai/goalkeeper_ai.gd`, & `scripts/match/match_ai_controller.gd` — Coordinated set-piece modes (`configure_set_piece()`), 10-man/short-handed tactical adaptation after dismissals, and GoalkeeperAI stoppage pause + penalty goal-line locking (`PENALTY_SET`).
- `scripts/match/football_match.gd` — Integrated `MatchRulesSystem`, `RefereeSystem`, `OffsideSystem`, and `MatchRestartController` into live match flow, out-of-play restarts, half-time break, indirect free-kick goal rule, and microsecond referee profiling (`get_last_referee_usec()`).
- `tests/runtime/test_phase4_actions_qa.gd` — Cleared Scenario 7's staged sliding-from-behind pending referee call before staging isolated Scenarios 8–10.

### Preserved Systems
- All Phase 0–6 systems, `PlayerData` schema, `SaveManager` (`save_version = 1`), Career, Training, `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 6 — Specialized Goalkeeper AI System (2026-12-04)

### New Files
- `scripts/match/ai/goalkeeper_ai_config.gd` (`GoalkeeperAIConfig`) — Centralized `Resource` storing tunable goalkeeper parameters: independent 20 Hz decision cadence (`0.05s`), trajectory horizon/sub-step, angle-bisection & boundary/anti-oscillation parameters, bounded reaction delay (`0.045s`–`0.210s`), diving reach/speed/duration/recovery, catch-vs-parry thresholds, safe-zone parry flanks, rebound recovery coordination, and distribution hold/distance ranges.
- `scripts/match/ai/goalkeeper_ai.gd` (`GoalkeeperAI`) — Independent goalkeeper AI component operating outside outfield `IndividualAI` while integrating with `MatchAIController` and `TeamTacticalAI`: angle-bisection positioning with strict goal-line/penalty-area constraints, 2.5D shot trajectory prediction via `BallTrajectory.predict_intercept_at_x()` (reusing scratch `BallPhysicsComponent` with zero duplicated physics), bounded attribute scaling (`reflexes`, `handling`, `positioning`, `agility`, `composure`, `decisions`), committed diving (`STANDING_SAVE`, `AERIAL_CATCH`, `DIVE_LEFT`, `DIVE_RIGHT`, `DIVE_LOW`, `DIVE_HIGH`) with recovery delay, catch vs. safe-zone outward parry vs. emergency deflection, post-parry rebound recovery with defender yield coordination, and tactical short/medium/long distribution (`BUILD_UP`, `COUNTER_ATTACK`, `ATTACKING`).
- `tests/unit/test_phase6_goalkeeper_ai.gd` — Dedicated 22-category, 36-assertion headless unit test suite covering initialization, goal-line/penalty bounds, angle bisection, lateral tracking & deadzone, ground/aerial/off-target prediction, reaction delay, reflexes/agility scaling, dive direction/commitment/reach, catch/parry/safe-zone parrying, rebound recovery, tactical distribution, numerical stability, consecutive shots, and 11v11 compatibility.
- `tests/runtime/test_phase6_goalkeeper_qa.tscn` & `tests/runtime/test_phase6_goalkeeper_qa.gd` — Live OpenGL Phase 6 visual QA harness + 300-frame 22-player benchmark capturing all 10 required goalkeeper screenshots.

### Modified Files
- `scripts/match/ball/ball_trajectory.gd` — Added reusable `predict_intercept_at_x()` helper stepping a cached scratch `BallPhysicsComponent` to predict ground/aerial/spinning trajectories and goal-line on-target crossings with zero duplicated physics.
- `scripts/match/match_footballer.gd` — Added `positioning_attr` mapped strictly from existing `PlayerData.positioning`, committed GK dive state & kinematics (`start_gk_dive()`, dive deceleration, post-dive recovery delay, reach/height bonuses), and lightweight top-down visual cues (`GK_DIVE`, `GK_CATCH`, `GK_PARRY`, `GK_AERIAL`).
- `scripts/match/ball/ball_interaction_system.gd` & `scripts/match/match_ball.gd` — Integrated Phase 6 `GoalkeeperAI.decide_catch_or_parry()` with safe-zone outward parry impulse, aerial claim detection, dive reach/height bonuses, and opponent awareness while preserving 100% backward compatibility with Phase 2 APIs.
- `scripts/match/match_ai_controller.gd` & `scripts/match/football_match.gd` — Instantiated independent `home_gk_ai` & `away_gk_ai`, replaced placeholder `_run_goalkeeper()` with `GoalkeeperAI` scheduling, added rebound defender-coordination clearance, parry notification hook, and `last_gk_ai_usec` / `get_last_gk_ai_usec()` profiling.
- `scripts/match/actions/football_action_system.gd` & `scripts/match/ai/individual_ai.gd` — Extended GK long-kick target scan radius to `1150.0` units, protected ball-holding GKs from illegal tackles/shoulder barges, and added realistic release-space screening (`GK_SCREEN_PRESS`) for pressing forwards.

### Preserved Systems
- All Phase 0–5 systems (11v11, 3 formations, 2.5D ball physics, modular locomotion, unified actions, two-layer tactical AI), `PlayerData` schema, `SaveManager` (`save_version = 1`), Career, Training, `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 5 — Two-Layer 11v11 Tactical AI System (2026-12-03)

### New Files
- `scripts/match/ai/tactical_ai_config.gd` (`TacticalAIConfig`) — Centralized `Resource` storing tunable two-layer AI parameters: 5 Hz Layer A team interval (`0.20s`), 10 Hz Layer B individual interval (`0.10s`), hard primary-presser cap (`max_primary_pressers = 2`), stamina pressing gates (`min_team_avg_stamina_high_press`, `min_player_stamina_to_press`), dynamic defensive line bounds, formation width/depth/compactness ranges, counter-attack & transition durations, anti-clumping separation radii, and passing/shooting/tackle decision thresholds.
- `scripts/match/ai/team_tactical_ai.gd` (`TeamTacticalAI`, Layer A — 5 Hz) — Team-level tactical brain managing all 9 tactical states (`ATTACKING`, `BUILD_UP`, `FINAL_THIRD`, `DEFENSIVE_TRANSITION`, `DEFENDING`, `HIGH_PRESS`, `MID_BLOCK`, `LOW_BLOCK`, `COUNTER_ATTACK`), dynamic formation slot projection preserving `4-3-3`/`4-4-2`/`4-2-3-1` topology across ball zones, dynamic defensive line/width/depth/compactness, coordinated pressing (strict max 1–2 primary pressers with beaten-player exclusion + 1–2 passing-lane cover players), opponent-first nearest-defender marking assignments, and pass-in-flight possession continuity (`pending_pass_sender`).
- `scripts/match/ai/individual_ai.gd` (`IndividualAI`, Layer B — 10 Hz) — Role-aware individual decision engine (`GK`, `CB`, `FB`, `CDM`, `CM`, `CAM`, `WINGER`, `STRIKER`) covering on-ball carrier decisions (user pass call priority, shooting windows, progressive/through/lofted passes, safe dribble/shield), off-ball attacking movements (`BUILD_UP_SPLIT`, `OVERLAP_RUN`, `UNDERLAP_RUN`, `PIVOT_SUPPORT`, `SHORT_SUPPORT`, `WIDE_STRETCH`, `FAR_POST_RUN`, `THROUGH_BALL_RUN`, `COUNTER_ATTACK`), defending behaviors (`PRIMARY_PRESS` with cover-shadow approach, active pass-lane interception read, `LANE_COVER`, `DEFENSIVE_RECOVERY`, goal-side `MARK_OPPONENT` with CB defensive-line clamping), and teammate anti-clumping (excluding goalkeeper).
- `tests/unit/test_phase5_tactical_ai.gd` — Dedicated 24-category, 42-assertion headless unit test suite covering all 9 tactical states, all 3 formations, pressing cap invariants, beaten-presser fallback, lane cover, stamina-gated pressing, role-specific attacking & defensive behaviors, anti-clumping, attribute scaling, exact 5 Hz / 10 Hz cadence, determinism, and NaN/Inf numerical stability.
- `tests/runtime/test_phase5_tactical_ai_qa.tscn` & `tests/runtime/test_phase5_tactical_ai_qa.gd` — Live OpenGL Phase 5 visual QA harness + 300-frame 22-player tactical benchmark capturing all 10 required tactical screenshots.

### Modified Files
- `scripts/match/match_ai_controller.gd` — Refactored into the two-layer scheduler (`TeamTacticalAI` at 5 Hz + `IndividualAI` at 10 Hz + 60 Hz steering through Phase 3 `step_movement()` and action execution through Phase 4 `perform_pass`/`perform_shoot`/`perform_tackle`), eliminating per-frame array allocations, preserving existing `_run_goalkeeper()` for Phase 6, and exposing `configure_teams()`, `reset_tactics()`, `get_team_context()`, `get_player_intent()`, `last_team_ai_usec`, `last_individual_ai_usec`, `last_step_usec`, `team_update_count`, and `individual_update_count`.
- `scripts/match/football_match.gd` — Wired `_ai_controller.configure_teams(home_form.id, away_form.id)` on match setup and `_ai_controller.reset_tactics()` on kickoff resets; exposed `get_last_team_ai_usec()`, `get_last_individual_ai_usec()`, and `get_ai_controller()`.
- `tests/runtime/test_phase2_ball_qa.gd` & `tests/runtime/test_phase4_actions_qa.gd` — Updated deterministic scenario staging (clearing open bounce lane from Phase 5 wide wingers, resetting tactical cache between staged scenarios) so live regression suites test isolated physics/action interactions cleanly alongside Phase 5 tactical AI.

### Preserved Systems
- All Phase 0, Phase 1 (11v11, 3 formations, `MatchCamera`, `TacticalMinimap`), Phase 2 (2.5D ball physics), Phase 3 (modular 22-player locomotion & stamina), Phase 4 (unified football actions), existing Goalkeeper AI (scoped for Phase 6), Career, Training, `SaveManager` (`save_version = 1`), `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 4 — Unified Football Action System (2026-12-03)

### New Files
- `scripts/match/actions/football_action_config.gd` (`FootballActionConfig`) — Centralized `Resource` storing tunable cooldowns, stamina costs, charge curves, overcharge spread trade-offs, pressure/orientation/weak-foot modifiers, standing & sliding tackle geometry, interception lane corridors, physical duel impulses, and loose-ball contest parameters.
- `scripts/match/actions/passing_system.gd` (`PassingSystem`) — Contextual passing selector and modifier engine (`GROUND_PASS`, `DRIVEN_PASS`, `LOFTED_PASS`, `THROUGH_BALL`, one-touch pass) integrating real `PlayerData` attributes (`passing`, `vision`, `dribbling`, `first_touch`, `composure`, `agility`, `preferred_foot`), body orientation, velocity stability, opponent pressure, and deterministic reason tags while delegating 2.5D trajectory math to Phase 2 `BallTrajectory`.
- `scripts/match/actions/shooting_system.gd` (`ShootingSystem`) — Contextual shooting selector and modifier engine (`NORMAL_SHOT`, `POWER_SHOT`, `FINESSE_SHOT`, `FIRST_TIME_SHOT`, charged shots) integrating `shooting`, `composure`, `dribbling`, `first_touch`, `strength`, `agility`, `preferred_foot`, bounded charge power-vs-accuracy trade-offs (with overcharge spread & elevation risk), distance, angle, velocity, and pressure.
- `scripts/match/actions/defending_system.gd` (`DefendingSystem`) — Short-range standing tackles (range, facing arc, shielding resistance, clean win vs. poke-loose deflection) and committed sliding tackles (forward momentum, duration, extended corridor reach, agility-scaled recovery delay, and `foul_risk` metadata for Phase 7).
- `scripts/match/actions/interception_system.gd` (`InterceptionSystem`) — Passing-lane interception evaluator weighting `interceptions`, `decisions`, `positioning`, `agility`, `first_touch`, body orientation, movement toward lane, ball speed, and aerial height clearance (clean trap vs. deflection, zero magnetic stealing).
- `scripts/match/actions/physical_duel_system.gd` (`PhysicalDuelSystem`) — Multi-attribute shoulder challenges (`strength` 32%, `agility`/balance 26%, `pace`/momentum 18%, `dribbling`/`tackling`+`composure` 14%, `stamina` 10%) and back-to-defender shielding contests with physical push impulses and recovery timers.
- `scripts/match/actions/ball_contest_system.gd` (`BallContestSystem`) — Loose-ball contest resolver combining kinematic arrival-time estimation, reach, orientation, balance, and reactions into a single physical winner or 50/50 ricochet knock without teleportation.
- `scripts/match/actions/football_action_system.gd` (`FootballActionSystem`) — Centralized, pure, deterministic action orchestrator managing validation, per-player cooldowns, stamina costs, execution APIs, per-frame interception/duel/contest stepping, and microsecond profiling (`last_step_usec`, `last_action_usec`).
- `tests/unit/test_phase4_football_actions.gd` — Dedicated 25-category, 47-assertion headless unit test suite.
- `tests/runtime/test_phase4_actions_qa.tscn` & `tests/runtime/test_phase4_actions_qa.gd` — Live OpenGL Phase 4 visual QA harness + 300-frame 22-player benchmark capturing all 10 required screenshots.

### Modified Files
- `scripts/match/match_input.gd` & `scripts/ui/touch_controls.gd` — Added bounded charge-on-hold tracking for Shoot and Pass (keyboard & Android touch buttons) plus contextual Finesse modifier (`is_finesse_modifier()`) while keeping all instant `trigger_virtual_*()` APIs 100% backward-compatible.
- `scripts/match/match_footballer.gd` — Routed `perform_pass()`, `perform_shoot()`, and `perform_tackle()` (standing & sliding) through shared `FootballActionSystem`; added sliding momentum/recovery kinematics, `apply_duel_impulse()`, and lightweight visual feedback cues (charge arc, slide sweep arc, interception/duel/contest rings).
- `scripts/match/match_ai_controller.gd` — Routed all AI passing, shooting, standing tackles, and sliding tackles through the shared `FootballActionSystem` with contextual pass/shot/tackle selection and light passing-lane awareness.
- `scripts/match/football_match.gd` — Owned and injected single shared `FootballActionSystem` across all 22 footballers, added `_step_unified_actions()` applying interception/duel/loose-contest outcomes through existing `MatchBall` ownership APIs, and exposed `get_action_system()` / `get_last_action_step_usec()`.

### Preserved Systems
- All Phase 0, Phase 1 (11v11, 3 formations, `MatchCamera`, `TacticalMinimap`), Phase 2 (2.5D ball physics), Phase 3 (modular 22-player locomotion & stamina), Career, Training, `SaveManager` (`save_version = 1`), `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 3 — Realistic Responsive Player Movement System (2026-12-03)

### New Files
- `scripts/match/movement/movement_config.gd` (`MovementConfig`) — Centralized `Resource` storing tunable locomotion parameters shared across all 22 footballers: speed tiers (walk/jog/run/sprint), acceleration curves (from standing, jogging, sprinting, speed-dependent falloff), natural deceleration vs. active braking, speed-dependent angular turn rates & turning radius, sharp-turn momentum loss & balance mitigation, ball-carrying & shielding mobility, stamina consumption/recovery/exhaustion hysteresis, fatigue penalties, and delta/speed caps.
- `scripts/match/movement/player_movement_state.gd` (`PlayerMovementState`) — Authoritative 9-state locomotion machine (`IDLE`, `WALKING`, `JOGGING`, `RUNNING`, `SPRINTING`, `BRAKING`, `TURNING`, `SHIELDING`, `RECOVERING`) with transition classifier and state-name helpers.
- `scripts/match/movement/player_stamina_component.gd` (`PlayerStaminaComponent`) — Deterministic stamina & fatigue simulation: sprint drain scaled inversely by `PlayerData.stamina`, faster stationary recovery vs. moving recovery, strict non-drain guarantee while stationary, post-sprint recovery delay, exhaustion hysteresis (`sprint_exit_min_stamina = 4.0` → `exhausted_recover_stamina = 20.0`), and bounded speed/acceleration penalties.
- `scripts/match/movement/player_movement_resolver.gd` (`PlayerMovementResolver`) — Allocation-free pure deterministic kinematics solver implementing speed-dependent acceleration, natural coasting, active opposite-input braking, smooth momentum preservation, speed-dependent angular turning & physical turning radius, sharp-turn momentum loss & ball-control stress, shielding mobility, real `PlayerData` attribute mapping (`pace`, `agility`, `strength`, `stamina`, `dribbling`), and NaN/Inf sanitization.
- `scripts/match/movement/player_movement_component.gd` (`PlayerMovementComponent`) — Unified per-footballer locomotion facade composing config, stamina, resolver, state, turn-stress decay, and per-step microsecond profiling (`last_step_usec`).
- `tests/unit/test_phase3_movement.gd` — Dedicated 20-category, 47-assertion headless unit test suite covering acceleration, max speed, natural deceleration, active braking, momentum preservation, turning responsiveness, turning radius, sprint acceleration, stamina consumption, stamina recovery & idle non-drain, fatigue effects, real `PlayerData` scaling, dribbling movement, sharp-turn ball separation, shielding, AI/user parity, numerical stability, determinism, and pitch boundaries.
- `tests/runtime/test_phase3_movement_qa.tscn` & `tests/runtime/test_phase3_movement_qa.gd` — Live OpenGL Phase 3 visual QA harness + 300-frame 22-player locomotion benchmark capturing all 9 required screenshots.

### Modified Files
- `scripts/match/match_footballer.gd` — Replaced single-curve `step_movement()` with shared `PlayerMovementComponent`; backed `facing_dir`, `match_stamina`, `movement_state`, `is_sprinting`, `is_shielding`, and `last_turn_stress` as single-source-of-truth properties; added `want_shield: bool = false` parameter, shielding tackle resistance scaled by `strength`, lightweight state-driven visual cues (facing flip, subtle stride bob/lean, braking/turning/shielding/low-stamina ring feedback), and `get_last_movement_usec()`.
- `scripts/match/ball/ball_control_system.gd` — Integrated carrier locomotion telemetry (`is_sprinting`, `is_shielding`, `last_turn_stress`) safely via null-checked `Variant` lookups into `step_controlled_dribble()`: shielding pulls ball closer for protection, sprint-dribbling lengthens touch lead, and over-aggressive sharp cuts at sprint with low `dribbling`/`agility` trigger natural loose-ball separation via Phase 2's existing `LOOSE` transition.
- `scripts/match/match_input.gd` & `scripts/ui/touch_controls.gd` — Added `is_shielding()` / `set_virtual_shield()` bound contextually to holding `action_tackle` (`L` key on PC / holding `Tackle` button on Android) while in possession, preserving all existing controls.
- `scripts/match/match_ai_controller.gd` — Added `last_step_usec` profiling and close-pressure AI carrier shielding while keeping AI strictly decoupled (decisions only → shared `step_movement()` execution).
- `scripts/match/football_match.gd` — Passed contextual `want_shield` for user player while possessing the ball, guarded tackle lunge when already in possession, and added `get_last_movement_total_usec()` and `get_last_ai_usec()` benchmark helpers.

### Preserved Systems
- All Phase 0, Phase 1 (11v11, 3 formations, `MatchCamera`, `TacticalMinimap`), Phase 2 (2.5D ball physics, all 8 kick types, independent trapping/dribbling), Career, Training, `SaveManager` (`save_version = 1`), `MatchStats`, `MatchSummary`, and PC/Android controls remained 100% functional with zero regressions.

---

## Phase 2 — Advanced 2.5D Ball Physics System (2026-12-03)

### New Files
- `scripts/match/ball/ball_physics_config.gd` (`BallPhysicsConfig`) — Centralized `Resource` holding tunable 2.5D physics parameters (turf friction, rolling drag, air drag, gravity, bounce restitution, spin/Magnus coefficients, goalpost/crossbar bounds, dribble touch cadence, trap/GK reach heights, and numerical safety caps).
- `scripts/match/ball/ball_physics_component.gd` (`BallPhysicsComponent`) — Pure, deterministic, allocation-free 2.5D ball kinematics engine: independent horizontal velocity/acceleration, ground friction/rolling resistance, stop threshold, altitude & gravity, multi-bounce energy decay, topspin dip & forward bounce kick, backspin float & turf check, sidespin Magnus curve, 4-goalpost circle collisions, crossbar rebounds, boundary rebounds, and NaN/Inf sanitization.
- `scripts/match/ball/ball_trajectory.gd` (`BallTrajectory`) — Unified trajectory calculator for all 8 kick types (`GROUND_PASS`, `THROUGH_BALL`, `LOFTED_PASS`, `DRIVEN_PASS`, `NORMAL_SHOT`, `POWER_SHOT`, `FINESSE_SHOT`, `FIRST_TIME_SHOT`), driven by real `PlayerData` attributes (`passing`, `shooting`, `dribbling`, `first_touch`, `vision`, `composure`, `decisions`, `agility`, `strength`, `preferred_foot`) with optional seeded `RandomNumberGenerator` for deterministic replay.
- `scripts/match/ball/ball_control_system.gd` (`BallControlSystem`) — Independent possession state machine (`LOOSE`, `CONTROLLED`, `CONTESTED`, `IN_FLIGHT`), attribute-scaled first-touch trapping, discrete physical dribbling touches (ball is never permanently glued to the carrier), and automatic loose-ball release when separated past control distance.
- `scripts/match/ball/ball_interaction_system.gd` (`BallInteractionSystem`) — Autoload-free player–ball interaction resolver for loose-ball recovery (best single claimant), fast-shot interceptions vs. physical body deflections, and goalkeeper catch vs. outward parry rebounds (`reflexes`, `handling`, `composure`).
- `tests/unit/test_phase2_ball_physics.gd` — Dedicated 18-category, 37-assertion headless ball physics unit test suite (including seeded determinism and numerical stability).
- `tests/runtime/test_phase2_ball_qa.tscn` & `tests/runtime/test_phase2_ball_qa.gd` — Live OpenGL Phase 2 visual QA harness + 22-player microsecond ball-physics benchmark capturing all 8 required Phase 2 screenshots.

### Modified Files
- `scripts/match/match_ball.gd` — Refactored to compose `BallPhysicsConfig`, `BallPhysicsComponent`, `BallControlSystem`, and `BallInteractionSystem` with single-source-of-truth accessors (`velocity`, `height`, `vertical_velocity`, `spin`, `owner_player`), unified `apply_kick_result()` / `try_interact_player()` / `process_loose_interactions()` API, and 2.5D top-down visuals (dynamic altitude shadow ellipse, sprite elevation & scale, aerial halo, spin/shot motion trails).
- `scripts/match/match_footballer.gd` — Wired remaining real `PlayerData` attributes (`first_touch`, `agility`, `vision`, `decisions`, `strength`, `interceptions`, `handling`, `preferred_foot`); routed `try_pickup_ball`, `perform_pass`, and `perform_shoot` (including first-time shots on reachable loose balls) through `BallTrajectory` and `MatchBall`.
- `scripts/match/football_match.gd` — Integrated `_ball.process_loose_interactions(_all_players)` per physics tick, contextual sprint-modified passes/shots (`THROUGH_BALL`, `POWER_SHOT`, `FIRST_TIME_SHOT`) preserving existing PC & Android controls, and `get_ball()` helper.

### Preserved Systems
- 11v11 spawning, all 3 formations (`4-3-3`, `4-4-2`, `4-2-3-1`), `MatchCamera`, `TacticalMinimap`, `MatchInput`, `TouchControls`, `CareerManager`, `SaveManager` (`save_version = 1`), `MatchStats`, `MatchSummary`, and `AudioManager` remained 100% functional with zero regressions.

---

## Phase 1 — 11v11 Match Foundation (2026-12-03)

### New Files
- `scripts/match/pitch_geometry.gd` (`PitchGeometry`) — Authoritative world-space 11v11 pitch dimensions (`2200×1360`, aspect ratio `1.6176`, world bounds `2480×1600`), penalty/goal areas, penalty spots, goals, corners, and normalized `[0..1, 0..1]` ↔ world coordinate transforms with attacking-direction mirroring.
- `scripts/match/pitch_renderer.gd` (`PitchRenderer`) — Procedural 16-bit stadium & pitch renderer driven strictly by `PitchGeometry` constants (mowed turf stripes, stands, perimeter ad boards, markings, penalty arcs, corner arcs, goal nets).
- `data/formations.json` — Data-driven formation definitions for `4-3-3`, `4-4-2`, and `4-2-3-1` (11 slots each with role, position code, tactical line, goalkeeper flag, and normalized coordinates).
- `scripts/match/formation_data.gd` (`FormationData`) — JSON formation loader, schema/overlap/goalkeeper validator with actionable error messages, and normalized→world slot mapper.
- `scripts/match/team_roster.gd` (`TeamRoster` + `RosterEntry`) — Scalable 11-starter + configurable bench substitute architecture, unique `player_id` and shirt number assignment, positional attribute generation, direct career-pro `PlayerData` reference (no duplication), and validated substitution swap (`substitute_player`).
- `scripts/match/match_camera.gd` (`MatchCamera`) — Broadcast `Camera2D` with `STANDARD` (`0.92` zoom) and `WIDE` (`0.52` zoom) modes, smooth player+ball follow with look-ahead, and strict `WORLD_RECT` boundary clamping.
- `scripts/ui/tactical_minimap.gd` (`TacticalMinimap`) & `scenes/ui/tactical_minimap.tscn` — Lightweight 30 Hz bottom-center 16-bit radar showing pitch markings, goals, all 22 active players (distinct Home/Away/GK/User indicators), and ball location.
- `tests/unit/test_phase1_foundation.gd` — 50 headless unit tests covering `PitchGeometry`, `FormationData` validation, and `TeamRoster` (starters, subs, uniqueness, substitutions).
- `tests/runtime/test_phase1_11v11_qa.tscn` & `tests/runtime/test_phase1_11v11_qa.gd` — 35 live OpenGL runtime assertions covering 11v11 spawning across all 3 formations, camera modes/bounds, minimap 22-player tracking, performance telemetry, and 7 visual QA screenshots.

### Modified Files
- `scripts/match/match_ball.gd` — Aliased `PITCH_RECT`, `GOAL_Y_MIN`, `GOAL_Y_MAX`, and `GOAL_DEPTH` directly to `PitchGeometry`; preserved goal/assist attribution for `is_career_pro` and `is_user_controlled`.
- `scripts/match/match_footballer.gd` — Added decoupled identity/role properties (`player_id`, `shirt_number`, `formation_slot`, `attack_direction`, `is_career_pro`, `is_user_controlled`, `is_goalkeeper`, `is_substitute`, `player_data`), added `configure_from_roster(...)` while keeping legacy `configure(...)`, and migrated clamping/shooting/reset to `PitchGeometry` + `attack_direction`.
- `scripts/match/match_ai_controller.gd` — Replaced hardcoded 5v5 `640/376` pitch literals with `PitchGeometry.CENTER_SPOT`, `PitchGeometry.PITCH_RECT`, and `p.attack_direction` (existing FSM preserved pending Phase 5).
- `scripts/match/football_match.gd` & `scenes/match/football_match.tscn` — Replaced hardcoded 5v5 spawning with validated `TeamRoster` + `FormationData` 11v11 spawning (22 active players, 0 substitutes spawned); integrated `PitchRenderer`, `MatchCamera`, `TacticalMinimap`, and HUD `CAM: STD/WIDE` toggle (`C` key / button); synced formation & stamina HUD on initialization and formation change.
- `tests/runtime_e2e_qa.gd` — Updated match entity count check (`10` → `22`) and test pitch coordinates to use `PitchGeometry` so all 50 existing E2E regression assertions run against the live 11v11 match.

### Preserved Systems (Zero Breaking Changes)
- `GameManager`, `CareerManager`, `MatchManager`, `SaveManager` (`save_version = 1`), `AudioManager`, `PlayerData`, `MatchStats`, `MatchSummary`, `MatchInput`, `TouchControls`, `data/clubs.json`, and `data/training.json` all remained intact and fully functional.
