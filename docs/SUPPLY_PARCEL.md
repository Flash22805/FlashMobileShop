# Supply parcel

Original small FlashMobile spare-parts delivery parcel, authored for the Stage 3 inventory and delivery interaction. The closed assembly is about 240 × 180 × 90 mm; the retained GLB includes a kraft corrugated shell, scored hinged lid panels, removable clear PET seal, dark ESD foam insert, one sleeved ASTRA ONE battery pack and a loose printed service receipt.

![Closed and opened supply parcel](previews/supply_parcel.png)

The closed front and back outer boards leave a 0.6 mm center seam and sit 3.8 mm above the inner left/right boards. Exterior paper facings stand 0.7 mm beyond the shell wall planes. Label, battery and receipt strokes use the original monoline glyph geometry with stronger contrast and weight.

## Named interaction nodes

| Exact root | Local pivot / purpose |
| --- | --- |
| ParcelBase | Bottom center of the parcel body; Blender source translation (0, 0, 0). |
| TapeSeal | Center of the top seam, source translation (0, 0, 0.085 m). Remove this root before opening flaps. |
| FlapFront | Front hinge at (0, -0.09, 0.085 m); printed label faces outward when closed. |
| FlapBack | Rear hinge at (0, 0.09, 0.085 m). |
| FlapLeft | Left hinge at (-0.12, 0, 0.085 m). |
| FlapRight | Right hinge at (0.12, 0, 0.085 m). |
| FoamTray | Insert bottom-center pivot at (0, 0, 0.007 m); three battery wells are spaced across X. |
| Receipt | Slip center at (0, -0.049, 0.044 m); lift independently. |
| BatteryPack | Pack bottom-center at (0, 0.019, 0.030 m); duplicate this root for order quantities 2 or 3. The model and its labels show one default pack and no fixed quantity. |

All lid roots are children of ParcelBase and have a zero rotation in the exported closed pose. Values below rotate the flap about its own local hinge axis; no animation is baked into the GLB.

| Flap | Blender local axis and open angle | Y-up glTF mapped axis and angle |
| --- | --- | --- |
| FlapFront | X -165° | X -165° |
| FlapBack | X +165° | X +165° |
| FlapLeft | Y +165° | Z -165° |
| FlapRight | Y -165° | Z +165° |

Source axes are Blender Z-up: X is parcel width, Y is depth, and the labeled front is -Y. The GLB is exported Y-up with the right-handed coordinate map (x, y, z) → (x, z, -y). This keeps front and back X-axis hinges unchanged; source Y-axis hinges map to the opposite-sign GLB Z-axis. Root translations in the table are the authored Blender-meter coordinates before that Y-up conversion.

The pack root is the runtime quantity unit: one instance is included by default, and the foam insert provides three matching slots. Receipt and pack transforms are independent of the flap roots. The four flap rotations are one-axis local rotations around their authored hinge origins. TapeSeal is a distinct root and should be removed before a flap rotates.

## Measured asset cost and checks

- Blender 4.5.16 LTS build 3f6797307da5; source mesh objects 41; source triangulated faces 9,728.
- GLB 539,508 bytes; 41 mesh nodes; 9,728 triangle instances; 12 shared PBR materials; embedded images 0; external URIs 0.
- Re-imported closed GLB bounds in Blender source axes: 241.4 mm, 183.2 mm, 95.9 mm.
- Validation reopened the retained blend, re-exported the GLB from it, imported that GLB into a fresh Blender scene, checked exact named roots, direct mesh ownership, pivot translations, closed dimensions, finite positions, unit normals, embedded dependencies and triangle/material/node limits.
- The single Blender Cycles preview shows the sealed asset and a second open copy with the four flaps at their documented angles and the removable tape taken away. Render-only staging meshes, floor, lights and camera are excluded from the GLB and retained blend.
- Godot import and runtime interaction were not performed in this bounded asset task; the lead can verify the import and wire the root nodes into Stage 3.

## Provenance and reproduction

All parcel, foam, sleeve, battery, receipt, barcode and monoline lettering geometry and copy are original project work. No third-party model, font, image, texture, paid provider or external GLB dependency was used. The existing Inter font and OFL-1.1 notice remain untouched for other assets.

~~~powershell
.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_supply_parcel.py
.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_supply_parcel.py -- --roundtrip
~~~

Authored outputs: tools/art/generate_supply_parcel.py, assets/source/supply_parcel.blend, assets/source/supply_parcel_stats.json, assets/models/supply_parcel.glb, docs/previews/supply_parcel.png and docs/SUPPLY_PARCEL.md.

## Lead engine admission check

The artist did not run Godot. The lead subsequently imported and launched the exact final GLB (SHA-256 `0d9d373db0c2baf0138df43b4578b42d29e0e759739c3836efc2ba0aa1256f90`) in an isolated copy of stable commit `785188b` using Godot 4.5.2. Headless editor import, direct PackedScene launch and strict resource checks passed with no engine error/warning/leak markers. Local logs are `.tools/parcel-qa-785188b/import.log` and `load.log`. This verifies the asset loads; physical unpacking and iPhone rendering remain future integration checks. The two outer lids must open before the inner lids. This admission note is a manual review record; regenerating this document requires recording the new asset hash and repeating admission checks.
