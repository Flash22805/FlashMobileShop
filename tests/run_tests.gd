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
 var scene := load("res://scenes/main.tscn") as PackedScene
 if scene != null and ResourceLoader.exists("res://assets/models/shop.glb"):
  var main := scene.instantiate()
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
   main._bench_action()
   for frame in range(900):
    await physics_frame
    if main.player.route_points.is_empty():
     break
   check(main.player.position.distance_to(main.bench_destination) < 0.7, "Player physically reaches workbench")
   check(main.player.position.distance_to(main.customer.position) > 0.5, "Player and NPC remain separated")
   var saved: Vector3 = main.camera.position
   main.enter_inspection()
   check(main.inspection and main.phone.visible, "Phone inspection shows imported parts")
   main.exit_inspection()
   check(not main.inspection and main.camera.position.is_equal_approx(saved), "Back restores shop camera")
  main.queue_free()
  await process_frame
 print("TEST RESULT: ", checks, " checks, ", failures, " failures")
 quit(0 if failures == 0 else 1)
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
