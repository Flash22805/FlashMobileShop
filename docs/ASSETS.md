# Stage 1 visual asset handoff

Generated on 2026-11-23 with Blender **4.5.16 LTS**, build `3f6797307da5` (2026-11-10). This is one visual family for lead review, not an approved finished game. The employee cowl was refined with sculpted red eye-mask contours and true apertures, and the employee asset and handoff metrics were refreshed. No scenes, workflows, export configuration, or root progress documents were changed by this assignment. No commit or push was made.

## Artifacts and measured cost

Triangle counts below are read from the final GLB triangle indices, counting every mesh instance. They agree with the retained source geometry. No image textures are used; materials use glTF PBR factors. These are geometry and file measurements, not device performance results.

| Export | Triangles | Mesh nodes | Materials | GLB bytes | Retained source |
| --- | ---: | ---: | ---: | ---: | --- |
| [shop.glb](../assets/models/shop.glb) | 95,572 | 816 | 23 | 2,915,072 | [shop.blend](../assets/source/shop.blend) |
| [phone.glb](../assets/models/phone.glb) | 12,382 | 90 | 14 | 361,044 | [phone.blend](../assets/source/phone.blend) |
| [customer.glb](../assets/models/customer.glb) | 11,988 | 75 | 12 | 564,724 | [customer.blend](../assets/source/customer.blend) |
| [employee.glb](../assets/models/employee.glb) | 11,030 | 68 | 11 | 536,312 | [employee.blend](../assets/source/employee.blend) |

All are below the requested 150k / 15k / 15k triangle limits. Shop mesh nodes remain separate for inspection and later interaction assignment; static batching and actual iPhone draw-call profiling remain integration work.

## Contents and coordinates

Dimensions are meters. Source uses Blender Z-up; GLB uses glTF Y-up. All GLBs are self-contained with no external buffers or images. Cameras and source area lights are excluded from the environment export; fixture light housings and emissive strips are exported. Preview lighting is retained in each `.blend`.

The shop has an 8 x 9 m usable floor, open south/east cutaway, tiled porcelain floor, beveled plaster/navy walls, walnut and champagne trim, recessed window, entry portal and door pull, dimensional `FLASHMOBILE SHOP` sign, fluted checkout, POS/card terminal, two glass display cabinets, detailed Astra merchandising phones and stands, accessory island, wall packaging shelves, stock shelving, plants and framed device art. The repair station includes a compartmented silicone mat, drawer, tool tray with three drivers and tweezers, articulated lamp, binocular microscope, pegboard organizer, diagnostic monitor and five-foot rolling stool. Static merchandising phones are compact fixture LODs; the full serviceable phone is the separate export.

The Astra One assembly is at the origin with its long axis along Blender Y and screen facing +Z. Its rounded body is approximately **0.074 x 0.156 x 0.008 m**. Reimported bounds including keys, port, screen and protruding optics are **0.07520 x 0.15638 x 0.010355 m**. It has a hollow metal rim, layered display, ceramic cover, three multi-layer optics, flash, front sensors, side keys, antenna breaks, individual speaker perforations, charging socket/tongue, battery, charging board, speaker and haptic motor. Required removable nodes are `Battery`, `Display`, `BackCover`, `Mainboard`, `CameraModule`, `FlexCable`, and `Screw_00` through `Screw_07`. Labels, optics, shields, flex connectors and screw slots belong to their logical removable parent. The assembled GLB is not the exploded presentation pose.

The original rig places the soles 0.0335 m above asset zero; `actor.gd` lowers the visual only by that measured amount while leaving the physical capsule unchanged. The customer keeps normal street clothing and has separate face, eyes/iris/pupils, brows, nose, ears, hair locks, hands/fingers, jacket details and sneakers. The separate employee uses the same authored base geometry and 16-bone rig with a fitted red suit, articulated cowl, sculpted red eye mask with open eye apertures and exposed lower face, polygonal gold ear bolts and chest lightning, white chest disc, gold belt, wrist bands and boot details. Costume geometry is original repository-authored mesh work; no DC assets or third-party character geometry were used. Connected weighted sleeve and trouser meshes bend across the joints. A **16-bone** skeleton exports four non-static clips: `WALK` (1.333 s, in place), `IDLE`, `TALK`, `INTERACT` (2 s each) on both actors. The character faces Blender -Y. Reimported geometry is 1.7265 m tall; lowest sole is 0.0335 m above asset zero, so place the imported character 0.0335 m lower when grounding it. These clips require gameplay selection/blending; no movement controller is included.

