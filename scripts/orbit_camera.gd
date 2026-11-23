class_name ShopOrbitCamera
extends Camera3D
var target: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var pitch: float = 0.83
var distance: float = 12.0
var min_distance: float = 5.0
var max_distance: float = 22.0
var reduced_motion: bool = false
var inspection: bool = false
var min_orthographic_size: float = 1.9
var max_orthographic_size: float = 2.5
func configure(center: Vector3, radius: float, phone: bool = false) -> void:
 projection = Camera3D.PROJECTION_PERSPECTIVE
 target = center
 inspection = phone
 yaw = 0.2 if not phone else 0.25
 pitch = 0.83 if not phone else 0.7
 min_distance = radius * (1.15 if phone else 0.8)
 max_distance = radius * 5.0
 distance = radius * (2.2 if phone else 3.15)
 near = 0.01 if phone else 0.05
 far = 5.0 if phone else 180.0
 _update_pose()
func orbit(delta: Vector2) -> void:
 if reduced_motion:
  delta *= 0.65
 yaw -= delta.x * 0.006
 pitch = clampf(pitch + delta.y * 0.004, -1.42 if inspection else 0.15, 1.42)
 _update_pose()
func zoom(amount: float) -> void:
 if projection == Camera3D.PROJECTION_ORTHOGONAL:
  size = clampf(size * exp(amount), min_orthographic_size, max_orthographic_size)
  return
 distance = clampf(distance * exp(amount), min_distance, max_distance)
 _update_pose()
func _update_pose() -> void:
 position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
 look_at(target, Vector3.UP)
