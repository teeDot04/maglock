# MagLock — Video Recording Audit, 60 FPS Fix & New Controls Plan

**Video Audited:** `00:00–00:58` OPPO A3 gameplay capture (with ColorOS Game Sidebar active)  
**Key Verdict:** **This is NOT a phone 30 FPS cap.** At `00:05–00:06`, FPS spiked up to **`38 FPS (26.3 ms)`**—proving the display/phone allows frames faster than 30 FPS. The greybox scene is genuinely spending **~26–55 ms per frame** (plus a small screen-recording tax compared to your earlier unrecorded `30 FPS` screenshot).

---

## 1. Timestamped Breakdown from Your Recording

### Performance Pattern (Clear GPU / Fillrate Signature)
* **`00:00–00:03`:** **`5–10 FPS (100–200 ms)`** right at the start while facing the dark shadow/wall (initial shader/pipeline warmup + recorder ramp-up).
* **`00:04–00:06`:** Jumps to **`27–38 FPS (26.3 ms)`** while facing a plain nearby wall with minimal sky/distant geometry visible.
* **`00:07–00:09`:** `WALK 5.0 m/s` -> `SPRINT 7.6 m/s` settles around **`25–29 FPS (34.5–40.0 ms)`**.
* **`00:10`:** Drops hard to **`16 FPS (62.5 ms)`** the exact moment the camera looks straight up into the **sky/sun disc**.
* **`00:12–00:38`:** Moving across the open yard hovers at **`19–27 FPS (37.0–52.6 ms)`**.
* **`00:54–00:58`:** Standing completely **`IDLE 0.0 m/s`** at the end still runs at **`18–22 FPS (45.5–55.6 ms)`**.

**Why FPS swings from `38` -> `20` -> `16`:**  
Performance drops strictly as **sky + shadowed yard pixel coverage** grows, and stays slow even while standing still (`IDLE`). That points directly to:
1. Heavy fragment/shadow cost (`DirectionalLight3D` PSSM 2-split shadows, likely a large default shadow atlas like `4096` or `MSAA` in `project.godot`).
2. `ProceduralSkyMaterial` + `ACES` tonemapping pixel cost (notice the drop to `16 FPS` looking straight into the sun at `00:10`).
3. Every-frame full-screen UI redraws in `scripts/touch_controls.gd` (because `reticle_updated` emits every physics tick even while `IDLE`), which draws detailed vector icons/arcs/text across the entire canvas 60 times a second.

### Real Visual & Gameplay Bugs Spotted in the Clip
1. **Z-fighting on the slate-blue slide tunnel (`00:39–00:40`):** Shimmering horizontal blue/beige stripes flicker across the face of the tunnel. In `scripts/greybox_yard.gd`, the tunnel walls and overhead beam share the **exact same outer X/Z planes** (`x = -12.8 / -7.2` and `z = -5.25 / 0.25`). Same overlap exists on the single slide barrier at `z = 8.0`.
2. **ADS sight cube blocks the crosshair (`00:41`, `00:48–00:49`, `00:53`):** When `[ADS]` is active, the solid black sight cube sits right dead-center over the white crosshair (`ads_pos.y = -0.062`), obscuring your target.
3. **Very dark navy shadows + jagged edges (`00:00`, `00:22`, `00:41`, `00:46`, `00:52`):** Shadowed faces drop too dark (`ambient_light_energy = 0.55`), and hard shadow edges stair-step aggressively.
4. **Slide transition check (`00:33–00:34`):** At `00:33` you were at `SPRINT 7.6 m/s`, then at `00:34` sprint-lock cleared and speed dropped straight to `CROUCH 2.8 m/s` right in front of the tunnel.
5. **Empty stub ammo (`00:00–00:58`):** HUD stayed at `STUB 00 / 000` for the whole recording—consider higher reserve ammo (`999`) later if you want nonstop dry-fire testing.

### What Looked Great in the Clip
* **Custom vector HUD/icons & dynamic state visuals:** The crouch button turning yellow and morphing into the **slide icon while sprinting**, plus the **orange sprint-lock ring**, read cleanly in motion.
* **Core locomotion:** Walking, sprinting, climbing the East ramp (`00:12–00:13`), vaulting/passing over amber blocks (`00:22`), jumping off the deck (`00:14`), and wall sliding without clipping (`00:28`) all look smooth.

