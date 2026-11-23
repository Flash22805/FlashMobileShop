class_name ShopNavigation
extends Node3D
const STEP: float = 0.30
const RADIUS: float = 0.26
var graph := AStar3D.new()
var floor_box: AABB
var floor_y: float
var columns: int
var rows: int
var capsule := CapsuleShape3D.new()
func build(box: AABB, elevation: float) -> void:
 floor_box = box
 floor_y = elevation
 columns = int(floor_box.size.x / STEP)
 rows = int(floor_box.size.z / STEP)
 capsule.radius = RADIUS + 0.045
 capsule.height = 1.70
 graph.clear()
 for z in range(rows):
  for x in range(columns):
   var point := Vector3(box.position.x + (x + 0.5) * STEP, floor_y, box.position.z + (z + 0.5) * STEP)
   if inside(point) and clear_at(point):
    graph.add_point(z * columns + x, point)
 for id in graph.get_point_ids():
  var x: int = int(id) % columns
  var z: int = int(id) / columns
  for offset in [Vector2i(1, 0), Vector2i(0, 1)]:
   var nx: int = x + offset.x
   var nz: int = z + offset.y
   var next: int = nz * columns + nx
   if nx < columns and nz < rows and graph.has_point(next) and segment_clear(graph.get_point_position(id), graph.get_point_position(next)):
    graph.connect_points(id, next)
func clear_at(point: Vector3) -> bool:
 var state := get_world_3d().direct_space_state
 var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.2, point - Vector3.UP * 0.15, 1)
 var hit: Dictionary = state.intersect_ray(ground)
 if hit.is_empty() or absf(hit.position.y - floor_y) > 0.08:
  return false
 var query := PhysicsShapeQueryParameters3D.new()
 query.shape = capsule
 query.transform.origin = point + Vector3.UP * 0.87
 query.collision_mask = 1
 return state.intersect_shape(query, 1).is_empty()
func route(start: Vector3, destination: Vector3, avoid: Vector3 = Vector3.INF) -> PackedVector3Array:
 if graph.get_point_count() == 0 or not inside(destination) or not clear_at(destination):
  return PackedVector3Array()
 var from_id: int = graph.get_closest_point(start)
 var to_id: int = graph.get_closest_point(destination)
 if graph.get_point_position(to_id).distance_to(destination) > STEP * 1.6:
  return PackedVector3Array()
 var disabled: Array[int] = []
 if avoid.is_finite():
  if Vector2(destination.x, destination.z).distance_to(Vector2(avoid.x, avoid.z)) < 0.62:
   return PackedVector3Array()
  for id in graph.get_point_ids():
   var point := graph.get_point_position(id)
   if Vector2(point.x, point.z).distance_to(Vector2(avoid.x, avoid.z)) < 0.68:
    graph.set_point_disabled(id, true)
    disabled.append(id)
 var result := graph.get_point_path(from_id, to_id, false)
 for id in disabled:
  graph.set_point_disabled(id, false)
 return result
func inside(point: Vector3) -> bool:
 return point.x > floor_box.position.x + RADIUS and point.x < floor_box.end.x - RADIUS and point.z > floor_box.position.z + RADIUS and point.z < floor_box.end.z - RADIUS and absf(point.y - floor_y) < 0.15
func nearest(point: Vector3) -> Vector3:
 if graph.get_point_count() == 0:
  return Vector3.INF
 return graph.get_point_position(graph.get_closest_point(point))

func segment_clear(start: Vector3, finish: Vector3) -> bool:
 var query := PhysicsShapeQueryParameters3D.new()
 query.shape = capsule
 query.transform.origin = start + Vector3.UP * 0.87
 query.motion = finish - start
 query.collision_mask = 1
 var fractions := get_world_3d().direct_space_state.cast_motion(query)
 return fractions[0] >= 0.999

func nearest_reachable(point: Vector3, from: Vector3) -> Vector3:
 var start_id: int = graph.get_closest_point(from)
 var visited: Dictionary = {start_id: true}
 var pending: Array[int] = [start_id]
 var best: Vector3 = graph.get_point_position(start_id)
 var best_distance: float = INF
 while not pending.is_empty():
  var current: int = pending.pop_back()
  var candidate: Vector3 = graph.get_point_position(current)
  var distance: float = Vector2(candidate.x, candidate.z).distance_squared_to(Vector2(point.x, point.z))
  if distance < best_distance:
   best_distance = distance
   best = candidate
  for neighbor in graph.get_point_connections(current):
   if not visited.has(neighbor):
    visited[neighbor] = true
    pending.append(neighbor)
 return best
