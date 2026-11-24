extends Node3D
signal foundation_ready

var environment: ShopEnvironment
var navigation: ShopNavigation
var camera: ShopOrbitCamera
var gestures: ShopGestures
var hud: ShopHUD
var player: ShopActor
var customer: ShopActor
var phone: PhoneInspection
var workspace: RepairWorkspace
var session: RepairController
var inspection: bool = false
var phone_inspection_mode: bool = false
var ready_for_play: bool = false
var bench_destination: Vector3
var shop_pose: Dictionary
var customer_destination: Vector3
var customer_going_out: bool = false
var customer_reentering: bool = false
var customer_waiting_offscreen: bool = false
var customer_cycle: int = 0
var customer_retry_seconds: float = 0.0
var customer_cooldown_seconds: float = 0.0
var application_focused: bool = true
const CUSTOMER_RETRY_INTERVAL: float = 0.4
const CUSTOMER_RETURN_DELAY_SECONDS: float = 60.0
var test_mode: bool = false
var test_slot: String = "qa-run"
var test_load_existing_profile: bool = false
var queue_fixture_mode: bool = false
var queue_fixture_enabled: bool = false
var queue_fixture_snapshot: Dictionary = {}
var queue_fixture_writer: Callable = Callable()
var queue_fixture_reader: Callable = Callable()
var queue_selection_rebuild_pending: bool = false
var capture_mode: String = ""
const CUSTOMER_NAMES: Array[String] = ["Алексей", "Нина", "Марк", "Майя"]

func configure_test_mode(slot: String = "qa-run", load_existing_profile: bool = false) -> void:
 test_mode = true
 test_slot = slot
 test_load_existing_profile = load_existing_profile

func configure_queue_test_mode(snapshot: Dictionary, writer: Callable, reader: Callable = Callable(), slot: String = "") -> void:
 if slot.is_empty():
  slot = "queue-%d-%d" % [OS.get_process_id() % 100000, Time.get_ticks_usec() % 10000000]
 test_mode = true
 test_slot = slot
 test_load_existing_profile = false
 queue_fixture_mode = true
 queue_fixture_snapshot = snapshot.duplicate(true)
 queue_fixture_writer = writer
 queue_fixture_reader = reader

