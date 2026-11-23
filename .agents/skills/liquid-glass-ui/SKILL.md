---
name: liquid-glass-ui
description: Use when designing or implementing the game’s translucent, glass-inspired interface for portrait iPhone screens.
---

# Liquid Glass UI

## Procedure

1. Define the screen’s primary action, hierarchy, safe areas, and portrait layout before adding glass effects. Use Figma only after confirming the connected tool supports the required inspection or design operation.
2. Establish reusable color, radius, spacing, blur, opacity, and type tokens. Keep text and controls readable over every background state.
3. Build a Godot fallback from translucent panels, restrained blur, edge highlights, soft shadows, and short transitions. Keep blur and overdraw bounded for mobile GPU cost.
4. Use native iOS glass APIs only after verifying a supported integration path for the project’s Godot version and iOS range. Describe the Godot treatment as an imitation when it is not native.
5. Check narrow portrait layouts, notches and safe areas, dynamic text lengths, touch target sizes, contrast, keyboard/safe-area interactions, and reduced-motion behavior.

## Completion criteria

- Core actions remain discoverable and usable without visual effects.
- Russian and English strings fit at supported portrait sizes.
- Glass effects preserve legibility and do not rely on native APIs unless integration was verified.
- The fallback is visually coherent and does not cause unmeasured performance claims.