## Reproduction and evidence

The installer supplied Blender inside a nested distribution directory during this task. The exact successful PowerShell commands were:

```powershell
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' --version
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/generate_assets.py *> docs/previews/generation.log
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/generate_assets.py -- phone *> docs/previews/phone_generation.log
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/generate_assets.py -- customer *> docs/previews/customer_generation.log
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/generate_assets.py -- employee *> docs/previews/employee_generation.log
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/render_bench_preview.py *> docs/previews/bench_preview.log
py -3 tools/art/validate_glb.py *> docs/previews/glb_validation.log
py -3 -c "from tools.art.validate_glb import validate; print(validate('employee',15000))"
& '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe' -b -t 4 --python-exit-code 1 --python tools/art/inspect_roundtrip.py *> docs/previews/roundtrip.log
```

The phone, customer, and employee commands above are final visual refinements after the full generation. Running the current generator once reproduces all four assets and nine previews. If the installer later flattens Blender into `.tools/blender-4.5.16/blender.exe`, use that executable with the same arguments. `--no-render` checks geometry/export without rendering; individual names `phone`, `shop`, `customer`, `employee` limit regeneration. The fixed random seed is 28.

Rendering uses **Cycles CPU**, 24 samples with denoising, as the reproducible headless software path. No GPU or Eevee performance is claimed. Source PBR values export directly; the subtle procedural walnut bump is source/render only and GLB walnut intentionally retains its flat PBR base. UVs come from Blender primitives where present; the rounded procedural meshes have no texture dependency.

`validate_glb.py` checks phone, shop, customer, and employee files: the baseline three-asset report remains in `assets/source/glb_validation.json`; employee metrics are recorded in `assets/source/employee_stats.json` and printed by the validator. GLB header/chunks and binary accessor bounds; finite geometry, normals, transforms and animation samples; triangle budgets; named meshes/materials; required phone/shop/character components; non-static named animations; embedded dependencies. See [glb_validation.json](../assets/source/glb_validation.json) and per-asset `*_stats.json` under `assets/source`.

`inspect_roundtrip.py` successfully reopened all three `.blend` files and separately imported every GLB back into Blender. It verifies mesh-node names/counts, dimensions and the customer armature. Blender's importer adds an `Icosphere` bone display gizmo; the check excludes only objects explicitly referenced as bone custom shapes. That helper is not present in the exported GLB. Results: [roundtrip_validation.json](../assets/source/roundtrip_validation.json).

## Preview review

The asset author opened and visually inspected the following rendered PNGs. This is a first-pass inspection, not lead approval:

- [Shop hero](previews/shop_hero.png)
- [Repair workbench](previews/repair_bench.png)
- [Phone front](previews/phone_front.png), [back](previews/phone_back.png), [exploded](previews/phone_exploded.png)
- [Customer](previews/customer.png), [talk gesture](previews/customer_talk.png)
- [Employee](previews/employee.png), [mid-talk gesture](previews/employee_talk.png)

The first character render exposed separated oval limb segments; these were replaced by connected weighted clothing. The first bench close-up was obscured by shelving; the final camera reveals the mat, lamp, tools and microscope. The final talk preview demonstrates a bent elbow without a visible gap. The glass display fronts remain transparent and their frames/readable edges remain visible in the hero image.

Godot import/render review and actual gameplay/device checks belong to the lead integration stage and were **not run by this asset assignment**. In particular, glTF glass transmission/alpha sorting and animation orientation need their Godot view check. The service caption has low contrast in the warm preview and can be adjusted after the lead visual review. No content family expansion was started.

## Provenance

All shop, phone, customer geometry, rigging, animation poses and PBR recipes are original procedural work authored for this repository in [generate_assets.py](../tools/art/generate_assets.py). No marketplace models, photographic textures, provider-generated meshes, downloaded character assets or real manufacturer logos are used. Astra One is a fictional device family specified for this project.

The sole bundled third-party creative input is the unmodified **Inter** font from Blender 4.5.16: Copyright 2020 The Inter Project Authors, SIL Open Font License 1.1. The exact font, copyright notice and full license are retained in [assets/source/typography](../assets/source/typography/NOTICE.txt). Lettering is converted to mesh; there is no runtime font dependency. Original project geometry and shaders are delivered as project source, with no external asset-license restrictions introduced by those originals. The employee costume is original geometry authored directly in `generate_assets.py` and `employee.blend`; its Flash-inspired styling was created without downloaded or licensed DC character assets.
