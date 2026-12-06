# BEYOND THE PITCH — PROJECT HEALTH AUDIT & PHASE 12 CHECKPOINT

**Checkpoint Date:** 2026-12-06  
**Approval Status:** **Phases 1–12 Officially Approved**  
**Engine:** Godot `4.4.1.stable.official.49a5bc7b6` (`GL Compatibility`, typed GDScript)  
**Save Schema:** `SaveManager.SAVE_VERSION = 1` (Backward-compatible across all phases)

---

## 1. Current Architecture Overview

The project is organized into clean, modular, decoupled layers with pure autoload-free domain systems beneath thin Godot scene/autoload coordinators:

| Layer | Location | Core Responsibilities |
| :--- | :--- | :--- |
| **Autoloads (5)** | `scripts/autoload/` | `AudioManager`, `SaveManager` (`SAVE_VERSION = 1`), `CareerManager`, `MatchManager`, `GameManager` |
| **Canonical Data** | `scripts/player/`, `data/` | `PlayerData` (single authoritative player schema), `clubs.json` (8 clubs / 3 tiers), `formations.json` (`4-3-3`, `4-4-2`, `4-2-3-1`), `training.json` |
| **11v11 Match Engine** | `scripts/match/` | `PitchGeometry`, `FormationData`, `TeamRoster`, `MatchCamera`, `PitchRenderer` (baked crowd strips), `MatchFootballer`, `MatchBall`, `FootballMatch`, `MatchInput`, `MatchStats`, `MatchSummary` |
| **Match Subsystems** | `scripts/match/{ball,movement,actions,ai,rules,control,animation}/` | 2.5D Ball Physics, Movement & Stamina, Unified Actions, Two-Layer Tactical AI, Goalkeeper AI, Referee/Offside/Set-Pieces, Unified Control/Switching, 16-Bit Sprite/FX Presentation |
| **Career & Club Management** | `scripts/career/{.,transfer,contracts,negotiation,squad,ui}/` | `MatchRatingSystem`, `PlayerDevelopmentSystem`, `CareerProgressionSystem`, `CareerMatchSync`, `TransferMarketRepository`, `TransferMarketSystem`, `ContractManagementSystem`, `TransferNegotiationSystem`, `SquadManagementSystem`, plus 4 on-demand `CareerDashboard` views |
| **UI & Controls** | `scenes/`, `scripts/ui/` | `MainMenu`, `CharacterCreation`, `CareerDashboard`, `MatchSummary`, `TouchControls`, `VirtualJoystick`, `TacticalMinimap`, `PlayerControlHUD` |
| **Automated QA** | `tests/{.,unit,runtime,performance}/` | 13 headless unit suites (`619` assertions) + 13 live OpenGL runtime/perf suites (`347` assertions) |

**Workspace Inventory (Verified 2026-12-06):**
- `113` validated GDScripts (`172` files in `scripts/` incl. `.uid`), `10` scenes, `3` JSON data files, `43` asset files (`24` PNGs, `8` WAVs, fonts/theme), `66` test files, `14` documentation files in `docs/`.
- Zero accidental `.log`, `.tmp`, `.bak`, or screenshot files inside the project directory.
- Pre-existing legacy Windows export binaries (`builds/windows/BeyondThePitch.exe` `95.16 MB`, `.pck`, `.console.exe`) remain untouched in `builds/` and should be excluded in `.gitignore`.

---

## 2. Approved Phases (1–12)

| Phase | Milestone | Status | Dedicated Assertions |
| :---: | :--- | :---: | :---: |
| 0 | Full Architecture Audit & Baseline | **APPROVED** | `26` unit + `50` E2E |
| 1 | 11v11 Match Foundation | **APPROVED** | `50` unit + `35` live |
| 2 | Advanced 2.5D Ball Physics | **APPROVED** | `37` unit + `9` live |
| 3 | Realistic Responsive Player Movement | **APPROVED** | `47` unit + `24` live |
| 4 | Unified Football Action System | **APPROVED** | `47` unit + `23` live |
| 5 | Two-Layer 11v11 Tactical AI | **APPROVED** | `42` unit + `23` live |
| 6 | Specialized Goalkeeper AI | **APPROVED** | `36` unit + `23` live |
| 7 | Modular Referee & Match Rules System | **APPROVED** | `40` unit + `23` live |
| 8 | Unified Player Control & Switching | **APPROVED** | `55` unit + `25` live |
| 9 | 16-Bit Animation & Match Presentation | **APPROVED** | `62` unit + `23` live |
| 10 | Career System Integration | **APPROVED** | `39` unit + `19` live |
| 11 | Profiling & Performance Optimization | **APPROVED** | `32` unit + `22` live |
| 12 | Transfer Market, Contracts & Squad Management | **APPROVED** | `106` unit + `48` live |

---

## 3. Current Test & Quality Baseline

