# Progress

Last updated: 2026-11-23

## Status

Current branch: `main`, based on `fbc2ee86067827064819df39335c18db3dd1e5f7`. The Stage 1 visual foundation was pushed as `18e3125fbb80b120873116d3546691e3b61ffe5a`. Latest CI: Linux run [45190196689](https://github.com/Flash22805/FlashMobileShop/actions/runs/45190196689) succeeded. macOS run [45190196734](https://github.com/Flash22805/FlashMobileShop/actions/runs/45190196734) passed import, resources, 76 checks, and launch, then Godot iOS export configuration validation failed without a diagnostic. Godot 4.5.2 source shows this blank-error path when ETC2/ASTC texture import is disabled. The required project setting has now been added and locally verified; lead review, push, and cloud rerun are pending. No IPA or Xcode build success is claimed. There is no repair loop, economy, payment, save/recovery, completed gameplay, or real-iPhone performance claim.

## Stage 1 QA evidence (2026-11-23)

- Clean staging: ignored `.tools/qa-final`, containing project config, scenes, scripts, tests, assets (including `assets/source/.gdignore`), and only `tools/ci`, `tools/capture`, plus a staged copy of the GLB validator. No prior `.godot` cache was copied.
- Engine: `.tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --version` returned `4.5.2.stable.official.6ce3de25a`.
- Clean import: `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/import.log --timeout 300 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --editor --path .tools/qa-final --quit` — passed; no `ERROR`, `SCRIPT ERROR`, or thumbnail errors.
- Resource validation: `py -3.12 tools/ci/check_resources.py .tools/qa-final` — passed.
- Foundation tests: `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/tests.log --timeout 300 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --path .tools/qa-final --script res://tests/run_tests.gd` — **76 checks, 0 failures**. Includes the preserved 71 checks, real `SceneTree.paused` gesture regression, and employee import/animation/model-distinction/grounding assertions.
- Headless scene launch: `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/launch.log --timeout 120 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --path .tools/qa-final --quit-after 120` — passed without engine/script errors.
- Four-asset GLB validation: `py -3.12 .tools/qa-final/tools/art/validate_glb.py` (staged validator; writes only into staging) — phone, shop, customer, and employee all PASS. Employee includes IDLE, WALK, TALK, INTERACT; all four models passed bounds, geometry, and expected structure checks.
- CI helpers: `py -3.12 -m unittest discover -s tools/ci -p 'test_*.py' -v` — 6 passed, 0 failed.
- Visual capture: non-headless Godot 4.5.2 on `Forward Mobile`, NVIDIA GeForce RTX 4060 Laptop GPU, 720×1280; capture command `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/capture.log --timeout 90 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --path .tools/qa-final --resolution 720x1280 -- --capture --capture-dir=res://tools/capture/output` — shop and phone PNGs saved and visually reviewed. Published only these verified captures: `docs/previews/godot_shop.png`, `docs/previews/godot_phone.png`.
- These are desktop renderer captures and automated checks. No physical iPhone playtest or performance result is claimed. No commit or push was made; lead review is pending.

## Historical preparation evidence (Stage 0)

- Lead-reviewed preparation commit: `cdcf024d4dfea1bb3b6da0db5f62903614ff46c5` on `main`.
- GitHub Actions preparation workflow: succeeded, run [45184445664](https://github.com/Flash22805/FlashMobileShop/actions/runs/45184445664).
- Figma contains two editable UI layout frames, reviewed at [nodes 2:12 and 2:25](https://www.figma.com/design/nOAfeMPUrd54A3I3n1nREl). These are layout frames; no native glass implementation is claimed.
- CI helper verification command: `py -3.12 -m unittest discover -s tools/ci -p test_*.py -v` — 6 tests passed, 0 failed (2026-11-23).
- Local Godot executable: `C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.4.1\Godot_v4.4.1-stable_win64_console.exe` (4.4.1 stable).
- Local Blender executable: `C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\blender-4.5.16\blender-4.5.16-windows-x64\blender.exe` (4.5.16 LTS).
- This preparation record predates Stage 1 implementation. Stage 1 import, scene, resource, and interaction checks are listed above. No iOS build or physical-device checks are claimed.

## Historical repository baseline (preparation session)

- Added origin: https://github.com/Flash22805/FlashMobileShop.git
- Fetched and checked out the existing origin/main branch.
- Baseline HEAD: 570258f (Reset FlashMobileShop repository: remove obsolete prototype tools/generate_icons.py).
- The baseline commit had an empty tracked tree. No remote files were removed or overwritten.
- Subsequent project and CI files are being developed in parallel; this documentation update does not audit or alter those concurrent changes.

## Historical environment evidence (preparation session)

Provided preflight facts:

- Python 3.12.9 is available.
- GitHub read/write connector access and Figma whoami were confirmed.
- Blender, Godot, the Game Development Studio CLI, and gh were not on PATH before this task.
- The Game Development Studio package provides skills only and requires a separately installed CLI; no provider-side asset generation is assumed.
- gpt-6.1-luna is unsupported in this environment; gpt-6-luna works and the sol model is allowed.

Local verification and installation:

- Godot 4.4.1 stable Windows x64 was extracted to C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.4.1. The console executable is Godot_v4.4.1-stable_win64_console.exe. Running it with --version returned 4.4.1.stable.official.49a5bc7b6.
- The Godot download archive SHA-256 is 1C729738F42E43036A7147838AA9FA56D62101CF90884F315E1AB525E8E69D61.
- The Godot archive also matched the SHA-512 checksum published in the official Godot 4.4.1 release asset.
- Blender 4.5.16 LTS Windows x64 was extracted to C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\blender-4.5.16\blender-4.5.16-windows-x64. Running blender.exe --version reported Blender 4.5.16 LTS; a headless Python API startup also reported 4.5.16 LTS.
- Blender archive SHA-256 E258E90A1EBC14798AD65B3426BC5F11F5E0E013541C61CC7C3EE9BBF4CA0CE6 matched the checksum published in the official Blender 4.5 download directory.
- The eight project skills each passed the skill-creator quick_validate.py command.
- The preparation GitHub Actions workflow succeeded on GitHub (run 45184445664; see verified evidence above).
- The original brief was copied byte-for-byte to docs/PROJECT_BRIEF.md. SHA-256 for both source and copy: FD23E5255B526B52014A91CDC381B09DAD92C0680C42B4513613321CF74645A9.
- This preparation record predates Stage 1 implementation. Stage 1 import, scene, resource, and interaction checks are recorded above. No iOS build or device checks are claimed.

## Historical completed items in preparation task

- Created all eight requested skills under .agents/skills.
- Added the root agent rules, all 16 project requirements, and incremental progress, review, and commit discipline.
- Added ignore rules for Godot cache, local tool installs, tool downloads, temporary exports, build output, and logs; source GLBs, previews, and test scripts remain trackable.
- Added a preparation-only GitHub Actions check for the required docs and skill frontmatter.
- Preserved the complete original brief byte-for-byte at docs/PROJECT_BRIEF.md.
- Wrote a truthful README and this evidence log.
- Installed and version-checked portable Godot and Blender under the ignored .tools directory. No paid services were used.

## Historical next task at preparation close

Stage 2 was the next task at preparation close: implement the first repair loop with real tool and part dragging, ordered state validation, customer payment, and atomic save/recovery. Include success, invalid/repeated action, interrupted operation, and corrupted/incomplete save recovery checks. Do not implement Stage 2 as part of Stage 1 QA.

### Historical Stage 1 visual foundation gate

The shop, detailed furniture, lighting, camera and touch interaction, one animated customer, one detailed smartphone, one employee, and one repair workbench form the first visual quality gate. The visual gate passed review; Stage 2 is the next authorized scope.


## CI workflow correction (2026-11-23)

- Updated `.github/workflows/ios.yml` and `.github/workflows/validate.yml`: job-level `CI_LOG_DIR` now uses `build/ios-logs` and `build/validation-logs`; failure artifact paths use those same directories. `$RUNNER_TEMP` remains in shell commands for exported build products. Inspection found no other job-level `runner.*` expressions.
- GitHub rejected runs 45189197422 and 45189199797 before jobs started because the job-level environment expressions used `runner.temp`. The corrected workflows are pending rerun. This local edit has not been committed or pushed; GitHub Actions syntax has not been claimed as locally verified.
- Latest Stage 1 checks reported for the masked employee: Godot 4.5.2 import and resource checks passed, 76 checks passed, visual captures reviewed; logs `.tools/release-*.log`. No IPA has been built.

## CI capture output path fix (2026-11-23)

- Latest `main` CI runs 45189761156 (Linux) and 45189761155 (macOS) started successfully; helper tests, clean import, and scene launch passed. Resource validation failed with `scripts/main.gd: missing resource: tools/capture/output`.
- Changed `_capture()` default output from the ignored repository path `res://tools/capture/output` to writable runtime path `user://captures`; `--capture-dir` still overrides the destination. This is pending CI rerun.
- Validation of this change: pending. The prior code revision passed all 76 foundation checks; they were not rerun for this capture-path-only change. No workflow changes, commit, or push.

## iOS export configuration fix (2026-11-23)

- CI state on base `fbc2ee86067827064819df39335c18db3dd1e5f7`: Linux run 45190196689 succeeded. macOS run 45190196734 passed clean import, resource validation, all 76 checks, and headless launch, then Godot export configuration validation failed with a blank diagnostic before Xcode.
- Confirmed against Godot 4.5.2 `editor_export_platform_apple_embedded.cpp` (`has_valid_project_configuration`, lines 2148–2150): iOS export is invalid when `ResourceImporterTextureSettings::should_import_etc2_astc()` is false, without setting an error string. The official Godot 4.5 ProjectSettings reference names the setting `rendering/textures/vram_compression/import_etc2_astc`.
- Added `textures/vram_compression/import_etc2_astc=true` under `[rendering]` in `project.godot`. Existing Mobile renderer settings remain unchanged.
- Verification: `py -3.12 tools/ci/run_logged.py --log .tools/ios-export-config-import.log --timeout 300 -- .tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --headless --editor --path . --quit` exited successfully; neither this import log nor the settings-probe log contains `ERROR` or `SCRIPT ERROR`. A temporary GDScript queried the effective `ProjectSettings` value using Godot 4.5.2 and printed `rendering/textures/vram_compression/import_etc2_astc=true`; the probe file was removed.
- The 76-check suite was not rerun locally for this configuration-only change. The change is uncommitted and unpushed; lead diff review and the cloud workflow rerun are pending. No successful iOS export, Xcode build, or IPA is claimed.
