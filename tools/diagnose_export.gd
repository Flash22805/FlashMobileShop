extends SceneTree

func _initialize() -> void:
    var platform: EditorExportPlatform = null
    for i in EditorExport.get_export_platform_count():
        var candidate := EditorExport.get_export_platform(i)
        if candidate.get_name() == "iOS":
            platform = candidate
            break
    if platform == null:
        printerr("iOS export platform not found")
        quit(2)
        return
    var preset := platform.create_preset()
    preset.set_name("iOS")
    preset.set("application/app_store_team_id", "ABCDE12XYZ")
    preset.set("application/bundle_identifier", "com.flash22805.flashmobileshop")
    preset.set("application/export_project_only", true)
    var message := ""
    var missing := false
    var ok := platform.can_export(preset, message, missing)
    print("IOS_EXPORT_CAN_EXPORT=", ok)
    print("IOS_EXPORT_MISSING_TEMPLATES=", missing)
    print("IOS_EXPORT_DIAGNOSTICS=", message)
    quit(0 if ok else 1)
