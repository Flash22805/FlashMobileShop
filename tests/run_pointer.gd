extends SceneTree
var game: Node
var checks: int = 0
var failures: int = 0
var touch_mode: bool = false
var original_shop: Dictionary = {}
var post_shop_taps: int = 0
var captured_walks: int = 0
var touch_previous: Vector2
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL POINTER: ", label)
func point(node: Node3D) -> Vector2: return game.camera.unproject_position(node.global_position)
func emit_mouse(pos: Vector2, pressed: bool) -> void:
 if touch_mode:
  touch_previous = pos
  await touch(7, pos, pressed)
  return
 var e := InputEventMouseButton.new()
 e.button_index = MOUSE_BUTTON_LEFT
 e.position = pos
 e.pressed = pressed
 Input.parse_input_event(e)
 await process_frame
func move(pos: Vector2) -> void:
 if touch_mode:
  await touch_move(7, pos)
  return
 var e := InputEventMouseMotion.new()
 e.position = pos
 e.button_mask = MOUSE_BUTTON_MASK_LEFT
 Input.parse_input_event(e)
 await process_frame
func settle() -> void:
 for i in range(100):
  await process_frame
  if not game.workspace.busy: break
func tap(node: Node3D) -> void:
 await emit_mouse(point(node), true)
 await emit_mouse(point(node), false)
func select(tool: String) -> void:
 await tap(game.workspace.tool_nodes[tool])
 check(game.workspace.selected_tool == tool, "select " + tool)
func drag(node: Node3D, dest: Vector3) -> void:
 var start: Vector2 = point(node)
 var end: Vector2 = game.camera.unproject_position(dest)
 await emit_mouse(start, true)
 await move(start.lerp(end, 0.5))
 await move(end)
 await emit_mouse(end, false)
 if touch_mode: check(game.gestures.all_touches.is_empty(), "completed touch drag releases finger7")
 await settle()
func phase(expected: String) -> void:
 check(game.session.domain.order.get("phase") == expected, "phase " + expected + " actual " + str(game.session.domain.order.get("phase")))
func screw(index: int, tightening: bool = false) -> void:
 var node: Node3D = game.phone.find_part("Screw_%02d" % index)
 var center: Vector2 = point(node)
 var candidate: Dictionary = game.workspace._candidate_at(center)
 check(candidate.get("kind") == "screw" and candidate.get("index") == index, "independent screw hit " + str(index))
 await emit_mouse(center + Vector2(10, 0), true)
 for step in range(1, 49):
  await move(center + Vector2.from_angle(step * TAU / 24.0) * 10.0)
 var end: Vector2 = center + Vector2(10, 0)
 if tightening: end = game.camera.unproject_position(game.workspace.original_part_transforms[str(node.name)].origin)
 await emit_mouse(end, false)
 if touch_mode: check(game.gestures.all_touches.is_empty(), "completed touch drag releases finger7")
 await settle()
 var mask: int = int(game.session.domain.order.get("tightened_screws" if tightening else "removed_screws", 0))
 check((mask & (1 << index)) != 0, "screw committed " + str(index))