---

## 2. Diagnostic & FPS Fix Plan

**Do NOT change:** Existing button sizes, positions, or custom vector icons in `scripts/touch_controls.gd`.

### A. Stop Idle Full-Screen Redraws (`scripts/player_controller.gd` + `scripts/touch_controls.gd`)
* In `player_controller.gd`: Cache `_last_emitted_bloom` and `_last_emitted_ads`. Only emit `reticle_updated` when `absf(_bloom - _last_emitted_bloom) > 0.005` or `ads_now != _last_emitted_ads`.
* In `touch_controls.gd`: Guard `set_reticle_state()` and `set_weapon_visuals()` so `queue_redraw()` is skipped when values haven't changed.

### B. Fix the 3 Quick Greybox Bugs (`scripts/greybox_yard.gd` + `scripts/player_controller.gd`)
* **Fix Z-fighting:** Widen the single slide beam (`z = 8.0`) width from `5.6` to `5.66`, and widen/lengthen the long tunnel roof beam (`z = -2.5`) from `Vector3(5.6, 0.76, 5.5)` to `Vector3(5.66, 0.76, 5.56)`.
* **Fix ADS sight blocking crosshair:** Lower `ads_pos` from `Vector3(0.0, -0.062, -0.22)` to `Vector3(0.0, -0.088, -0.22)`.
* **Lift crushed shadows:** Raise `env.ambient_light_energy` from `0.55` to `0.85`.

### C. Add the 4-Button GPU Profiler Switchboard (`scripts/greybox_yard.gd`)
* Force `RenderingServer.directional_shadow_atlas_set_size(1024, true)` on load.
* Add 4 small toggle buttons under `_hud_stats` (and raise `TOP_HUD_GUARD_Y` in `touch_controls.gd` to `96.0`):
  1. **`SHD`** — Cycle `DirectionalLight3D` shadows: `2-Split` -> `Orthogonal` -> `OFF`.
  2. **`RES`** — Cycle `get_viewport().scaling_3d_scale`: `1.0` -> `0.85` -> `0.75`.
  3. **`SKY`** — Toggle `Environment.BG_SKY` (`ProceduralSkyMaterial`) vs flat `Environment.BG_COLOR`.
  4. **`AA`** — Toggle `get_viewport().msaa_3d`: `MSAA_DISABLED` vs `MSAA_2X`.
* Append `CPU %.1f ms` (`Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0`) and screen refresh rate (`DisplayServer.screen_get_refresh_rate()`) to `_hud_stats`.

### D. Audit `project.godot`
Review `rendering/renderer/rendering_method`, `msaa_3d`, `directional_shadow/size`, `soft_shadow_filter_quality`, `vsync_mode`, and `application/run/max_fps`.

---

## 3. New Controls & Mechanics (Matches *Delta Force Mobile* / *CoD Mobile*)

### E. Dedicated Prone / Dolphin Dive / Stand-Up Button
* **One smart button (`trigger_prone_or_dive()`):**
  * **Sprinting forward on the ground** (`_is_sprinting_intent()`, `move_in.y < -0.45`, `horiz_speed > walk_speed * 1.05`) -> **Dolphin Dive**: launches forward/slightly up (`dive_speed = 8.8`, `dive_jump_velocity = 3.8`) with a subtle pitch/roll tilt, cancels ADS/slide/reload, and lands straight into **prone** with a short `0.28s` settle recovery.
  * **Standing / walking / crouching** -> Drops straight into **Prone** (`prone_speed = 1.55`).
  * **Already Prone** -> **Stands up** (if `STAND_HEIGHT` headroom raycast is clear; drops to crouch if only `CROUCH_HEIGHT` fits; stays prone if pinned inside a low gap).
