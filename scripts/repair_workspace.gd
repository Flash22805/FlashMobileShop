class_name RepairWorkspace
extends Node3D

signal hint_changed(message_key: String)

const DRAG_THRESHOLD: float = 14.0
const HIT_RADIUS: float = 48.0
const SCREW_HIT_RADIUS: float = 48.0
const SCREW_TURN: float = PI * 1.65

var phone: PhoneInspection
var environment: ShopEnvironment
var camera: ShopOrbitCamera
var controller: RepairController
var active: bool = false
var busy: bool = false
var selected_tool: String = ""
var pointer_candidate: Dictionary = {}
var pointer_kind: String = ""
var pointer_index: int = -1
var pointer_origin: Vector2 = Vector2.ZERO
var pointer_last: Vector2 = Vector2.ZERO
var pointer_dragging: bool = false
var screw_rotation: float = 0.0
var screw_last_angle: float = 0.0
var generation: int = 0
var drag_transform: Transform3D
var tool_homes: Dictionary = {}
var probe_homes: Dictionary = {}
var action_tween: Tween
var tool_nodes: Dictionary = {}
var clamp_nodes: Array[MeshInstance3D] = []
var hidden_source_tools: Array[MeshInstance3D] = []
var shop_visibility: Dictionary = {}
var shop_transforms: Dictionary = {}
var replacement_battery: Node3D
var wrong_battery: Node3D
var incorrect_tag: Label3D
var original_part_transforms: Dictionary = {}
var connector_home: Vector3 = Vector3.ZERO
var tray_center: Vector3 = Vector3(2.38, 1.055, -3.42)
var phone_home_bounds: AABB
var guidance: RepairGuidance
var focused_screw: int = -1
var camera_aspect_scale: float = 1.0
var original_zoom_bounds: Array[float] = []

func build(phone_view: PhoneInspection, shop: ShopEnvironment, view_camera: ShopOrbitCamera, session: RepairController) -> void:
 phone = phone_view
 environment = shop
 camera = view_camera
 controller = session
 if not controller.order_selection_will_change.is_connected(abort_in_flight):
  controller.order_selection_will_change.connect(abort_in_flight)
 var layer := CanvasLayer.new()
 layer.layer = 0
 add_child(layer)
 guidance = RepairGuidance.new()
 guidance.workspace = self
 layer.add_child(guidance)
 get_viewport().size_changed.connect(_resize_camera)
 for mesh in environment.meshes: shop_visibility[mesh.get_path()] = mesh.visible
 _build_tools()
 # Preserve the original detailed phone and holder.

func enter() -> void:
 original_zoom_bounds = [camera.min_orthographic_size, camera.max_orthographic_size]
 phone.reset_parts_to_authored_pose()
 active = true
 busy = false
 selected_tool = ""
 for mesh in environment.meshes:
  shop_visibility[mesh.get_path()] = mesh.visible
  shop_transforms[mesh.get_path()] = mesh.global_transform
 _set_shop_focus(true)
 _focus_support()
 _show_tools(true)
 for clamp in clamp_nodes: clamp.visible = true
 phone.enter_repair_pose(_mat_center() + Vector3(-0.22, 0, 0), _mat_surface())
 phone.show()
 _ground_node(phone)
 phone._refresh_bounds()
 _cache_part_transforms()
 _position_camera()
 _layout_tools()
 rebuild_from_state()
 hint_changed.emit("repair_select_tool")

func exit() -> void:
 abort_in_flight()
 if active:
  camera.min_orthographic_size = original_zoom_bounds[0]
  camera.max_orthographic_size = original_zoom_bounds[1]
 generation += 1
 if action_tween != null and action_tween.is_running(): action_tween.kill()
 action_tween = null
 if controller != null: controller.cancel_pending()
 busy = false
 active = false
 focused_screw = -1
 if guidance != null: guidance.hide()
 selected_tool = ""
 pointer_candidate.clear()
 pointer_dragging = false
 _show_tools(false)
 for clamp in clamp_nodes: clamp.visible = false
 _set_shop_focus(false)
 if replacement_battery != null:
  replacement_battery.visible = false
  var source_battery: Node3D = phone.find_part("Battery")
  if source_battery != null: replacement_battery.transform = source_battery.transform
 if wrong_battery != null:
  wrong_battery.visible = false
  var source_battery: Node3D = phone.find_part("Battery")
  if source_battery != null: wrong_battery.transform = source_battery.transform
 phone.reset_parts_to_authored_pose()
 phone.enter_inspection_pose()
 phone.hide()

