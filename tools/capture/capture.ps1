param(
    [string]$OutputDirectory = "res://tools/capture/output",
    [string]$GodotPath = (Join-Path $PSScriptRoot "../../.tools/godot-4.5.2/Godot_v4.5.2-stable_win64_console.exe")
)
$ErrorActionPreference = "Stop"
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
& $GodotPath --path $projectRoot --resolution 720x1280 -- --capture "--capture-dir=$OutputDirectory"
exit $LASTEXITCODE
