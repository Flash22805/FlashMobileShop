# Progress

Last updated: 2026-11-24 (Europe/Moscow)

## Current status

**Latest reviewed release: iPhone 13 correction, `7d445cef4bb5e27561d05d036bbe6fd9d7fecfdb`.** Button touch routing, fullscreen aspect expansion, safe-area menus and tall-screen repair framing are fixed. Linux/macOS checks and the actual Xcode arm64 build passed. The newly downloaded IPA was independently verified locally; links and hashes are below. The older `8104eef` IPA has the reported usability defect. Physical iPhone 13 retesting of this new IPA remains outstanding; desktop synthetic touch is not device certification.

The first Stage 2 battery-service loop is implemented and lead-reviewed locally. It uses the detailed imported phone, five original repair tools, physical mouse/touch gestures, ordered reassembly, customer payment, stock/accounting, and validated persistent saves. The Flash-costumed employee and reviewed shop remain intact. This is one complete repair type for Astra One, not a finished game.

Stage 2 is complete and pushed as `8104eefdb2823c261212aa1551266b534ac333bb`. Independent clean-copy QA and the final manual-load delta retake passed. Linux validation [45255852718](https://github.com/Flash22805/FlashMobileShop/actions/runs/45255852718), preparation [45255852943](https://github.com/Flash22805/FlashMobileShop/actions/runs/45255852943), and the actual unsigned iOS build [45255856369](https://github.com/Flash22805/FlashMobileShop/actions/runs/45255856369) all succeeded for that source. This IPA includes the battery-repair loop.

## iPhone 13 input and fullscreen correction

Reviewed fix `4b736c0e538a399f45868bcbba02f626f9e835a9` was pushed to `origin/main`. Its first hosted validation correctly failed on the new test capture output being treated as a missing resource. The followup moves generated output to `user://captures` without loosening any CI/resource check. A fresh copy of 101 tracked files without caches, ignored files, raw sources or capture output passed resource validation; headless 292/0 and rendered 293/0 checks passed again. Evidence: `.tools/mobile-ui-followup-clean-resources.log`, `mobile-ui-followup-headless.log`, `mobile-ui-followup-render.log`.

- Enabled standard Button touch-to-mouse emulation. World gestures ignore only emulated mouse events, retaining native touch and hardware mouse. GUI-owned fingers remain excluded from world input through drag/release; GUI tracking stores only actual GUI touches. The lead rejected an intermediate filter that would have blocked world touches.
- Set canvas_items stretch aspect to expand. A rendered old-configuration 390x844 diagnostic showed a 76-pixel top/bottom letterbox offset. The corrected real engine run maps the expanded logical viewport to the full 390x844 window with zero offset; this is desktop reproduction of iPhone 13 proportions, not device certification.
- Convert the OS safe area through the viewport transform and screen/window origins, clamp all four edges and defer layout until the root has its size. Pause/confirmation use the same safe margins; a full-viewport blocker prevents gutter/covered-button click-through. Confirmation accept/cancel/Escape and RU/EN labels remain functional.
- Added `tests/run_mobile_ui.gd` to the shared Linux/macOS CI gate. It injects actual ScreenTouch press/release through `Input.parse_input_event` at Button centers, with screen-coordinate conversion; it does not invoke button action handlers or emit their signals. It observes engine-generated emulated mouse events and asserts changes to language, pause, save/load, offers, bench, purchase and cancellation. Fixtures prepare valid orders/actor positions; this does not claim physical walking or a full repair through the GUI suite.
- Author verification: strict import/resources passed; mobile UI **292 checks, 0 failures**, with **63 observed emulated presses**; rendered Mobile/Vulkan **293 checks, 0 failures** including PNG capture; repair pointer **2,731 passed**, foundation **245 passed**, no failures. Separate logs `.tools/mobile-ui.log`, `mobile-ui-render.log`, `mobile-pointer-final.log`, `mobile-foundation.log`; commands in `.tools/mobile-ui-fix.md`.
- Layout assertions cover 390x844, 720x1280 and narrow 320x740 RU/EN shop/offer/repair/pause/confirmation; unit fixtures cover all four scaled safe insets, clipping and origin conversion. Native world tap/orbit execute once despite emulation, actual mouse still works, and GUI-origin drag/release stays out of the world. [Reviewed actual desktop capture](docs/previews/godot_mobile_fullscreen.png).
- Independent Luna QA: mobile UI 292, backend 1,118, customer routes 31 and six Python helpers passed. An isolated project copy changed only mouse-from-touch back to false: its import passed, then the GUI suite failed as expected with 45 failures across 400 checks and zero emulated presses. Positive/negative logs contain no engine error, warning or leak markers. Evidence: `.tools/mobile-qa/REPORT.md` and logs in that directory. This reproduces the button-input cause without changing the root configuration. No physical iPhone validation is claimed. Known unrelated presentation issue: cancellation feedback currently displays the `order_cancelled` key.

### Tall-screen repair framing followup

After `a68b7b88f22790a5f09f7c01491e2fd95a416b61` was reviewed/pushed, the lead rendered the actual repair at 390x844 and found the newly expanded aspect clipped the outer PH000/meter tools. The repair camera now scales orthographic height and zoom bounds from the authored 720x1280 aspect; resize preserves the selected zoom. Exit restores the original zoom bounds and exact saved camera transform. Models, part/tool positions and economy are unchanged.

Final author checks: strict import passed; expanded GUI **398/0**, rendered Mobile/Vulkan GUI **399/0**, pointer **2,731/0**. New assertions project full visible mesh bounds for five tools, phone, removed cover/battery and two spare families into the HUD-free band at 390x844, 720x1280 and 320x740; bounded zoom, repeated resize and exact camera restoration also pass. Independent Luna delta reran the expanded GUI suite: **398 checks, 0 failures, 63 emulated presses**. Logs: `.tools/mobile-repair-{import,gui,gui-render,pointer,capture}.log` and `.tools/mobile-qa/framing-delta.log`; commands in `.tools/mobile-repair-framing.md`. No engine errors/warnings/leaks were found. [Lead-reviewed tall repair capture](docs/previews/godot_mobile_repair_fullscreen.png). The actual iOS build including this followup succeeded, as recorded below.

## Implemented repair slice

- Customer physically reaches the counter, offers a 4,200-ruble battery job, leaves after the transaction, and returns with the next unique offer. A blocked counter/exit retains its intended goal and retries every 0.4 seconds after the obstruction clears. Retries stop during pause and repair view.
- Player approaches the workbench. Meter diagnosis, cover removal, each of eight separate screw operations, flex disconnection, battery removal/replacement, reconnection, eight screw returns, cover replacement and power QC operate on real imported 3D parts. Parts follow drag input; screws respond to circular movement. A tap alone cannot repair a part.
- Tool, operation order, destination and battery-family checks reject invalid actions. Connector damage produces failed QC and requires reopening, eight screws, connector reseating and reassembly. Rework does not consume a second battery.
- Starting balance: 150,000 rubles. One compatible battery costs 1,500; stock is consumed on successful installation; payment is 4,200 exactly once after passed QC. A normal first job ends at **152,700 / stock 0**; two paid jobs, including rework, end at **155,400 / stock 0**. Ledger cost, revenue and profit are shown.
- Schema-validated saves check order phases, masks, flags, history, money and stock against ledger entries. Autosave follows committed actions; pause offers manual save/load/new game/cancel. Flushed validated temporary files, valid backup and rollback recovery preserve corrupt bytes as evidence. Crash windows are filesystem fixtures; no physical power-loss/fsync guarantee is claimed.
- Successful manual load reconciles the physical customer flow with the loaded order: terminal/empty state closes repair and starts departure, offered state exposes the offer UI, and active state revokes obsolete exit intent. Paid-history fixtures retain 152,700, stock 0 and exactly one revenue entry; failed loads leave the order/customer flow intact.
- Mouse/touch ownership, second fingers, cancel, UI release, pause/focus and loading during a drag/tween restore stable state. Completed touch IDs are removed; a new finger can operate the shop after leaving repair. Saved language/reduced motion are reapplied. RU/EN HUD and camera-facing Astra One/XL labels make spare compatibility readable.
- Repair view reuses the authored tabletop/mat; mesh bounds ground parts and tools. Original shop transforms/visibility and perspective camera are restored on exit. Orthographic repair zoom and perspective phone inspection are both supported.

## Verification evidence

Engine: Godot **4.5.2.stable.official.6ce3de25a**, Windows desktop. Final implementation-author logs are under ignored `.tools/root-stage2/`; final independent clean-copy logs are under `.tools/qa-final-stage2/`.

- `py -3.12 tools/ci/run_logged.py --log .tools/root-stage2/foundation-final.log --timeout 180 -- .tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd` — **245 checks, 0 failures**. Preserves foundation regressions; the count includes both-language strings, not 245 new mechanics.
- Equivalent logged `--script res://tests/run_backend.gd` — **1,118 passed, 0 failed**; `--script res://tests/run_pointer.gd` — **2,731 passed, 0 failed**; `--script res://tests/run_customer_routes.gd` — **31 passed, 0 failed**. Latest targeted logs: `.tools/edge-load-pointer-verified.log` and `.tools/edge-load-routes.log`. Geometry restoration checks account for many pointer assertions. The pointer suite actually injects mouse events for the first order and ScreenTouch/ScreenDrag for the second/rework order.
- Import, resource validation, read-only repair-tool GLB validation, and headless launch with `-- --test-mode --test-slot=root-stage2-launch` passed. `py -3.12 -m unittest discover -s tools/ci -p 'test_*.py' -v` — **6 passed**. `git diff --check` passed.
- Independent clean-base QA in `.tools/qa-final-stage2/REPORT.md` passed 245 foundation, 1,118 backend, 2,730 pointer, 15 customer-route and 6 helper checks, plus actual player-walk counter/exit recovery probes, clean import/resources/launch and all five GLB validations. Independent final delta QA in `.tools/qa-final-stage2/DELTA.md` refreshed the four changed scripts/tests and their UIDs from source `8104eef`, verified matching hashes before/after, and passed import/resources, 2,731 pointer and 31 customer-route checks. No errors, warnings or ObjectDB leaks were found. Protected configuration and all five model hashes remained identical. Hosted Linux and macOS CI independently passed the final 245/1,118/2,731/31 suites and six Python helpers.
- A separate Luna QA reproduced the old candidate's stopped-customer defect using actual player movement and production rerouting, and confirmed the unreadable wrong-family tag. Those findings drove the current retry and billboard fixes; historical report: `.tools/qa-stage2/REPORT.md`. That older candidate is deliberately frozen and is not the release source.
- Clean resource gate: `.tools/clean-resource-gate` started without `.godot` or `tools/capture/output`; fresh import, resources and isolated launch passed with capture output still absent. The repair capture default is `user://captures/repair`; explicit `--capture-dir` overrides remain available.
- Mobile Vulkan captures at **720x1280 on RTX 4060 Laptop GPU** show opened, battery-removed and reassembled/passed-QC states in RU and EN. Lead reviewed actual screenshots, including grounded parts and readable family labels. Capture states are deterministic; separate pointer tests prove the gesture flow.

These are desktop/headless checks and desktop Mobile-renderer captures. No physical iPhone playtest, sustained iPhone 13 FPS, signed build, or complete-game claim is made.

## Latest verified iPhone 13 correction IPA

Source `7d445cef4bb5e27561d05d036bbe6fd9d7fecfdb`, reviewed and pushed to `origin/main`. [Linux 45265035701](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035701), [macOS/iOS 45265035761](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035761) and [preparation 45265036138](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265036138) all succeeded. Linux and macOS each passed foundation **245**, backend **1,118**, pointer **2,731**, mobile UI **398** (63 observed emulated presses), customer routes **31**, and six Python helpers, with no failed checks. iOS then exported Xcode, compiled Release iPhoneOS arm64 (`BUILD SUCCEEDED`) and verified the unsigned IPA.

- [Current unsigned IPA artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035761/artifacts/14862961062): ZIP **27,860,788 bytes**, SHA-256 `ef517bcc1eabf99e1a75ba50bbcae452ab4af45957ffbfeb1c34c040e6b96992`; expires `2026-11-30T21:02:39Z` (2026-12-01 00:02:39 Moscow).
- [Current Xcode project artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035761/artifacts/14862328415): ZIP **113,455,158 bytes**, SHA-256 `6ff08d2a2be68906d71ec67127a0b66570e13de39922e0bf15383f6162026619`.
- Retained local file: `build/mobile-ui-release/FlashMobileShop-unsigned.ipa`, **27,973,097 bytes**, SHA-256 `38737b5c031bc567a5b0e5e44922225592e39d0cf64daf4126d055f4b5c1ff05`. The downloaded ZIP matched the GitHub digest. `py -3.12 tools/ci/check_ipa.py build/mobile-ui-release/FlashMobileShop-unsigned.ipa` independently passed: unsigned iPhoneOS arm64 executable and Godot resource pack verified.
- External signing remains required. No physical device, iOS safe-area, sustained FPS or complete-game result is claimed. Generated IPA/ZIP files remain ignored.

## Historical Stage 2 IPA (before iPhone 13 correction)

Source: `8104eefdb2823c261212aa1551266b534ac333bb`. The macOS job exported the Release Xcode project, compiled the actual iPhoneOS arm64 executable (`BUILD SUCCEEDED`), packaged the IPA and passed `tools/ci/check_ipa.py`. Signing is external; physical-device testing remains outstanding.

- [Unsigned IPA artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45255856369/artifacts/14857941879), `FlashMobileShop-unsigned-IPA`: ZIP 27,855,545 bytes; SHA-256 `48dad3ffb01814d050ea7da64c3ffd30b4c9b877a0d3d6c84db73033863d28a0`.
- [Xcode project artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45255856369/artifacts/14857612187), `FlashMobileShop-iOS-Xcode-project`: ZIP 113,449,808 bytes; SHA-256 `46720fb46eb4fe23d0dba820e7aec3f91d0cc315025ba9e39c03be11ca2f45d1`.
- GitHub retention expires 2026-11-30 at approximately 20:09 UTC. Local retained IPA: `build/stage2-release/FlashMobileShop-unsigned.ipa`, 27,967,842 bytes; SHA-256 `b83f0fe6e7d11711fc62dbca648cfec34e4f19ac75de0ee3dd58aa91302d3642`.
- The downloaded artifact ZIP hash matched GitHub's digest. Independent local command `py -3.12 tools/ci/check_ipa.py build/stage2-release/FlashMobileShop-unsigned.ipa` succeeded: unsigned iPhoneOS arm64 executable and Godot resource pack verified. Generated build files remain ignored.

## CI and assets

`tools/ci/validate.sh`, shared by Linux and macOS iOS jobs, now runs resource checks, repair-tool geometry validation, foundation/backend/pointer/customer-route suites and an isolated headless launch. Strict logging still fails on Godot errors even with exit code zero. Godot, templates, export settings and signing policy were not changed in this stage.

Reviewed repair frames: [opened](docs/previews/godot_repair_opened.png), [battery removed](docs/previews/godot_repair_battery_removed.png), [reassembled/QC](docs/previews/godot_repair_reassembled_qc.png), [English](docs/previews/godot_repair_battery_removed_en.png).

The five original tools passed Blender source reopen, GLB round-trip, geometry/normal/pivot/bounds checks and visual review: **11,790 triangles, 34 mesh nodes, 8 materials, 269,856 bytes**, no external URIs/textures. See [repair-tool handoff](docs/REPAIR_TOOLS.md). Reviewed source shop/phone/customer/Flash employee models and provenance remain in [ASSETS.md](docs/ASSETS.md). No marketplace/provider meshes or paid asset services were used; existing Inter font attribution/license is retained.

## Reviewed and pushed milestones

- `cdcf024d4dfea1bb3b6da0db5f62903614ff46c5` — preparation, eight project Skills and verified local tools; preparation CI [45184445664](https://github.com/Flash22805/FlashMobileShop/actions/runs/45184445664) succeeded.
- `18e3125fbb80b120873116d3546691e3b61ffe5a` — detailed 3D shop and Flash employee visual foundation.
- `f84caa10bfc6535fdd959d3bd9cc351d50d21704` — workflow log-context fix; `fbc2ee86067827064819df39335c18db3dd1e5f7` — writable capture output. Both were pushed and their CI failures resolved.
- `b4d20a8fc7e0f95fcbf85443b26642dc4accb584` — mobile texture imports required by iOS; actual unsigned arm64 Xcode/IPA build [45237998120](https://github.com/Flash22805/FlashMobileShop/actions/runs/45237998120) succeeded. Downloaded foundation IPA was independently verified at `build/stage1-release/FlashMobileShop-unsigned.ipa`, SHA-256 `f3f5a2537e648a1566846986286cfec1122d36b19d7b710514e09f020659ef80`.
- `93b86bf` — successful iOS evidence documented and pushed.
- `4c558c99af29f91adf4ee0a61c9bcf5a14cd488d` — original detailed repair tools, reviewed and pushed; Linux [45246376201](https://github.com/Flash22805/FlashMobileShop/actions/runs/45246376201) and iOS [45246376099](https://github.com/Flash22805/FlashMobileShop/actions/runs/45246376099) checks succeeded.

- `8104eefdb2823c261212aa1551266b534ac333bb` — complete first battery repair with durable saves and customer recovery, reviewed and pushed to `origin/main`; Linux/macOS checks and actual unsigned arm64 IPA succeeded as linked above.

- `4b736c0e538a399f45868bcbba02f626f9e835a9` — reviewed/pushed Button touch, fullscreen and safe-area fixes; initial clean CI capture-path failure resolved below.
- `a68b7b88f22790a5f09f7c01491e2fd95a416b61` — reviewed/pushed generated capture path correction, preserving strict resource gates.
- `7d445cef4bb5e27561d05d036bbe6fd9d7fecfdb` — reviewed/pushed tall-screen repair framing and exact camera restoration; latest Linux/macOS/unsigned IPA and local artifact verification succeeded.

## Exact next task

First collect a physical iPhone 13 retest of the NEW `7d445ce` IPA: language and pause/resume taps, customer accept/decline, bench entry, battery purchase/back, safe notch/home-indicator margins and fullscreen shop/repair framing. Preserve the existing user profile when updating. Fix any device-specific issue before feature expansion.

After device usability feedback, start one bounded Stage 3 inventory/delivery task: inspect inventory/ledger contracts, design versioned save migration, then implement real spare-parts delivery/receipt with an authored detailed 3D package, stock reservation and accounting. Delegate implementation, preserve the passed repair/models, validate save compatibility, stock/cash invariants and physical receipt, review, commit/push and update this file. Do not change the repair state machine unless the new contract requires it.

Further fault types, sales, day/progression systems, audio and device profiling remain future work. Stage 3 implementation has not started. The corrected unsigned IPA is built and verified; external signing and physical iPhone retest remain outstanding.

## Tooling and references

- Godot: `.tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe`; Blender: `.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe` (4.5.16 LTS). Python 3.12 is invoked with `py -3.12`. Local tools/builds/caches are ignored.
- Requested `gpt-6.1-luna` profiles are unavailable here; `gpt-6-luna` is the working Luna fallback. Luna handled original assets, initial implementation, CI and independent QA; Sol handled reviewed persistence/integration fixes. The lead reviewed implementation and did not author it.
- Original brief: [PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md), SHA-256 `FD23E5255B526B52014A91CDC381B09DAD92C0680C42B4513613321CF74645A9`.
- Figma: [editable layout frames](https://www.figma.com/design/nOAfeMPUrd54A3I3n1nREl), nodes 2:12 and 2:25; layout references, not a native glass implementation.
