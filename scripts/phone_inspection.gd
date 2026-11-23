class_name PhoneInspection
extends Node3D

var bounds: AABB
var center: Vector3
var radius: float
var model: Node3D
var meshes: Array[MeshInstance3D] = []
var parts: Dictionary = {}
var initial_part_transforms: Dictionary = {}
const REPAIR_SCALE: float = 3.5

func build() -> bool:
 var scene := load("res://assets/models/phone.glb") as PackedScene
 if scene == null:
  push_error("Required phone.glb missing")
  return false
 position = Vector3(0, 20, 0)
 model = scene.instantiate() as Node3D
 add_child(model)
 _collect(model)
 if meshes.is_empty(): return false
 _refresh_bounds()
 for name in ["BackCover", "Battery", "FlexCable"]:
  var part: Node3D = find_part(name)
  if part != null: initial_part_transforms[name] = part.transform
 for index in range(8):
  var screw: Node3D = find_part("Screw_%02d" % index)
  if screw != null: initial_part_transforms[screw.name] = screw.transform
 var light := OmniLight3D.new()
 light.position = Vector3(0.4, 0.8, 0.4)
 light.omni_range = 3.0
 light.light_energy = 1.5
 add_child(light)
 return true

func find_part(part_name: String) -> Node3D:
 if parts.has(part_name): return parts[part_name] as Node3D
 return null

func enter_inspection_pose() -> void:
 position = Vector3(0, 20, 0)
 rotation = Vector3.ZERO
 scale = Vector3.ONE
 _refresh_bounds()

func enter_repair_pose(mat_center: Vector3, mat_surface_y: float) -> void:
 var orientation: Basis = Basis(Vector3.RIGHT, PI)
 var basis := orientation.scaled(Vector3.ONE * REPAIR_SCALE)
 global_transform = Transform3D(basis, Vector3(mat_center.x, mat_surface_y + 0.014, mat_center.z))
 _refresh_bounds()

func reset_parts_to_authored_pose() -> void:
 for part_name in initial_part_transforms:
  var part: Node3D = find_part(str(part_name))
  if part != null:
   part.transform = initial_part_transforms[part_name]
   part.visible = true
 _refresh_bounds()

func _refresh_bounds() -> void:
 if meshes.is_empty(): return
 bounds = ShopEnvironment.mesh_bounds(meshes[0])
 for mesh in meshes:
  bounds = bounds.merge(ShopEnvironment.mesh_bounds(mesh))
 center = bounds.get_center()
 radius = maxf(bounds.size.length() * 0.65, 0.1)

func _collect(node: Node) -> void:
 if node is MeshInstance3D:
  var layer_name := str(node.name).to_lower()
  if layer_name == "displayactivearea": node.position.y += 0.0003
  elif layer_name == "displaywallpaper": node.position.y += 0.0006
  elif layer_name in ["displayisland", "lockclock", "lockdate", "gesturebar", "frontcamera", "facesensor"]: node.position.y += 0.0009
  if layer_name in ["displayactivearea", "displaywallpaper"]:
   var original := node.get_active_material(0) as StandardMaterial3D
   if original != null:
    var screen := original.duplicate() as StandardMaterial3D
    screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    node.material_override = screen
  meshes.append(node)
  node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if node.name in ["BackCover", "Battery", "FlexCable", "Screw_00", "Screw_01", "Screw_02", "Screw_03", "Screw_04", "Screw_05", "Screw_06", "Screw_07"]:
   parts[str(node.name)] = node
 for child in node.get_children(): _collect(child)
