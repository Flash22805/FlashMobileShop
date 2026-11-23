---
name: godot-4-game-development
description: Use when implementing or debugging Godot 4 gameplay, GDScript, scenes, input, resources, or project checks.
---

# Godot 4 Game Development

## Procedure

1. Read project.godot and the scenes, scripts, and resources touched by the task. Confirm the installed Godot version, renderer, screen orientation, and target device before choosing APIs.
2. Give each gameplay responsibility a clear owner. Keep state, presentation, input, and persistence in separate scenes or scripts with small signal-based interfaces.
3. Use typed GDScript and explicit resource paths. Prefer reusable scenes and resources over duplicated node trees. Make touch input, portrait framing, collision layers, and pause behavior part of the design.
4. Run a headless editor import and parse check with the project’s pinned engine, then run the affected scene or a reproducible interaction check. Inspect logs for missing resources, script errors, and import failures.
5. Exercise the actual mechanic and its invalid or boundary inputs. Add automated checks only when they can observe meaningful behavior, not merely the presence of nodes or text.

## Completion criteria

- Godot reports no parse or import errors for the changed project.
- All referenced scenes, scripts, and resources resolve.
- A concrete interaction demonstrates that the mechanic works.
- Systems have distinct responsibilities and remain usable on the portrait mobile target.
- Report which checks ran and which still require an editor or device.
