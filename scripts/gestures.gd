class_name ShopGestures
extends Node

signal tapped(position: Vector2)
signal orbited(delta: Vector2)
signal zoomed(amount: float)

const DRAG_THRESHOLD: float = 12.0
var fingers: Dictionary = {}
var all_touches: Dictionary = {}
var origin: Vector2
var last_position: Vector2
var dragging: bool = false
var multi_touch: bool = false
var mouse_down: bool = false
var interaction_handler: Callable
var interaction_captured: bool = false
var captured_mouse: bool = false
var captured_touch_index: int = -1
var gui_touches: Dictionary = {}

static func is_drag(start: Vector2, current: Vector2) -> bool:
 return start.distance_to(current) >= DRAG_THRESHOLD

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS

func set_interaction_handler(handler: Callable) -> void:
 _clear_gesture_state()
 interaction_handler = handler

func _process(_delta: float) -> void:
 if get_tree().paused: _clear_gesture_state()

func _notification(what: int) -> void:
 if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
  _clear_gesture_state()

func _cancel_interaction() -> void:
 if interaction_captured and interaction_handler.is_valid():
  var target: Object = interaction_handler.get_object()
  if target != null and target.has_method("cancel_pointer"):
   target.call("cancel_pointer")
 interaction_captured = false
 captured_mouse = false
 captured_touch_index = -1

func _clear_gesture_state() -> void:
 _cancel_interaction()
 fingers.clear()
 all_touches.clear()
 gui_touches.clear()
 dragging = false
 multi_touch = false
 mouse_down = false
 origin = Vector2.ZERO
 last_position = Vector2.ZERO

func _unhandled_input(event: InputEvent) -> void:
 if _is_emulated_mouse(event): return
 if get_tree().paused: return
 if event is InputEventScreenTouch and gui_touches.has(event.index):
  if not event.pressed: gui_touches.erase(event.index)
  return
 if event is InputEventScreenDrag and gui_touches.has(event.index): return
 if interaction_captured:
  _route_captured_event(event)
  return
 if event is InputEventScreenTouch:
  if event.canceled:
   _release_touch(event.index)
   return
  if event.pressed:
   if _try_capture(event): return
   fingers[event.index] = event.position
   if fingers.size() == 1:
    origin = event.position
    dragging = false
   else:
    multi_touch = true
  elif fingers.has(event.index):
   fingers.erase(event.index)
   if fingers.is_empty():
    if not dragging and not multi_touch and not is_drag(origin, event.position): tapped.emit(event.position)
    multi_touch = false
    dragging = false
 elif event is InputEventScreenDrag and fingers.has(event.index):
  var previous: Vector2 = fingers[event.index]
  if fingers.size() > 1:
   var ids: Array = fingers.keys()
   var other_index: int = int(ids[1] if ids[0] == event.index else ids[0])
   var other: Vector2 = fingers[other_index]
   zoomed.emit((previous.distance_to(other) - event.position.distance_to(other)) * 0.006)
  else:
   dragging = dragging or is_drag(origin, event.position)
   if dragging and not multi_touch: orbited.emit(event.relative)
  fingers[event.index] = event.position
 elif event is InputEventMouseButton:
  if event.button_index == MOUSE_BUTTON_LEFT:
   if event.pressed:
    if _try_capture(event): return
    mouse_down = true
    origin = event.position
    last_position = event.position
    dragging = false
   elif mouse_down:
    mouse_down = false
    if not dragging and not is_drag(origin, event.position): tapped.emit(event.position)
  elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
   zoomed.emit(-0.13)
  elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
   zoomed.emit(0.13)
 elif event is InputEventMouseMotion and mouse_down:
  dragging = dragging or is_drag(origin, event.position)
  if dragging: orbited.emit(event.position - last_position)
  last_position = event.position

func _route_captured_event(event: InputEvent) -> void:
 var matching_release: bool = false
 var cancel_primary: bool = false
 if event is InputEventScreenTouch:
  matching_release = not captured_mouse and event.index == captured_touch_index and not event.pressed
  cancel_primary = not captured_mouse and event.index == captured_touch_index and event.canceled
 elif event is InputEventMouseButton:
  matching_release = captured_mouse and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
 elif event is InputEventMouseMotion:
  matching_release = false
 if cancel_primary:
  _cancel_interaction()
  _release_touch(event.index)
  get_viewport().set_input_as_handled()
  return
 if interaction_handler.is_valid(): interaction_handler.call(event)
 if matching_release:
  if event is InputEventScreenTouch: _release_touch(event.index)
  else: _release_mouse()
  interaction_captured = false
  captured_mouse = false
  captured_touch_index = -1
 get_viewport().set_input_as_handled()

func _try_capture(event: InputEvent) -> bool:
 if not interaction_handler.is_valid(): return false
 var handled: bool = bool(interaction_handler.call(event))
 if not handled: return false
 interaction_captured = true
 captured_mouse = event is InputEventMouseButton
 captured_touch_index = event.index if event is InputEventScreenTouch else -1
 get_viewport().set_input_as_handled()
 return true

func _input(event: InputEvent) -> void:
 if _is_emulated_mouse(event): return
 if interaction_captured and not get_tree().paused:
  _route_captured_event(event)
  return
 if get_tree().paused:
  if event is InputEventScreenTouch and not event.pressed: call_deferred("_release_touch", event.index)
  elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT: call_deferred("_release_mouse")
  _clear_gesture_state()
  return
 if event is InputEventScreenTouch and event.pressed:
  if _is_gui_touch(event.position):
   gui_touches[event.index] = true
   return
  all_touches[event.index] = true
  if all_touches.size() > 1: multi_touch = true
 elif event is InputEventScreenTouch and not event.pressed:
  if gui_touches.has(event.index):
   call_deferred("_release_gui_touch", event.index)
   return
  call_deferred("_release_touch", event.index)
 elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
  call_deferred("_release_mouse")

func _release_touch(index: int) -> void:
 fingers.erase(index)
 all_touches.erase(index)
 if all_touches.is_empty():
  multi_touch = false
  dragging = false

func _release_gui_touch(index: int) -> void:
 gui_touches.erase(index)

func _is_gui_touch(position: Vector2) -> bool:
 for node in get_tree().root.find_children("*", "Control", true, false):
  var control := node as Control
  if not control.is_visible_in_tree() or control.mouse_filter == Control.MOUSE_FILTER_IGNORE: continue
  if control.get_global_rect().has_point(position): return true
 return false

static func _is_emulated_mouse(event: InputEvent) -> bool:
 return event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION

func _release_mouse() -> void:
 mouse_down = false