func touch(index: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
 var e := InputEventScreenTouch.new()
 e.index = index
 e.position = pos
 e.pressed = pressed
 e.canceled = canceled
 Input.parse_input_event(e)
 await process_frame
func touch_move(index: int, pos: Vector2) -> void:
 var e := InputEventScreenDrag.new()
 e.index = index
 e.position = pos
 e.relative = pos - touch_previous
 touch_previous = pos
 Input.parse_input_event(e)
 await process_frame
func interruptions() -> void:
 var cover: Node3D = game.phone.find_part("BackCover")
 var home: Transform3D = cover.global_transform
 var start: Vector2 = point(cover)
 var dest: Vector2 = game.camera.unproject_position(game.workspace._tray_point(0))
 await touch(2, start, true)
 await touch_move(2, start.lerp(dest, 0.4))
 check(not cover.global_transform.is_equal_approx(home), "part follows live pointer")
 await touch(3, dest, true)
 await touch_move(3, dest)
 await touch(3, dest, false)
 check(game.workspace.pointer_index == 2, "second finger cannot steal")
 await touch(2, dest, false, true)
 check(cover.global_transform.is_equal_approx(home), "canceled touch restores transform")
 await emit_mouse(start, true)
 await move(start.lerp(dest, 0.4))
 game.hud._toggle_pause()
 await process_frame
 check(cover.global_transform.is_equal_approx(home) and game.workspace.pointer_candidate.is_empty(), "actual pause rolls back")
 game.hud._toggle_pause()
 await process_frame
 await emit_mouse(start, true)
 await move(start.lerp(dest, 0.4))
 game.gestures._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
 check(cover.global_transform.is_equal_approx(home), "focus interruption rolls back")
 await emit_mouse(start, true)
 await move(start.lerp(dest, 0.4))
 game.hud.load_requested.emit()
 check(cover.global_transform.is_equal_approx(home), "load mid-drag rolls back")
 await emit_mouse(start, true)
 await move(dest)
 await emit_mouse(dest, false)
 game.hud.load_requested.emit()
 await create_timer(0.45).timeout
 check(cover.global_transform.is_equal_approx(home) and not game.workspace.busy, "load kills pending tween")
 phase("remove_cover")
 await emit_mouse(start, true)
 await move(Vector2(650, 1230))
 await emit_mouse(Vector2(650, 1230), false)
 check(game.workspace.pointer_candidate.is_empty() and cover.global_transform.is_equal_approx(home), "UI release cannot leave drag stuck")
 phase("remove_cover")
func support_checks() -> void:
 for pair in [[game.workspace.replacement_battery, "ASTRA ONE"], [game.workspace.wrong_battery, "ASTRA XL"]]:
  var found: bool = false
  for tag in pair[0].find_children("*", "Label3D", true, false):
   if tag.text == pair[1] and tag.billboard == BaseMaterial3D.BILLBOARD_ENABLED and tag.font_size >= 24: found = true
  check(found, "readable billboard family " + str(pair[1]))
 var mat: AABB = ShopEnvironment.mesh_bounds(game.workspace._mat_mesh())
 var nodes: Array[Node3D] = []
 for tool in game.workspace.tool_nodes.values(): nodes.append(tool)
 for part in ["BackCover", "Battery", "FlexCable"]: nodes.append(game.phone.find_part(part))
 nodes.append(game.workspace.replacement_battery)
 nodes.append(game.workspace.wrong_battery)
 for i in range(8): nodes.append(game.phone.find_part("Screw_%02d" % i))
 var overlay_top: float = game.hud.balance_label.get_parent().get_parent().get_global_rect().end.y
 var overlay_bottom: float = game.hud.status.get_parent().get_parent().get_global_rect().position.y
 for node in nodes:
  if not node.is_visible_in_tree(): continue
  var bounds: AABB = game.workspace._world_bounds(node)
  check(absf(bounds.position.y - (mat.end.y + 0.001)) < 0.0001, "mesh grounded " + str(node.name))
  check(bounds.position.x >= mat.position.x and bounds.end.x <= mat.end.x and bounds.position.z >= mat.position.z and bounds.end.z <= mat.end.z, "full mesh supported " + str(node.name))
  var projected: Rect2 = game.workspace._projected_bounds(node)
  check(projected.position.y > overlay_top and projected.end.y < overlay_bottom and projected.position.x > 0 and projected.end.x < 720, "full mesh outside HUD " + str(node.name))
func restore_checks() -> void:
 for mesh in game.environment.meshes:
  var expected: Dictionary = original_shop[mesh.get_path()]
  check(mesh.global_transform.is_equal_approx(expected.transform) and mesh.visible == expected.visible, "exact shop restore " + str(mesh.name))
func camera_checks() -> void:
 var size_before: float = game.camera.size
 var width_before: float = game.workspace._projected_bounds(game.phone.find_part("BackCover")).size.x
 var wheel := InputEventMouseButton.new()
 wheel.button_index = MOUSE_BUTTON_WHEEL_UP
 wheel.position = Vector2(40, 280)
 wheel.pressed = true
 Input.parse_input_event(wheel)
 await process_frame
 check(game.camera.size < size_before and game.workspace._projected_bounds(game.phone.find_part("BackCover")).size.x > width_before, "wheel visibly changes orthographic size")
 game.camera.size = 2.25
 size_before = game.camera.size
 await touch(4, Vector2(40,280), true)
 await touch(5, Vector2(200,280), true)
 touch_previous = Vector2(200,280)
 await touch_move(5, Vector2(240,280))
 await touch(5, Vector2(240,280), false)
 await touch(4, Vector2(40,280), false)
 check(game.camera.size < size_before, "background pinch changes orthographic size")
 game.camera.zoom(-100)
 check(is_equal_approx(game.camera.size, 1.9), "orthographic lower bound")
 game.camera.zoom(100)
 check(is_equal_approx(game.camera.size, 2.5), "orthographic upper bound")
 game.camera.size = 2.25
 game._inspect_from_repair()
 check(game.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "repair inspector restores perspective")
 restore_checks()
 game.exit_inspection()
 check(game.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "shop perspective restored")
 game.enter_repair_workspace()
 await process_frame
func run() -> void:
 root.size = Vector2i(720,1280)
 game = load("res://scenes/main.tscn").instantiate()
 game.configure_test_mode("pointer_" + str(Time.get_ticks_usec()))
 root.add_child(game)
 for i in range(150):
  await process_frame
  if game.ready_for_play: break
 game.session.update_setting("language", "en")
 game.session.update_setting("reduced_motion", true)
 game.camera.reduced_motion = false
 game.player.reduced_motion = false
 game.customer.reduced_motion = false
 game.hud.load_requested.emit()
 check(game.camera.reduced_motion and game.player.reduced_motion and game.customer.reduced_motion and game.hud.motion_button.button_pressed and ShopLocale.language == "en", "manual load reapplies saved motion and language")
 check(game.hud.last_save_ok == game.session.last_save_ok, "persistent HUD save result")
 game.gestures.tapped.connect(func(_p: Vector2):
  if game.workspace.active: captured_walks += 1
  else: post_shop_taps += 1)
 game.session.create_offer("Pointer Client")
 game.hud.offer_accepted.emit()
 game.hud.battery_purchase_requested.emit()
 for mesh in game.environment.meshes: original_shop[mesh.get_path()] = {"transform":mesh.global_transform, "visible":mesh.visible}
 game.enter_repair_workspace()
 await process_frame
 await camera_checks()
 phase("diagnose")
 await tap(game.phone.find_part("BackCover"))
 phase("diagnose")
 await drag(game.workspace.tool_nodes["meter"], game.phone.center)
 phase("remove_cover")
 await select("plastic_pick")
 await tap(game.phone.find_part("BackCover"))
 phase("remove_cover")
 await interruptions()
 await drag(game.phone.find_part("BackCover"), game.workspace._tray_point(0))
 phase("remove_screws")
 await select("ph000")
 for i in range(8): await screw(i)
 phase("disconnect_flex")
 await select("spudger")
 await drag(game.phone.find_part("FlexCable"), game.workspace._tray_point(2))
 phase("remove_battery")
 await drag(game.phone.find_part("Battery"), game.workspace._tray_point(3))
 phase("install_battery")
 support_checks()
 var stable_home: Transform3D = game.workspace.original_part_transforms["Battery"]
 var snapshot: Dictionary = game.session.domain.snapshot()
 game.exit_repair_workspace()
 restore_checks()
 game.enter_repair_workspace()
 check(game.workspace.original_part_transforms["Battery"].is_equal_approx(stable_home) and game.session.domain.snapshot() == snapshot, "reentry preserves canonical homes and state")
 await select("tweezers")
 await drag(game.workspace.wrong_battery, game.workspace.original_part_transforms["Battery"].origin)
 phase("install_battery")
 await drag(game.workspace.replacement_battery, game.workspace.original_part_transforms["Battery"].origin)
 phase("connect_flex")
 await select("spudger")
 await drag(game.phone.find_part("FlexCable"), game.workspace._connector_position())
 phase("tighten_screws")
 await select("ph000")
 for i in range(8): await screw(i, true)
 phase("replace_cover")
 await select("plastic_pick")
 await drag(game.phone.find_part("BackCover"), game.workspace.original_part_transforms["BackCover"].origin)
 phase("quality")
 await drag(game.workspace.tool_nodes["meter"], game.phone.center)
 phase("issue")
 game.hud.issue_requested.emit()
 phase("complete")
 game.hud.issue_requested.emit()
 check(game.session.domain.cash == 152700 and game.session.domain.inventory[RepairDomain.BATTERY_ID] == 0, "payment 152700 stock0 duplicate safe")
 touch_mode = true
 game.session.create_offer("Rework Client")
 game.hud.offer_accepted.emit()
 game.hud.battery_purchase_requested.emit()
 game.enter_repair_workspace()
 await process_frame
 phase("diagnose")
 await tap(game.phone.find_part("BackCover"))
 phase("diagnose")
 await drag(game.workspace.tool_nodes["meter"], game.phone.center)
 phase("remove_cover")
 await select("plastic_pick")
 await tap(game.phone.find_part("BackCover"))
 phase("remove_cover")
 await drag(game.phone.find_part("BackCover"), game.workspace._tray_point(0))
 phase("remove_screws")
 await select("ph000")
 for i in range(8): await screw(i)
 phase("disconnect_flex")
 await drag(game.phone.find_part("FlexCable"), game.workspace._tray_point(2))
 check(game.session.domain.order["damage"] == 1, "wrong connector tool records damage")
 phase("disconnect_flex")
 await select("spudger")
 await drag(game.phone.find_part("FlexCable"), game.workspace._tray_point(2))
 phase("remove_battery")
 await drag(game.phone.find_part("Battery"), game.workspace._tray_point(3))
 phase("install_battery")
 var rework_home: Transform3D = game.workspace.original_part_transforms["Battery"]
 var rework_snapshot: Dictionary = game.session.domain.snapshot()
 game.exit_repair_workspace()
 restore_checks()
 game.enter_repair_workspace()
 check(game.workspace.original_part_transforms["Battery"].is_equal_approx(rework_home) and game.session.domain.snapshot() == rework_snapshot, "reentry preserves canonical homes and state")
 await select("tweezers")
 await drag(game.workspace.wrong_battery, game.workspace.original_part_transforms["Battery"].origin)
 phase("install_battery")
 await drag(game.workspace.replacement_battery, game.workspace.original_part_transforms["Battery"].origin)
 phase("connect_flex")
 await select("spudger")
 await drag(game.phone.find_part("FlexCable"), game.workspace._connector_position())
 phase("tighten_screws")
 await select("ph000")
 for i in range(8): await screw(i, true)
 phase("replace_cover")
 await select("plastic_pick")
 await drag(game.phone.find_part("BackCover"), game.workspace.original_part_transforms["BackCover"].origin)
 phase("quality")
 await drag(game.workspace.tool_nodes["meter"], game.phone.center)
 phase("rework")
 check(game.workspace._candidate_at(point(game.phone.find_part("FlexCable"))).get("part") != "flex_cable", "no through-cover rework picking")
 await select("plastic_pick")
 await drag(game.phone.find_part("BackCover"), game.workspace._tray_point(0))
 phase("remove_screws")
 await select("ph000")
 for i in range(8): await screw(i)
 phase("disconnect_flex")
 await select("spudger")
 await drag(game.phone.find_part("FlexCable"), game.workspace._tray_point(2))
 phase("connect_flex")
 await drag(game.phone.find_part("FlexCable"), game.workspace._connector_position())
 phase("tighten_screws")
 await select("ph000")
 for i in range(8): await screw(i, true)
 phase("replace_cover")
 await select("plastic_pick")
 await drag(game.phone.find_part("BackCover"), game.workspace.original_part_transforms["BackCover"].origin)
 phase("quality")
 await drag(game.workspace.tool_nodes["meter"], game.phone.center)
 phase("issue")
 game.hud.issue_requested.emit()
 phase("complete")
 game.hud.issue_requested.emit()
 check(game.session.domain.cash == 155400 and game.session.domain.inventory[RepairDomain.BATTERY_ID] == 0, "rework payment stock0 duplicate safe")
 check(game.gestures.all_touches.is_empty() and not game.gestures.interaction_captured and captured_walks == 0, "completed touch7 has no capture or accidental shop taps")
 await process_frame
 await process_frame
 var taps_before: int = post_shop_taps
 # Choose a real world region after layout instead of assuming a fixed pixel
 # remains outside every localized, content-sized HUD panel.
 var tap_position: Vector2 = Vector2.INF
 for y in range(300, 901, 80):
  for x in range(40, 681, 80):
   var point: Vector2 = Vector2(x, y)
   var blocked: bool = false
   for control in game.hud.root.find_children("*", "Control", true, false):
    if control.is_visible_in_tree() and control.mouse_filter != Control.MOUSE_FILTER_IGNORE and control.get_global_rect().has_point(point):
     blocked = true
     break
   if not blocked:
    tap_position = point
    break
  if tap_position.is_finite(): break
 check(tap_position.is_finite(), "fresh shop tap has a HUD-free world position")
 await touch(8, tap_position, true)
 await touch(8, tap_position, false)
 # Ordinary shop release intentionally clears touch bookkeeping deferred.
 await process_frame
 await process_frame
 check(post_shop_taps == taps_before + 1 and game.gestures.all_touches.is_empty() and not game.gestures.multi_touch, "fresh finger8 taps shop after repair exit")
 var slot: String = game.session.save_slot
 game.exit_repair_workspace()
 game.queue_free()
 await process_frame
 await process_frame
 for file in DirAccess.get_files_at(RepairSave.SAVE_DIR):
  if file.begins_with(slot + ".json"):
   DirAccess.remove_absolute(RepairSave.SAVE_DIR.path_join(file))
 print("POINTER CHECKS: %d passed, %d failed" % [checks-failures, failures])
 quit(1 if failures else 0)