func rebuild_from_state() -> void:
 if phone == null or controller == null or phone.parts.is_empty(): return
 var state: Dictionary = controller.domain.order
 if state.is_empty():
  for part in ["BackCover", "Battery", "FlexCable"]: _restore_part(part)
  for index in range(8): _restore_part("Screw_%02d" % index)
  return
 var phase: String = str(state.get("phase", ""))
 var removed_mask: int = int(state.get("removed_screws", 0))
 var tightened_mask: int = int(state.get("tightened_screws", 0))
 _restore_part("BackCover")
 if bool(state.get("cover_removed", false)):
  _park("BackCover", _tray_point(0))
 for index in range(8):
  var screw_name: String = "Screw_%02d" % index
  _restore_part(screw_name)
  var removed: bool = (removed_mask & (1 << index)) != 0
  var tightened: bool = (tightened_mask & (1 << index)) != 0
  if removed and not tightened and bool(state.get("cover_removed", false)):
   _park(screw_name, _screw_tray_point(index))
 _restore_part("FlexCable")
 if not bool(state.get("flex_connected", true)):
  _park("FlexCable", _tray_point(2))
  phone.find_part("FlexCable").rotate_y(PI / 2.0)
 _restore_part("Battery")
 var original_battery: Node3D = phone.find_part("Battery")
 if bool(state.get("battery_installed", false)):
  _park("Battery", _tray_point(3))
 else:
  if bool(state.get("battery_removed", false)): _park("Battery", _tray_point(3))
 _update_battery_variants(state)
 focused_screw = pending_screw()

func handle_pointer_event(event: InputEvent) -> bool:
 if not active or busy or get_tree().paused: return false
 if not pointer_candidate.is_empty():
  if event is InputEventScreenTouch and event.pressed and (pointer_kind != "touch" or event.index != pointer_index): return true
  if event is InputEventScreenTouch and not event.pressed and (pointer_kind != "touch" or event.index != pointer_index): return true
  if event is InputEventScreenDrag and (pointer_kind != "touch" or event.index != pointer_index): return true
  if event is InputEventMouseButton and pointer_kind != "mouse": return true
  if event is InputEventMouseMotion and pointer_kind != "mouse": return true
 if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
  if event.pressed:
   var handled: bool = _pointer_down(event.position)
   if handled: pointer_kind = "mouse"
   return handled
  if not pointer_candidate.is_empty():
   _pointer_up(event.position)
   return true
 if event is InputEventScreenTouch:
  if event.canceled:
   cancel_pointer()
   return true
  if event.pressed:
   var handled: bool = _pointer_down(event.position)
   if handled:
    pointer_kind = "touch"
    pointer_index = event.index
   return handled
  if not pointer_candidate.is_empty():
   _pointer_up(event.position)
   return true
 if event is InputEventMouseMotion and not pointer_candidate.is_empty():
  _pointer_move(event.position)
  return true
 if event is InputEventScreenDrag and not pointer_candidate.is_empty():
  _pointer_move(event.position)
  return true
 return false

func cancel_pointer() -> void:
 if not pointer_candidate.is_empty():
  var node: Node3D = pointer_candidate.get("node")
  if is_instance_valid(node): node.global_transform = drag_transform
 pointer_candidate.clear()
 pointer_kind = ""
 pointer_index = -1
 pointer_dragging = false
 screw_rotation = 0.0

func _pointer_down(screen: Vector2) -> bool:
 if not pointer_candidate.is_empty(): return true
 var candidate: Dictionary = _candidate_at(screen)
 if candidate.is_empty(): return false
 pointer_candidate = candidate
 drag_transform = candidate["node"].global_transform
 pointer_kind = ""
 pointer_origin = screen
 pointer_last = screen
 pointer_dragging = false
 screw_rotation = 0.0
 if str(candidate.get("kind", "")) == "screw":
  focused_screw = int(candidate["index"])
  var center: Vector2 = guidance.wheel_center() if candidate.get("assisted", false) else camera.unproject_position(candidate["node"].global_position)
  screw_last_angle = atan2(screen.y - center.y, screen.x - center.x)
  if candidate.get("assisted", false): pointer_candidate["wheel_tracking"] = screen.distance_to(center) >= 70 and screen.distance_to(center) <= 130
 return true

