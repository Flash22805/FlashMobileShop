extends SceneTree

# All actions use the engine's ScreenTouch -> emulated mouse -> GUI path.
class InputProbe extends Node:
 var emulated_presses: int = 0
 func _input(event: InputEvent) -> void:
  if event is InputEventMouseButton and event.pressed and event.device == InputEvent.DEVICE_ID_EMULATION:
   emulated_presses += 1

var game: Node
var probe: InputProbe
var checks: int = 0
var failures: int = 0
var counts: Dictionary = {}
var taps: int = 0
var orbits: int = 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL MOBILE UI: ", label)

func settle() -> void:
 for i in range(6): await process_frame

func touch(pos: Vector2, pressed: bool) -> void:
 var event := InputEventScreenTouch.new()
 event.index = 0
 event.position = root.get_screen_transform() * pos
 event.pressed = pressed
 Input.parse_input_event(event)
 await process_frame

func tap_at(pos: Vector2) -> void:
 await touch(pos, true)
 await touch(pos, false)
 await settle()

func press(button: Button) -> void:
 check(button.is_visible_in_tree() and not button.disabled, "action available: " + button.text)
 await tap_at(button.get_global_rect().get_center())

func watch(signal_name: String) -> void:
 counts[signal_name] = 0
 game.hud.connect(signal_name, func(): counts[signal_name] += 1)

func layout(label: String) -> void:
 var hud: ShopHUD = game.hud
 var bounds: Rect2 = hud.safe_content_rect.grow(0.1)
 check(hud.root.size.is_equal_approx(root.get_visible_rect().size), label + " full HUD viewport")
 for node in hud.root.find_children("*", "Button", true, false):
  if node.is_visible_in_tree():
   check(bounds.encloses(node.get_global_rect()), label + " button within safe rect: " + str(node.get_path()) + " rect=" + str(node.get_global_rect()) + " safe=" + str(bounds))
 if hud.modal.visible: check(bounds.encloses(hud.modal.get_global_rect()), label + " modal safe")
 if hud.confirmation_layer.visible: check(bounds.encloses(hud.confirm_new_game.get_global_rect()), label + " confirmation safe")

func safe_helpers() -> void:
 var viewport := Rect2(0, 0, 780, 1688)
 var converted := ShopHUD.logical_safe_rect(Rect2i(10, 47, 365, 763), Vector2i(1000, 200), Vector2i(1000, 200), Transform2D(Vector2(0.5, 0), Vector2(0, 0.5), Vector2.ZERO), viewport)
 check(converted.is_equal_approx(Rect2(20, 94, 730, 1526)), "all four safe edges: left20 top94 right30 bottom68")
 var offset := ShopHUD.logical_safe_rect(Rect2i(20, 30, 300, 600), Vector2i(1000, 200), Vector2i(1010, 220), Transform2D.IDENTITY, Rect2(0, 0, 390, 844))
 check(offset.is_equal_approx(Rect2(10, 10, 300, 600)), "screen origin and window offset")
 check(ShopHUD.logical_safe_rect(Rect2i(), Vector2i.ZERO, Vector2i.ZERO, Transform2D.IDENTITY, viewport) == viewport, "invalid safe area fallback")
 check(ShopHUD.logical_safe_rect(Rect2i(-20, -20, 2000, 2000), Vector2i.ZERO, Vector2i.ZERO, Transform2D.IDENTITY, viewport) == viewport, "safe area clipped to viewport")

func camera_snapshot() -> Dictionary:
 var result: Dictionary = {}
 for key in ["transform", "target", "yaw", "pitch", "distance", "min_distance", "max_distance", "projection", "size", "near", "far", "inspection", "min_orthographic_size", "max_orthographic_size"]:
  result[key] = game.camera.get(key)
 return result

