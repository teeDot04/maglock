# Development

## Target stack (locked)
- **Engine:** Godot **4.8-stable** (Jolt Physics 3D default for new projects).
- **Language:** Typed GDScript only.
- **Platform:** Android (`arm64-v8a`), targeting smooth performance on budget/mid-range 720p phones (e.g., Adreno 610 class GPU).
- **Renderer:** `Mobile` (`Vulkan 1.1+`).
  - Required `project.godot` settings under `[rendering]`:
    - `renderer/rendering_method="mobile"`
    - `renderer/rendering_method.mobile="mobile"`
    - `textures/vram_compression/import_etc2_astc=true` *(reimport assets after toggling)*
  - **Banned on Mobile:** `SDFGI`, `VoxelGI`, volumetric fog / `FogVolume`, `SSR`, `SSAO`, `SSIL`.
  - **Allowed lighting:** `DirectionalLight3D`, `WorldEnvironment` (always set explicitly), `ReflectionProbe`, and baked `LightmapGI`.
  - **Fallback plan:** If Vulkan causes crashes or heavy driver stutter on target hardware, switch to `gl_compatibility` (OpenGL ES 3.0) *only after asking*—note that experimental texture streaming does nothing in Compatibility, and `GPUParticles3D` should be checked or swapped for `CPUParticles3D`.

## Performance guardrails
- Target frame time: `< 16.6 ms` (60 FPS) or `< 33.3 ms` (30 FPS floor).
- Keep draw calls `< 200` per frame and physics steps `< 4 ms`.
- Use Godot 4.8 allocation-free physics queries where rays/shape casts run every physics tick.

## Initial scope (Phase 1)
Build only what is needed to test movement and gunplay feel on-device:
- One greybox movement & shooting-target map (primitive shapes first).
- Player movement: run/sprint, jump, climb/mantle, tactical knee-slide.
- Basic rifle viewmodel + shooting targets with clear hit feedback.
- Responsive Android multi-touch controls.
- No enemy AI bots, menus, or final art until on-device movement feels right.

## Verification commands
When Godot 4.8 is available (locally or in CI):
- Import assets: `godot --headless --path . --import`
- Check script syntax: `godot --headless --path . --check-only --script <path>`
- Always scan output logs for `SCRIPT ERROR` and `ERROR:`.

## Obtainium & Android CI signing
- Pushes to `main` publish/overwrite the rolling pre-release tag `dev-latest` with `maglock-debug.apk` (`arm64-v8a`) attached.
- **Obtainium setup:** Add `https://github.com/teeDot04/maglock`, enable **Include prereleases**, and set version detection to **Use release date as version string** so each overwritten `dev-latest` build registers as an update. If the repository is private (or hits rate limits), add a read-only fine-grained GitHub token in Obtainium settings.
- **GitHub Secrets for persistent signing on `main`** (keeps the signing certificate identical across builds so Obtainium updates install in-place without uninstalling):
  - `ANDROID_KEYSTORE_BASE64`: Base64-encoded `.keystore`/`.jks` file (e.g. `base64 -w0 maglock-ci.keystore`).
  - `ANDROID_KEYSTORE_PASSWORD`: Keystore password (must match the key password for Godot template export signing).
  - `ANDROID_KEYSTORE_KEY_ALIAS`: Key alias inside the keystore.
- If none of the three secrets are set on a `main` push, CI falls back to generating an ephemeral debug keystore (with a warning; cert changes will require uninstall/reinstall). If only a subset is set, CI fails. Pull request builds always use an ephemeral debug keystore.