func _pointer_move(screen: Vector2) -> void:
 if pointer_candidate.is_empty(): return
 pointer_dragging = pointer_dragging or pointer_origin.distance_to(screen) >= DRAG_THRESHOLD
 if pointer_dragging and str(pointer_candidate.get("kind", "")) == "screw":
  var center: Vector2 = guidance.wheel_center() if pointer_candidate.get("assisted", false) else camera.unproject_position(pointer_candidate["node"].global_position)
  var angle: float = atan2(screen.y - center.y, screen.x - center.x)
  if pointer_candidate.get("assisted", false):
   var on_ring: bool = screen.distance_to(center) >= 70 and screen.distance_to(center) <= 130
   if not on_ring or not pointer_candidate.get("wheel_tracking", false):
    screw_rotation = 0.0
    screw_last_angle = angle
    pointer_candidate["wheel_tracking"] = on_ring
    pointer_last = screen
    return
  var delta: float = wrapf(angle - screw_last_angle, -PI, PI)
  screw_last_angle = angle
  # A straight stroke through the center has an undefined angle; it is not a turn.
  if absf(delta) > PI * 0.6 or screen.distance_to(center) < 4.0:
   screw_rotation = 0.0
   pointer_last = screen
   return
  screw_rotation += delta
  var screw: Node3D = pointer_candidate["node"]
  screw.rotation.y += delta
 elif pointer_dragging:
  var node: Node3D = pointer_candidate["node"]
  var ray_origin: Vector3 = camera.project_ray_origin(screen)
  var ray_normal: Vector3 = camera.project_ray_normal(screen)
  var held_meter: bool = pointer_candidate.get("tool", "") == "meter"
  var drag_height: float = _mat_surface() + 0.001
  if held_meter:
   var bounds: AABB = _world_bounds(node)
   drag_height = phone_home_bounds.end.y + 0.02 + node.global_position.y - bounds.position.y
  var point: Variant = Plane(Vector3.UP, drag_height).intersects_ray(ray_origin, ray_normal)
  if point != null:
   var middle: Vector3 = _mat_center()
   node.global_position = Vector3(clampf(point.x, middle.x - 0.57, middle.x + 0.57), point.y, clampf(point.z, middle.z - 0.55, middle.z + 0.61))
   if not held_meter: _ground_node(node)
 pointer_last = screen

func _pointer_up(screen: Vector2) -> void:
 var candidate: Dictionary = pointer_candidate.duplicate()
 var moving: Node3D = candidate.get("node")
 if is_instance_valid(moving): moving.global_transform = drag_transform
 var was_dragging: bool = pointer_dragging or pointer_origin.distance_to(screen) >= DRAG_THRESHOLD
 var rotation_amount: float = absf(screw_rotation)
 pointer_candidate.clear()
 pointer_kind = ""
 pointer_index = -1
 pointer_dragging = false
 screw_rotation = 0.0
 var kind: String = str(candidate.get("kind", ""))
 if kind == "tool":
  var tool: String = str(candidate.get("tool", ""))
  if was_dragging and tool == "meter" and _near_phone(screen):
   selected_tool = tool
   _start_action("diagnose" if str(controller.domain.order.get("phase", "")) == "diagnose" else "quality_test", {"tool": tool, "target": "phone"}, tool_nodes.get(tool), phone.center)
  else:
   if not was_dragging:
    selected_tool = tool
    _highlight_tools()
    hint_changed.emit("tool_selected")
   elif tool in ["meter"]:
    hint_changed.emit("drop_on_phone")
  return
 if kind == "screw":
  if not was_dragging or rotation_amount < (RepairGuidance.WHEEL_TURN if candidate.get("assisted", false) else SCREW_TURN):
   hint_changed.emit("turn_screw")
   return
  var index: int = int(candidate.get("index", -1))
  var phase: String = str(controller.domain.order.get("phase", ""))
  var action: String = "tighten_screw" if phase == "tighten_screws" else "remove_screw"
  var payload := {"tool": selected_tool, "index": index, "rotation": rotation_amount, "target": "phone" if action == "tighten_screw" else "tray"}
  _start_action(action, payload, candidate.get("node") as Node3D, _screw_tray_point(index) if action == "remove_screw" else candidate["home"])
  return
 if kind in ["part", "replacement", "wrong_battery"]:
  if not was_dragging:
   hint_changed.emit("drag_part")
   return
  _dispatch_part_drag(candidate, screen)

