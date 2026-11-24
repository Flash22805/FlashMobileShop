extends SceneTree

var game: Node
var checks: int = 0
var failures: int = 0
var capture: bool = false
var previous: Vector2
var observed_hints: Array[String] = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL REPAIR UX: ", label)

func observe_hint(message_key: String) -> void:
 observed_hints.append(message_key)

func economy_snapshot() -> Dictionary:
 return {
  "cash": game.session.domain.cash,
  "inventory": game.session.domain.inventory.duplicate(true),
  "ledger": game.session.domain.ledger.duplicate(true)
 }

func check_economy_unchanged(before: Dictionary, label: String) -> void:
 check(economy_snapshot() == before, label)

func frames(count: int = 4) -> void:
 for i in range(count): await process_frame

func touch(point: Vector2, pressed: bool, index: int = 0, canceled: bool = false) -> void:
 var event := InputEventScreenTouch.new()
 event.index = index
 event.position = root.get_screen_transform() * point
 event.pressed = pressed
 event.canceled = canceled
 Input.parse_input_event(event)
 previous = point
 await process_frame

func move(point: Vector2, index: int = 0) -> void:
 var event := InputEventScreenDrag.new()
 event.index = index
 event.position = root.get_screen_transform() * point
 event.relative = root.get_screen_transform().basis_xform(point - previous)
 Input.parse_input_event(event)
 previous = point
 await process_frame

func point(node: Node3D) -> Vector2: return game.camera.unproject_position(node.global_position)

func settled() -> void:
 await create_timer(0.4).timeout
 await frames()
 check(not game.workspace.busy and game.session.pending_action.is_empty(), "no pending action after animation")

func snapshot(name: String) -> void:
 if not capture: return
 await frames()
 await RenderingServer.frame_post_draw
 var directory: String = "user://captures/repair-ux"
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
 check(root.get_texture().get_image().save_png(directory.path_join(name + ".png")) == OK, "runtime capture " + name)
 print("REPAIR UX CAPTURE ", ProjectSettings.globalize_path(directory.path_join(name + ".png")))

func select_tool(tool: String) -> void:
 var at: Vector2 = point(game.workspace.tool_nodes[tool])
 await touch(at, true)
 await touch(at, false)
 check(game.workspace.selected_tool == tool, "native touch selects " + tool)

func perform(action: String, payload: Dictionary) -> void:
 check(game.session.perform(action, payload), "prepare fixture " + action)
 await frames()

func check_phase(phase: String) -> void:
 check(game.session.domain.order.get("phase") == phase, "phase " + phase)
 check(game.hud.status.text.contains(ShopLocale.text("guide_title_" + phase)), "stable step title " + phase)
 check(game.hud.hint.text.contains(ShopLocale.text("phase_" + phase)), "gesture instruction " + phase)
 var tool: String = RepairGuidance.tool_for(phase)
 if not tool.is_empty(): check(game.hud.hint.text.contains(ShopLocale.text("guide_tool_" + tool)), "named required tool " + phase)

func ring_gesture(index: int, tightening: bool) -> void:
 var workspace: RepairWorkspace = game.workspace
 check(workspace.focused_screw == index, "automatic next real screw focus " + str(index))
 var node: Node3D = game.phone.find_part("Screw_%02d" % index)
 check(node is MeshInstance3D, "authored screw mesh " + str(index))
 var home: Transform3D = node.global_transform
 var center: Vector2 = workspace.guidance.wheel_center()
 var start: Vector2 = center + Vector2(100,0)
 await touch(start, true)
 check(workspace.pointer_candidate.get("assisted", false), "wheel owns native finger")
 check(workspace.pointer_index == 0 and game.gestures.captured_touch_index == 0, "native pointer zero owner")
 for step in range(1,33):
  await move(center + Vector2.from_angle(TAU * step / 32.0 * (-1 if index % 2 else 1)) * 100)
  if step == 12:
   check(absf(workspace.screw_rotation) > 1.8, "continuous angular progress")
   check(not node.global_basis.is_equal_approx(home.basis), "real mesh rotates before release")
   if index == 0 and not tightening: await snapshot("screw-wheel-progress")
 var mask_key: String = "tightened_screws" if tightening else "removed_screws"
 check((int(game.session.domain.order[mask_key]) & (1 << index)) == 0, "gesture alone does not commit until release")
 check(RepairGuidance.screw_percent(workspace.screw_rotation) == 100, "ready gesture displays 100")
 if index == 0 and not tightening: await snapshot("screw-wheel-ready")
 await touch(start, false)
 await settled()
 check(int(game.session.domain.order[mask_key]) == (1 << (index + 1)) - 1, "independent mask commits once " + str(index))
 var expected: Vector3 = workspace.original_part_transforms[str(node.name)].origin if tightening else workspace._screw_tray_point(index)
 check(point(node).distance_to(game.camera.unproject_position(expected)) < 4, "actual screw animates to destination " + str(index))
 if index < 7:
  var counter_key: String = "guide_screws_tightened" if tightening else "guide_screws_removed"
  check(game.hud.hint.text.contains(ShopLocale.text(counter_key) % (index + 1)), "HUD live screw count " + str(index + 1))
 check(game.gestures.all_touches.is_empty(), "no retained finger")