func _ready() -> void:
 _lighting()
 hud = ShopHUD.new()
 add_child(hud)
 session = RepairController.new()
 add_child(session)
 session.feedback.connect(hud.show_status)
 session.supplier_changed.connect(_on_supplier_changed)
 session.order_issued.connect(_on_order_issued)
 hud.bench_requested.connect(_bench_action)
 hud.back_requested.connect(_on_back)
 hud.offer_accepted.connect(_accept_offer)
 hud.offer_declined.connect(_decline_offer)
 hud.battery_purchase_requested.connect(_buy_battery)
 hud.issue_requested.connect(_issue_order)
 hud.inspection_requested.connect(_inspect_from_repair)
 hud.save_requested.connect(_save_manual)
 hud.load_requested.connect(_load_manual)
 hud.new_game_requested.connect(_new_game)
 hud.cancel_order_requested.connect(_cancel_order)
 hud.phone_selection_requested.connect(_select_current_phone)
 hud.journal_opened.connect(_on_journal_opened)
 hud.motion_changed.connect(_set_reduced_motion)
 hud.language_changed.connect(_set_language)
 var args: PackedStringArray = OS.get_cmdline_user_args()
 if "--test-mode" in args: test_mode = true
 for arg in args:
  if arg.begins_with("--test-slot="): test_slot = arg.trim_prefix("--test-slot=")
 if "--capture-repair" in args: capture_mode = "repair"
 elif "--capture" in args: capture_mode = "foundation"
 var isolated_mode: bool = queue_fixture_mode or (test_mode and not test_load_existing_profile) or not capture_mode.is_empty()
 var slot: String = test_slot if test_mode else ("capture-repair" if capture_mode == "repair" else "capture-shop" if capture_mode == "foundation" else "profile")
 session.start(slot, isolated_mode)
 if queue_fixture_mode:
  queue_fixture_enabled = session.enable_queue_fixture(queue_fixture_snapshot, queue_fixture_writer, queue_fixture_reader)
  if not queue_fixture_enabled:
   push_error("Queue selection fixture could not be seeded through its isolated checkpoint")
 session.state_changed.connect(_on_session_changed)
 if session.is_queue_adapter():
  session.order_selection_will_change.connect(_on_order_selection_will_change)
 ShopLocale.language = str(session.domain.settings.get("language", "ru"))
 hud.set_session(_presentation_snapshot(), int(session.domain.inventory[RepairDomain.BATTERY_ID]), session.domain.profit())
 environment = ShopEnvironment.new()
 add_child(environment)
 if not environment.build(): return
 phone = PhoneInspection.new()
 add_child(phone)
 if not phone.build(): return
 phone.hide()
 navigation = ShopNavigation.new()
 add_child(navigation)
 camera = ShopOrbitCamera.new()
 add_child(camera)
 camera.current = true
 var floor_center := environment.floor_bounds.get_center()
 floor_center.y = environment.floor_y + 0.5
 camera.configure(floor_center, maxf(environment.floor_bounds.size.x, environment.floor_bounds.size.z) * 0.57)
 var workspace_scene := load("res://scenes/repair_workspace.tscn") as PackedScene
 if workspace_scene == null:
  push_error("Required repair workspace scene missing")
  return
 workspace = workspace_scene.instantiate() as RepairWorkspace
 add_child(workspace)
 workspace.build(phone, environment, camera, session)
 workspace.guidance.hud = hud
 workspace.hint_changed.connect(func(key: String):
  hud.selected_tool = workspace.selected_tool
  hud.show_status(key))
 gestures = ShopGestures.new()
 add_child(gestures)
 gestures.tapped.connect(_tap)
 gestures.orbited.connect(camera.orbit)
 gestures.zoomed.connect(camera.zoom)
 await get_tree().physics_frame
 await get_tree().physics_frame
 navigation.build(environment.floor_bounds, environment.floor_y)
 if navigation.graph.get_point_count() == 0:
  push_error("No navigable floor cells")
  return
 player = ShopActor.new()
 player.name = "Player"
 add_child(player)
 player.position = navigation.nearest(floor_center + Vector3(0.9, 0, 1.0))
 player.build(true)
 bench_destination = navigation.nearest_reachable(environment.bench + Vector3(0, 0, 0.9), player.position)
 customer = ShopActor.new()
 customer.name = "Customer"
 add_child(customer)
 customer.position = navigation.nearest_reachable(environment.entrance, player.position)
 if customer.position.distance_to(player.position) < 0.7:
  customer.position = navigation.nearest(environment.entrance + Vector3(-1, 0, 0))
 customer.build()
 customer.arrived.connect(_customer_arrived)
 customer.blocked.connect(_reroute_customer)
 player.blocked.connect(_reroute_player)
 customer_destination = navigation.nearest_reachable(environment.counter + Vector3(0, 0, 0.95), customer.position)
 var startup_phase: String = str(session.domain.order.get("phase", ""))
 if startup_phase in ["complete", "cancelled", "declined"]:
  _park_customer_for_cooldown()
 else:
  customer.follow(navigation.route(customer.position, customer_destination, player.position))
 hud.show_status("waiting")
 ready_for_play = true
 if customer_waiting_offscreen: hud.show_status("customer_cooldown")
 _on_session_changed()
 foundation_ready.emit()
 if capture_mode == "repair": call_deferred("_capture_repair")
 elif capture_mode == "foundation": call_deferred("_capture")

