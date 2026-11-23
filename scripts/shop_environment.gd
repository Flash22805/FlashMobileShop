class_name ShopEnvironment
extends Node3D
var shop: Node3D
var floor_bounds: AABB
var bounds: AABB
var floor_y: float = 0.0
var bench: Vector3
var entrance: Vector3
var counter: Vector3
var meshes: Array[MeshInstance3D] = []
func build() -> bool:
 var scene := load("res://assets/models/shop.glb") as PackedScene
 if scene == null:
  push_error("Required artist asset missing: shop.glb")
  return false
 shop = scene.instantiate() as Node3D
 add_child(shop)
 _collect(shop)
 if meshes.is_empty():
  push_error("Shop contains no imported meshes")
  return false
 bounds = mesh_bounds(meshes[0])
 var floor_area: float = 0.0
 for mesh in meshes:
  var box := mesh_bounds(mesh)
  bounds = bounds.merge(box)
  var area: float = box.size.x * box.size.z
  if "floor" in str(mesh.name).to_lower() and area > floor_area:
   floor_bounds = box
   floor_area = area
  var low_decoration: bool = box.end.y < 0.10
  if mesh.mesh != null and not low_decoration:
   mesh.create_trimesh_collision()
 if floor_area == 0.0:
  push_error("Artist shop needs a named Floor mesh for walkable extent")
  return false
 floor_y = floor_bounds.end.y
 for mesh in meshes:
  if "porcelaintile" in str(mesh.name).to_lower():
   floor_y = maxf(floor_y, mesh_bounds(mesh).end.y)
 var floor_body := StaticBody3D.new()
 var floor_shape := CollisionShape3D.new()
 var floor_box := BoxShape3D.new()
 floor_box.size = Vector3(floor_bounds.size.x, 0.1, floor_bounds.size.z)
 floor_shape.shape = floor_box
 floor_shape.position = Vector3(floor_bounds.get_center().x, floor_y - 0.05, floor_bounds.get_center().z)
 floor_body.add_child(floor_shape)
 add_child(floor_body)
 bench = _named_center(["repairdesk_walnuttop", "workbench", "repairbench", "repair_bench"], floor_bounds.get_center())
 entrance = _named_center(["welcomemat", "entrance"], Vector3(0, floor_y, floor_bounds.end.z - 0.8))
 counter = _named_center(["checkoutcounter", "counter"], floor_bounds.get_center())
 return true
func _collect(node: Node) -> void:
 if node is MeshInstance3D:
  meshes.append(node)
 for child in node.get_children():
  _collect(child)
static func mesh_bounds(mesh: MeshInstance3D) -> AABB:
 return mesh.global_transform * mesh.get_aabb()
func _named_center(names: Array, fallback: Vector3) -> Vector3:
 for mesh in meshes:
  for key in names:
   if str(key) in str(mesh.name).to_lower():
    return mesh_bounds(mesh).get_center()
 return fallback