func direct_tightening_regression() -> void:
 var workspace: RepairWorkspace = game.workspace
 var domain: RepairDomain = game.session.domain
 var fixture: Dictionary = domain.snapshot()
 var economy_before: Dictionary = economy_snapshot()
 var node: Node3D = game.phone.find_part("Screw_00")
 var home: Vector3 = workspace.original_part_transforms[str(node.name)].origin
 var center: Vector2 = point(node)
 var start: Vector2 = center + Vector2(12, 0)
 check(domain.order.get("phase") == "tighten_screws" and workspace.screw_pending(0), "direct fixture is a valid pending-tightening state")
 check(node.visible and node.global_position.distance_to(home) > 0.1, "direct fixture uses the real screw parked in the tray")

 # A partial direct gesture, unlike a completed turn, must remain a no-op.
 observed_hints.clear()
 workspace.hint_changed.connect(observe_hint)
 await touch(start, true)
 check(workspace.pointer_candidate.get("kind") == "screw" and not workspace.pointer_candidate.get("assisted", false), "partial gesture starts on direct screw head")
 for step in range(1, 7): await move(center + Vector2.from_angle(TAU * step / 32.0) * 12)
 await touch(center + Vector2.from_angle(TAU * 6.0 / 32.0) * 12, false)
 workspace.hint_changed.disconnect(observe_hint)
 check(not workspace.busy and game.session.pending_action.is_empty(), "incomplete direct circle never prepares an action")
 check(int(domain.order.tightened_screws) == int(fixture.order.tightened_screws) and domain.order.phase == "tighten_screws", "incomplete direct circle does not advance phase or screw counter")
 check(observed_hints.has("turn_screw"), "incomplete direct circle retains turn guidance")
 check_economy_unchanged(economy_before, "incomplete direct circle leaves economy unchanged")

 # Cancellation during a live direct rotation restores the actual mesh.
 var screw_transform: Transform3D = node.global_transform
 await touch(start, true)
 for step in range(1, 7): await move(center + Vector2.from_angle(TAU * step / 32.0) * 12)
 await touch(center + Vector2.from_angle(TAU * 6.0 / 32.0) * 12, false, 0, true)
 check(node.global_transform.is_equal_approx(screw_transform), "canceled direct circle restores real screw transform")
 check(not workspace.busy and game.session.pending_action.is_empty(), "canceled direct circle never prepares an action")
 check(int(domain.order.tightened_screws) == int(fixture.order.tightened_screws) and domain.order.phase == "tighten_screws", "canceled direct circle does not advance phase or screw counter")
 check_economy_unchanged(economy_before, "canceled direct circle leaves economy unchanged")

 # Complete the same gesture with a wrong tool; domain validation must reject it.
 await select_tool("meter")
 var home_screen: Vector2 = game.camera.unproject_position(home)
 await touch(start, true)
 check(workspace.pointer_candidate.get("kind") == "screw" and not workspace.pointer_candidate.get("assisted", false), "wrong-tool probe still starts as a direct screw gesture")
 for step in range(1, 33): await move(center + Vector2.from_angle(TAU * step / 32.0) * 12)
 await touch(home_screen, false)
 check(not workspace.busy and game.session.pending_action.is_empty(), "wrong-tool direct turn is rejected without animation")
 check(int(domain.order.tightened_screws) == int(fixture.order.tightened_screws) and domain.order.phase == "tighten_screws", "wrong-tool direct turn does not advance phase or screw counter")
 check(int(domain.order.mistakes) == int(fixture.order.mistakes) + 1, "wrong-tool direct turn reaches domain tool validation")
 check_economy_unchanged(economy_before, "wrong-tool direct turn leaves economy unchanged")

 # Restore the valid fixture after the intentional rejection, then test a real
 # native touch circle lifted at the tray. The action must animate home and
 # commit exactly once through the existing controller.
 check(domain.restore(fixture), "restore valid tightening snapshot after invalid probes")
 game.session.save_manual()
 workspace.rebuild_from_state()
 game.hud.refresh()
 await frames()
 await select_tool("ph000")
 check(domain.snapshot() == fixture, "direct regression begins from the exact valid fixture")
 center = point(node)
 start = center + Vector2(12, 0)
 home_screen = game.camera.unproject_position(home)
 check(not workspace._near_part(start, home, 30.0), "direct release point remains far from screw home")
 observed_hints.clear()
 workspace.hint_changed.connect(observe_hint)
 await touch(start, true)
 check(workspace.pointer_candidate.get("kind") == "screw" and int(workspace.pointer_candidate.get("index", -1)) == 0 and not workspace.pointer_candidate.get("assisted", false), "native touch captures expected real tray screw directly")
 for step in range(1, 33): await move(center + Vector2.from_angle(TAU * step / 32.0) * 12)
 check(absf(workspace.screw_rotation) >= RepairWorkspace.SCREW_TURN, "direct circle reaches real turn threshold")
 check((int(domain.order.tightened_screws) & 1) == 0, "direct gesture waits for release before domain commit")
 await touch(start, false)
 check(start.distance_to(home_screen) > 30.0, "native touch releases at the tray, beyond the old home radius")
 check(workspace.busy and game.session.pending_action.get("action", "") == "tighten_screw", "valid direct turn enters existing controller animation")
 check(int(domain.order.tightened_screws) == 0, "direct turn remains uncommitted while screw animates home")
 await settled()
 workspace.hint_changed.disconnect(observe_hint)
 check(int(domain.order.tightened_screws) == 1 and domain.order.phase == "tighten_screws", "direct tray release tightens only expected index and keeps phase")
 check(node.global_position.is_equal_approx(home), "directly tightened real screw animates back to its actual home")
 check(observed_hints.count("repair_step_updated") == 1, "direct tightening updates the step counter exactly once")
 check(not observed_hints.has("drop_on_phone"), "direct tray release never emits generic phone-drop feedback")
 check(game.hud.hint.text.contains(ShopLocale.text("guide_screws_tightened") % 1), "direct tightening shows counter value one")
 check_economy_unchanged(economy_before, "direct tightening leaves cash, stock, and ledger unchanged")

 check(domain.restore(fixture), "restore tightening fixture before assisted regression")
 game.session.save_manual()
 workspace.rebuild_from_state()
 game.hud.refresh()
 await frames()
 check(domain.snapshot() == fixture, "eight assisted assertions retain their original valid fixture")