func _lighting() -> void:
 var world := WorldEnvironment.new()
 var settings := Environment.new()
 settings.background_mode = Environment.BG_COLOR
 settings.background_color = Color("0a101c")
 settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 settings.ambient_light_color = Color("bdcee8")
 settings.ambient_light_energy = 0.42
 settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
 world.environment = settings
 add_child(world)
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-55, -25, 0)
 sun.light_color = Color("ffe9ce")
 sun.light_energy = 0.95
 sun.shadow_enabled = true
 sun.directional_shadow_max_distance = 30
 add_child(sun)
 var fill := DirectionalLight3D.new()
 fill.rotation_degrees = Vector3(-35, 140, 0)
 fill.light_color = Color("b6d6ff")
 fill.light_energy = 0.35
 add_child(fill)

func _physics_process(_delta: float) -> void:
 if not ready_for_play or inspection: return
 if customer_waiting_offscreen:
  _advance_customer_schedule(_delta)
 elif customer != null and not customer.talk and customer.route_points.is_empty():
  customer_retry_seconds += _delta
  if customer_retry_seconds >= CUSTOMER_RETRY_INTERVAL:
   customer_retry_seconds = 0.0
   _reroute_customer()
 else:
  customer_retry_seconds = 0.0
 var near_bench: bool = player.position.distance_to(bench_destination) < 0.7
 if near_bench != hud.action.has_meta("near_bench"):
  if near_bench: hud.action.set_meta("near_bench", true)
  else: hud.action.remove_meta("near_bench")
  hud.refresh()

func _notification(what: int) -> void:
 if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
  application_focused = false
 elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
  application_focused = true

func _tap(screen: Vector2) -> void:
 if not ready_for_play or inspection: return
 var ray_from := camera.project_ray_origin(screen)
 var ray_end := ray_from + camera.project_ray_normal(screen) * 150.0
 var query := PhysicsRayQueryParameters3D.create(ray_from, ray_end, 1)
 var hit := get_world_3d().direct_space_state.intersect_ray(query)
 if hit.is_empty():
  hud.show_status("blocked")
  return
 var point: Vector3 = hit.position
 if point.distance_to(environment.bench) < 1.3 and player.position.distance_to(bench_destination) < 0.8:
  _bench_action()
  return
 _walk_to(point)

func _walk_to(point: Vector3) -> void:
 var path := navigation.route(player.position, point, customer.position)
 if path.is_empty(): hud.show_status("blocked")
 else: player.follow(path)

func _bench_action() -> void:
 if not ready_for_play: return
 if player.position.distance_to(bench_destination) < 0.7:
  var phase: String = str(session.domain.order.get("phase", ""))
  if not session.domain.order.is_empty() and phase not in ["offered", "complete", "cancelled", "declined"]:
   enter_repair_workspace()
  else:
   enter_inspection()
 else:
  _walk_to(bench_destination)
  hud.show_status("approach")

func _save_camera_pose() -> void:
 shop_pose = {"target": camera.target, "yaw": camera.yaw, "pitch": camera.pitch, "distance": camera.distance, "min": camera.min_distance, "max": camera.max_distance, "projection": camera.projection, "size": camera.size, "near": camera.near, "far": camera.far, "inspection": camera.inspection}
 shop_pose["transform"] = camera.transform

func enter_repair_workspace() -> void:
 if inspection or workspace == null or session.domain.order.is_empty(): return
 var phase: String = str(session.domain.order.get("phase", ""))
 if phase == "offered":
  hud.show_status("no_order")
  return
 inspection = true
 phone_inspection_mode = false
 _save_camera_pose()
 player.set_physics_process(false)
 customer.set_physics_process(false)
 workspace.enter()
 gestures.set_interaction_handler(Callable(workspace, "handle_pointer_event"))
 hud.phone_mode = false
 hud.repair_mode = true
 hud.set_session(_presentation_snapshot(), int(session.domain.inventory[RepairDomain.BATTERY_ID]), session.domain.profit())
 hud.show_status("repair_select_tool")

