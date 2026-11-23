# Repair tool set

Original close-view repair tools for the Stage 2 battery workflow. Geometry is in meters. The retained Blender scene is Z-up; the exported GLB is Y-up, so tools lie in local XZ with +Y as top face.

![Repair tools beauty sheet](previews/repair_tools.png)

## Tool groups and pivots

| GLB root | Contents | Local origin |
|---|---|---|
| `ToolPH000` | Knurled micro-driver, rotary end cap, narrow steel shaft and formed PH000 cross bit | Grip center |
| `ToolSpudger` | Molded nylon body, thin broad pry paddle, fluted grip and narrow pointed end | Grip center |
| `ToolPlasticPick` | Chamfered rounded cobalt triangle with three molded grip beads | Geometric center |
| `ToolTweezers` | Spring bow and two separate curved, tapered jaws with an open gap | Closed spring bow |
| `ToolMeter` | Contoured meter, `4.18 V` LCD, selector, sockets, separate leads and pointed probes | Meter body center |

The source `.blend` lays the groups out for the render. Blender-meter root translations are: `ToolPH000` `(-0.15, 0.08, 0.0)`; `ToolSpudger` `(0.015, 0.08, 0.0)`; `ToolPlasticPick` `(0.175, 0.075, 0.0)`; `ToolTweezers` `(-0.115, -0.08, 0.0)`; `ToolMeter` `(0.115, -0.08, 0.0)`. These are staging offsets only. The GLB roots are normalized to `(0, 0, 0)` for runtime. Mesh children are centered on their own origins and placed relative to the tool root. Meter cable and probe meshes are direct children of `ToolMeter`.

## Measured cost and validation

- Blender 4.5.16 LTS; 34 source mesh objects; 11,790 source triangles.
- GLB: 34 mesh nodes, 11,790 triangle instances, 8 materials, 269,856 bytes; embedded images: 0; external URIs: 0.
- Budgets: at most 12,000 triangles, 60 mesh nodes and 9 materials.
- QA reopened the retained blend and imported the GLB into a fresh Blender scene. It checked exact root names, zero GLB pivots, child ownership, finite geometry/normals, dimensions, embedded data and exclusion of the render-only workbench.
- Beauty render: Cycles CPU, 4 threads, 24 samples, 1100 × 1000. This is Blender asset validation; no Godot import or gameplay/device test was run here.

## Provenance and reproduction

Original tool geometry. Inter is the existing licensed project font; see `assets/source/typography/OFL-1.1.txt` and `NOTICE.txt`. Text is converted to mesh; there are no bitmap textures or external dependencies.

```powershell
.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_repair_tools.py
.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_repair_tools.py -- --roundtrip
```

Generated files: `tools/art/generate_repair_tools.py`, `assets/source/repair_tools.blend`, `assets/source/repair_tools_stats.json`, `assets/models/repair_tools.glb`, `docs/previews/repair_tools.png`.
