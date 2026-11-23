# FLASHMOBILE SHOP

A portrait 3D mobile-shop and repair game in development for iOS, targeting iPhone 13.

## Current slice

The reviewed shop contains detailed original models, an animated customer and a Flash-costumed employee. The first Astra One battery job now has physical part/tool gestures, eight independently handled screws, diagnosis, replacement, reassembly, QC/rework, payment, stock and persistent saves. RU/EN controls, pause, camera orbit/zoom and phone inspection are available.

A compatible battery costs 1,500 in-game rubles and the completed service pays 4,200. Starting at 150,000, a normal first job ends at **152,700**. Wrong parts/tools, skipped steps and repeated payments are rejected. This is one repair slice; the game is not finished.

The iPhone 13 correction enables HUD Button touch input, prevents duplicate world gestures and fills taller screens with safe-area-aware menus. Repair framing keeps all five tools visible. GUI-touch tests, Linux/macOS validation and the actual iOS build passed for `7d445ce`. A physical iPhone 13 retest is still needed.

## Play locally

Open `project.godot` in **Godot 4.5.2**, or run the installed portable engine:

```powershell
& .tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe --path .
```

Tap/click the floor to walk; drag background to orbit, pinch/wheel to zoom. Accept the customer's offer, walk to the bench and enter repair. Tap a tool to select it; drag the meter/parts and turn each screw as instructed. Buy the compatible spare, reassemble, pass QC and issue the phone. Pause offers save/load, cancel and new game.

Reviewed desktop repair capture: [battery replacement](docs/previews/godot_repair_battery_removed.png).

## Verification and builds

[PROGRESS.md](PROGRESS.md) records exact checks, limits, commits and the next task. The [latest iOS build for `7d445ce`](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035761) passed export, Release arm64 compilation and IPA verification, including 398 GUI-touch/layout checks. Download the [current unsigned IPA artifact](https://github.com/Flash22805/FlashMobileShop/actions/runs/45265035761/artifacts/14862961062); its independently verified local copy is `build/mobile-ui-release/FlashMobileShop-unsigned.ipa`. GitHub retention expires on 2026-12-01 at 00:02 Moscow. External signing is required. No physical-device performance result is claimed. Older `8104eef` IPAs have the reported button/letterbox defect.

Standalone checks use Godot 4.5.2 with `--headless --path . --script` and `res://tests/run_tests.gd`, `run_backend.gd`, `run_pointer.gd`, `run_mobile_ui.gd`, or `run_customer_routes.gd`. Test scenes use isolated save slots. Linux and iOS CI share [validate.sh](tools/ci/validate.sh).

## Sources

[Original brief](docs/PROJECT_BRIEF.md), [asset handoff/provenance](docs/ASSETS.md), [repair tools](docs/REPAIR_TOOLS.md). Models retain reproducible Blender sources. Existing font license/attribution is included. `.tools`, `.godot` and exported builds are local generated files and are not source deliverables.
