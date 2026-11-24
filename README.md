# FLASHMOBILE SHOP

A portrait 3D mobile-shop and repair game in development for iOS, targeting iPhone 13.

## Current slice

The reviewed shop contains detailed original models, an animated customer and a Flash-costumed employee. The first Astra One battery job now has physical part/tool gestures, eight independently handled screws, diagnosis, replacement, reassembly, QC/rework, payment, stock and persistent saves. RU/EN controls, pause, camera orbit/zoom and phone inspection are available.

A compatible battery costs 1,500 in-game rubles and the completed service pays 4,200. Starting at 150,000, a normal first job ends at **152,700**. Wrong parts/tools, skipped steps and repeated payments are rejected. This is one repair slice; the game is not finished.

The iPhone 13 correction enables HUD Button touch input, prevents duplicate world gestures and fills taller screens with safe-area-aware menus. Repair framing keeps all five tools visible. GUI-touch tests, Linux/macOS validation and the actual iOS build passed for `7d445ce`. A physical iPhone 13 retest is still needed.

Repair guidance now shows readable RU/EN steps, highlighted targets and explicit feedback. The meter visibly follows your finger; a large screw wheel rotates each real fastener until 100%, then asks you to release. Independent touch QA, rendered checks and the actual iOS build passed for `765bb28`. A physical iPhone 13 retest remains outstanding.

## Play locally

Open `project.godot` in **Godot 4.5.2**, or run the installed portable engine:

```powershell
& .tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --path .
```

Tap/click the floor to walk; drag background to orbit, pinch/wheel to zoom. Accept the customer's offer, walk to the bench and enter repair. Follow the step and named tool. Drag the meter or part to the highlighted target; green means the current action is valid. For screws, trace the large wheel to 100% and release; each screw advances separately. Buy the compatible spare, reassemble, pass QC and issue the phone. Pause offers save/load, cancel and new game.

Reviewed desktop repair frames: [meter drag](docs/previews/godot_repair_meter_drag.png), [screw wheel](docs/previews/godot_repair_screw_wheel.png).

## Verification and builds

[PROGRESS.md](PROGRESS.md) records exact checks, limits, commits and the next task. The [latest iOS build for `785188b`](https://github.com/Flash22805/FlashMobileShop/actions/runs/45314232136) passed export, Release arm64 compilation and IPA verification. It includes direct/guided screw auto-seating plus compatible versioned saves and battery reservation. Both OS jobs passed 1,370 migration checks and the full regression suite. Download the [current unsigned IPA artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45314232136/artifacts/14884637677); its independently verified local copy is `build/save-foundation-release/FlashMobileShop-unsigned.ipa`. GitHub retention expires on 2026-12-01 at 05:45 Moscow. External signing is required. Supplier/parcel gameplay and physical-device performance are not claimed.

The audited [development roadmap](docs/ROADMAP.md) includes the latest requested customer rhythm, pedestrians, repair catalog, staff and upgrades. Multiple shops follow the core stages.

Standalone checks use Godot 4.5.2 with `--headless --path . --script` and `res://tests/run_tests.gd`, `run_backend.gd`, `run_pointer.gd`, `run_mobile_ui.gd`, `run_repair_ux.gd`, or `run_customer_routes.gd`. Test scenes use isolated save slots. Linux and iOS CI share [validate.sh](tools/ci/validate.sh).

## Sources

[Original brief](docs/PROJECT_BRIEF.md), [asset handoff/provenance](docs/ASSETS.md), [repair tools](docs/REPAIR_TOOLS.md). Models retain reproducible Blender sources. Existing font license/attribution is included. `.tools`, `.godot` and exported builds are local generated files and are not source deliverables.