func repair_visual_bounds(label: String) -> void:
 var hud: ShopHUD = game.hud
 var top: float = hud.balance_label.get_parent().get_parent().get_global_rect().end.y
 var bottom: float = hud.status.get_parent().get_parent().get_global_rect().position.y
 var safe_rect: Rect2 = hud.safe_content_rect
 var usable := Rect2(safe_rect.position.x, top, safe_rect.size.x, bottom - top)
 var nodes: Array[Node3D] = []
 for tool in game.workspace.tool_nodes.values(): nodes.append(tool)
 check(nodes.size() == 5, label + " all five tools checked")
 nodes.append(game.phone)
 nodes.append(game.phone.find_part("BackCover"))
 nodes.append(game.phone.find_part("Battery"))
 nodes.append(game.workspace.replacement_battery)
 nodes.append(game.workspace.wrong_battery)
 for node in nodes:
  check(node != null and node.is_visible_in_tree(), label + " visible repair mesh")
  if node != null:
   var bounds: Rect2 = game.workspace._projected_bounds(node)
   check(usable.encloses(bounds), label + " full visual bounds in safe HUD-free band: " + str(node.name))

func repair_aspect_checks() -> void:
 var camera: ShopOrbitCamera = game.camera
 var saved_order: Dictionary = game.session.domain.order.duplicate(true)
 # Presentation fixture includes parked cover/battery and both spare families.
 game.session.domain.order["cover_removed"] = true
 game.session.domain.order["battery_removed"] = true
 game.workspace.rebuild_from_state()
 for dimensions in [Vector2i(390, 844), Vector2i(720, 1280), Vector2i(320, 740), Vector2i(390, 844)]:
  root.size = dimensions
  await settle()
  var viewport_size: Vector2 = root.get_visible_rect().size
  var factor: float = maxf(1.0, (viewport_size.y / viewport_size.x) / (1280.0 / 720.0))
  check(is_equal_approx(camera.size, 2.25 * factor), str(dimensions) + " default framing survives resize")
  repair_visual_bounds(str(dimensions))
  camera.zoom(-100.0)
  check(is_equal_approx(camera.size, 1.9 * factor), str(dimensions) + " minimum zoom bounded")
  root.size = Vector2i(720, 1280) if dimensions != Vector2i(720, 1280) else Vector2i(390, 844)
  await settle()
  var resized: Vector2 = root.get_visible_rect().size
  var resized_factor: float = maxf(1.0, (resized.y / resized.x) / (1280.0 / 720.0))
  check(is_equal_approx(camera.size, 1.9 * resized_factor), "resize preserves minimum zoom")
  camera.zoom(100.0)
  check(is_equal_approx(camera.size, 2.5 * resized_factor), "maximum zoom bounded after resize")
  root.size = dimensions
  await settle()
  check(is_equal_approx(camera.size, 2.5 * factor), "resize preserves maximum zoom")
  camera.size = 2.25 * factor
 game.session.domain.order = saved_order
 game.workspace.rebuild_from_state()

