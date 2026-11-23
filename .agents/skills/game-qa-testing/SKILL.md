---
name: game-qa-testing
description: Use when planning or executing checks for gameplay, scenes, assets, economy, saves, UI, or iOS builds.
---

# Game QA Testing

## Procedure

1. Turn each feature’s acceptance criteria into observable player actions and expected state changes. Include normal, boundary, invalid, and recovery paths.
2. Check resource references, imported assets, scene loading, GDScript parsing, and engine logs with the project’s pinned Godot version.
3. Exercise gameplay flows end to end: customer choice, transaction totals, repair order, stock changes, upgrades, save/load, day close, and next-day state. Verify balances and inventory, not just UI text.
4. Test corrupted or incomplete saves, interrupted operations, repeated inputs, and scene exits where they can affect persistence or economy.
5. Validate iOS artifacts separately from game logic. Inspect the IPA contents and record simulator or device results without treating a successful compile as a complete playtest.
6. Put commands, environment, results, and known gaps in PROGRESS.md. Never infer that an unrun test passed.

## Completion criteria

- Every claimed flow has a reproducible check and recorded result.
- No required scene, asset, save path, or build artifact is missing.
- Economy and repair outcomes match expected state after success and failure paths.
- Limits are stated explicitly when testing was parser-only, editor-only, simulator-only, or device-level.
