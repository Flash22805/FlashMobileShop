class_name ShopActor
extends CharacterBody3D
signal arrived
signal blocked
var stalled_seconds: float = 0.0
var route_points := PackedVector3Array()
var route_index: int = 0
var speed: float = 1.25
var visual: Node3D
var animator: AnimationPlayer
var moving: bool = false
var talk: bool = false
var reduced_motion: bool = false
var last_animation: StringName
func build(player: bool = false) -> void:
 collision_layer = 2
 collision_mask = 3
 safe_margin = 0.01
 var capsule := CapsuleShape3D.new()
 capsule.radius = ShopNavigation.RADIUS
 capsule.height = 1.65
 var shape := CollisionShape3D.new()
 shape.shape = capsule
 shape.position.y = 0.84
 add_child(shape)
 var model_path := "res://assets/models/employee.glb" if player else "res://assets/models/customer.glb"
 var scene := load(model_path) as PackedScene
 if scene == null:
  push_error("Required actor model unavailable: " + model_path)
  return
 visual = scene.instantiate() as Node3D
 add_child(visual)
 visual.position.y = -0.0335
 animator = _animation(visual)
 _play("idle")
func _animation(node: Node) -> AnimationPlayer:
 if node is AnimationPlayer:
  return node
 for child in node.get_children():
  var found := _animation(child)
  if found != null:
   return found
 return null
func follow(points: PackedVector3Array) -> void:
 route_points = points
 route_index = 0
 stalled_seconds = 0
 talk = false
func _physics_process(delta: float) -> void:
 var direction := Vector3.ZERO
 while route_index < route_points.size():
  var offset := route_points[route_index] - global_position
  offset.y = 0
  if offset.length() < 0.025:
   route_index += 1
  else:
   direction = offset.normalized()
   break
 moving = direction.length_squared() > 0.1
 velocity.x = direction.x * speed
 velocity.z = direction.z * speed
 velocity.y = -1.0 if is_on_floor() else velocity.y - 12.0 * delta
 if moving and visual != null:
  visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), minf(delta * 9.0, 1.0))
 var before := global_position
 move_and_slide()
 var displacement := global_position - before
 displacement.y = 0
 if moving and displacement.length() < speed * delta * 0.2:
  stalled_seconds += delta
  if stalled_seconds > 0.8:
   stalled_seconds = 0
   blocked.emit()
 else:
  stalled_seconds = 0
 _play("walk" if moving else ("talk" if talk else "idle"))
 if not moving and not route_points.is_empty():
  route_points.clear()
  arrived.emit()
func _play(kind: String) -> void:
 if animator == null:
  return
 if reduced_motion and kind != "walk":
  animator.pause()
  return
 for animation in animator.get_animation_list():
  if kind in str(animation).to_lower():
   if last_animation != animation or not animator.is_playing():
    animator.get_animation(animation).loop_mode = Animation.LOOP_LINEAR
    animator.play(animation, 0.15)
    last_animation = animation
   return