func enter_inspection() -> void:
 if inspection: return
 inspection = true
 phone_inspection_mode = true
 _save_camera_pose()
 player.set_physics_process(false)
 customer.set_physics_process(false)
 if workspace != null: workspace.exit()
 phone.enter_inspection_pose()
 phone.show()
 camera.configure(phone.center, phone.radius, true)
 hud.phone_mode = true
 hud.repair_mode = false
 hud.show_status("phone")

func _inspect_from_repair() -> void:
 if not workspace.active: return
 workspace.exit()
 gestures.set_interaction_handler(Callable())
 phone_inspection_mode = true
 phone.enter_inspection_pose()
 phone.show()
 camera.configure(phone.center, phone.radius, true)
 hud.repair_mode = false
 hud.phone_mode = true
 hud.show_status("phone")

func exit_inspection() -> void:
 if not inspection: return
 if workspace != null and workspace.active: workspace.exit()
 if gestures != null: gestures.set_interaction_handler(Callable())
 inspection = false
 phone_inspection_mode = false
 phone.hide()
 _restore_shop_camera()
 player.set_physics_process(true)
 customer.set_physics_process(true)
 hud.phone_mode = false
 hud.repair_mode = false
 hud.show_status("talk" if customer.talk else "waiting")

func exit_repair_workspace() -> void:
 if not inspection or workspace == null or not workspace.active: return
 workspace.exit()
 gestures.set_interaction_handler(Callable())
 inspection = false
 phone_inspection_mode = false
 _restore_shop_camera()
 player.set_physics_process(true)
 customer.set_physics_process(true)
 hud.phone_mode = false
 hud.repair_mode = false
 hud.show_status("talk" if customer.talk else "waiting")

func _restore_shop_camera() -> void:
 if shop_pose.is_empty(): return
 camera.target = shop_pose.target
 camera.yaw = shop_pose.yaw
 camera.pitch = shop_pose.pitch
 camera.distance = shop_pose.distance
 camera.min_distance = shop_pose.min
 camera.max_distance = shop_pose.max
 camera.projection = shop_pose.projection
 camera.size = shop_pose.size
 camera.near = shop_pose.near
 camera.far = shop_pose.far
 camera.inspection = shop_pose.inspection
 camera.transform = shop_pose.transform

func _on_back() -> void:
 if hud.phone_mode: exit_inspection()
 elif hud.repair_mode: exit_repair_workspace()

func _accept_offer() -> void:
 if session.accept_offer(): hud.show_status("order_accepted")

func _decline_offer() -> void:
 if session.decline_offer(): _send_customer_out()

func _buy_battery() -> void:
 session.buy_battery()

func _issue_order() -> void:
 session.issue_order()

func _select_current_phone(order_id: String) -> void:
 if session.is_queue_adapter():
  if not session.select_order(order_id):
   queue_selection_rebuild_pending = false
   hud.show_status("queue_selection_failed")
   return
  if not workspace.active:
   _bench_action()
  return
 var order: Dictionary = session.domain.order
 if str(order.get("id", "")) != order_id or str(order.get("phase", "")) in ["offered", "declined", "complete", "cancelled"]:
  hud.show_status("journal_read_only")
  return
 hud.selected_order_id = order_id
 hud.refresh()
 _bench_action()

func _cancel_order() -> void:
 if session.cancel_order():
  if workspace.active: exit_repair_workspace()
  elif inspection: exit_inspection()
  _send_customer_out()

func _on_order_issued() -> void:
 if workspace.active: exit_repair_workspace()
 _send_customer_out()
 hud.show_status("payment_received")

func _new_game() -> void:
 if workspace.active: exit_repair_workspace()
 elif inspection: exit_inspection()
 session.new_game()
 if _has_fresh_order_state(): _preserve_initial_customer_availability()
 else: _send_customer_out()

func _save_manual() -> void:
 session.save_manual()

