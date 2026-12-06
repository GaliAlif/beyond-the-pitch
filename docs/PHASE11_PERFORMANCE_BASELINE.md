# PHASE 11 — PERFORMANCE BASELINE REPORT

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GL Compatibility` / OpenGL 3.3.0)  
**Profiling Harness:** `tests/performance/test_phase11_profiler.tscn` (`--disable-vsync`)  
**Host Hardware (Desktop Baseline):** 12th Gen Intel Core i3-1215U, Intel UHD Graphics, Windows  
**Android Hardware Status:** No physical Android device or `adb` binary present on this workstation (desktop simulation only; see `docs/PHASE11_ANDROID_PROFILING.md`).

---

## 1. Executive Baseline Overview

All 8 required profiling scenarios (**A–H**) were executed against the unmodified, verified **Phase 10** codebase (`22 / 22` suites, `758 / 758` assertions passing) prior to making any optimization changes.

- **Overall Stability:** Excellent — `0` orphan nodes across every scenario, `0.00 MB` static memory growth and `0` object/node growth across 900 live match frames + 3 full scene reload cycles (Scenario H).
- **Render Headroom (Desktop):** High average render throughput (`668–953 FPS` uncapped on desktop), leaving strong headroom on PC, **but** live 11v11 simulation exhibits measurable CPU spikes (`AI max = 5,720 µs`, `p95 = 3,196 µs`), redundant per-frame HUD/UI rebuilds (`253–259 µs/frame`), over-triggered AI cadences (`TeamA = 14.3 Hz`, `IndivB = 18.8 Hz`, `GK = 35.3 Hz/GK`), and per-frame `PackedVector2Array`/Dictionary/theme-override churn that directly impact mobile (Android) frame pacing and battery efficiency.

---

## 2. Scenario-by-Scenario Baseline Measurements (A–H)

| Scenario | Render FPS (Avg) | Render Frame Avg / P95 / Max (ms) | Draw Calls (Avg) | Render Objects (Avg) | Static RAM (MB) | Peak RAM (MB) | VRAM / Tex Mem (KB) | Nodes / Objects | Orphans |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Main Menu Idle** (120f) | `668.4` | `1.50 / 2.86 / 4.32` | `18.0` | `234.0` | `37.40` | `59.88` | `18,558.9 / 12,298.0` | `35 / 1,519` | `0` |
| **B. Career Dashboard** (120f) | `953.3` | `1.04 / 2.54 / 3.06` | `86.0` | `792.0` | `41.76` | `59.88` | `18,876.5 / 12,582.6` | `223 / 1,918` | `0` |
| **C. Match Init** (22 players) | — | Cold: `474.72 ms` / Warm 22p respawn: `13.16 ms` | — | — | `50.39` (`+8.63`) | `59.88` | — (5 shared sheets) | `161 / —` | `0` |
| **D. Full 11v11 Match** (360f sim + 180f render) | `677.4` | `1.48 / 3.96 / 7.86` | `98.3` | `1,195.2` | `50.76` | `65.90` | `22,061.8 / 9,491.5` | `161 / 2,010` | `0` |
| **E. High-Intensity Gameplay** (240f sim + 180f render) | `782.0` | `1.28 / 3.30 / 5.76` | `102.3` | `1,209.2` | `50.66` | `65.90` | `22,061.8 / 9,491.5` | `161 / 2,009` | `0` |
| **F. Match Summary & Career Sync** | `876.8` | `1.14 ms` (trans: `60.75 ms`, sync: `94.3 µs`) | `18.0` | — | `53.00` | `65.90` | — | — | `0` |
| **G. Save & Load** (6,750 B JSON) | — | Cold save: `2.84 ms` / Warm: `1.56 ms` / Cold load: `18.47 ms` / Warm: `10.07 ms` / Summary: `1.12 ms` | — | — | — | — | — | — | `0` |
| **H. Long-Session** (900f, 3 reloads) | — | Physics tick avg: `16.66 → 16.66 ms` (`0.00 ms` drift) | — | — | `55.04 → 55.04` (`+0.00`) | `65.90` | Tex: `9,704.8` stable | `161 / 2,014` (`+0 / +0`) | `0` |

---

## 3. Match Simulation Subsystem Breakdown (Scenarios D & E)

| Subsystem | Scenario D Avg (µs) | Scenario E Avg (µs) | Scenario D P95 / Max (µs) | Cadence / Notes |
|---|---:|---:|---:|---|
| **`MatchAIController.step_all` (Total)** | **`1,868.8`** | **`1,826.6`** | **`3,196.0 / 5,720.0`** | **#1 Bottleneck (~62% of match script CPU)** |
| ↳ `TeamTacticalAI` (Layer A, 2 teams) | `571.9` | `553.7` | — | **86 updates / 6.0s = 14.3 Hz** (target: ~5 Hz!) |
| ↳ `IndividualAI` (Layer B, 2 teams) | `630.1` | `677.9` | — | **113 updates / 6.0s = 18.8 Hz** (target: ~10 Hz!) |
| ↳ `GoalkeeperAI` (2 GKs combined) | `89.7` | `104.7` | — | **423 updates / 6.0s = 35.3 Hz/GK** (target: ~20 Hz!) |
| ↳ `PlayerMovementComponent` (22 players) | `453.0` | `509.4` | — | `~20.6 µs/player` (22 `CharacterBody2D` active objects, `0.5–0.8` collision pairs/frame) |
| **`FootballMatch._update_live_player_hud()`** | **`253.1`** | **`258.5`** | — | **#2 Bottleneck — runs unconditionally at 60 Hz** |
| **`MatchPresentationManager + Referee`** | **`101.2`** | **`103.8`** | — | **#3 Bottleneck — `RefereeAnimationController` calls `add_theme_color_override` + `queue_redraw()` at 60 Hz** |
| **`FootballActionSystem.step_match_actions()`** | **`85.8`** | **`132.0`** | — | **#4 Bottleneck — `.keys()` array & dict allocations every frame** |
| **`PlayerControlManager.step_live()`** | `73.5` | `38.0` | — | Low cost, allocates return dict each tick |
| **`BallPhysicsComponent.step()`** | `23.3` | `24.6` | — | Ultra-fast |
| **`RefereeSystem + OffsideSystem`** | `11.8` | `23.4` | — | Ultra-fast |

### Career & Save Subsystem Breakdown (Scenarios F & G)
- **`CareerMatchSync.sync_match_to_career()`:** `94.3 µs` avg (`116.0 µs` max)
  - `MatchRatingSystem.evaluate()`: `11.4 µs`
  - `PlayerDevelopmentSystem.evaluate_match_development()`: `16.3 µs`
  - `CareerProgressionSystem.apply_post_match_progression()`: `26.9 µs`
- **`PlayerData` Serialization:** `to_dict()` = `134.6 µs`, `from_dict()` = `216.1 µs` (`6,750 B` JSON payload)
- **`SaveManager` I/O:** `warm_save` = `1.56 ms`, `summary_read` = `1.12 ms`. Note: `cold_load` (`18.47 ms`) and `warm_load` (`10.07 ms`) immediately following `save_career()` (`file.flush()`) reflect Windows NTFS write-barrier + antivirus real-time scan latency on freshly written files rather than GDScript parsing overhead (`from_dict` is `0.22 ms`, cached `summary_read` is `1.12 ms`).

---

## 4. Measured Bottlenecks & Ranked Optimization Plan

### Priority 1 — AI Scheduling, Spikes & Hot-Path Allocations (`MatchAIController`, `TeamTacticalAI`, `IndividualAI`, `GoalkeeperAI`)
1. **Unstaggered Dual-Team Spikes (`5,720 µs` max):** Currently both Home and Away `TeamTacticalAI` + both `IndividualAI` evaluations execute on the exact same physics tick, and transient loose-ball ownership flips immediately force full Layer A + Layer B recomputation (`14.3 Hz` / `18.8 Hz` instead of `5 Hz` / `10 Hz`).
   - *Fix:* Stagger Home vs Away Layer A and Layer B ticks across alternating frames during scheduled updates, debounce transient rapid ownership flips (while remaining immediate on genuine team possession changes), and eliminate redundant `p.try_pickup_ball(ball)` calls when the ball is already owned or >48 px away.
2. **Dynamic `Node.get(...)` & Allocation Churn in AI Loops:** `TeamTacticalAI` and `IndividualAI` call Variant property lookups (`p.get("...")`) and `distance_to()` (`sqrt`) inside `O(N^2)` marking, pass-option, and anti-clumping loops, and allocate new `presser_candidates` Dictionaries + `assigned_defs` every update.
   - *Fix:* Add typed `MatchFootballer` fast paths (with duck-typed fallback for unit tests), switch distance comparisons to `distance_squared_to()`, and reuse pre-allocated scratch buffers.
3. **GoalkeeperAI Per-Frame `extract_player_attrs()` & Over-Triggering (`35.3 Hz/GK`):** `GoalkeeperAI.update()` allocates an 18-key `Dictionary` via `BallInteractionSystem.extract_player_attrs(gk)` on every 60 Hz tick even when the 20 Hz decision timer has not elapsed.
   - *Fix:* Early-out on non-decision frames before extracting attributes, and cache `gk_attrs` when unchanged.

### Priority 2 — HUD & Presentation Dirty-Flagging (`FootballMatch`, `PlayerControlHUD`, `RefereeAnimationController`, `PlayerSpriteAnimator`)
1. **60 Hz Unconditional HUD Rebuild (`253–259 µs/frame`):** `_update_live_player_hud()` formats strings, allocates a 13-key `get_hud_state()` Dictionary, and calls `add_theme_color_override()` twice on every physics frame even when stats and controlled player are unchanged.
   - *Fix:* Dirty-flag match stats text, stamina bar threshold/color tier, and `PlayerControlHUD` state so updates execute only on actual state transitions.
2. **60 Hz Referee Theme Override & Redraw (`101–104 µs/frame`):** `RefereeAnimationController._sync_visuals()` calls `_label.add_theme_color_override()` and `queue_redraw()` every single physics tick even when idle/jogging with no signal active.
   - *Fix:* Dirty-flag sprite frame/flip/label/color and only call `queue_redraw()` when visual state changes or an active animated signal (e.g., whistle arc) is ticking.
3. **22-Player Unconditional Sprite Writes:** `PlayerSpriteAnimator.apply_controller_to_sprite()` writes 5 `Sprite2D` properties for all 22 players every physics tick even when unchanged.
   - *Fix:* Guard `frame`, `flip_h`, `position`, `rotation`, and `scale` writes with equality checks.

### Priority 3 — Rendering & Draw Buffer Reuse (`BallPresentationController`, `MatchBall`, `MatchFootballer`, `TacticalMinimap`)
1. **Per-Frame `PackedVector2Array` + Trig Allocations:** `BallPresentationController._draw_ellipse()` allocates a 14-point `PackedVector2Array` and evaluates 14 `cos`/`sin` pairs every draw frame; `MatchFootballer._draw()` allocates selection chevron/arrowhead `PackedVector2Array`s every frame.
   - *Fix:* Precompute static unit ellipse points and reuse member `PackedVector2Array` scratch buffers; guard `MatchBall` and `MatchFootballer` `queue_redraw()` calls with dirty checks.
2. **Minimap Refresh Rate:** `TacticalMinimap` redraws at 30 Hz; lowering to 20 Hz (`0.05s`) cuts radar CPU & canvas re-submission by 33% with indistinguishable visual fluidity.

### Priority 4 — Action System & Loose-Ball Fast Paths (`FootballActionSystem`, `BallInteractionSystem`)
1. **Per-Frame Cooldown `.keys()` & Empty Dict Allocations (`86–132 µs/frame`):** `FootballActionSystem.tick_cooldowns()` iterates and allocates `.keys()` arrays every tick even when no cooldowns are active; `step_match_actions()` and `BallInteractionSystem` allocate fresh `"none"` Dictionaries every tick.
   - *Fix:* Track active cooldowns and prune expired entries; reuse shared read-only `"none"` result dictionaries; use `distance_squared_to()` + typed `MatchFootballer` fast paths.

### Explicitly Non-Bottlenecked Systems (Do Not Speculatively Rewrite)
- `BallPhysicsComponent` (`23 µs/frame`), `RefereeSystem + OffsideSystem` (`12–23 µs/frame`), `CareerMatchSync` (`94 µs` post-match), and `SaveManager` backup recovery (`1.56 ms` warm save) are already well within budget and will be preserved untouched.
