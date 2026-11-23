# iOS build without owning a Mac

The GitHub Actions workflow `.github/workflows/ios.yml` runs Godot 4.4.1 on a GitHub-hosted macOS machine. It exports an **unsigned Xcode project**, not a ready-to-install IPA. The job uploads the resulting project as a GitHub Actions artifact.

## Why not directly an IPA?
Godot's iOS exporter generates an Xcode project. An installable IPA additionally requires Xcode compilation and appropriate Apple signing/provisioning. The project export intentionally sets `application/export_project_only=true` and does not claim the result is sideloadable.

## How to use
1. Open Actions > iOS Xcode project export > Run workflow.
2. Wait for the macOS job to complete.
3. Download the Xcode project artifact.
4. For a signed IPA, add a separate Xcode build and signing job with credentials supplied through GitHub Actions secrets; never commit certificates or passwords.

A free Apple ID can have signing and sideloading limitations. On private repositories, macOS GitHub Actions minutes can be billed/limited.

## Current state
Godot Linux headless validation is configured separately. The macOS export is an additional build check, not proof that the game is production-ready or fully playable on iPhone.
