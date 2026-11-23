---
name: realistic-smartphone-repair
description: Use when building repairable phone models, component interactions, or ordered smartphone repair gameplay.
---

# Realistic Smartphone Repair

## Procedure

1. Define the phone family, fault, required tools, replacement part, and expected final test before building the repair sequence.
2. Model the shell, display, cameras, battery, speakers, charging board, connectors, screws, and flex cables as distinct named parts when the repair requires them. Keep each part’s fit, contact point, and orientation consistent.
3. Represent the operation as explicit repair states with allowed next actions. Gate each action on the correct tool, part, and order; expose progress through visible part movement and tool animation.
4. Make removal, replacement, and reassembly reversible where appropriate. Handle wrong tools, wrong parts, skipped steps, damaged connectors, and failed quality checks as real outcomes rather than silent button presses.
5. Test one valid repair end to end and attempt invalid steps before and after each gated transition. Confirm the finished device returns to gameplay in a testable condition.

## Completion criteria

- Players can identify and manipulate the relevant physical parts.
- Correct actions visibly advance the repair; invalid actions do not falsely complete it.
- Failure and quality-control paths have clear feedback and consistent state.
- The model and interaction sequence work at the intended mobile camera scale.