func _part_drag_spec(candidate: Dictionary) -> Dictionary:
 var phase: String = str(controller.domain.order.get("phase", ""))
 var kind: String = str(candidate.get("part", ""))
 var action: String = ""
 var target: String = ""
 var dest: Vector3 = Vector3.ZERO
 var payload_part: String = kind
 var family: String = ""
 match kind:
  "back_cover":
   if phase == "replace_cover":
    action = "replace_cover"
    target = "phone"
    dest = candidate.get("home", phone.center)
   else:
    action = "remove_cover"
    target = "tray"
    dest = _tray_point(0)
  "flex_cable":
   if phase == "disconnect_flex":
    action = "disconnect_flex"
    target = "tray"
    dest = _tray_point(2)
   else:
    action = "connect_flex"
    target = "connector"
    dest = _connector_position()
  "battery":
   action = "remove_battery"
   target = "tray"
   dest = _tray_point(3)
  "replacement_battery", "wrong_family_battery":
   action = "install_battery"
   target = "phone"
   dest = original_part_transforms["Battery"].origin
   payload_part = "replacement_battery"
   family = RepairDomain.FAMILY_ID if kind == "replacement_battery" else "astra_one_xl"
  _:
   return {}
 var payload := {"tool": selected_tool, "part": payload_part, "target": target}
 if not family.is_empty(): payload["family"] = family
 return {"action": action, "payload": payload, "destination": dest, "rect": phone_drop_rect() if target == "phone" else drop_rect(dest, 46.0 if target == "connector" else 64.0)}

func _dispatch_part_drag(candidate: Dictionary, screen: Vector2) -> void:
 var spec: Dictionary = _part_drag_spec(candidate)
 if spec.is_empty(): return
 var target: String = spec["payload"]["target"]
 if not spec["rect"].has_point(screen):
  hint_changed.emit("drop_in_tray" if target == "tray" else "drop_on_phone")
  return
 _start_action(spec["action"], spec["payload"], candidate.get("node") as Node3D, spec["destination"])

func _start_action(action: String, payload: Dictionary, moving_node: Node3D, destination: Vector3) -> void:
 if not controller.prepare_action(action, payload): return
 busy = true
 generation += 1
 var ticket: int = generation
 var tween := create_tween()
 action_tween = tween
 tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
 # Meter stays on the bench. Only its two real probe meshes contact the phone.
 if action in ["diagnose", "quality_test"] and tool_nodes.has("meter"):
  var meter_node: Node3D = tool_nodes["meter"]
  var offset: float = -0.018
  for child in meter_node.get_children():
   if "probe" in str(child.name).to_lower():
    probe_homes[child] = child.transform
    tween.parallel().tween_property(child, "global_position", phone.center + Vector3(offset, 0.04, 0), 0.16)
    offset += 0.036
  tween.tween_interval(0.15)
 elif moving_node != null:
  tween.tween_property(moving_node, "global_position", destination, 0.12 if camera.reduced_motion else 0.3)
 else:
  tween.tween_interval(0.1)
 tween.tween_callback(_finish_action.bind(ticket))

func _finish_action(ticket: int) -> void:
 if ticket != generation: return
 _restore_tools()
 action_tween = null
 busy = false
 if controller.commit_pending():
  rebuild_from_state()
  hint_changed.emit("repair_step_updated")

func _candidate_at(screen: Vector2) -> Dictionary:
 var state: Dictionary = controller.domain.order
 if state.is_empty(): return {}
 var pending: int = pending_screw()
 if pending >= 0:
  var nearest_screw: Dictionary = {}
  var best_distance: float = INF
  for index in range(8):
   if not screw_pending(index): continue
   var screw: Node3D = phone.find_part("Screw_%02d" % index)
   var distance: float = _screen_distance(screen, screw.global_position)
   if distance <= SCREW_HIT_RADIUS and distance < best_distance:
    best_distance = distance
    nearest_screw = screw_candidate(index)
  # Exact head preserves direct gestures; the visible wheel precedes expanded hits.
  if best_distance <= 24.0: return nearest_screw
  if guidance.wheel_hit(screen):
   var result: Dictionary = screw_candidate(focused_screw if screw_pending(focused_screw) else pending)
   result["assisted"] = true
   return result
  if not nearest_screw.is_empty(): return nearest_screw
 var candidates: Array[Dictionary] = []
 for tool_name in tool_nodes:
  var tool_node: Node3D = tool_nodes[tool_name]
  if tool_node.is_visible_in_tree(): candidates.append({"kind": "tool", "tool": str(tool_name), "node": tool_node})
 var opened: bool = bool(state.get("cover_removed", false))
 for name in ["BackCover", "FlexCable", "Battery"]:
  var part: Node3D = phone.find_part(name)
  if part == null or not part.is_visible_in_tree(): continue
  if not opened and name != "BackCover": continue
  var kind: String = {"BackCover": "back_cover", "FlexCable": "flex_cable", "Battery": "battery"}[name]
  candidates.append({"kind": "part", "part": kind, "node": part, "home": original_part_transforms[name].origin})
 if opened:
  for index in range(8):
   var screw: Node3D = phone.find_part("Screw_%02d" % index)
   if screw != null and screw.is_visible_in_tree() and screw_pending(index):
    candidates.append({"kind": "screw", "index": index, "node": screw, "home": original_part_transforms[str(screw.name)].origin})
 if replacement_battery != null and replacement_battery.is_visible_in_tree() and not bool(state.get("battery_installed", false)):
  candidates.append({"kind": "replacement", "part": "replacement_battery", "node": replacement_battery})
 if wrong_battery != null and wrong_battery.is_visible_in_tree():
  candidates.append({"kind": "wrong_battery", "part": "wrong_family_battery", "node": wrong_battery})
 var nearest: Dictionary = {}
 var best: float = INF
 for candidate in candidates:
  var node: Node3D = candidate["node"]
  var distance: float = _screen_distance(screen, node.global_position)
  var tolerance: float = SCREW_HIT_RADIUS if candidate["kind"] == "screw" else HIT_RADIUS
  var score: float = distance
  if distance > tolerance:
   if candidate["kind"] == "screw": continue
   var rect: Rect2 = _projected_bounds(node)
   if not rect.grow(12.0).has_point(screen): continue
   score = tolerance + screen.distance_to(rect.get_center()) * 0.1
  if score < best:
   best = score
   nearest = candidate
 return nearest

