# PHASE 11 — ANDROID PROFILING & MOBILE READINESS REPORT

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GL Compatibility` / OpenGL ES 3.0 mobile target)  
**Target Platform:** Android (`arm64-v8a`)

> [!IMPORTANT]
> **Physical Android Hardware Status:** No physical Android device or `adb` binary (`Android Platform-Tools`) was detected on this development workstation (`Get-Command adb` returned `NOT FOUND`). All runtime numbers in Phase 11 are **Windows Desktop (`GL Compatibility`) simulation results** and are **NOT** claimed as physical Android device validation. Physical Android benchmarking remains required on target hardware prior to public mobile release.

---

## 1. Static Android Configuration & Export Readiness Audit

| Category | Setting / Asset | Verified State | Assessment |
|---|---|---|---|
| **Renderer** | `renderer/rendering_method.mobile` (`project.godot`) | `"gl_compatibility"` | Optimal for broad mid/low-range Android GPU support (Adreno, Mali, PowerVR) |
| **Pixel Art Filtering** | `default_texture_filter` + explicit `TEXTURE_FILTER_NEAREST` | `0` (Nearest) + `snap_2d_transforms_to_pixel=true`, `snap_2d_vertices_to_pixel=true` | Crisp 16-bit sprites without mipmap/trilinear bloat |
| **Display Stretch** | `viewport_width=1280`, `viewport_height=720`, `stretch/mode="canvas_items"` | Landscape 16:9 base; anchors responsive for 19.5:9 / 20:9 displays | Safe; verify `stretch/aspect="expand"` vs `"keep"` on ultra-wide phones during device test |
| **Export Preset** | `export_presets.cfg` (`preset.1`: Android) | `arm64-v8a=true`, `immersive_mode=true`, `permissions/internet=false`, `exclude_filter="tests/*"` | Clean offline-first APK config; Godot `4.4.1.stable` export templates confirmed installed |
| **Touch Controls** | `scenes/ui/touch_controls.tscn` + `scripts/ui/touch_controls.gd` | Auto-enabled on `OS.has_feature("android")`; bottom-left `VirtualJoystick` (`148x148`), bottom-right `PASS`/`SHOOT`/`SPRINT`/`TACKLE` (`106x66` each) + `SWITCH` (`224x48`) | Good ergonomics with 24px edge margins; unified with `MatchInput` (supports tap & hold-to-charge) |
| **Shared Sprite Sheets** | `PlayerSpriteAnimator` + `PitchRenderer` | 5 shared sprite sheets (`384x128` RGBA) + 2 half-res baked crowd strips (`~1140x24` RGBA) | Total texture memory `~9.8 MB`, VRAM `~22.3 MB` — very lightweight for 2–4 GB RAM Android devices |
| **Memory Footprint** | Desktop static RAM & long-session stability | `50.7–55.5 MB` static RAM, `66.8 MB` peak, `0.00 MB` growth across 3 reloads, `0` orphan nodes | Well below mobile OOM thresholds even on budget Android hardware |

---

## 2. Mobile-Focused Optimizations Completed in Phase 11

Every optimization applied in Phase 11 directly targets mobile CPU, GPU fillrate, and battery/thermal constraints:

1. **-71% Canvas Render Objects (`1,195 → ~344`):** Baking `PitchRenderer`'s ~840 individual `draw_rect()` crowd squares into 2 static `ImageTexture` strips (`TEXTURE_FILTER_NEAREST`) massively reduces per-frame 2D draw-list submission overhead on mobile tile-based GPUs (Mali / Adreno).
2. **Staggered AI Cadence & Fixed GK 60 Hz Runaway (`423 → ~252` updates/6s):** Fixing `GoalkeeperAI._decision_accum` (which previously ran at 60 Hz for 33 seconds after kickoff/set pieces) and staggering Home/Away Layer A & B updates directly lowers sustained single-core CPU load and thermal throttling risk during 90-second matches.
3. **Dirty-Flagged HUD & Referee Presentation (`HUD -88%`, `Presentation -84%`):** Eliminating 60 Hz `add_theme_color_override()` calls, string formatting, and unconditional `queue_redraw()` on `PlayerControlHUD`, `FootballMatch`, `RefereeAnimationController`, `MatchBall`, and `MatchFootballer` removes unnecessary UI canvas re-uploads on mobile.
4. **20 Hz `TacticalMinimap` Refresh (`30 Hz → 20 Hz`):** Cuts radar redraw work by 33% with zero perceptual drop on mobile screens.
5. **Zero-Allocation Draw & Action Fast Paths:** Precomputed unit ellipse table + reused `PackedVector2Array` buffers in `BallPresentationController` and `MatchFootballer`, spatial culling in `InterceptionSystem`, and shared `"none"` result constants eliminate thousands of short-lived heap allocations per minute.

---

## 3. Mobile Thermal, Battery & Aspect-Ratio Risk Notes

- **VSync & Frame Pacing:** Release Android exports should keep VSync enabled (`60 FPS` cap) rather than uncapped FPS to avoid unnecessary battery drain and thermal throttling on 90/120 Hz phones.
- **Ultra-Wide Screens (20:9 / Punch-Hole Cutouts):** `TouchControls` currently uses `24 px` left/right margins (`LeftMargin`, `RightMargin`, `SwitchMargin`). On physical Android devices with rounded corners or camera cutouts, verify `DisplayServer.get_display_safe_area()` inset comfort during hardware QA.
- **Career Dashboard Draw Calls (`86`):** `CareerDashboard` sits at `86` draw calls due to multiple retro panel/stat rows (`1.0 ms` on desktop). Because it is a static menu screen with zero physics simulation, GPU cost is negligible on Android unless scrolling jank appears on low-end GPUs.

---

## 4. Physical Android Profiling Checklist (Ready to Execute When Device Is Available)

### Prerequisites
1. Install Android SDK Platform-Tools (`adb`) and OpenJDK 17, and configure Android SDK path + debug keystore in Godot 4.4.1 Editor Settings.
2. Connect an Android device (`arm64-v8a`, Android 10+) with **USB Debugging** enabled and verify:
   ```powershell
   adb devices
   ```
3. Export a debug-profiled APK (excluding `tests/*` for release or including `tests/performance/*` for an automated perf build):
   ```powershell
   Godot_v4.4.1-stable_win64_console.exe --headless --path . --export-debug "Android" builds/android/BeyondThePitch_debug.apk
   adb install -r builds/android/BeyondThePitch_debug.apk
   ```

### On-Device Verification Protocol
- [ ] **Cold Boot & Main Menu:** Measure APK cold launch time to Main Menu (`< 3.0 s` target), confirm `60 FPS` steady, verify `0` Vulkan/GLES shader errors in `adb logcat -s godot`.
- [ ] **16:9 & 20:9 Safe-Area Layout:** Verify `TopBar`, `PlayerControlHUD`, `TacticalMinimap`, and `TouchControls` (`VirtualJoystick`, `PASS`, `SHOOT`, `SPRINT`, `TACKLE`, `SWITCH`) have zero overlap and comfortable thumb reach.
- [ ] **Touch Input Latency & Hold-to-Charge:** Verify simultaneous left-thumb movement (`VirtualJoystick`) + right-thumb hold-to-charge (`SHOOT`/`PASS`) + `SWITCH` multi-touch responsiveness.
- [ ] **Sustained 11v11 Match (3 Consecutive Full Matches, ~5 Minutes):**
  - Monitor frame pacing via `adb shell dumpsys gfxinfo com.beyondthepitch.game framestats` (target: `>= 58 FPS` avg, `< 5%` janky frames > `16.67 ms`, `0` freezes > `50 ms`).
  - Monitor RAM via `adb shell dumpsys meminfo com.beyondthepitch.game` at Match 1 vs Match 3 (target: `< 180 MB` PSS total, stable across match reloads).
  - Monitor thermal/battery behavior (`adb shell dumpsys battery` / `thermalservice`) for absence of severe thermal downclocking.
- [ ] **Background / Resume & Save Integrity:** Minimize app mid-career, resume, save career, force-close, relaunch, and verify `SaveManager` loads `save_version = 1` cleanly from Android `user://` internal storage.
