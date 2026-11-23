---
name: ios-github-actions-build
description: Use when configuring or debugging Godot iOS exports, Xcode builds, or unsigned IPA artifacts in GitHub Actions.
---

# iOS GitHub Actions Build

## Procedure

1. Confirm the Godot version, iOS export template version, project export preset, bundle identifier, minimum iOS target, and required signing mode. Use a macOS GitHub Actions runner for Xcode.
2. Make the workflow fail fast on project import, script, scene, asset, or export errors. Install or cache only version-matched Godot binaries and export templates.
3. Export the iOS Xcode project from Godot, then build it with xcodebuild using an explicit configuration and destination. Keep unsigned builds free of signing secrets and never imply they can be installed without an authorized signing or sideloading flow.
4. Package the built app into an unsigned IPA only after a successful Xcode build. Inspect the archive structure and required app metadata before publishing artifacts.
5. Upload the Xcode project and IPA using the requested artifact names. Preserve logs on failure and report the failing command and exit status.

## Completion criteria

- The workflow runs on macOS and uses compatible engine templates.
- Import, project validation, export, Xcode build, packaging, and IPA inspection must all pass before success.
- Artifact names are FlashMobileShop-iOS-Xcode-project and FlashMobileShop-unsigned-IPA.
- Report signing limitations and actual artifact paths; never label an unbuilt or signed artifact inaccurately.