func _load_manual() -> void:
 if workspace != null: workspace.abort_in_flight()
 if not session.load_manual(): return
 var phase: String = str(session.domain.order.get("phase", ""))
 if phase == "":
  if inspection: exit_inspection()
  if _has_fresh_order_state(): _preserve_initial_customer_availability()
  else: _send_customer_out()
 elif phase in ["complete", "cancelled", "declined"]:
  if inspection: exit_inspection()
  _send_customer_out()
 else:
  if phase == "offered" and inspection: exit_inspection()
  if customer_going_out or customer_waiting_offscreen:
   _recall_customer_for_loaded_order()

func _set_language(language: String) -> void:
 session.update_setting("language", language)
 hud.set_session(_presentation_snapshot(), int(session.domain.inventory[RepairDomain.BATTERY_ID]), session.domain.profit())

func _presentation_snapshot() -> Dictionary:
 return session.presentation_snapshot()

func _on_journal_opened() -> void:
 if workspace != null and workspace.active:
  workspace.abort_in_flight()

func _on_order_selection_will_change() -> void:
 # RepairWorkspace owns the pre-rebind abort. This marker lets the subsequent
 # state_changed rebuild skip a second abort of the same gesture.
 queue_selection_rebuild_pending = true

func _on_supplier_changed() -> void:
 if session == null or hud == null:
  return
 hud.last_save_ok = session.last_save_ok
 hud.refresh()

func _set_reduced_motion(value: bool) -> void:
 if camera != null: camera.reduced_motion = value
 if player != null: player.reduced_motion = value
 if customer != null: customer.reduced_motion = value
 if session != null: session.update_setting("reduced_motion", value)

func _on_session_changed() -> void:
 var selection_was_aborted: bool = queue_selection_rebuild_pending
 queue_selection_rebuild_pending = false
 if workspace != null and workspace.active and not selection_was_aborted: workspace.abort_in_flight()
 if session == null or hud == null: return
 ShopLocale.language = str(session.domain.settings.get("language", ShopLocale.language))
 var reduced: bool = bool(session.domain.settings.get("reduced_motion", false))
 if camera != null: camera.reduced_motion = reduced
 if player != null: player.reduced_motion = reduced
 if customer != null: customer.reduced_motion = reduced
 hud.motion_button.set_pressed_no_signal(reduced)
 hud.last_save_ok = session.last_save_ok
 hud.set_session(_presentation_snapshot(), int(session.domain.inventory.get(RepairDomain.BATTERY_ID, 0)), session.domain.profit())
 if workspace != null and workspace.active: workspace.rebuild_from_state()

func _customer_arrived() -> void:
 if customer.position.distance_to(_customer_goal()) > 0.16:
  _reroute_customer()
  return
 if customer_going_out:
  if _has_fresh_order_state(): _recall_customer_for_loaded_order()
  else: _park_customer_for_cooldown()
  return
 if customer_reentering:
  customer_reentering = false
 customer.talk = true
 var phase: String = str(session.domain.order.get("phase", ""))
 if session.domain.order.is_empty() or phase in ["complete", "cancelled", "declined"]: _make_customer_offer()
 hud.show_status("talk")

func _send_customer_out() -> void:
 if customer == null or navigation == null: return
 if customer_waiting_offscreen:
  if _has_fresh_order_state():
   _start_customer_reentry()
   return
  customer_cooldown_seconds = 0.0
  return
 customer.talk = false
 customer_going_out = true
 customer_reentering = false
 customer_retry_seconds = 0.0
 customer_cooldown_seconds = 0.0
 var exit_goal: Vector3 = navigation.nearest_reachable(environment.entrance, customer.position)
 if customer.position.distance_to(exit_goal) < 0.18:
  _park_customer_for_cooldown()
  return
 if customer.visual != null: customer.visual.visible = true
 customer.collision_layer = 2
 customer.collision_mask = 3
 customer.set_physics_process(true)
 _reroute_customer()

