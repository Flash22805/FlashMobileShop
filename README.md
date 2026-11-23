# FLASHMOBILE SHOP

FlashMobile Shop is planned as a portrait 3D shop, smartphone repair, and business simulator for iOS, with iPhone 13 as the primary target.

## Current status

Stage 1, the visual foundation, is reviewed and has a successful unsigned iOS build. The shop, phone, and customer are detailed 3D assets; the reviewed employee wears the Flash costume with an eye mask. Godot 4.5.2 import/resource validation, 76 foundation checks, and headless launch passed in CI. The first Stage 2 battery-repair job is in progress and has not yet been reviewed or verified.

The project is not a complete game. No physical iPhone playtest or performance result is claimed. The successful IPA artifact is unsigned. See [PROGRESS.md](PROGRESS.md) for build artifacts, exact verification evidence, and Stage 2 acceptance criteria. Reviewed desktop captures: [shop](docs/previews/godot_shop.png) and [phone inspection](docs/previews/godot_phone.png). The original brief is preserved in [docs/PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md).

## Planned stages

1. **Complete:** Establish and review the visual foundation: detailed shop, phone, workbench, customer, and employee.
2. **In progress:** Implement and verify the first physical-gesture repair loop, ordered repair state, customer payment, and versioned atomic save/recovery.
3. Expand inventory, customers, economy, and shop progression.
4. Polish animation, sound, UI, performance, and testing.
5. Export and validate iOS artifacts with GitHub Actions.

## Run locally

Launch the project with Godot 4.5.2: `Godot_v4.5.2-stable_win64.exe --path .`

Run the project checks with Godot 4.5.2: `Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd`

## Development tools and assets

Portable Godot and Blender installations, if present on a developer machine, live under the ignored `.tools` directory. They are not source deliverables and must not be committed. Asset validation does not establish third-party usage rights; any third-party assets need a suitable license.
