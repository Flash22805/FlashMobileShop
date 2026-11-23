---
name: mobile-3d-optimization
description: Use when profiling or reducing rendering, memory, animation, or loading costs for the iPhone 13 target.
---

# Mobile 3D Optimization

## Procedure

1. Profile a representative scene on the target device or a clearly identified substitute. Record build, device, renderer, resolution, frame time, memory, and test duration before changing quality.
2. Find measured bottlenecks first. Check draw calls, material variants, transparent surfaces, shadow casters, texture residency, mesh complexity, animation work, and scene loading.
3. Reduce cost where it preserves the intended silhouette and interaction: share materials, atlas repeated props, limit transparent layers and dynamic lights, add LODs where distance supports them, and compress or resize textures based on screen coverage.
4. Keep renderer features and shader choices compatible with the target. Add explicit quality settings or resolution scaling only when there is a tested fallback and the visual tradeoff is acceptable.
5. Repeat the same profile after changes and compare frame-time and memory results under the same conditions.

## Completion criteria

- Performance claims include device, build, renderer, scene, duration, and measured results.
- A 60 FPS target is reported as achieved only after sustained measurement on real iPhone 13 hardware.
- Any fallback quality mode preserves usable controls and readable UI.
- No optimization removes required model detail without visual review.
