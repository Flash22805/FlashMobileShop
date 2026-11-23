# Progress

Last updated: 2026-11-23

## Current status

- Last successfully built gameplay source: `b4d20a8fc7e0f95fcbf85443b26642dc4accb584`, pushed to `origin/main`. Documentation follow-up `93b86bf` was also reviewed and pushed.
- Stage 1 is the reviewed visual foundation only: detailed shop, phone and customer, plus the reviewed Flash costume with eye mask. Its 76 foundation checks passed. This does not represent a complete game.
- The first Stage 2 battery-repair job is in progress with another agent and remains unreviewed. No Stage 2 implementation or verification result is claimed here yet.
- GitHub Actions run [45237998120](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998120) succeeded for the pushed SHA. Job `137914765957` passed Godot 4.5.2 import, resource validation, 76 checks, and headless launch; Xcode arm64 reported `BUILD SUCCEEDED` at `2026-11-23T18:25:27Z`; unsigned IPA verification passed at `2026-11-23T18:25:30Z`.
- The run produced [FlashMobileShop unsigned IPA artifact 14849343047](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998120/artifacts/14849343047), ZIP size 27,503,425 bytes, SHA-256 `f95ae9f2719b31e99b1ecd01b2b582a959bb9025084a592db624c5b7fa1ac9d2`, and [Xcode project artifact 14849368057](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998120/artifacts/14849368057), ZIP size 113,097,866 bytes. Both expire 2026-11-30. The IPA is unsigned; no physical-device playtest or iPhone performance result is claimed.

- Linux validation run [45237998155](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998155) also completed successfully.
- Downloaded the successful IPA into ignored `build/stage1-release/FlashMobileShop-unsigned.ipa`; `py -3.12 tools/ci/check_ipa.py build/stage1-release/FlashMobileShop-unsigned.ipa` passed independently. IPA SHA-256: `f3f5a2537e648a1566846986286cfec1122d36b19d7b710514e09f020659ef80`.

## Stage 1 verification evidence

- CI run [45237998120](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998120), job `137914765957`, is the authoritative clean-run and iOS build record for `b4d20a8`.
- Local engine version previously recorded: `.tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --version` returned `4.5.2.stable.official.6ce3de25a`.
- The clean staged import command was `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/import.log --timeout 300 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --editor --path .tools/qa-final --quit`; it passed without `ERROR`, `SCRIPT ERROR`, or thumbnail errors. Resource validation used `py -3.12 tools/ci/check_resources.py .tools/qa-final` and passed.
- Foundation checks used `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/tests.log --timeout 300 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --path .tools/qa-final --script res://tests/run_tests.gd`: 76 checks, 0 failures. Headless launch used `py -3.12 tools/ci/run_logged.py --log .tools/qa-final/launch.log --timeout 120 -- C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe --headless --path .tools/qa-final --quit-after 120` and passed without engine or script errors.
- The recorded four-model GLB validator passed bounds, geometry, and expected-structure checks for phone, shop, customer, and employee; the employee model includes IDLE, WALK, TALK, and INTERACT animations. Desktop Forward Mobile captures at 720×1280 were visually reviewed and published as [shop](docs/previews/godot_shop.png) and [phone](docs/previews/godot_phone.png). These checks do not establish physical iPhone behavior or performance.
- Asset QA above checks imported structure and visual captures. It does not establish third-party asset rights; continue to require a suitable license for any third-party asset, as specified in [AGENTS.md](AGENTS.md).

## Next task: review and verify the Stage 2 battery job

After the in-progress implementation is available, review and QA the first physical-gesture battery repair flow with actual tool and part dragging. Acceptance evidence must cover ordered repair operations with 8 screws, a 1,500 inventory purchase, customer payment of 4,200, resulting balance 152,700, and versioned atomic save/recovery. Include invalid or repeated actions, interruption, and corrupted or incomplete save recovery. Then lead review, a focused commit and push, followed by a new iOS build. Record only results actually observed.

## Milestone and historical evidence

