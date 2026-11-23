# FLASHMOBILE SHOP

FlashMobile Shop is planned as a portrait 3D shop, smartphone repair, and business simulator for iOS, with iPhone 13 as the primary target.

## Current status

Stage 1 visual foundation is implemented; the initial visual direction was reviewed. The project has an imported shop, phone, customer, and employee, plus camera/touch interaction and the first visual scene. Godot 4.5.2 clean import, automated scene checks, and desktop Mobile-renderer captures pass. The game is not complete: no repair loop, economy, customer payment, or save/recovery system has been implemented, and no IPA or real-iPhone performance result is claimed.

Reviewed captures: [shop](docs/previews/godot_shop.png) and [phone inspection](docs/previews/godot_phone.png). See [PROGRESS.md](PROGRESS.md) for exact verification evidence and the next-stage acceptance criteria. The complete source brief is preserved in [docs/PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md).

## Planned stages

1. Establish and review the visual foundation: shop, phone, workbench, customer, and employee.
2. Implement the first repair loop with tool and part dragging, state validation, customer payment, and atomic save/recovery.
3. Expand inventory, customers, economy, and shop progression.
4. Polish animation, sound, UI, performance, and testing.
5. Export and validate iOS artifacts with GitHub Actions.

## Run locally

Launch the project with Godot 4.5.2: `Godot_v4.5.2-stable_win64.exe --path .`

Run the project checks with Godot 4.5.2: `Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd`

## Development tools

Portable Godot and Blender installations, if present on a developer machine, live under the ignored .tools directory. They are not source deliverables and must not be committed.