func _screen_distance(screen: Vector2, world: Vector3) -> float:
 if camera.is_position_behind(world): return INF
 return camera.unproject_position(world).distance_to(screen)

func _near_phone(screen: Vector2) -> bool:
 return phone_drop_rect().has_point(screen)

func _near_part(screen: Vector2, position: Vector3, tolerance: float) -> bool:
 return not camera.is_position_behind(position) and camera.unproject_position(position).distance_to(screen) <= tolerance

func _near_tray(screen: Vector2) -> bool:
 return _near_part(screen, tray_center, 125.0)

func _connector_position() -> Vector3:
 if connector_home != Vector3.ZERO: return connector_home
 if phone == null or phone.model == null: return phone.center if phone != null else Vector3.ZERO
 var connector: Node = phone.model.find_child("FlexConnector", true, false)
 if connector is Node3D: return (connector as Node3D).global_position
 return phone.find_part("FlexCable").global_position if phone.find_part("FlexCable") != null else phone.center

func abort_in_flight() -> void:
 cancel_pointer()
 _restore_tools()
 generation += 1
 if action_tween != null and action_tween.is_running(): action_tween.kill()
 action_tween = null
 busy = false
 pointer_candidate.clear()
 pointer_kind = ""
 pointer_index = -1
 pointer_dragging = false
 if controller != null: controller.cancel_pending()
 if active: rebuild_from_state()

func _mat_mesh() -> MeshInstance3D:
 return _find_shop_mesh("RepairMat")

func _mat_center() -> Vector3:
 var mat: MeshInstance3D = _mat_mesh()
 if mat == null: return environment.bench
 var center: Vector3 = mat.global_position
 center.y = _mat_surface()
 return center

func _mat_surface() -> float:
 var mat: MeshInstance3D = _mat_mesh()
 if mat == null: return environment.bench.y
 return ShopEnvironment.mesh_bounds(mat).end.y

func _position_camera() -> void:
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera_aspect_scale = 1.0
 camera.size = 2.25
 _resize_camera()
 camera.target = _mat_center() + Vector3(0, 0, 0.06)
 camera.inspection = true
 camera.near = 0.01
 camera.far = 5.0
 camera.yaw = 0.0
 camera.pitch = 1.42
 camera.min_distance = 0.8
 camera.max_distance = 2.5
 camera.distance = 1.8
 camera._update_pose()
 tray_center = _tray_point(0)

func _resize_camera() -> void:
 if not active: return
 var viewport_size: Vector2 = get_viewport().get_visible_rect().size
 if viewport_size.x <= 0.0 or viewport_size.y <= 0.0: return
 # Keep the authored 720x1280 horizontal framing as expand adds vertical space.
 # Rescale the current zoom too, so resizing preserves the player's zoom level.
 var aspect_scale: float = maxf(1.0, (viewport_size.y / viewport_size.x) / (1280.0 / 720.0))
 camera.min_orthographic_size = 1.9 * aspect_scale
 camera.max_orthographic_size = 2.5 * aspect_scale
 camera.size = clampf(camera.size / camera_aspect_scale * aspect_scale, camera.min_orthographic_size, camera.max_orthographic_size)
 camera_aspect_scale = aspect_scale