- `cdcf024d4dfea1bb3b6da0db5f62903614ff46c5` — preparation baseline and verified project tools; GitHub preparation workflow [45184445664](https://github.com/Flash22805/FlashMobileShop/actions/runs/45184445664) succeeded.
- `18e3125fbb80b120873116d3546691e3b61ffe5a` — detailed 3D shop and Flash-costumed employee visual foundation.
- `f84caa10bfc6535fdd959d3bd9cc351d50d21704` — corrected GitHub Actions job-level log directory contexts after runs `45189197422` and `45189199797` were rejected before jobs started.
- `fbc2ee86067827064819df39335c18db3dd1e5f7` — moved capture output to a writable runtime location after CI resource validation exposed the ignored output-directory issue.
- `b4d20a8fc7e0f95fcbf85443b26642dc4accb584` — enabled ETC2/ASTC texture imports required by iOS export; pushed and verified by the successful run above. The earlier macOS validation failure in run `45190196734` is resolved; no CI fix remains pending.
- Original brief preserved byte-for-byte at [docs/PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md), SHA-256 `FD23E5255B526B52014A91CDC381B09DAD92C0680C42B4513613321CF74645A9`.
- Figma layout frames are at [nodes 2:12 and 2:25](https://www.figma.com/design/nOAfeMPUrd54A3I3n1nREl). They are layout frames; native glass implementation is not claimed.
- Portable local tools: Godot 4.5.2 at `C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.5.2\Godot_v4.5.2-stable_win64_console.exe`; Blender 4.5.16 LTS at `C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\blender-4.5.16\blender-4.5.16-windows-x64\blender.exe`. Earlier preparation used Godot 4.4.1 at `C:\Users\Flash\Documents\ChatGPT\FlashMobileShop\.tools\godot-4.4.1\Godot_v4.4.1-stable_win64_console.exe`.
- The requested `gpt-6.1-luna` profile was unsupported in this environment; `gpt-6-luna` was the available fallback.
- Historical CI helper command: `py -3.12 -m unittest discover -s tools/ci -p 'test_*.py' -v` — 6 passed, 0 failed during preparation. This is historical evidence, not a new test run for this documentation update.

## Stage 2 asset milestone and active integration (2026-11-23)

- Lead reviewed the new original repair-tool generator and final rendered sheet. Five independently pivoted GLB groups: PH000 driver with formed cross bit, nylon spudger, rounded triangular opening pick, separate-jaw tweezers, and a multimeter with leads/probes. Retained source, provenance and reproduction: [docs/REPAIR_TOOLS.md](docs/REPAIR_TOOLS.md).
- Final asset: 11,790 triangle instances, 34 mesh nodes, 8 materials, 269,856 bytes, no external URIs or image textures. Blender 4.5.16 source reopen and GLB round-trip checks passed. Lead independently ran `py -3.12 -c "from tools.art.validate_glb import validate; print(validate('repair_tools', 12000))"`: PASS. `py -3.12 tools/ci/check_resources.py .` passed. The preview was opened and visually reviewed after fixing exposure, meter bezel placement and cable curves. This asset milestone does not claim completed gameplay or device testing.
- First-pass repair implementation remains uncommitted and under review. Its prior desktop run passed 243 checks without engine/script errors; subsequent edits still need independent QA. Initial portrait captures exposed occluded tools and overlapping trays, so that layout was not accepted.
- An isolated stronger persistence candidate at `.tools/backend-candidate/` passed 1,099 checks, zero failures, with clean Godot 4.5.2 import and test logs. Covers numeric JSON normalization, phase/accounting invariants, duplicate payments, ordered damage/rework, corruption/UTF-8 evidence and backup/rollback crash fixtures. It is not yet integrated into the game; these are filesystem fixtures, not physical power-loss tests.
- Exact next task: finish and review `.tools/interaction-candidate/`, which integrates the reviewed backend and new tool GLB, fixes live drag/twist and safe portrait framing, and tests the complete repair through real pointer events. Compare against the concurrently finishing initial implementation; merge only reviewed changes, wire persistent backend tests into CI, run independent clean import/resources/foundation/backend/pointer tests and Mobile captures, then commit/push and follow a new iOS build. Existing Stage 1 IPA remains the latest verified deliverable until that completes.
