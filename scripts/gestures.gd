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
static func is_drag(start: Vector2, current: Vector2) -> bool:
 return start.distance_to(current) >= DRAG_THRESHOLD
func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
func _process(_delta: float) -> void:
 if get_tree().paused:
  _clear_gesture_state()
func _notification(what: int) -> void:
 if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
  _clear_gesture_state()
func _clear_gesture_state() -> void:
 fingers.clear()
 all_touches.clear()
 dragging = false
 multi_touch = false
 mouse_down = false
 origin = Vector2.ZERO
 last_position = Vector2.ZERO
func _unhandled_input(event: InputEvent) -> void:
 if get_tree().paused:
  return
 if event is InputEventScreenTouch:
  if event.canceled:
   _release_touch(event.index)
   return
  if event.pressed:
   fingers[event.index] = event.position
   if fingers.size() == 1:
    origin = event.position
    dragging = false
   else:
    multi_touch = true
  elif fingers.has(event.index):
   fingers.erase(event.index)
   if fingers.is_empty():
    if not dragging and not multi_touch and not is_drag(origin, event.position):
     tapped.emit(event.position)
    multi_touch = false
    dragging = false
 elif event is InputEventScreenDrag and fingers.has(event.index):
  var previous: Vector2 = fingers[event.index]
  if fingers.size() > 1:
   var ids: Array = fingers.keys()
   var other: Vector2 = fingers[ids[1] if ids[0] == event.index else ids[0]]
   zoomed.emit((previous.distance_to(other) - event.position.distance_to(other)) * 0.006)
  else:
   dragging = dragging or is_drag(origin, event.position)
   if dragging and not multi_touch:
    orbited.emit(event.relative)
  fingers[event.index] = event.position
 elif event is InputEventMouseButton:
  if event.button_index == MOUSE_BUTTON_LEFT:
   if not event.pressed and not mouse_down:
    return
   mouse_down = event.pressed
   if event.pressed:
    origin = event.position
    last_position = event.position
    dragging = false
   elif not dragging and not is_drag(origin, event.position):
    tapped.emit(event.position)
  elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
   zoomed.emit(-0.13)
  elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
   zoomed.emit(0.13)
 elif event is InputEventMouseMotion and mouse_down:
  dragging = dragging or is_drag(origin, event.position)
  if dragging:
   orbited.emit(event.position - last_position)
  last_position = event.position
func _input(event: InputEvent) -> void:
 if get_tree().paused:
  if event is InputEventScreenTouch and not event.pressed:
   call_deferred("_release_touch", event.index)
  elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
   call_deferred("_release_mouse")
  _clear_gesture_state()
  return
 if event is InputEventScreenTouch and event.pressed:
  all_touches[event.index] = true
  if all_touches.size() > 1:
   multi_touch = true
 if event is InputEventScreenTouch and not event.pressed:
  call_deferred("_release_touch", event.index)
 elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
  call_deferred("_release_mouse")
func _release_touch(index: int) -> void:
 fingers.erase(index)
 all_touches.erase(index)
 if all_touches.is_empty():
  multi_touch = false
  dragging = false
func _release_mouse() -> void:
 mouse_down = false