func _layout_tools() -> void:
 var index: int = 0
 for key in tool_nodes:
  var node: Node3D = tool_nodes[key]
  node.scale = Vector3.ONE * 1.5
  node.global_position = _mat_center() + Vector3(-0.46 + index * 0.23, 0, -0.43)
  node.rotation.y = -PI / 2.0 if key == "tweezers" else 0.0
  if key == "tweezers": node.global_position.x -= 0.03
  _ground_node(node)
  tool_homes[key] = node.global_transform
  index += 1

func _highlight_tools() -> void:
 for key in tool_nodes:
  var node: Node3D = tool_nodes[key]
  for child in node.find_children("*", "MeshInstance3D", true, false):
   var material: StandardMaterial3D = child.material_override as StandardMaterial3D
   if material == null:
    var authored: StandardMaterial3D = child.get_active_material(0) as StandardMaterial3D
    if authored != null:
     material = authored.duplicate()
     child.material_override = material
   if material != null:
    material.emission_enabled = key == selected_tool
    material.emission = Color("409bff")
    material.emission_energy_multiplier = 0.35
  node.scale = Vector3.ONE * (1.62 if key == selected_tool else 1.5)
  if active: _ground_node(node)

func _restore_tools() -> void:
 for key in tool_homes:
  tool_nodes[key].global_transform = tool_homes[key]
 for probe in probe_homes:
  if is_instance_valid(probe): probe.transform = probe_homes[probe]
 probe_homes.clear()
 _highlight_tools()

func _cache_part_transforms() -> void:
 original_part_transforms.clear()
 connector_home = Vector3.ZERO
 connector_home = _connector_position()
 for name in ["BackCover", "FlexCable", "Battery"]:
  var part: Node3D = phone.find_part(name)
  if part != null: original_part_transforms[name] = part.global_transform
 for index in range(8):
  var name: String = "Screw_%02d" % index
  var part: Node3D = phone.find_part(name)
  if part != null: original_part_transforms[name] = part.global_transform
 phone_home_bounds = _world_bounds(phone.find_part("BackCover"))
 if replacement_battery != null:
  replacement_battery.queue_free()
  replacement_battery = null
 if wrong_battery != null:
  wrong_battery.queue_free()
  wrong_battery = null
 _make_battery_variants()

func _restore_part(name: String) -> void:
 var part: Node3D = phone.find_part(name)
 if part != null and original_part_transforms.has(name):
  part.global_transform = original_part_transforms[name]
  part.visible = true

func _park(name: String, point: Vector3) -> void:
 var part: Node3D = phone.find_part(name)
 if part == null: return
 part.visible = true
 part.global_position = point
 _ground_node(part)

func _screw_tray_point(index: int) -> Vector3:
 return _mat_center() + Vector3(0.04 + (index % 2) * 0.10, 0.04, -0.22 + (index / 2) * 0.12)

func _tray_point(index: int) -> Vector3:
 var offsets: Array[Vector3] = [Vector3(0.37, 0.045, 0), Vector3(0.08, 0.045, 0), Vector3(0.30, 0.045, 0.31), Vector3(-0.39, 0.045, 0.47), Vector3(-0.03, 0.045, 0.47), Vector3(0.33, 0.045, 0.47)]
 return _mat_center() + offsets[clampi(index, 0, 5)]

func _update_battery_variants(state: Dictionary) -> void:
 if replacement_battery == null or wrong_battery == null: return
 var inventory_count: int = int(controller.domain.inventory.get(RepairDomain.BATTERY_ID, 0))
 var installed: bool = bool(state.get("battery_installed", false))
 var order_id: String = str(state.get("id", ""))
 var available_to_selected: bool = inventory_count > 0
 if controller.is_queue_adapter():
  available_to_selected = controller.reserved_for(order_id)
 var battery_home: Vector3 = original_part_transforms["Battery"].origin
 replacement_battery.visible = installed or available_to_selected
 for tag in replacement_battery.find_children("*", "Label3D", true, false): tag.visible = not installed
 replacement_battery.global_position = battery_home if installed else _tray_point(4)
 wrong_battery.visible = active
 wrong_battery.global_position = _tray_point(5)
 if not installed: _ground_node(replacement_battery)
 _ground_node(wrong_battery)

