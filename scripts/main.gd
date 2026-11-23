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
var inspection: bool = false
var ready_for_play: bool = false
var bench_destination: Vector3
var shop_pose: Dictionary
func _ready() -> void:
 _lighting()
 hud = ShopHUD.new()
 add_child(hud)
 environment = ShopEnvironment.new()
 add_child(environment)
 if not environment.build():
  return
 phone = PhoneInspection.new()
 add_child(phone)
 if not phone.build():
  return
 phone.hide()
 navigation = ShopNavigation.new()
 add_child(navigation)
 camera = ShopOrbitCamera.new()
 add_child(camera)
 camera.current = true
 var floor_center := environment.floor_bounds.get_center()
 floor_center.y = environment.floor_y + 0.5
 camera.configure(floor_center, maxf(environment.floor_bounds.size.x, environment.floor_bounds.size.z) * 0.57)
 gestures = ShopGestures.new()
 add_child(gestures)
 gestures.tapped.connect(_tap)
 gestures.orbited.connect(camera.orbit)
 gestures.zoomed.connect(camera.zoom)
 hud.bench_requested.connect(_bench_action)
 hud.back_requested.connect(exit_inspection)
 hud.motion_changed.connect(_set_reduced_motion)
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
 customer.arrived.connect(func(): customer.talk = true; hud.show_status("talk"))
 var customer_destination := navigation.nearest_reachable(environment.counter + Vector3(0, 0, 0.95), customer.position)
 customer.follow(navigation.route(customer.position, customer_destination, player.position))
 customer.blocked.connect(func(): customer.follow(navigation.route(customer.position, customer_destination, player.position)))
 player.blocked.connect(_reroute_player)
 hud.show_status("waiting")
 ready_for_play = true
 foundation_ready.emit()
 if "--capture" in OS.get_cmdline_user_args():
  _capture()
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
 if not ready_for_play or inspection:
  return
 var near_bench: bool = player.position.distance_to(bench_destination) < 0.7
 if near_bench != hud.action.has_meta("near_bench"):
  if near_bench:
   hud.action.set_meta("near_bench", true)
  else:
   hud.action.remove_meta("near_bench")
  hud.refresh()
func _tap(screen: Vector2) -> void:
 if not ready_for_play or inspection:
  return
 var ray_from := camera.project_ray_origin(screen)
 var ray_end := ray_from + camera.project_ray_normal(screen) * 150.0
 var query := PhysicsRayQueryParameters3D.create(ray_from, ray_end, 1)
 var hit := get_world_3d().direct_space_state.intersect_ray(query)
 if hit.is_empty():
  hud.show_status("blocked")
  return
 var point: Vector3 = hit.position
 if point.distance_to(environment.bench) < 1.3 and player.position.distance_to(bench_destination) < 0.8:
  enter_inspection()
  return
 _walk_to(point)
func _walk_to(point: Vector3) -> void:
 var path := navigation.route(player.position, point, customer.position)
 if path.is_empty():
  hud.show_status("blocked")
 else:
  player.follow(path)
func _bench_action() -> void:
 if not ready_for_play:
  return
 if player.position.distance_to(bench_destination) < 0.7:
  enter_inspection()
 else:
  _walk_to(bench_destination)
  hud.show_status("approach")
func enter_inspection() -> void:
 if inspection:
  return
 inspection = true
 shop_pose = {"target": camera.target, "yaw": camera.yaw, "pitch": camera.pitch, "distance": camera.distance, "min": camera.min_distance, "max": camera.max_distance}
 phone.show()
 camera.configure(phone.center, phone.radius, true)
 player.set_physics_process(false)
 customer.set_physics_process(false)
 hud.phone_mode = true
 hud.show_status("phone")
func exit_inspection() -> void:
 if not inspection:
  return
 inspection = false
 phone.hide()
 camera.target = shop_pose.target
 camera.yaw = shop_pose.yaw
 camera.pitch = shop_pose.pitch
 camera.distance = shop_pose.distance
 camera.min_distance = shop_pose.min
 camera.max_distance = shop_pose.max
 camera.near = 0.05
 camera.far = 180.0
 camera.inspection = false
 camera._update_pose()
 player.set_physics_process(true)
 customer.set_physics_process(true)
 hud.phone_mode = false
 hud.show_status("talk" if customer.talk else "waiting")
func _capture() -> void:
 get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
 get_tree().root.content_scale_size = Vector2i(720, 1280)
 var output: String = "res://tools/capture/output"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="):
   output = arg.trim_prefix("--capture-dir=")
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

func _set_reduced_motion(value: bool) -> void:
 camera.reduced_motion = value
 if player != null:
  player.reduced_motion = value
 if customer != null:
  customer.reduced_motion = value

func _reroute_player() -> void:
 if not player.route_points.is_empty():
  var destination: Vector3 = player.route_points[-1]
  player.follow(navigation.route(player.position, destination, customer.position))
