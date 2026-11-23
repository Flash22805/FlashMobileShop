# Project agent instructions

## Roles and execution

- The lead Codex agent is the architect and reviewer. It plans work, inspects diffs, and does not edit implementation code itself; assigned subagents implement changes.
- An agent receiving a task prefixed with [SUBAGENT_TASK] performs that assignment directly and does not delegate to or invoke nested agents.
- Before changing files, read this document and PROGRESS.md, inspect the current branch and working tree, and preserve unrelated work.

## Project requirements

1. Do not build a primitive game out of rectangles.
2. Do not replace real 3D models with schematic blocks.
3. Do not substitute gameplay mechanics with buttons.
4. Do not present a prototype as a finished game.
5. Do not put all gameplay logic in one file.
6. Do not leave broken scenes.
7. Do not ignore Godot errors.
8. Do not call an IPA ready without a successful build.
9. Do not use third-party assets without a suitable license.
10. Do not invent test results.
11. Do not replace detailed models with simple primitives for speed.
12. Do not stop after creating one screen.
13. Check every created game asset.
14. Keep the project structure understandable.
15. Preserve reviewed work in GitHub and report whether it was pushed.
16. Work in stages with concrete completion criteria.

## Work and commit discipline

- Keep each change within the active stage and avoid empty placeholder systems.
- Update PROGRESS.md after each meaningful work session with completed items, exact commands or observations that support claims, remaining work, and blockers.
- Validate the affected scenes, assets, scripts, or documents before reporting completion. Distinguish parsing/build checks from actual gameplay and device testing.
- Keep changes in small, reviewable increments. The lead must inspect git diff before a milestone is committed.
- After lead review, make a focused commit for each completed milestone and record its hash in PROGRESS.md. Push only the reviewed commit to the intended branch and record success; never claim a remote update unless push succeeded.
- Leave failed or incomplete work uncommitted unless the lead explicitly requests a checkpoint.