func _make_battery_variants() -> void:
 var source: Node3D = phone.find_part("Battery")
 if source == null or source.get_parent() == null: return
 replacement_battery = source.duplicate() as Node3D
 replacement_battery.name = "ReplacementBattery_AstraOne"
 source.get_parent().add_child(replacement_battery)
 replacement_battery.transform = source.transform
 replacement_battery.visible = false
 var correct_mat := StandardMaterial3D.new()
 correct_mat.albedo_color = Color("50c99a")
 correct_mat.metallic = 0.36
 correct_mat.roughness = 0.34
 replacement_battery.material_override = correct_mat
 wrong_battery = source.duplicate() as Node3D
 wrong_battery.name = "WrongFamilyBattery_AstraXL"
 source.get_parent().add_child(wrong_battery)
 wrong_battery.transform = source.transform
 wrong_battery.scale = source.scale * Vector3(0.84, 1.08, 0.9)
 wrong_battery.visible = false
 var wrong_mat := StandardMaterial3D.new()
 wrong_mat.albedo_color = Color("da625d")
 wrong_mat.metallic = 0.24
 wrong_mat.roughness = 0.5
 wrong_battery.material_override = wrong_mat
 incorrect_tag = Label3D.new()
 incorrect_tag.text = "ASTRA XL"
 incorrect_tag.font_size = 32
 incorrect_tag.modulate = Color("ffdbd7")
 incorrect_tag.position = Vector3(0, 0.018, 0)
 incorrect_tag.pixel_size = 0.00045
 wrong_battery.add_child(incorrect_tag)
 _configure_family_tag(incorrect_tag, "ASTRA XL", Color("ffdbd7"))
 var correct_tag := Label3D.new()
 replacement_battery.add_child(correct_tag)
 _configure_family_tag(correct_tag, "ASTRA ONE", Color("ddfff0"))

func _build_tools() -> void:
 var scene: PackedScene = load("res://assets/models/repair_tools.glb")
 var imported: Node3D = scene.instantiate()
 var names: Dictionary = {"ph000": "ToolPH000", "spudger": "ToolSpudger", "plastic_pick": "ToolPlasticPick", "tweezers": "ToolTweezers", "meter": "ToolMeter"}
 for key in names:
  var original: Node3D = imported.find_child(names[key], true, false)
  var visual: Node3D = original.duplicate()
  add_child(visual)
  visual.transform = Transform3D.IDENTITY
  visual.visible = false
  tool_nodes[key] = visual
 imported.free()

func _build_clamps() -> void:
 var source: MeshInstance3D = _find_shop_mesh("Mat_compartmentRim")
 if source == null: return
 var phone_center: Vector3 = _mat_center()
 var jaw_material := StandardMaterial3D.new()
 jaw_material.albedo_color = Color("97aebf")
 jaw_material.metallic = 0.64
 jaw_material.roughness = 0.31
 for side in [-1.0, 1.0]:
  var jaw := MeshInstance3D.new()
  jaw.name = "RepairClampJaw"
  jaw.mesh = source.mesh
  jaw.material_override = jaw_material
  jaw.scale = Vector3(0.45, 2.2, 0.85)
  jaw.position = Vector3(phone_center.x + side * PhoneInspection.REPAIR_SCALE * 0.078, _mat_surface() + 0.052, phone_center.z)
  jaw.visible = false
  add_child(jaw)
  clamp_nodes.append(jaw)

func _find_shop_mesh(exact_name: String) -> MeshInstance3D:
 for mesh in environment.meshes:
  if str(mesh.name).to_lower() == exact_name.to_lower(): return mesh
 return null

func _show_tools(show_tools: bool) -> void:
 for node in tool_nodes.values(): node.visible = show_tools
 for source in hidden_source_tools:
  if is_instance_valid(source): source.visible = not show_tools

func _set_shop_focus(focused: bool) -> void:
 for mesh in environment.meshes:
  if not is_instance_valid(mesh): continue
  if focused:
   var name: String = str(mesh.name).to_lower()
   mesh.visible = "floor" in name or "porcelain" in name or "grout" in name or "repairdesk_walnuttop" in name or "repairdesk_steelleg" in name or "repairdesk_drawer" in name or "repairmat" in name
  else:
   var path: NodePath = mesh.get_path()
   if shop_visibility.has(path): mesh.visible = bool(shop_visibility[path])
   if shop_transforms.has(path): mesh.global_transform = shop_transforms[path]

func _notification(what: int) -> void:
 if active and what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
  abort_in_flight()

func _process(_delta: float) -> void:
 if busy and controller != null and controller.pending_action.is_empty(): abort_in_flight()

func _projected_bounds(node: Node3D) -> Rect2:
 var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
 if node is MeshInstance3D: meshes.append(node)
 var result: Rect2 = Rect2(camera.unproject_position(node.global_position), Vector2.ZERO)
 for mesh in meshes:
  var bounds: AABB = ShopEnvironment.mesh_bounds(mesh)
  for x in [bounds.position.x, bounds.end.x]:
   for y in [bounds.position.y, bounds.end.y]:
    for z in [bounds.position.z, bounds.end.z]:
     result = result.expand(camera.unproject_position(Vector3(x,y,z)))
 return result

