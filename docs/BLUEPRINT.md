# MagLock v1.0 — Production Blueprint (Godot 4.8 Mobile, No-PC Workflow)

Source of truth for all edits (Termux, Google AI Studio, GitHub Actions).
Do NOT violate renderer, asset, or scope constraints without explicit approval.

## 1. Target Hardware & Hard Budgets
- **Device:** OPPO A3 4G (`CPH2669`) — Snapdragon 6s 4G Gen 1 (`SM6115`), Adreno 610 (Vulkan 1.1, 128 shaders, TBDR), 720×1604 (20:9, 8-bit IPS LCD, 60/90 Hz), 4–8 GB LPDDR4X, eMMC 5.1, `oem-pseudo-gyro`.
- **Default Frame Lock:** **30 FPS** (`33.3 ms`, clean 2× on 60 Hz / 3× on 90 Hz) via `Engine.max_fps` or adaptive VSync. Optional 45 FPS (90 Hz) / 60 FPS uses lower render scale (`sqrt(budget / pixels)` clamped `0.5–1.0`) + FSR 1.0.
- **Per-Frame Ceilings (30 FPS):**
  - Visible triangles: **80k–130k** (hard ceiling ~180k)
  - Draw calls: **≤120–150** (aim ≤100)
  - Shadow pass: **1 `DirectionalLight3D`**, `1024×1024` atlas, max distance **45–50 m**
  - Anti-aliasing: **Off** or **2× MSAA** (never 4×)
  - Memory: **≤250–350 MB VRAM**, **≤512 MB RAM**
  - Transparent overdraw: **<1.5–2×**; split opaque vehicle bodies from glass
  - Geometry rules: `<65,536` vertices per mesh (16-bit indices), avoid <4 px micro-triangles and thin slivers, avoid unnecessary double-sided culling.

## 2. Godot 4.8-stable Renderer & Visual Rules
- **Renderer:** `rendering/renderer/rendering_method = "mobile"` (Vulkan 1.1). Never switch to Forward+ (mobile perf cliff) or Compatibility (`GPUParticles3D` silently fails).
- **Use on Mobile:** `LightmapGI` (4.8 directional specular supported), 1 exterior + 1 shaded `ReflectionProbe`, max 8 `Decal`s/mesh (AABB-culled), warm distance fog (~75 m → 200+ m), `Use Debanding = true` (8-bit display), `ORMMaterial3D`, `Trail3D`, `GPUParticles3D`, `MultiMeshInstance3D`.
- **Do NOT Assume on Mobile:** Contact shadows (Forward+ only), Multi-Bounce AO (Forward+ only), SDFGI, VoxelGI, Volumetric Fog, SSAO, SSR, HDR output on Android.
- **AgX Check:** Verify sunlit white reaches clean white in Godot 4.8-stable (compare AgX vs ACES/Filmic on a test sphere).
- **Contact Darkening:** Soft dark ellipse `Decal`s or offset quads under tires, crates, sandbags, benches, tables.
- **Signage Fix:** Operations bunker reads `OPERATIONS | STORY · EXTRACTION · WARFIGHT`. Range markers along left berm: `10m, 20m, 25m, 45m, 50m, 100m, 150m, 200m` (fix any typos/duplicates).

## 3. World & Scene Architecture (Kill the Monolith)
Split `greybox_yard.gd` into modular scenes:
- `res://scenes/world/camp_hub.tscn` — Concept-image outpost: Operations bunker, helipad + Chinook, tanker, Humvee, olive tent, watchtower, chain-link fence, dirt berms, `WorldEnvironment`, `DirectionalLight3D`, `LightmapGI`, `ReflectionProbe`, terrain splat.
- `res://scenes/range/firing_range_200m.tscn` — Open canopy, firing tables/benches/rack, distance signs, 2 lateral moving rail targets (20 m, 45 m), 10–200 m steel plates, articulated multi-hitbox dummy.
- `res://scenes/range/gunsmith_bay.tscn` — **Separate scene** loading trimmed `shooting_range_5lane.glb` strictly for SR/MR gunsmith modification & close-range bullet-reaction testing (NOT instanced inside `camp_hub.tscn`).
- `res://scenes/props/*.tscn` — Inherited scenes per `.glb` with verified scale, `minY = 0.0`, `ORMMaterial3D` overrides, `VisibilityRange`, and primitive `CollisionShape3D` proxies (no heavy trimeshes).
- `res://data/weapons/*.tres` — `WeaponData` custom `Resource` (fire rate, recoil, ADS FOV, damage multipliers, tracer speed, audio cues).
- **Physics:** Jolt (default). Use Godot 4.8 non-allocating space queries / class-instance raycasts; pool tracers (`Trail3D`), impacts, and audio voices.
- **Ballistics:** 10–50 m instant hitscan; 100–200 m hybrid hitscan + short travel delay/arc tracer.

