# Agent Guide

This repo is an original 3D first-person tactical movement and shooting game built in **Godot 4.8** for **Android (`arm64-v8a`)**.

Read `docs/README.md` for architecture notes and build setup. Read `docs/movement-feel.md` before changing movement, physics, camera, or touch controls.

## One task per PR
- Keep each PR to one task or fix. Do not mix unrelated edits or speculative cleanups.
- Work on a branch and open a PR. Never push directly to `main` and never force-push `main`.
- Check `git status` before staging and commit only files relevant to the task.
- Never bump the project version, change the renderer, or add plugins/dependencies without asking first.
- Never add unrequested gameplay features (no bots, menus, inventories, or extra maps unless the task asks for them).

## Implementation rules
- Read existing scripts and callers before editing. Reuse established patterns and make surgical edits—do not rewrite working files.
- Typed GDScript only for now (no C#/.NET, no C++/GDExtension).
- 100% original or verified CC0 assets and code only. Never copy or extract assets from third-party commercial games.
- No placeholder hacks or silent hardcoded fallbacks that hide missing nodes or broken paths.
- Keep `.uid` and `.import` sidecar files paired whenever moving or renaming scripts, shaders, or assets.
- Respect Android budget limits listed in `docs/development.md` (no `Forward+`-only features, keep draw calls lean, avoid heavy per-frame allocations).
- Follow Godot 4.8 rules: do not override removed `Node3D._enter_world` / `_exit_world` (use notifications), and do not make a GDScript class inherit from its own inner class.
- Engine is locked to Godot 4.8 for mobile; do not propose switching engines unless building for PC.


## Verify and report
- Never claim code, imports, or builds passed unless Godot 4.8 or CI actually ran and finished green.
- Check CI logs for `SCRIPT ERROR` and `ERROR:`—exit code `0` alone is not enough.
- Report concisely: files changed, what was verified (with exact command/CI status), and anything still unverified on a physical device.