func _world_bounds(node: Node3D) -> AABB:
 var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
 if node is MeshInstance3D: meshes.append(node)
 var result: AABB
 var initialized: bool = false
 for mesh in meshes:
  if not mesh.is_visible_in_tree(): continue
  var bounds: AABB = ShopEnvironment.mesh_bounds(mesh)
  result = result.merge(bounds) if initialized else bounds
  initialized = true
 return result

func _ground_node(node: Node3D) -> void:
 var bounds: AABB = _world_bounds(node)
 if bounds.size.length_squared() > 0:
  node.global_position.y += _mat_surface() + 0.001 - bounds.position.y

func _focus_support() -> void:
 var mat: MeshInstance3D = _mat_mesh()
 if mat == null: return
 var center: Vector3 = mat.global_position
 var bounds: AABB = ShopEnvironment.mesh_bounds(mat)
 mat.global_basis = mat.global_basis.scaled(Vector3(1.35 / bounds.size.x, 1, 1.50 / bounds.size.z))
 # Reuse the authored beveled walnut slab; keep its original height.
 var slab: MeshInstance3D = _find_shop_mesh("RepairDesk_WalnutTop")
 if slab != null:
  bounds = ShopEnvironment.mesh_bounds(slab)
  slab.global_basis = slab.global_basis.scaled(Vector3(maxf(bounds.size.x, 1.48) / bounds.size.x, 1, 2.05 / bounds.size.z))
  var enlarged: AABB = ShopEnvironment.mesh_bounds(slab)
  slab.global_position.x += center.x - enlarged.get_center().x
  slab.global_position.z += center.z - enlarged.get_center().z

func _configure_family_tag(tag: Label3D, family: String, tint: Color) -> void:
 tag.text = family
 tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
 tag.no_depth_test = true
 tag.font_size = 28
 tag.outline_size = 8
 tag.modulate = tint
 tag.pixel_size = 0.00025
 tag.position = Vector3(0, 0.002, 0)

func screw_pending(index: int) -> bool:
 if index < 0 or index >= 8: return false
 var state: Dictionary = controller.domain.order
 var phase: String = str(state.get("phase", ""))
 if phase not in ["remove_screws", "tighten_screws"]: return false
 return (int(state.get("removed_screws" if phase == "remove_screws" else "tightened_screws", 0)) & (1 << index)) == 0

func pending_screw() -> int:
 for index in range(8):
  if screw_pending(index): return index
 return -1

func screw_candidate(index: int) -> Dictionary:
 var node: Node3D = phone.find_part("Screw_%02d" % index)
 return {"kind": "screw", "index": index, "node": node, "home": original_part_transforms[str(node.name)].origin}

func phone_drop_rect() -> Rect2:
 # Cached world-space bounds stay at the phone even while its cover is held/parked.
 var bounds := Rect2(camera.unproject_position(phone_home_bounds.position), Vector2.ZERO)
 for x in [phone_home_bounds.position.x, phone_home_bounds.end.x]:
  for y in [phone_home_bounds.position.y, phone_home_bounds.end.y]:
   for z in [phone_home_bounds.position.z, phone_home_bounds.end.z]:
    bounds = bounds.expand(camera.unproject_position(Vector3(x,y,z)))
 return bounds.grow(8.0)

func drop_rect(world: Vector3, radius: float) -> Rect2:
 return Rect2(camera.unproject_position(world) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)

func guided_drop_valid(screen: Vector2) -> bool:
 return guided_drop_reason(screen) == "guide_valid_drop"

# Pure preview: use the same geometry, action and payload as release.
func guided_drop_reason(screen: Vector2) -> String:
 if pointer_candidate.is_empty() or not pointer_dragging or busy or get_tree().paused: return "guide_invalid_drop"
 if pointer_candidate.get("kind", "") == "tool":
  if pointer_candidate.get("tool", "") != "meter" or not _near_phone(screen): return "guide_invalid_drop"
  var action: String = "diagnose" if str(controller.domain.order.get("phase", "")) == "diagnose" else "quality_test"
  var reason: String = controller.domain.can_apply(action, {"tool":"meter", "target":"phone"})
  return "guide_valid_drop" if reason.is_empty() else reason
 var spec: Dictionary = _part_drag_spec(pointer_candidate)
 if spec.is_empty() or not spec["rect"].has_point(screen): return "guide_invalid_drop"
 var reason: String = controller.domain.can_apply(spec["action"], spec["payload"])
 return "guide_valid_drop" if reason.is_empty() else reason