* **Important Godot 4 capsule safety check:** `CapsuleShape3D` requires $\text{height} \ge 2 \times \text{radius}$. Since `CAPSULE_RADIUS = 0.38`, set **`PRONE_HEIGHT = 0.78`** (never lower than `0.76`, or Godot clamps/breaks capsule collisions!) and `PRONE_EYE_Y = 0.45` (`DIVE_EYE_Y = 0.56`).
* **Anti-stuck dive guard:** Exit `_is_diving` when touching down after leaving the ground **or** after a `0.75s` safety max timer (prevents hanging in `DIVE` if you dive into a tight corner or ramp edge). Disable auto-mantle while diving or prone.
* **Stance transitions:** Tapping **Jump** while prone stands up (instead of jumping from your belly); tapping **Crouch** while prone rises to crouch (if clearance passes). Add `DIVE` and `PRONE` labels to `get_stance_label()`.
* **Button placement & icon:** Place along the right-thumb arc left of Crouch/Slide at `Vector2(vp.x - pad_r - 210.0 * unit, vp.y - pad_b - 178.0 * unit)` with radius `30.0 * unit`. Match your existing vector-icon style so it dynamically previews **Prone** (standing/crouch), **Dive** (while sprinting), or **Stand Up** (while prone). Add desktop key `KEY_Z` fallback for testing.

### F. Second Hip-Fire Shoot Button
* **Independent touch index (`_hip_fire_idx`):** Tracks its own finger completely separate from `_fire_idx`, `_move_idx`, and `_look_idx` so releasing one button never cancels the other.
* **True hip-fire behavior:** Calls `set_touch_hip_firing(is_firing: bool)`. While held, **suppresses ADS** (`_is_ads_active()` returns `false`) so you immediately fire from the hip even if ADS was left toggled ON—matching *CoD Mobile* / *Delta Force Mobile* hip-fire button feel. (No look-drag attached to this button so an index-finger tap never jerks aim.)
* **Placement (3-finger claw friendly without blocking the joystick):** Upper-left edge below the `TOP_HUD_GUARD_Y = 96.0` toggle row: `Vector2(pad_l + 68.0 * unit, maxf(TOP_HUD_GUARD_Y + 46.0 * unit, vp.y * 0.36))`, radius `34.0 * unit`. Because button hit-testing runs **before** the left 45% dynamic joystick capture, the lower-left thumb area stays completely open. *(When we build the HUD customizer later, you can drag/resize both fire buttons anywhere you like.)*

---

## 4. Ready-to-Paste Prompt for AI Studio

Attach these **4 exact files** from your repo:
1. `project.godot`
2. `scripts/player_controller.gd`
3. `scripts/touch_controls.gd` (your latest version with custom vector icons)
4. `scripts/greybox_yard.gd`

Paste this prompt verbatim:

> We recorded MagLock on an OPPO A3 (Snapdragon 6s Gen 1 / Adreno 610, Godot 4.8-stable, Mobile renderer) and confirmed it is NOT a 30 FPS phone cap: FPS peaks at 38 FPS facing a close wall, drops to 16 FPS looking at the sun disc, and idles at 18–22 FPS (45–55 ms) across the yard. Apply ONLY these surgical edits to the attached files and return the modified files in full (strictly typed GDScript, no Godot 4.8 standalone-string comment warnings, do NOT change existing button sizes/positions or my existing custom vector icons):
>
> 1. `scripts/player_controller.gd`:
>    - Cache `_last_emitted_bloom` and `_last_emitted_ads`. In `_update_weapon_stub()`, only emit `reticle_updated` when `absf(_bloom - _last_emitted_bloom) > 0.005` or `ads_now != _last_emitted_ads`.
>    - Lower `ads_pos` from `Vector3(0.0, -0.062, -0.22)` to `Vector3(0.0, -0.088, -0.22)` so the blocky sight no longer covers the center crosshair while ADS.
>    - Add **Prone / Dolphin Dive / Stand Up** (`trigger_prone_or_dive()` plus desktop `KEY_Z` fallback):
>      - Use `PRONE_HEIGHT = 0.78` (valid for `CAPSULE_RADIUS = 0.38`, since `height >= 2 * radius`), `PRONE_EYE_Y = 0.45`, `DIVE_EYE_Y = 0.56`, `prone_speed = 1.55`, `dive_speed = 8.8`, `dive_jump_velocity = 3.8`, `dive_cooldown = 0.45`, `dive_recover_duration = 0.28`, and a `0.75s` max dive safety timeout.
>      - Replace `_has_stand_clearance()` with a parameterized `_has_clearance(target_height: float) -> bool` checking ray headroom from `global_position + Vector3(0.0, PRONE_HEIGHT * 0.65, 0.0)` up to `target_height + 0.04`.
>      - If sprinting forward on the floor (`_is_sprinting_intent()`, `move_in.y < -0.45`, `horiz_speed > walk_speed * 1.05`), launch a Dolphin Dive (locks `_dive_dir`, cancels ADS/reload/slide, sets `_is_diving = true`, `_is_prone = true`, lands into prone with brief deceleration recovery and subtle camera tilt).
>      - Otherwise toggle between prone and standing (stand checks `_has_clearance(STAND_HEIGHT)`, falls back to crouch if `_has_clearance(CROUCH_HEIGHT)` passes, stays prone if blocked).
>      - Disable auto-mantle while `_is_diving` or `_is_prone`. Tapping Jump while prone stands up (or crouches if low ceiling); tapping Crouch while prone rises to crouch if clear. Include `"DIVE"` and `"PRONE"` in `get_stance_label()`.
>    - Add **second Hip-Fire button hook** `set_touch_hip_firing(is_firing: bool)` tracked in `_touch_hip_firing`:
>      - `firing_now` becomes `_touch_firing or _touch_hip_firing or _desktop_firing`.
>      - While `_touch_hip_firing` is true, `_is_ads_active()` returns `false` so it strictly hip-fires even if ADS is toggled on.
> 2. `scripts/touch_controls.gd`:
>    - Do NOT alter existing button sizes, positions, or custom vector icon drawings.
>    - Add equality checks inside `set_reticle_state()` and `set_weapon_visuals()` so `queue_redraw()` only fires when values actually changed.
>    - Raise `TOP_HUD_GUARD_Y` to `96.0` so taps on the debug toggle row below the top-left FPS label are not swallowed by the joystick.
>    - Add two new signals: `signal prone_pressed` and `signal hip_fire_changed(is_firing: bool)`.
>    - Add a `set_stance_visual(stance_label: String)` method (with equality check before `queue_redraw()`) so the new Prone/Dive button can dynamically show a matching minimalist vector icon for **Prone** (default), **Dive** (when `stance_label == "SPRINT"`), or **Stand Up** (when `stance_label == "PRONE"`).
>    - Add **Prone/Dive button** at `Vector2(vp.x - pad_r - 210.0 * unit, vp.y - pad_b - 178.0 * unit)` with radius `30.0 * unit` emitting `prone_pressed`.
>    - Add **second Hip-Fire button** on the upper-left at `Vector2(pad_l + 68.0 * unit, maxf(TOP_HUD_GUARD_Y + 46.0 * unit, vp.y * 0.36))` with radius `34.0 * unit`, tracked by its own `_hip_fire_idx: int = -1` (checked BEFORE the left 45% joystick capture, no look-drag forwarding) emitting `hip_fire_changed(true/false)` with a crisp minimalist vector bullet/hip-fire icon.
> 3. `scripts/greybox_yard.gd`:
>    - Cap directional shadow atlas to `1024` via `RenderingServer.directional_shadow_atlas_set_size(1024, true)`.
>    - Fix Z-fighting on the two slate-blue slide barriers: widen the single slide beam (`z = 8.0`) width from `5.6` to `5.66`, and widen/lengthen the long tunnel roof beam (`z = -2.5`) from `Vector3(5.6, 0.76, 5.5)` to `Vector3(5.66, 0.76, 5.56)`.
>    - Raise `env.ambient_light_energy` from `0.55` to `0.85` so shadowed faces are readable instead of dark navy.
>    - Wire `prone_pressed` -> `trigger_prone_or_dive`, `hip_fire_changed` -> `set_touch_hip_firing`, and `stance_changed` -> `touch_ui.set_stance_visual`.
>    - Add a compact row of 4 small toggle buttons under `_hud_stats`: `SHD` (2-split -> orthogonal -> OFF), `RES` (`scaling_3d_scale`: `1.0` -> `0.85` -> `0.75`), `SKY` (`BG_SKY` vs flat `BG_COLOR`), and `AA` (`MSAA_DISABLED` vs `MSAA_2X`).
>    - Append `CPU %.1f ms` (using `Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0`) and screen refresh rate (`DisplayServer.screen_get_refresh_rate()`) to `_hud_stats`.
> 4. `project.godot`: Review `rendering/renderer/rendering_method`, `msaa_3d`, `directional_shadow/size`, `soft_shadow_filter_quality`, `vsync_mode`, and `application/run/max_fps`. List any setting that is too heavy for Adreno 610 as exact single-line edits rather than rewriting the whole file.