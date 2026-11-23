---
name: blender-3d-asset-production
description: Use when creating, refining, optimizing, or exporting Blender models and materials for the game.
---

# Blender 3D Asset Production

## Procedure

1. Inspect the asset’s in-game view, scale, silhouette, and interaction needs before modeling. Do not treat an unmodified cube or rectangle as a finished phone, fixture, or character.
2. Use a reproducible Blender scene or Python script. Build readable forms with appropriate bevels, layered parts, fasteners, and functional details; keep movable or repairable parts as separate meshes.
3. Set real-world scale, object names, origins, transforms, normals, and material assignments. Create UVs where textures need them and use physically based material values appropriate to glass, metal, plastic, fabric, or rubber.
4. Optimize geometry and texture sizes for the mobile view without removing the details that define the asset. Keep source .blend files and generated previews with the project.
5. Export GLB or glTF with required materials and textures. Reopen the source, inspect a rendered preview, and import the export into Godot to catch missing meshes, materials, scale, orientation, and external dependencies.

## Completion criteria

- The asset reads correctly at intended gameplay distance and close-up distance.
- Geometry, normals, materials, UVs, scale, and part separation are checked.
- The exported file opens in Godot without missing dependencies.
- The source scene and preview are retained; report polygon and texture costs when measured.
