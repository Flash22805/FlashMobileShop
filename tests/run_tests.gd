extends SceneTree
var failures: int = 0
var checks: int = 0
var tap_count: int = 0
var orbit_count: int = 0
var zoom_count: int = 0
func _initialize() -> void:
 call_deferred("_run")
func check(condition: bool, message: String) -> void:
 checks += 1
 if not condition:
  failures += 1
  push_error("TEST FAILED: " + message)
func _run() -> void:
 if "--fixtures-only" in OS.get_cmdline_user_args():
  await _navigation_checks()
  print("FIXTURE RESULT: ", checks, " checks, ", failures, " failures")
  quit(0 if failures == 0 else 1)
  return
 for path in ["res://scenes/main.tscn", "res://assets/models/shop.glb", "res://assets/models/phone.glb", "res://assets/models/customer.glb"]:
  check(ResourceLoader.load(path) != null, "Resource loads: " + path)
 check(not ShopGestures.is_drag(Vector2.ZERO, Vector2(11, 0)), "Tap below threshold")
 check(ShopGestures.is_drag(Vector2.ZERO, Vector2(12, 0)), "Drag at threshold")
 var gestures := ShopGestures.new()
 root.add_child(gestures)
 gestures.tapped.connect(func(_p: Vector2): tap_count += 1)
 gestures.orbited.connect(func(_d: Vector2): orbit_count += 1)
 gestures.zoomed.connect(func(_a: float): zoom_count += 1)
 _touch(gestures, 0, true, Vector2(200, 200))
 _touch(gestures, 0, false, Vector2(202, 200))
 check(tap_count == 1, "Single touch emits tap")
 await process_frame
 _touch(gestures, 0, true, Vector2(200, 200))
 _touch(gestures, 1, true, Vector2(300, 200))
 _touch(gestures, 1, false, Vector2(300, 200))
 _touch(gestures, 0, false, Vector2(200, 200))
 check(tap_count == 1, "Pinch releases never walk")
 await process_frame
 _touch(gestures, 0, true, Vector2(200, 200))
 var drag := InputEventScreenDrag.new()
 drag.index = 0
 drag.position = Vector2(240, 200)
 drag.relative = Vector2(40, 0)
 gestures._unhandled_input(drag)
 _touch(gestures, 0, false, Vector2(240, 200))
 check(tap_count == 1, "Orbit drag never walks")
 var mouse_press := InputEventMouseButton.new()
 mouse_press.button_index = MOUSE_BUTTON_LEFT
 mouse_press.pressed = true
 mouse_press.position = Vector2(200, 200)
 gestures._input(mouse_press)
 var mouse_release := InputEventMouseButton.new()
 mouse_release.button_index = MOUSE_BUTTON_LEFT
 mouse_release.pressed = false
 mouse_release.position = Vector2(200, 200)
 gestures._input(mouse_release)
 gestures._unhandled_input(mouse_release)
 check(tap_count == 1, "Mouse press consumed by UI cannot walk on release")
 await process_frame
 _touch(gestures, 2, true, Vector2(200, 200))
 _touch(gestures, 2, false, Vector2(200, 200), true)
 check(tap_count == 1, "Canceled touch never emits tap")
 _touch(gestures, 3, true, Vector2(200, 200))
 gestures.mouse_down = true
 gestures._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
 check(gestures.fingers.is_empty() and gestures.all_touches.is_empty() and not gestures.mouse_down and not gestures.dragging and not gestures.multi_touch, "Focus loss clears all gesture state")
 _touch(gestures, 4, true, Vector2(200, 200))
 gestures.mouse_down = true
 gestures.origin = Vector2(200, 200)
 gestures.last_position = Vector2(200, 200)
 paused = true
 var paused_press := InputEventMouseButton.new()
 paused_press.button_index = MOUSE_BUTTON_LEFT
 paused_press.pressed = true
 paused_press.position = Vector2(200, 200)
 gestures._input(paused_press)
 var paused_motion := InputEventMouseMotion.new()
 paused_motion.position = Vector2(240, 200)
 paused_motion.relative = Vector2(40, 0)
 gestures._input(paused_motion)
 gestures._unhandled_input(paused_motion)
 var paused_wheel := InputEventMouseButton.new()
 paused_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
 paused_wheel.pressed = true
 gestures._input(paused_wheel)
 gestures._unhandled_input(paused_wheel)
 var paused_drag := InputEventScreenDrag.new()
 paused_drag.index = 4
 paused_drag.position = Vector2(240, 200)
 paused_drag.relative = Vector2(40, 0)
 gestures._input(paused_drag)
 gestures._unhandled_input(paused_drag)
 var paused_release := InputEventMouseButton.new()
 paused_release.button_index = MOUSE_BUTTON_LEFT
 paused_release.pressed = false
 gestures._input(paused_release)
 await process_frame
 paused = false
 _touch(gestures, 4, false, Vector2(200, 200))
 check(tap_count == 1 and orbit_count == 1 and zoom_count == 0, "Real tree pause blocks tap, orbit and wheel/pinch zoom; same touch release after resume does not tap")
 check(gestures.fingers.is_empty() and gestures.all_touches.is_empty() and not gestures.mouse_down, "Paused releases clear gesture state")
 gestures.queue_free()
 for key in ShopLocale.TEXT:
  ShopLocale.language = "ru"
  var ru: String = ShopLocale.text(key)
  ShopLocale.language = "en"
  check(not ru.is_empty() and not ShopLocale.text(key).is_empty(), "Both translations: " + key)
 ShopLocale.language = "ru"
 await _navigation_checks()
 await _repair_domain_checks()
 await _repair_save_checks()
 await _repair_controller_checks()
 var scene := load("res://scenes/main.tscn") as PackedScene
 if scene != null and ResourceLoader.exists("res://assets/models/shop.glb"):
  var main := scene.instantiate()
  main.configure_test_mode("foundation_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
  root.add_child(main)
  for frame in range(180):
   await physics_frame
   if main.ready_for_play:
    break
  check(main.ready_for_play, "Imported shop starts and builds navigation")
  if main.ready_for_play:
   for frame in range(30):
    if main.player.is_on_floor():
     break
    await physics_frame
   check(main.player.visual != null and main.player.animator != null, "Employee GLB loads for player with AnimationPlayer")
   if main.player.animator != null:
    var employee_animations: String = str(main.player.animator.get_animation_list()).to_lower()
    check("idle" in employee_animations and "walk" in employee_animations and "talk" in employee_animations and "interact" in employee_animations, "All four employee animation clips imported")
   check(main.customer.visual != null and main.customer.visual.scene_file_path.ends_with("customer.glb") and main.player.visual.scene_file_path.ends_with("employee.glb"), "Customer and employee use distinct imported models")
   check(main.player.is_on_floor() and main.player.visual.position.y < 0.0, "Employee capsule and model are grounded at shop floor")
   check(main.navigation.graph.get_point_count() > 20, "Shop has walkable floor")
   check(not main.navigation.route(main.customer.position, main.navigation.nearest_reachable(main.environment.counter + Vector3(0,0,0.95),main.customer.position)).is_empty(), "Customer entrance connects to counter")
   check(not main.navigation.route(main.player.position, main.bench_destination).is_empty(), "Player connects to workbench")
   check(main.customer.animator != null, "Imported customer contains AnimationPlayer")
   if main.customer.animator != null:
    var animations: String = str(main.customer.animator.get_animation_list()).to_lower()
    check("walk" in animations and "idle" in animations and "talk" in animations, "Walk, idle, talk clips imported")
   for frame in range(900):
    await physics_frame
    if main.customer.talk:
     break
   check(main.customer.talk, "Customer physically reaches counter and talks")
   check(str(main.session.domain.order.get("phase", "")) == "offered", "Counter arrival creates a real battery repair offer")
   main._accept_offer()
   check(str(main.session.domain.order.get("phase", "")) == "diagnose", "Accepting offer opens ordered battery repair")
   main._bench_action()
   for frame in range(900):
    await physics_frame
    if main.player.route_points.is_empty():
     break
   check(main.player.position.distance_to(main.bench_destination) < 0.7, "Player physically reaches workbench")
   check(main.player.position.distance_to(main.customer.position) > 0.5, "Player and NPC remain separated")
   check(main.session.perform("diagnose", {"tool": "meter", "target": "phone"}), "Meter diagnosis commits before physical cover work")
   main.enter_repair_workspace()
   check(main.workspace.active and main.phone.visible, "Accepted battery order opens the 3D repair workspace")
   var plastic_pick: Node3D = main.workspace.tool_nodes["plastic_pick"]
   var tool_screen: Vector2 = main.camera.unproject_position(plastic_pick.global_position)
   _mouse(main.gestures, true, tool_screen)
   _mouse(main.gestures, false, tool_screen)
   await process_frame
   check(main.workspace.selected_tool == "plastic_pick", "Pointer tap selects the imported plastic pry tool")
   var before_tap_phase: String = str(main.session.domain.order["phase"])
   var cover_node: Node3D = main.phone.find_part("BackCover")
   var cover_screen: Vector2 = main.camera.unproject_position(cover_node.global_position)
   _mouse(main.gestures, true, cover_screen)
   _mouse(main.gestures, false, cover_screen)
   await process_frame
   check(str(main.session.domain.order["phase"]) == before_tap_phase, "A tap on the rear cover cannot complete physical repair")
   var camera_yaw_before_drag: float = main.camera.yaw
   var tray_screen: Vector2 = main.camera.unproject_position(main.workspace.tray_center)
   _touch(main.gestures, 0, true, cover_screen)
   _touch(main.gestures, 1, true, cover_screen + Vector2(90, 50))
   _touch(main.gestures, 1, false, cover_screen + Vector2(90, 50))
   check(main.gestures.interaction_captured, "Second finger cannot steal a part drag or release camera capture")
   var cover_drag := InputEventScreenDrag.new()
   cover_drag.index = 0
   cover_drag.position = tray_screen
   cover_drag.relative = tray_screen - cover_screen
   main.gestures._input(cover_drag)
   main.gestures._unhandled_input(cover_drag)
   _touch(main.gestures, 0, false, tray_screen)
   for frame in range(90):
    if not main.workspace.busy: break
    await process_frame
   check(str(main.session.domain.order["phase"]) == "remove_screws", "Dragging the cover commits only after its animation completes")
   check(is_equal_approx(main.camera.yaw, camera_yaw_before_drag), "Part drag is captured before camera orbit")
   main.exit_repair_workspace()
   var saved: Vector3 = main.camera.position
   main.enter_inspection()
   check(main.inspection and main.phone.visible, "Phone inspection shows imported parts")
   main.exit_inspection()
   check(not main.inspection and main.camera.position.is_equal_approx(saved), "Back restores shop camera")
  var main_actual_slot: String = main.session.save_slot
  main.queue_free()
  await process_frame
  _cleanup_slot(main_actual_slot)
 print("TEST RESULT: ", checks, " checks, ", failures, " failures")
 quit(0 if failures == 0 else 1)
func _repair_domain_checks() -> void:
 var domain := RepairDomain.new()
 check(domain.cash == 150000 and int(domain.inventory[RepairDomain.BATTERY_ID]) == 0, "New profile starts with ₽150,000 and no battery stock")
 check(domain.make_offer("QA Client") and domain.accept_offer(), "Battery offer can be accepted")
 var poor := RepairDomain.new()
 poor.cash = 1000
 check(poor.buy_battery() == "insufficient_funds" and poor.cash == 1000 and int(poor.inventory[RepairDomain.BATTERY_ID]) == 0, "Supplier blocks an unaffordable battery without changing state")
 check(domain.buy_battery().is_empty() and domain.cash == 148500 and int(domain.inventory[RepairDomain.BATTERY_ID]) == 1, "Supplier charges ₽1,500 and adds one Astra battery")
 check(domain.buy_battery() == "stock_owned" and domain.cash == 148500, "Supplier does not duplicate a battery already in the tray")
 check(domain.can_apply("remove_battery", {"tool": "spudger", "part": "battery", "target": "tray"}) == "wrong_order", "Battery removal is rejected before diagnosis and cover work")
 check(domain.apply_action("diagnose", {"tool": "meter", "target": "phone"}), "Correct meter action advances diagnosis")
 check(domain.can_apply("remove_cover", {"tool": "ph000", "part": "back_cover", "target": "tray"}) == "wrong_tool", "Incorrect cover tool is rejected")
 domain.record_rejection("wrong_tool", "remove_cover")
 check(domain.apply_action("remove_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "tray"}), "Plastic pick removes the cover")
 for index in range(4):
  check(domain.apply_action("remove_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "tray"}), "Screw %02d is removed individually" % index)
 check(domain.can_apply("remove_screw", {"tool": "ph000", "index": 0, "rotation": PI * 2.0, "target": "tray"}) == "repeated_action", "An already removed screw is individually guarded")
 check(int(domain.order["removed_screws"]) == 15 and str(domain.order["phase"]) == "remove_screws", "Each removed screw has its own saved bit")
 check(not domain.apply_action("remove_screw", {"tool": "ph000", "index": 4, "rotation": 0.2, "target": "tray"}), "A tap or short turn cannot remove a screw")

func _repair_controller_checks() -> void:
 var slot: String = _qa_slot("flow")
 var controller := RepairController.new()
 root.add_child(controller)
 controller.start(slot, true)
 slot = controller.save_slot
 check(controller.create_offer("QA Client") and controller.accept_offer(), "Controller persists offer and acceptance")
 check(controller.buy_battery(), "Controller purchases replacement battery")
 check(not controller.perform("remove_battery", {"tool": "spudger", "part": "battery", "target": "tray"}), "Controller rejects a skipped repair step")
 check(controller.perform("diagnose", {"tool": "meter", "target": "phone"}), "Controller commits diagnostic action")
 check(not controller.perform("remove_cover", {"tool": "ph000", "part": "back_cover", "target": "tray"}), "Controller rejects wrong physical tool")
 check(controller.perform("remove_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "tray"}), "Controller commits cover removal")
 for index in range(4):
  check(controller.perform("remove_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "tray"}), "Controller saves screw %02d" % index)
 check(controller.save_manual(), "Manual save succeeds in an isolated QA slot")
 var resumed := RepairController.new()
 root.add_child(resumed)
 resumed.start(slot, false)
 check(int(resumed.domain.order.get("removed_screws", 0)) == 15 and str(resumed.domain.order.get("phase", "")) == "remove_screws", "Load restores partial screw progress without replay")
 check(resumed.domain.cash == 148500 and int(resumed.domain.inventory[RepairDomain.BATTERY_ID]) == 1, "Load restores cash and unconsumed spare")
 check(not resumed.perform("remove_screw", {"tool": "ph000", "index": 0, "rotation": PI * 2.0, "target": "tray"}), "Loaded screw cannot be removed twice")
 for index in range(4, 8):
  check(resumed.perform("remove_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "tray"}), "Resumed repair tracks screw %02d" % index)
 check(resumed.perform("disconnect_flex", {"tool": "spudger", "part": "flex_cable", "target": "tray"}), "Flex cable disconnects after all eight screws")
 check(resumed.perform("remove_battery", {"tool": "spudger", "part": "battery", "target": "tray"}), "Original battery is removed")
 var cash_before_wrong_part: int = resumed.domain.cash
 check(not resumed.perform("install_battery", {"tool": "tweezers", "part": "replacement_battery", "family": "astra_one_xl", "target": "phone"}), "Wrong-family spare is rejected")
 check(int(resumed.domain.inventory[RepairDomain.BATTERY_ID]) == 1 and resumed.domain.cash == cash_before_wrong_part, "Wrong-family spare never grants stock or money")
 check(resumed.perform("install_battery", {"tool": "tweezers", "part": "replacement_battery", "family": RepairDomain.FAMILY_ID, "target": "phone"}), "Compatible replacement installs")
 check(int(resumed.domain.inventory[RepairDomain.BATTERY_ID]) == 0, "Successful installation consumes exactly one replacement")
 check(resumed.perform("connect_flex", {"tool": "spudger", "part": "flex_cable", "target": "connector"}), "Flex cable reconnects")
 for index in range(8):
  check(resumed.perform("tighten_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "phone"}), "Screw %02d is tightened individually" % index)
 check(resumed.perform("replace_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "phone"}), "Cover is reinstalled")
 check(resumed.perform("quality_test", {"tool": "meter", "target": "phone"}), "Completed battery job passes the power test")
 check(str(resumed.domain.order["phase"]) == "issue" and bool(resumed.domain.order["qc_passed"]), "Payment remains gated until quality passes")
 check(resumed.domain.cash == 148500, "Repair revenue is not paid before issue")
 check(resumed.issue_order(), "Quality-passed phone can be issued once")
 var ledger_after_issue: int = resumed.domain.ledger.size()
 check(resumed.domain.cash == 152700 and resumed.domain.profit() == 2700 and int(resumed.domain.inventory[RepairDomain.BATTERY_ID]) == 0, "Normal cycle ends at ₽152,700, ₽2,700 profit and zero stock")
 check(not resumed.issue_order() and resumed.domain.cash == 152700 and resumed.domain.ledger.size() == ledger_after_issue, "Repeated issue cannot pay twice")
 check(resumed.save_manual(), "Completed order saves")
 var loaded_complete := RepairController.new()
 root.add_child(loaded_complete)
 loaded_complete.start(slot, false)
 check(str(loaded_complete.domain.order.get("phase", "")) == "complete" and bool(loaded_complete.domain.order.get("paid", false)), "Load preserves paid completion state")
 check(not loaded_complete.issue_order() and loaded_complete.domain.cash == 152700, "Reload cannot duplicate completed payment")
 controller.queue_free()
 resumed.queue_free()
 loaded_complete.queue_free()
 await process_frame
 _cleanup_slot(slot)

 var recovery_slot: String = _qa_slot("backup")
 var data := RepairDomain.new()
 check(RepairSave.save_slot(recovery_slot, data.snapshot()).ok, "Initial isolated save writes")
 # Keep accounting invariant; change a valid setting.
 data.settings["language"] = "en"
 check(RepairSave.save_slot(recovery_slot, data.snapshot()).ok, "Second save keeps the previous valid version as backup")
 var primary_path: String = _slot_path(recovery_slot)
 var corrupt_primary: String = "{ damaged"
 _write_raw(primary_path, corrupt_primary)
 var recovered: Dictionary = RepairSave.load_slot(recovery_slot)
 check(bool(recovered.get("ok", false)) and bool(recovered.get("recovered", false)), "Corrupt primary recovers from valid backup")
 check(int(recovered["data"]["cash"]) == 150000 and str(recovered["data"]["settings"]["language"]) == "ru", "Backup restores the last committed full snapshot")
 check(_has_evidence(recovery_slot), "Corrupt save bytes are preserved as evidence")
 check(_evidence_has_bytes(recovery_slot, corrupt_primary.to_utf8_buffer()), "Corrupt supported primary bytes are preserved exactly")
 check(RepairSave.load_slot(recovery_slot).ok, "Recovered primary is valid on the next load")
 _cleanup_slot(recovery_slot)

 var incomplete_slot: String = _qa_slot("incomplete")
 _write_raw(_slot_path(incomplete_slot), "{\"version\":1,\"inventory\":{}}")
 var incomplete: Dictionary = RepairSave.load_slot(incomplete_slot)
 check(not bool(incomplete.get("ok", false)) and not bool(incomplete.get("not_found", false)), "Incomplete save is rejected instead of treated as new game")
 check(_has_evidence(incomplete_slot), "Incomplete save is kept for diagnosis")
 _cleanup_slot(incomplete_slot)

 var unsupported_slot: String = _qa_slot("unsupported")
 check(RepairSave.save_slot(unsupported_slot, RepairDomain.new().snapshot()).ok, "Unsupported-version fixture has a primary")
 var old_version := RepairDomain.new()
 old_version.settings["language"] = "en"
 check(RepairSave.save_slot(unsupported_slot, old_version.snapshot()).ok, "Unsupported-version fixture has a valid backup")
 var unsupported_primary: String = _slot_path(unsupported_slot)
 var older_backup_path: String = unsupported_primary + ".bak"
 var older_backup_bytes: PackedByteArray = FileAccess.get_file_as_bytes(older_backup_path)
 var future_full: Dictionary = old_version.snapshot()
 future_full["version"] = 99
 var future_full_bytes: PackedByteArray = JSON.stringify(future_full).to_utf8_buffer()
 _write_raw(unsupported_primary, future_full_bytes.get_string_from_utf8())
 var unsupported_full: Dictionary = RepairSave.load_slot(unsupported_slot)
 check(not bool(unsupported_full.get("ok", false)) and unsupported_full.get("error", "") == "unsupported_version", "Full future version refuses the compatible backup")
 check(FileAccess.get_file_as_bytes(unsupported_primary) == future_full_bytes and FileAccess.get_file_as_bytes(older_backup_path) == older_backup_bytes, "Full future primary and older backup stay byte-identical")
 var future_minimal: String = "{\"version\":99}"
 var future_minimal_bytes: PackedByteArray = future_minimal.to_utf8_buffer()
 _write_raw(unsupported_primary, future_minimal)
 var unsupported_minimal: Dictionary = RepairSave.load_slot(unsupported_slot)
 check(not bool(unsupported_minimal.get("ok", false)) and unsupported_minimal.get("error", "") == "unsupported_version", "Minimal future version refuses the compatible backup")
 check(FileAccess.get_file_as_bytes(unsupported_primary) == future_minimal_bytes and FileAccess.get_file_as_bytes(older_backup_path) == older_backup_bytes, "Minimal future primary and older backup stay byte-identical")
 _cleanup_slot(unsupported_slot)

 var failed_save := RepairController.new()
 root.add_child(failed_save)
 failed_save.start(_qa_slot("failed"), true)
 var failed_actual_slot: String = failed_save.save_slot
 failed_save.save_slot = "../profile"
 check(not failed_save.save_manual() and not failed_save.last_save_ok, "Failed save reports failure and never claims it was saved")
 failed_save.queue_free()
 _cleanup_slot(failed_actual_slot)
 var cancel_slot: String = _qa_slot("cancel")
 var cancel_session := RepairController.new()
 root.add_child(cancel_session)
 cancel_session.start(cancel_slot, true)
 cancel_slot = cancel_session.save_slot
 cancel_session.create_offer("First Client")
 cancel_session.accept_offer()
 check(cancel_session.cancel_order(), "Accepted order can be cancelled from recovery menu")
 check(cancel_session.create_offer("Next Client") and str(cancel_session.domain.order.get("customer", "")) == "Next Client", "Next customer can arrive after cancellation")
 check(cancel_session.accept_offer() and str(cancel_session.domain.order.get("phase", "")) == "diagnose", "Cancelled order does not softlock the next battery job")
 cancel_session.queue_free()
 await process_frame
 _cleanup_slot(cancel_slot)

 var rework_slot: String = _qa_slot("rework")
 var damaged := RepairController.new()
 root.add_child(damaged)
 damaged.start(rework_slot, true)
 rework_slot = damaged.save_slot
 damaged.create_offer("Rework Client")
 damaged.accept_offer()
 damaged.buy_battery()
 damaged.perform("diagnose", {"tool": "meter", "target": "phone"})
 damaged.perform("remove_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "tray"})
 for index in range(8): damaged.perform("remove_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "tray"})
 check(not damaged.perform("disconnect_flex", {"tool": "ph000", "part": "flex_cable", "target": "tray"}), "Wrong tool on connector is rejected and records damage")
 check(int(damaged.domain.order["damage"]) == 1, "Connector mistake is retained as repair damage")
 damaged.perform("disconnect_flex", {"tool": "spudger", "part": "flex_cable", "target": "tray"})
 damaged.perform("remove_battery", {"tool": "spudger", "part": "battery", "target": "tray"})
 damaged.perform("install_battery", {"tool": "tweezers", "part": "replacement_battery", "family": RepairDomain.FAMILY_ID, "target": "phone"})
 damaged.perform("connect_flex", {"tool": "spudger", "part": "flex_cable", "target": "connector"})
 for index in range(8): damaged.perform("tighten_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "phone"})
 damaged.perform("replace_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "phone"})
 check(damaged.perform("quality_test", {"tool": "meter", "target": "phone"}) and str(damaged.domain.order["phase"]) == "rework" and bool(damaged.domain.order["flex_connected"]), "Failed quality check physically returns the damaged connector for rework")
 check(not damaged.perform("rework_flex", {"tool": "spudger", "part": "flex_cable", "target": "connector"}), "Closed cover blocks rework")
 damaged.perform("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
 for index in range(8): damaged.perform("remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
 damaged.perform("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
 check(damaged.perform("rework_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"}), "Accessible flex rework clears damage")
 for index in range(8): damaged.perform("tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
 damaged.perform("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
 check(damaged.perform("quality_test", {"tool": "meter", "target": "phone"}) and str(damaged.domain.order["phase"]) == "issue", "Repaired device can pass the second quality test")
 damaged.queue_free()
 await process_frame
 _cleanup_slot(rework_slot)
 await process_frame

func _repair_save_checks() -> void:
 var domain := RepairDomain.new()
 var malformed: Dictionary = domain.snapshot()
 malformed.erase("cash")
 check(RepairDomain.validate_snapshot(malformed) == "incomplete_save", "Validated save schema rejects a missing balance")
 var unsupported: Dictionary = domain.snapshot()
 unsupported["version"] = RepairDomain.SAVE_VERSION + 1
 check(RepairDomain.validate_snapshot(unsupported) == "unsupported_version", "Validated save schema rejects unsupported version")
 check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "Current save schema accepts a complete domain snapshot")

func _qa_slot(suffix: String) -> String:
 return "qa_%s_%d_%d" % [suffix, OS.get_process_id(), Time.get_ticks_usec()]

func _slot_path(slot: String) -> String:
 return RepairSave._path(slot)

func _write_raw(path: String, content: String) -> void:
 DirAccess.make_dir_recursive_absolute(path.get_base_dir())
 var file := FileAccess.open(path, FileAccess.WRITE)
 if file == null:
  check(false, "QA fixture file can be written")
  return
 file.store_string(content)
 file.flush()
 file.close()

func _has_evidence(slot: String) -> bool:
 var directory: String = ProjectSettings.globalize_path(RepairSave.SAVE_DIR)
 for file_name in DirAccess.get_files_at(directory):
  if str(file_name).begins_with(slot + ".json.corrupt."): return true
 return false

func _evidence_has_bytes(slot: String, expected: PackedByteArray) -> bool:
 var directory: String = ProjectSettings.globalize_path(RepairSave.SAVE_DIR)
 if not DirAccess.dir_exists_absolute(directory): return false
 for file_name in DirAccess.get_files_at(directory):
  var name: String = str(file_name)
  if name.begins_with(slot + ".json.corrupt.") and FileAccess.get_file_as_bytes(directory.path_join(name)) == expected: return true
 return false

func _cleanup_slot(slot: String) -> void:
 var directory: String = ProjectSettings.globalize_path(RepairSave.SAVE_DIR)
 if not DirAccess.dir_exists_absolute(directory): return
 for file_name in DirAccess.get_files_at(directory):
  if str(file_name).begins_with(slot + ".json"):
   DirAccess.remove_absolute(directory.path_join(str(file_name)))

func _mouse(gestures: ShopGestures, pressed: bool, point: Vector2) -> void:
 var event := InputEventMouseButton.new()
 event.button_index = MOUSE_BUTTON_LEFT
 event.pressed = pressed
 event.position = point
 gestures._input(event)
 gestures._unhandled_input(event)

func _touch(gestures: ShopGestures, index: int, pressed: bool, point: Vector2, canceled: bool = false) -> void:
 var touch := InputEventScreenTouch.new()
 touch.index = index
 touch.pressed = pressed
 touch.position = point
 touch.canceled = canceled
 gestures._input(touch)
 gestures._unhandled_input(touch)
func _box(parent: Node3D, location: Vector3, size: Vector3) -> StaticBody3D:
 var body := StaticBody3D.new()
 body.position = location
 var shape := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = size
 shape.shape = box
 body.add_child(shape)
 parent.add_child(body)
 return body
func _navigation_checks() -> void:
 var fixture := Node3D.new()
 root.add_child(fixture)
 _box(fixture, Vector3(0, -0.1, 0), Vector3(6, 0.2, 6))
 var wall := _box(fixture, Vector3(0, 1, 0), Vector3(0.2, 2, 3))
 var nav := ShopNavigation.new()
 fixture.add_child(nav)
 await physics_frame
 await physics_frame
 nav.build(AABB(Vector3(-3, -0.2, -3), Vector3(6, 0.2, 6)), 0)
 var start := Vector3(-2, 0, 0)
 var finish := Vector3(2, 0, 0)
 var path := nav.route(start, finish)
 check(path.size() > 2, "AStar detours around modeled obstacle")
 for point in path:
  check(not (absf(point.x) < 0.35 and absf(point.z) < 1.5), "Route stays outside obstacle envelope")
 check(nav.route(start, Vector3(0, 0, 0)).is_empty(), "Obstacle tap rejected")
 check(nav.route(start, Vector3(4, 0, 0)).is_empty(), "Off floor rejected")
 var mover := CharacterBody3D.new()
 mover.collision_layer = 2
 mover.collision_mask = 3
 var capsule := CapsuleShape3D.new()
 capsule.radius = 0.26
 capsule.height = 1.65
 var shape := CollisionShape3D.new()
 shape.shape = capsule
 shape.position.y = 0.84
 mover.add_child(shape)
 fixture.add_child(mover)
 mover.position = start
 await physics_frame
 for frame in range(100):
  mover.velocity = Vector3(3, -1, 0)
  mover.move_and_slide()
  await physics_frame
 check(mover.position.x < -0.30, "CharacterBody movement cannot cross wall")
 var barrier := wall.get_child(0) as CollisionShape3D
 (barrier.shape as BoxShape3D).size = Vector3(0.2, 2, 6)
 await physics_frame
 await physics_frame
 nav.build(AABB(Vector3(-3, -0.2, -3), Vector3(6, 0.2, 6)), 0)
 check(nav.route(start, finish).is_empty(), "Disconnected floor rejected without partial route")
 fixture.queue_free()
 await process_frame