- **Automated Test Suites**: **26 / 26 PASSING — `966 / 966` assertions (`0` failures)**
  - Headless Unit Suites: **13 / 13 (`619 / 619`)**
  - Live OpenGL Runtime Suites: **13 / 13 (`347 / 347`)**
- **Static Project Validator**: `113 GDScripts, 5 autoloads, 24 PNGs, 8 WAVs — 0 error(s), 0 warning(s)`
- **Main-Scene Verbose Shutdown Leak Check (`--verbose --quit-after 15`, Default & Dummy Audio)**: `EXIT=0`, `0` orphans, `0` leaked RIDs, `0` errors, `0` warnings.
- **Live 11v11 Performance Baseline (Desktop `GL Compatibility`, Intel UHD Graphics, On Battery)**:
  - Uncapped Render Throughput: **`469.5 FPS`** (`~2.13 ms/frame`)
  - Canvas Render Objects: **`344.7`** (baked crowd strips)
  - Match Subsystems: `MatchAIController` `2.48 ms` avg, `GoalkeeperAI` `160` updates/4s (`~20 Hz/GK`), `MatchPresentation` `28 µs`, `HUD` `25 µs`
  - Multi-reload Stability: **`0.00 MB`** static RAM growth, **`0`** orphan nodes

---

## 4. Known Limitations & Remaining Technical Debt

### Known Limitations
1. **Permanent Transfers Only**: Loans, player-plus-cash swaps, release-clause poaching by AI clubs, and background AI-to-AI transfer window simulation are not implemented in Phase 12.
2. **Club Roster → Live Match Sync**: `TeamRoster.build_for_club()` continues building deterministic 11v11 match lineups cleanly from `clubs.json` + Career Pro, while Phase 12 signings are managed inside `TransferMarketRepository` and `SquadManagementSystem`; unifying matchday 11v11 lineup spawning directly from `CareerManager.get_squad_overview()` starters/subs is a high-value future bridge.
3. **Handball Rule**: Deliberately unsupported because 2D footballers do not use articulated arm/hand colliders (explicitly documented in Phase 7).
4. **Placeholder 16-Bit Sprite Sheets**: Phase 9 sprite sheets (`assets/sprites/sheets/*.png`) are coherent original placeholder pixel art ready for final artist polish.
5. **Windows Battery VSync Throttling**: On unplugged Windows laptops under `Balanced` power plans, Intel UHD DWM VSync paces `SwapBuffers` to ~24 Hz even though uncapped rendering sustains `362–519 FPS`.
6. **Legacy Windows Build in `builds/`**: `builds/windows/BeyondThePitch.exe` predates Phases 1–12 and has not yet been re-exported from the Phase 12 codebase.

### Remaining Technical Debt
- **No Git Repository Initialized Yet**: Workspace has no `.git/` directory or `.gitignore`; initializing version control before Phase 13 is strongly recommended.
- **`FootballMatch` Coordinator Size**: `scripts/match/football_match.gd` acts as the central coordinator across Phases 1–11; modular helpers keep subsystems decoupled, though future features (substitutions, competition brackets) should continue extracting logic into pure helper classes rather than growing `football_match.gd`.
- **Single-Season Fixture Rotation**: `CareerManager.get_next_opponent_club()` currently rotates sequentially through `clubs.json` rather than running a full league table, standings, promotion/relegation, and cup schedule.

---

## 5. Android Validation Status

- **Not Validated on Physical Android Hardware**: No physical Android device or `adb` connection is available on this workstation.
- **Static & Desktop Readiness**: `GL Compatibility` renderer, `1280×720` `canvas_items` stretch, `20:9` ultrawide scaling (`1000×450`), `VirtualJoystick`, `TouchControls` (including `SWITCH`), and Phase 11 mobile optimization checklist (`docs/PHASE11_ANDROID_PROFILING.md`) are in place; physical APK export, touch ergonomics, and thermal/GPU profiling on real Android hardware remain required before a mobile release.

---

## 6. Recommended Next Development Priorities (Candidates — Not Started)

1. **Candidate A — Season League Table, Cup Competitions & Live Squad-to-Match Bridge**: Connect Phase 12's managed Starting XI/substitutes directly into 11v11 match spawning, add full league standings, fixtures calendar, promotion/relegation across Tiers 1–3, and knockout cup competitions.
2. **Candidate B — Transfer Windows, AI-to-AI Market Activity & Career Pro Transfer Offers**: Add seasonal transfer windows, incoming bids for the Career Pro and club players, AI club signings, and optional loan deals.
3. **Candidate C — Live Matchday Tactics, Mid-Match Substitutions & Audio/Art Polish**: Enable in-match tactical mentality/formation changes, bench-to-pitch substitutions using Phase 12 squad substitutes, expanded 16-bit crowd/SFX audio, and final pixel art polish.
4. **Candidate D — Release Engineering, Windows/Android Exports & On-Device Android QA**: Re-export fresh Windows Desktop & Android APK builds from the approved Phase 12 baseline, execute smoke tests, and run physical Android profiling (`docs/PHASE11_ANDROID_PROFILING.md`).
