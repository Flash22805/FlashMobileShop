---
name: game-development-studio-integration
description: Use when checking or using the connected Game Development Studio for game assets, rendering, or Godot integration.
---

# Game Development Studio Integration

## Procedure

1. Inspect the currently connected tool list and descriptions for the Studio. Identify the exact available operations before proposing or invoking them.
2. Confirm whether the package exposes a callable provider or only skill instructions. A skills-only package that requires a separate CLI does not prove that generation or rendering is available.
3. If an asset operation is available, request a bounded deliverable with target format, scale, visual constraints, and license needs. Save the returned source and export in the repository.
4. Inspect the actual output for geometry, materials, dimensions, texture links, and visual quality. Import it into Godot and resolve issues before calling it usable.
5. If the operation is unavailable, record the limitation and continue with a verified local workflow such as Blender Python and GLB export. Do not invent plugin capabilities or use a paid service without explicit authorization.

## Completion criteria

- Every claimed Studio capability is backed by a callable operation observed in the current environment.
- Generated files exist locally, can be inspected, and open in the target engine.
- The source, export, license, tool version, and known limitations are recorded.
- No generated result is represented as verified before inspection and import.