func readable_layout_checks() -> void:
 var hud: ShopHUD = game.hud
 var saved: Dictionary = hud.current_state.duplicate(true)
 var saved_language: String = ShopLocale.language
 var saved_tool: String = hud.selected_tool
 # Preserve the existing stocked layout matrix while the live repair starts stock-free.
 var source_visible: bool = game.workspace.replacement_battery.visible
 hud.current_state["inventory"][RepairDomain.BATTERY_ID] = 1
 game.workspace.replacement_battery.visible = true
 for dimensions in [Vector2i(720,1280), Vector2i(320,740), Vector2i(390,844)]:
  root.size = dimensions
  await frames(8)
  for language in ["ru", "en"]:
   ShopLocale.language = language
   for phase in RepairGuidance.PHASES + ["rework"]:
    hud.current_state["order"]["phase"] = phase
    # Wrong selected tool used to add a whole redundant line.
    hud.selected_tool = "meter" if RepairGuidance.tool_for(phase) != "meter" else "ph000"
    hud.refresh()
    await frames(3)
    var label: String = str(dimensions) + language + phase
    check(hud.hint.get_theme_font_size("font_size") >= 26 and hud.status.get_theme_font_size("font_size") >= 26, label + " readable text")
    var band: Rect2 = game.workspace.guidance.band().grow(12)
    var nodes: Array = game.workspace.tool_nodes.values() + [game.phone, game.workspace.replacement_battery, game.workspace.wrong_battery]
    for node in nodes:
     if node.is_visible_in_tree(): check(band.encloses(game.workspace._projected_bounds(node)), label + " world clear of HUD " + str(node.name))
    for button in hud.root.find_children("*", "Button", true, false):
     if button.is_visible_in_tree(): check(hud.safe_content_rect.grow(0.1).encloses(button.get_global_rect()), label + " safe button " + button.text)
 game.workspace.replacement_battery.visible = source_visible
 hud.current_state = saved
 hud.selected_tool = saved_tool
 ShopLocale.language = saved_language
 hud.refresh()
 root.size = Vector2i(390,844)
 await frames(8)