## 4. Asset, Texture, Audio & Git Hygiene
- **3D Pipeline:** Keep raw downloads in `assets/raw_models/` (excluded from Git `main` / APK). Run Blender CLI (`bpy`) to normalize meters, `minY = 0.0`, identity transforms, split by material, selectively decimate micro-clutter (never fused tarp+ribs in one pass), clamp matte roughness (`≥0.75`, metallic `0.0` on fabric/dirt/concrete/wood/burlap).
- **glTF-Transform:** `dedup`, `prune`, `weld`, border-locked `simplify`, `resize` (`1024px` heroes, `512px` props, max one `2048px` atlas), JPEG/WebP conversion, **`--compress false` ALWAYS**. Stock Godot rejects Draco (`KHR_draco_mesh_compression`) and `EXT_meshopt_compression`.
- **Import Flags:** Enable `Import ETC2 ASTC`, delete `.godot/imported/` to force reimport, `mipmaps/generate = true`, and `Preserve Alpha Test Coverage` on alpha-scissor foliage and chain-link cards (`<22 m` distance-gated to limit Early-Z loss).
- **Target Budgets (LOD0):** Carbine 3.5–8k | Chinook 6–12k | Humvee/Tanker 4–9k | Bunker 0.8–2.5k | Dummy 1.2–3k | Open canopy 1–2.5k | Tent 958 | Watchtower 2,040 | Sandbag cluster 0.4–1k | Crates/props 100–600 | Pines 300–900 (`MultiMesh` + impostor >60 m) | `shooting_range_5lane.glb` trimmed target **≤15–25k** inside `gunsmith_bay.tscn`.
- **Audio:** Short SFX → **WAV QOA** (4.8 default, ~17 KB/s mono). Loops/ambience → **Ogg Vorbis** (~12 KB/s stereo CBR). Fixed pool of `8–12` `AudioStreamPlayer3D` + Audio Bus Reverb (concrete slapback indoors vs dry outdoors).
- **Android Packaging:** Avoid folders starting with `_` (Gradle drops them). Target `arm64-v8a` only, `binary_format/embed_pck = true`, Zstd (`compression/mode = 3`). Keep shipped `.glb`s ≤2–4 MB each. Credits tracked in `assets/models/credits.txt` + in-game UI (CC0 / CC BY only; no CC BY-NC).

## 5. UI & Controls (Godot 4.8)
- **Safe Area:** Root HUD `MarginContainer` driven by `DisplayServer.get_display_safe_area()`.
- **Controls:** Floating left movement joystick (drag-up sprint lock), right-half swipe-look, primary fire + optional claw secondary, ADS, Crouch, Prone, Jump, Reload. Keep **gyro OFF by default** (`oem-pseudo-gyro` software sensor).
- **UI Optimization:** Use `resize_font_to_fit` (`minimum_font_size` / `maximum_font_size`) — NOT `auto_font_size`. Use Theme-level UI sounds, `StyleBoxFlat` / single UI atlas, `mouse_filter = MOUSE_FILTER_IGNORE` on passive containers. Pause/halve 3D render cadence behind full-screen Operations/Gunsmith menus.
- **Palette:** Dark olive-slate `#141814` (~85% opacity), khaki-amber border `#c8a858`, off-white text. Toggleable `DBG` pill (`FPS | ms | stance | speed | Hz`).

## 6. CI/CD Pipeline (`ubuntu-latest`, 1× minutes)
1. **Asset QA Gate:** Khronos glTF Validator, block Draco/Meshopt, check tri/material/texture/pivot limits.
2. **Visual Verification:** Render multi-angle PNG screenshots (4 corners, canopy downrange, Operations doorway, top-down, Gunsmith bay) using `xvfb-run` + Mesa `Lavapipe` Vulkan (`VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json xvfb-run -a godot --path . --rendering-method mobile --rendering-driver vulkan`). Evaluate `godot-ship-kit` (`gsk`, tested on 4.6.3 — verify 4.8 compatibility before locking in). Software shots verify layout/grounding/orientation/color — NOT Adreno FPS.
3. **Signed Export:** JDK 17, matching Godot 4.8 export templates, Base64 keystore secrets with fail-fast `keytool` check, absolute paths, `permissions: contents: write`, cache `.godot/`, verify **16 KB page alignment**.

## 7. v1.0 Scope Lock & Milestone Gates
**In v1.0:** Camp hub + 200 m range + Gunsmith 5-lane bay (SR/MR tweaks) + Operations mode-select tablet (Range LIVE; Story/Extraction/Warfight preview cards) + 3–5 weapons + articulated dummy + 2 moving rail targets + 30 s timed drill w/ high score + credits UI + locked 30 FPS APK.
**Deferred to v1.1+:** Story missions, Extraction AI, Warfight, multiplayer, destruction, weather, iOS.

- **M1 — CI Safety Net:** `.glb` QA + `Lavapipe` screenshots + cached signed APK. *Gate:* push produces PNGs + green APK.
- **M2 — Modular Greybox Lock:** Split scenes + primitive colliders + fixed 10–200 m signs + `gunsmith_bay.tscn` stub. *Gate:* zero floating/clipping props in CI shots; layout frozen.
- **M3 — Gunfeel & Dummy Loop:** `WeaponData`, 4.8 raycasts, `Trail3D`, articulated dummy, rail movers, 30 s drill, SR/MR mod tweaks. *Gate:* feels good, ≥30 FPS solid.
- **M4 — Hero Art Swap:** Decimated/normalized hero `.glb`s + trimmed `shooting_range_5lane.glb` + `MultiMesh` nature + ETC2/ASTC reimport. *Gate:* QA passes, APK ≤100–120 MB.
- **M5 — Lighting, Audio & UI:** `LightmapGI`, decals, haze, QOA/Ogg + bus reverb, Operations UI, `resize_font_to_fit`, safe area. *Gate:* 30-min soak at locked 30 FPS, RAM ≤512 MB.
- **M6 — Release:** 16 KB alignment + signing + credits + 30 s clip + publish (itch.io / Play closed test).

## 8. Rules for AI Studio / Coding Assistants
- Read this file before proposing code or shader changes.
- Edit **one module / one milestone item per PR**; never rewrite unrelated files.
- Never introduce Draco/Meshopt, Forward+-only features, unpooled runtime spawns, or 4K textures.
- Always state exact Godot 4.8 APIs and leave CI screenshot verification to confirm 3D placement.