func _park_customer_for_cooldown() -> void:
 if customer == null: return
 customer_going_out = false
 customer_reentering = false
 customer_waiting_offscreen = true
 customer_cooldown_seconds = 0.0
 customer_retry_seconds = 0.0
 customer.talk = false
 customer.route_points.clear()
 customer.moving = false
 if customer.visual != null: customer.visual.visible = false
 customer.collision_layer = 0
 customer.collision_mask = 0
 customer.set_physics_process(false)
 if hud != null: hud.show_status("customer_cooldown")

func _advance_customer_schedule(delta: float) -> void:
 if not customer_waiting_offscreen or delta <= 0.0 or not application_focused or get_tree().paused or inspection:
  return
 customer_cooldown_seconds = minf(CUSTOMER_RETURN_DELAY_SECONDS, customer_cooldown_seconds + delta)
 if customer_cooldown_seconds >= CUSTOMER_RETURN_DELAY_SECONDS:
  _start_customer_reentry()

func _start_customer_reentry() -> void:
 if customer == null or navigation == null or not customer_waiting_offscreen: return
 customer_waiting_offscreen = false
 customer_cooldown_seconds = 0.0
 customer_going_out = false
 customer_reentering = true
 customer.talk = false
 if customer.visual != null: customer.visual.visible = true
 customer.collision_layer = 2
 customer.collision_mask = 3
 customer.set_physics_process(true)
 customer_destination = navigation.nearest_reachable(environment.counter + Vector3(0, 0, 0.95), customer.position)
 _reroute_customer()

func _recall_customer_for_loaded_order() -> void:
 if customer == null or navigation == null: return
 customer_going_out = false
 customer_waiting_offscreen = false
 customer_cooldown_seconds = 0.0
 customer_reentering = true
 customer.talk = false
 if customer.visual != null: customer.visual.visible = true
 customer.collision_layer = 2
 customer.collision_mask = 3
 customer.set_physics_process(true)
 customer_retry_seconds = 0.0
 customer_destination = navigation.nearest_reachable(environment.counter + Vector3(0, 0, 0.95), customer.position)
 _reroute_customer()

func _has_fresh_order_state() -> bool:
 return session != null and session.domain.order.is_empty() and session.domain.history.is_empty()

func _preserve_initial_customer_availability() -> void:
 if customer == null or navigation == null: return
 if customer_waiting_offscreen or customer_going_out:
  _recall_customer_for_loaded_order()
  return
 customer_destination = navigation.nearest_reachable(environment.counter + Vector3(0, 0, 0.95), customer.position)
 if customer.position.distance_to(customer_destination) < 0.16:
  customer.talk = true
  _make_customer_offer()
  hud.show_status("talk")
  return
 customer.talk = false
 if customer.visual != null: customer.visual.visible = true
 customer.collision_layer = 2
 customer.collision_mask = 3
 customer.set_physics_process(true)
 if customer.route_points.is_empty(): _reroute_customer()

func _make_customer_offer() -> void:
 var name: String = CUSTOMER_NAMES[customer_cycle % CUSTOMER_NAMES.size()] if ShopLocale.language == "ru" else ["Alex", "Nina", "Mark", "Maya"][customer_cycle % 4]
 customer_cycle += 1
 session.create_offer(name)

func _customer_goal() -> Vector3:
 if customer_going_out:
  return navigation.nearest_reachable(environment.entrance, customer.position)
 return customer_destination

func _reroute_customer() -> void:
 if customer == null or navigation == null or customer.talk: return
 var route: PackedVector3Array = navigation.route(customer.position, _customer_goal(), player.position)
 # Empty routes retain the intended destination and are retried by the owner.
 customer.follow(route)

func _reroute_player() -> void:
 if not player.route_points.is_empty():
  var destination: Vector3 = player.route_points[-1]
  player.follow(navigation.route(player.position, destination, customer.position))