func run() -> void:
 check(ProjectSettings.get_setting("display/window/stretch/aspect") == "expand", "project uses expanding aspect")
 check(Input.emulate_mouse_from_touch, "project enables mouse from touch")
 root.content_scale_size = Vector2i(720, 1280)
 root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
 root.size = Vector2i(390, 844)
 game = load("res://scenes/main.tscn").instantiate()
 game.configure_test_mode("mobile_ui_" + str(Time.get_ticks_usec()))
 root.add_child(game)
 for i in range(150):
  await process_frame
  if game.ready_for_play: break
 check(game.ready_for_play, "game loaded")
 # Freeze autonomous customer movement while exercising valid session fixtures.
 game.set_physics_process(false)
 game.customer.set_physics_process(false)
 game.player.set_physics_process(false)
 probe = InputProbe.new()
 probe.process_mode = Node.PROCESS_MODE_ALWAYS
 root.add_child(probe)
 for signal_name in ["save_requested", "load_requested", "offer_accepted", "offer_declined", "bench_requested", "back_requested", "battery_purchase_requested", "cancel_order_requested", "new_game_requested"]: watch(signal_name)
 game.gestures.tapped.connect(func(_p: Vector2): taps += 1)
 game.gestures.orbited.connect(func(_d: Vector2): orbits += 1)
 var languages: Array[String] = []
 game.hud.language_changed.connect(func(value: String): languages.append(value))
 await settle()
 safe_helpers()
 var screen_rect: Rect2 = root.get_screen_transform() * root.get_visible_rect()
 check(screen_rect.position.is_zero_approx() and screen_rect.size.is_equal_approx(Vector2(390, 844)), "390x844 full screen without letterbox")
 check(root.get_visible_rect().size.y > 1500, "tall aspect expands logical height")
 layout("iPhone13 RU")
 var empty_journal_snapshot: Dictionary = game.session.domain.snapshot()
 var empty_journal_route: PackedVector3Array = game.player.route_points.duplicate()
 await press(game.hud.journal_button)
 check(game.hud.order_journal.visible and game.hud.order_journal.records.is_empty(), "native touch opens an empty phones journal")
 layout("iPhone13 empty journal")
 var journal_taps_before: int = taps
 await tap_at(Vector2(2, 2))
 check(game.hud.order_journal.visible and taps == journal_taps_before and game.player.route_points == empty_journal_route and game.session.domain.snapshot() == empty_journal_snapshot, "journal safe gutter does not click through to world or mutate state")
 await press(game.hud.order_journal.close_button)
 check(not game.hud.order_journal.visible and game.session.domain.snapshot() == empty_journal_snapshot, "native touch closes the journal without changing the empty profile")
 await press(game.hud.language_button)
 check(languages == ["en"] and ShopLocale.language == "en", "language changes exactly once")
 check(probe.emulated_presses > 0, "parse_input_event generated emulated mouse observably")
 layout("iPhone13 EN")
 var gui_start: Vector2 = game.hud.language_button.get_global_rect().get_center()
 await touch(gui_start, true)
 var gui_drag := InputEventScreenDrag.new()
 gui_drag.index = 0
 gui_drag.position = root.get_screen_transform() * Vector2(350, 700)
 gui_drag.relative = root.get_screen_transform().basis_xform(Vector2(350, 700) - gui_start)
 Input.parse_input_event(gui_drag)
 await process_frame
 await touch(Vector2(350, 700), false)
 await settle()
 check(taps == 0 and orbits == 0 and languages == ["en"], "GUI drag released over world keeps GUI ownership")
 await press(game.hud.pause_button)
 check(paused and game.hud.modal.visible, "touch pauses")
 layout("paused")
 await press(game.hud.save_button)
 check(counts.save_requested == 1 and game.session.last_save_ok, "manual save once")
 game.session.domain.settings.language = "ru" # In-memory difference; load must restore saved EN.
 await press(game.hud.load_button)
 check(counts.load_requested == 1 and ShopLocale.language == "en", "manual load restores saved state once")
 await press(game.hud.new_game_button)
 check(game.hud.confirmation_layer.visible, "confirmation opened")
 layout("confirmation")
 await press(game.hud.resume_button) # Covered by the confirmation: must not activate.
 check(paused and game.hud.confirmation_layer.visible, "confirmation blocks covered resume")
 await tap_at(Vector2(2, 2))
 check(paused and counts.new_game_requested == 0, "safe gutter cannot click through modal")
 await press(game.hud.cancel_confirmation_button)
 check(not game.hud.confirmation_layer.visible and paused, "confirmation cancel preserves pause")
 await press(game.hud.new_game_button)
 var escape := InputEventKey.new()
 escape.keycode = KEY_ESCAPE
 escape.pressed = true
 Input.parse_input_event(escape)
 await settle()
 escape = escape.duplicate()
 escape.pressed = false
 Input.parse_input_event(escape)
 await settle()
 check(paused and not game.hud.confirmation_layer.visible, "Escape cancels confirmation before resume")
 await press(game.hud.new_game_button)
 await press(game.hud.confirm_button)
 check(counts.new_game_requested == 1 and game.session.domain.order.is_empty(), "confirmed new game once")
 await press(game.hud.resume_button)
 check(not paused and not game.hud.modal.visible and not game.hud.modal_blocker.visible, "touch resumes")
 check(game.session.create_offer("Alex"), "valid offer fixture")
 await settle()
 layout("offer")
 await press(game.hud.decline_button)
 check(counts.offer_declined == 1 and game.session.domain.order.phase == "declined", "decline applied once")
 check(game.session.create_offer("Nina"), "second valid offer fixture")
 await settle()
 await press(game.hud.accept_button)
 check(counts.offer_accepted == 1 and game.session.domain.order.phase == "diagnose", "accept applied once")
 var accepted_order: Dictionary = game.session.domain.order.duplicate(true)
 game.player.position = game.bench_destination
 game.hud.action.set_meta("near_bench", true)
 game.hud.refresh()
 await settle()
 var original_camera: Dictionary = camera_snapshot()
 await press(game.hud.action)
 check(counts.bench_requested == 1 and game.workspace.active, "bench touch enters repair")
 layout("repair")
 check(game.hud.title.text.contains(OrderJournal.model_name(accepted_order)) and game.hud.title.text.contains(OrderJournal.order_number(str(accepted_order.get("id", "")))), "repair header identifies the active real order and model")
 await press(game.hud.purchase_button)
 check(counts.battery_purchase_requested == 1 and game.session.domain.cash == 148500 and game.session.domain.inventory[RepairDomain.BATTERY_ID] == 1, "purchase stock and cash once")
 await repair_aspect_checks()
 await press(game.hud.back)
 check(counts.back_requested == 1 and not game.workspace.active, "back exits repair")
 check(camera_snapshot() == original_camera, "repair exit restores exact original camera state")
 root.size = Vector2i(720, 1280)
 await settle()
 check(camera_snapshot() == original_camera, "resize after repair leaves restored camera unchanged")
 root.size = Vector2i(390, 844)
 await settle()
 await press(game.hud.pause_button)
 await press(game.hud.cancel_button)
 check(counts.cancel_order_requested == 1 and game.session.domain.order.phase == "cancelled", "pause cancel order once")
 await press(game.hud.resume_button)
 # A native world touch must survive GUI bookkeeping; emulated mouse must not duplicate it.
 check(taps == 0 and orbits == 0, "all GUI actions stay out of world gestures")
 var world := Vector2(350, 700)
 var before: int = taps
 var emulated_before: int = probe.emulated_presses
 await tap_at(world)
 check(taps == before + 1 and probe.emulated_presses > emulated_before, "native world tap once despite emulation")
 check(game.gestures.gui_touches.is_empty() and game.gestures.all_touches.is_empty(), "touch ownership released")
 var orbit_before: int = orbits
 await touch(world, true)
 var drag := InputEventScreenDrag.new()
 drag.index = 0
 drag.position = root.get_screen_transform() * (world + Vector2(40, 0))
 drag.relative = root.get_screen_transform().basis_xform(Vector2(40, 0))
 Input.parse_input_event(drag)
 await process_frame
 await touch(world + Vector2(40, 0), false)
 await settle()
 check(orbits == orbit_before + 1 and taps == before + 1, "native orbit once without duplicate tap")
 for pressed in [true, false]:
  var mouse := InputEventMouseButton.new()
  mouse.device = 0
  mouse.button_index = MOUSE_BUTTON_LEFT
  mouse.position = root.get_screen_transform() * world
  mouse.pressed = pressed
  Input.parse_input_event(mouse)
  await process_frame
 check(taps == before + 2, "hardware mouse still taps")
 for dimensions in [Vector2i(720, 1280), Vector2i(320, 740)]:
  root.size = dimensions
  for language in ["ru", "en"]:
   game.session.update_setting("language", language)
   await settle()
   layout(str(dimensions) + language)
   await press(game.hud.pause_button)
   layout("modal " + str(dimensions) + language)
   await press(game.hud.new_game_button)
   layout("confirm " + str(dimensions) + language)
   await press(game.hud.cancel_confirmation_button)
   await press(game.hud.resume_button)
   check(game.session.create_offer("Alex"), "layout valid offer fixture")
   await settle()
   layout("offer " + str(dimensions) + language)
   await press(game.hud.accept_button)
   await press(game.hud.action)
   layout("repair " + str(dimensions) + language)
   await press(game.hud.back)
   await press(game.hud.pause_button)
   await press(game.hud.cancel_button)
   await press(game.hud.resume_button)
 root.size = Vector2i(390, 844)
 await settle()
 if "--capture-mobile-ui" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
  var capture_directory: String = "user://captures"
  var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(capture_directory))
  var capture_path: String = capture_directory.path_join("mobile-ui-390x844.png")
  await RenderingServer.frame_post_draw
  check(directory_error == OK and root.get_texture().get_image().save_png(capture_path) == OK, "render capture saved")
  print("MOBILE UI CAPTURE: ", ProjectSettings.globalize_path(capture_path))
 print("MOBILE UI: ", checks, " checks, ", failures, " failures; emulated presses=", probe.emulated_presses)
 game.queue_free()
 probe.queue_free()
 await process_frame
 quit(0 if failures == 0 else 1)