func run() -> void:
 capture = "--capture-repair-ux" in OS.get_cmdline_user_args()
 root.content_scale_size = Vector2i(720,1280)
 root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
 root.size = Vector2i(390,844)
 game = load("res://scenes/main.tscn").instantiate()
 game.configure_test_mode("repair_ux_" + str(Time.get_ticks_usec()))
 root.add_child(game)
 for i in range(150):
  await process_frame
  if game.ready_for_play: break
 check(game.ready_for_play, "game loaded")
 game.session.update_setting("reduced_motion", true)
 game.session.create_offer("UX")
 game.session.accept_offer()
 game.enter_repair_workspace()
 await frames()
 var workspace: RepairWorkspace = game.workspace
 check(workspace.guidance.mouse_filter == Control.MOUSE_FILTER_IGNORE, "guidance passive")
 check_phase("diagnose")
 await readable_layout_checks()
 check(RepairGuidance.screw_percent(RepairGuidance.WHEEL_TURN - 0.001) == 99, "no premature 100 before threshold")
 check(RepairGuidance.screw_percent(RepairGuidance.WHEEL_TURN) == 100, "100 at actual threshold")
 var meter: Node3D = workspace.tool_nodes["meter"]
 var home: Transform3D = meter.global_transform
 var start: Vector2 = point(meter)
 var edge: Vector2 = workspace.phone_drop_rect().position + workspace.phone_drop_rect().size * Vector2(0.08,0.7)
 check(workspace._near_phone(edge), "actual phone edge is valid")
 check(edge.distance_to(game.camera.unproject_position(game.phone.center)) > 75, "edge lies beyond old center radius")
 await touch(start, true)
 check(workspace.pointer_index == 0, "meter held immediately through passive overlay")
 await move(edge)
 check(not meter.global_transform.is_equal_approx(home), "detailed meter group follows before release")
 check(point(meter).distance_to(edge) < 12, "meter follows finger location")
 check(workspace.guided_drop_valid(edge), "meter valid domain preview")
 var hover_snapshot: Dictionary = game.session.domain.snapshot()
 for repeat in range(5): workspace.guided_drop_valid(edge)
 check(game.session.domain.snapshot() == hover_snapshot, "hover has no domain mutation")
 check(workspace._world_bounds(meter).position.y > workspace.phone_home_bounds.end.y, "held meter body above phone")
 await snapshot("meter-held-valid-phone")
 if capture:
  ShopLocale.language = "en"
  game.hud.refresh()
  await snapshot("meter-held-valid-phone-en")
  ShopLocale.language = "ru"
  game.hud.refresh()
 await touch(edge, false, 0, true)
 check(meter.global_transform.is_equal_approx(home), "cancel restores meter")
 check_phase("diagnose")
 for interruption in ["pause", "focus", "load"]:
  await touch(start, true)
  await move(edge)
  if interruption == "pause":
   game.hud._toggle_pause()
   await frames()
   check(not workspace.guidance.visible, "guidance hidden during pause")
   check(workspace.pointer_candidate.is_empty() and is_zero_approx(workspace.screw_rotation), "pause clears ghost progress immediately")
   game.hud._toggle_pause()
   await frames()
   check(workspace.guidance.visible, "guidance restored on resume")
  elif interruption == "focus": game.gestures._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
  else: game.hud.load_requested.emit()
  await frames()
  check(meter.global_transform.is_equal_approx(home) and workspace.pointer_candidate.is_empty(), interruption + " restores group")
  check(workspace.probe_homes.is_empty() and not workspace.busy, interruption + " clears transient probes")
  await touch(edge, false)
 observed_hints.clear()
 workspace.hint_changed.connect(observe_hint)
 await touch(start, true)
 await move(workspace.guidance.band().position + Vector2(30,80))
 await touch(workspace.guidance.band().position + Vector2(30,80), false)
 workspace.hint_changed.disconnect(observe_hint)
 check_phase("diagnose")
 check(meter.global_transform.is_equal_approx(home), "invalid release restores meter")
 check(observed_hints.has("drop_on_phone"), "invalid meter release retains phone-drop feedback")
 var probe_transforms: Dictionary = {}
 for child in meter.get_children():
  if "probe" in str(child.name).to_lower(): probe_transforms[child] = child.transform
 for interruption in ["pause", "focus", "load"]:
  await touch(point(meter), true)
  await move(edge)
  await touch(edge, false)
  await frames(2)
  check(workspace.busy and not workspace.probe_homes.is_empty(), "real probe animation pending " + interruption)
  if interruption == "pause":
   game.hud._toggle_pause()
   await frames()
   check(not workspace.guidance.visible, "guidance hidden during pause")
   check(workspace.pointer_candidate.is_empty() and is_zero_approx(workspace.screw_rotation), "pause clears ghost progress immediately")
   game.hud._toggle_pause()
   await frames()
   check(workspace.guidance.visible, "guidance restored on resume")
  elif interruption == "focus": workspace._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
  else: game.hud.load_requested.emit()
  await settled()
  check_phase("diagnose")
  for probe in probe_transforms:
   check(probe.transform.is_equal_approx(probe_transforms[probe]), interruption + " restores actual probe transform")
  check(workspace.probe_homes.is_empty(), interruption + " kills probe tween without ghosts")
 await touch(point(meter), true)
 await move(edge)
 await touch(edge, false)
 await settled()
 check_phase("remove_cover")
 await select_tool("plastic_pick")
 var cover: Node3D = game.phone.find_part("BackCover")
 await touch(point(cover), true)
 var destination: Vector2 = game.camera.unproject_position(workspace._tray_point(0))
 await move(destination)
 await touch(destination, false)
 await settled()
 check_phase("remove_screws")
 await select_tool("ph000")
 for size_value in [Vector2i(320,740), Vector2i(720,1280), Vector2i(390,844)]:
  root.size = size_value
  await frames(8)
  var wheel: Rect2 = Rect2(workspace.guidance.wheel_center() - Vector2.ONE * 105, Vector2.ONE * 210)
  check(workspace.guidance.band().encloses(wheel), "wheel inside HUD free band " + str(size_value))
  for button in game.hud.root.find_children("*", "Button", true, false):
   if button.is_visible_in_tree(): check(not wheel.intersects(button.get_global_rect()), "wheel clear of button " + button.text)
 # Native wheel interception at both camera bounds, without committing a screw.
 var default_size: float = game.camera.size
 for minimum in [false, true]:
  if minimum: game.camera.zoom(-100)
  else: game.camera.size = default_size
  await frames()
  var wheel_center: Vector2 = workspace.guidance.wheel_center()
  var before: Dictionary = game.session.domain.snapshot()
  await touch(wheel_center, true)
  check(workspace.pointer_candidate.get("assisted", false), "filled center captures wheel " + str(minimum))
  check(is_zero_approx(workspace.screw_rotation), "center has zero turn")
  await touch(wheel_center, false)
  check(game.session.domain.snapshot() == before, "center tap never captures underlying part")
  await touch(wheel_center, true)
  await move(wheel_center + Vector2(100,0))
  check(is_zero_approx(workspace.screw_rotation), "leaving center starts without angular jump")
  for step in range(1,33): await move(wheel_center + Vector2.from_angle(TAU * step / 32.0) * 100)
  check(RepairGuidance.screw_percent(workspace.screw_rotation) == 100, "center then annulus completes full turn")
  await touch(wheel_center + Vector2(100,0), false, 0, true)
  for cardinal in range(4):
   var angle: float = cardinal * PI / 2
   var ring_start: Vector2 = wheel_center + Vector2.from_angle(angle) * 100
   await touch(ring_start, true)
   check(workspace.pointer_candidate.get("assisted", false), "cardinal owns wheel %s %d" % [minimum, cardinal])
   for step in range(1,33): await move(wheel_center + Vector2.from_angle(angle + TAU * step / 32.0) * 100)
   check(RepairGuidance.screw_percent(workspace.screw_rotation) == 100, "cardinal full circle %s %d" % [minimum, cardinal])
   await touch(ring_start, false, 0, true)
  check(game.session.domain.snapshot() == before, "wheel boundary probes preserve domain")
 game.camera.size = default_size
 await frames()
 var center: Vector2 = workspace.guidance.wheel_center()
 var wheel_start: Vector2 = center + Vector2(100,0)
 await touch(wheel_start, true)
 await touch(wheel_start, false)
 check(int(game.session.domain.order.removed_screws) == 0, "tap cannot remove")
 await touch(wheel_start, true)
 for step in range(32): await move(center + Vector2.from_angle(0.08 if step % 2 else -0.08) * 100)
 await touch(wheel_start, false)
 check(int(game.session.domain.order.removed_screws) == 0, "oscillating jitter cannot fill turn")
 await touch(wheel_start, true)
 for step in range(12): await move(wheel_start + Vector2(-step * 10,0))
 await touch(wheel_start - Vector2(110,0), false)
 check(int(game.session.domain.order.removed_screws) == 0, "linear stroke cannot remove")
 await touch(wheel_start, true)
 await move(center + Vector2(0,100))
 await touch(wheel_start, true, 1)
 await move(center - Vector2(100,0), 1)
 await touch(wheel_start, false, 1)
 check(workspace.pointer_index == 0, "second finger cannot steal wheel")
 await touch(center + Vector2(0,100), false)
 check(int(game.session.domain.order.removed_screws) == 0, "incomplete circle and second finger cannot remove")
 var real_screw: Node3D = game.phone.find_part("Screw_00")
 var screw_home: Transform3D = real_screw.global_transform
 for interruption in ["cancel", "pause", "focus", "load"]:
  await touch(wheel_start, true)
  await move(center + Vector2(0,100))
  check(not real_screw.global_basis.is_equal_approx(screw_home.basis), "screw rotates before " + interruption)
  if interruption == "cancel": await touch(center + Vector2(0,100), false, 0, true)
  elif interruption == "pause":
   game.hud._toggle_pause()
   await frames()
   check(not workspace.guidance.visible, "guidance hidden during pause")
   check(workspace.pointer_candidate.is_empty() and is_zero_approx(workspace.screw_rotation), "pause clears ghost progress immediately")
   game.hud._toggle_pause()
   await frames()
   check(workspace.guidance.visible, "guidance restored on resume")
  elif interruption == "focus": game.gestures._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
  else: game.hud.load_requested.emit()
  await frames()
  check(real_screw.global_transform.is_equal_approx(screw_home), interruption + " restores actual screw")
  check(workspace.pointer_candidate.is_empty() and is_zero_approx(workspace.screw_rotation), interruption + " clears wheel gesture")
  await touch(wheel_start, false)
  check_phase("remove_screws")
 for index in range(8): await ring_gesture(index, false)
 check_phase("disconnect_flex")
 await perform("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
 await perform("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
 check(game.session.domain.inventory[RepairDomain.BATTERY_ID] == 0, "install starts without purchased stock")
 check(not workspace.replacement_battery.is_visible_in_tree(), "no green battery before purchase")
 check(workspace.guidance.visible_source("install_battery") == null, "no guidance on hidden source")
 for language in ["ru", "en"]:
  ShopLocale.language = language
  game.hud.refresh()
  check(game.hud.hint.text.contains(ShopLocale.text("guide_buy_battery")), "localized buy instruction " + language)
 ShopLocale.language = "ru"
 game.hud.refresh()
 await frames()
 await snapshot("battery-before-purchase")
 var cash_before_buy: int = game.session.domain.cash
 var ledger_before_buy: int = game.session.domain.ledger.size()
 check(game.hud.purchase_button.is_visible_in_tree(), "actual buy button visible")
 var buy_point: Vector2 = game.hud.purchase_button.get_global_rect().get_center()
 await touch(buy_point, true)
 await touch(buy_point, false)
 await frames()
 check(game.session.domain.inventory[RepairDomain.BATTERY_ID] == 1, "native buy button obtains one battery")
 check(game.session.domain.cash == cash_before_buy - RepairDomain.BATTERY_COST and game.session.domain.ledger.size() == ledger_before_buy + 1, "only authorized battery purchase charged")
 check(workspace.replacement_battery.is_visible_in_tree(), "green source visible after purchase")
 check(workspace.guidance.visible_source("install_battery") == workspace.replacement_battery, "guidance now points to actual green source")
 check(not game.hud.hint.text.contains(ShopLocale.text("guide_buy_battery")), "purchase instruction switches automatically")
 await snapshot("battery-after-purchase")
 check_phase("install_battery")
 await select_tool("tweezers")
 var phone_spot: Vector2 = workspace.phone_drop_rect().get_center()
 var battery_state: Dictionary = game.session.domain.snapshot()
 await touch(point(workspace.wrong_battery), true)
 await move(phone_spot)
 check(workspace.pointer_candidate.get("kind") == "wrong_battery", "real red battery held")
 check(not workspace.guided_drop_valid(phone_spot), "wrong family never green")
 check(workspace.guidance.held_message() == ShopLocale.text("wrong_family"), "displayed wrong-family reason")
 check(workspace.guided_drop_reason(workspace.guidance.band().position) == "guide_invalid_drop", "position hint only outside actual target")
 await snapshot("battery-wrong-family")
 await touch(phone_spot, false, 0, true)
 await select_tool("meter")
 await touch(point(workspace.replacement_battery), true)
 await move(phone_spot)
 check(not workspace.guided_drop_valid(phone_spot), "wrong tool never green")
 check(workspace.guidance.held_message() == ShopLocale.text("wrong_tool"), "displayed wrong-tool reason")
 await snapshot("battery-wrong-tool")
 await touch(phone_spot, false, 0, true)
 await select_tool("tweezers")
 await touch(point(workspace.replacement_battery), true)
 await move(phone_spot)
 check(workspace.guided_drop_valid(phone_spot), "green compatible battery valid")
 var stock: int = game.session.domain.inventory[RepairDomain.BATTERY_ID]
 game.session.domain.inventory[RepairDomain.BATTERY_ID] = 0
 check(not workspace.guided_drop_valid(phone_spot), "no stock never green")
 check(workspace.guidance.held_message() == ShopLocale.text("no_spare"), "displayed depleted-stock reason")
 game.session.domain.inventory[RepairDomain.BATTERY_ID] = stock
 await snapshot("battery-valid")
 await touch(phone_spot, false, 0, true)
 check(game.session.domain.snapshot() == battery_state, "all battery previews preserve inventory order ledger")
 await touch(point(workspace.replacement_battery), true)
 await move(phone_spot)
 check(workspace.guidance.held_message() == ShopLocale.text("guide_valid_drop"), "valid release caption matches domain")
 await touch(phone_spot, false)
 await settled()
 check_phase("connect_flex")
 check(game.session.domain.inventory[RepairDomain.BATTERY_ID] == 0, "actual valid release consumes one purchased battery")
 await perform("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
 check_phase("tighten_screws")
 await select_tool("ph000")
 await direct_tightening_regression()
 for index in range(8): await ring_gesture(index, true)
 check_phase("replace_cover")
 check(not game.session.domain.order.get("paid", false) and game.session.domain.cash == 148500, "wheel never pays or auto finishes")
 for language in ["ru", "en"]:
  ShopLocale.language = language
  for phase in RepairGuidance.PHASES + ["rework"]:
   var fixture: Dictionary = game.session.domain.order.duplicate(true)
   fixture["phase"] = phase
   var help: String = RepairGuidance.help_for(fixture, "")
   check(not help.contains("guide_") and not RepairGuidance.title_for(fixture).contains("guide_"), "localized phase " + language + " " + phase)
 # Route an actual GUI button with the passive layer present.
 var language_before: String = ShopLocale.language
 await touch(game.hud.language_button.get_global_rect().get_center(), true)
 await touch(game.hud.language_button.get_global_rect().get_center(), false)
 check(ShopLocale.language != language_before, "HUD button routing survives guidance")
 game.exit_repair_workspace()
 await frames()
 check(not workspace.guidance.visible and workspace.pointer_candidate.is_empty(), "exit clears overlay and drag")
 print("REPAIR UX CHECKS: ", checks - failures, " passed, ", failures, " failed")
 game.queue_free()
 await frames()
 quit(0 if failures == 0 else 1)