func _capture() -> void:
 get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
 get_tree().root.content_scale_size = Vector2i(720, 1280)
 var output: String = "user://captures"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
 await get_tree().create_timer(2.0).timeout
 await RenderingServer.frame_post_draw
 var result: int = get_viewport().get_texture().get_image().save_png(output.path_join("shop.png"))
 print("CAPTURE shop: ", result)
 enter_inspection()
 await get_tree().create_timer(0.5).timeout
 await RenderingServer.frame_post_draw
 result = get_viewport().get_texture().get_image().save_png(output.path_join("phone.png"))
 print("CAPTURE phone: ", result)
 get_tree().quit(0 if result == OK else 1)

func _capture_repair() -> void:
 if "--capture-en" in OS.get_cmdline_user_args():
  session.update_setting("language", "en")
 get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
 get_tree().root.content_scale_size = Vector2i(720, 1280)
 var output: String = "user://captures/repair"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
 if session.domain.order.is_empty() or str(session.domain.order.get("phase", "")) in ["complete", "cancelled", "declined"]:
  session.domain.make_offer("Нина")
 session.domain.accept_offer()
 session.domain.cash = 150000
 session.domain.inventory[RepairDomain.BATTERY_ID] = 0
 session.domain.ledger.clear()
 session.buy_battery()
 enter_repair_workspace()
 if not await _capture_perform("diagnose", {"tool": "meter", "target": "phone"}):
  get_tree().quit(1)
  return
 if not await _capture_perform("remove_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "tray"}):
  get_tree().quit(1)
  return
 assert(session.domain.order["cover_removed"])
 await _capture_frame(output.path_join("repair_opened.png"))
 var sequence_ok: bool = true
 for index in range(8):
  if sequence_ok: sequence_ok = await _capture_perform("remove_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "tray"})
 if sequence_ok: sequence_ok = await _capture_perform("disconnect_flex", {"tool": "spudger", "part": "flex_cable", "target": "tray"})
 if sequence_ok: sequence_ok = await _capture_perform("remove_battery", {"tool": "spudger", "part": "battery", "target": "tray"})
 if not sequence_ok:
  push_error("Repair capture could not reach battery-removed state")
  get_tree().quit(1)
  return
 workspace.rebuild_from_state()
 assert(session.domain.order["battery_removed"] and session.domain.order["cover_removed"])
 await _capture_frame(output.path_join("repair_battery_removed.png"))
 sequence_ok = await _capture_perform("install_battery", {"tool": "tweezers", "part": "replacement_battery", "family": RepairDomain.FAMILY_ID, "target": "phone"})
 if sequence_ok: sequence_ok = await _capture_perform("connect_flex", {"tool": "spudger", "part": "flex_cable", "target": "connector"})
 for index in range(8):
  if sequence_ok: sequence_ok = await _capture_perform("tighten_screw", {"tool": "ph000", "index": index, "rotation": PI * 2.0, "target": "phone"})
 if sequence_ok: sequence_ok = await _capture_perform("replace_cover", {"tool": "plastic_pick", "part": "back_cover", "target": "phone"})
 if sequence_ok: sequence_ok = await _capture_perform("quality_test", {"tool": "meter", "target": "phone"})
 if not sequence_ok:
  push_error("Repair capture could not reach reassembled state")
  get_tree().quit(1)
  return
 workspace.rebuild_from_state()
 assert(session.domain.order["qc_passed"] and not session.domain.order["cover_removed"])
 await _capture_frame(output.path_join("repair_reassembled_qc.png"))
 print("CAPTURE repair: three rendered repair states saved to ", output)
 get_tree().quit(0)

func _capture_perform(action: String, payload: Dictionary) -> bool:
 var succeeded: bool = session.perform(action, payload)
 if succeeded:
  workspace.rebuild_from_state()
  await get_tree().process_frame
 return succeeded

func _capture_frame(path: String) -> void:
 await get_tree().create_timer(0.45).timeout
 await RenderingServer.frame_post_draw
 var result: int = get_viewport().get_texture().get_image().save_png(path)
 if result != OK: push_error("Capture failed: " + path)
 else: print("CAPTURE ", path, " ", result)
