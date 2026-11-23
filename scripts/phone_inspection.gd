class_name PhoneInspection
extends Node3D
var bounds: AABB
var center: Vector3
var radius: float
func build() -> bool:
 var scene := load("res://assets/models/phone.glb") as PackedScene
 if scene == null:
  push_error("Required phone.glb missing")
  return false
 position = Vector3(0, 20, 0)
 var model := scene.instantiate() as Node3D
 add_child(model)
 var meshes: Array[MeshInstance3D] = []
 _collect(model, meshes)
 if meshes.is_empty():
  return false
 bounds = ShopEnvironment.mesh_bounds(meshes[0])
 for mesh in meshes:
  bounds = bounds.merge(ShopEnvironment.mesh_bounds(mesh))
 center = bounds.get_center()
 radius = maxf(bounds.size.length() * 0.65, 0.1)
 var light := OmniLight3D.new()
 light.position = Vector3(0.4, 0.8, 0.4)
 light.omni_range = 3.0
 light.light_energy = 1.5
 add_child(light)
 return true
func _collect(node: Node, meshes: Array[MeshInstance3D]) -> void:
 if node is MeshInstance3D:
  # The source layers are micrometres apart; give the inspection overlays a
  # small depth gap so a mobile depth buffer resolves their authored surfaces.
  var layer_name := str(node.name).to_lower()
  if layer_name == "displayactivearea":
   node.position.y += 0.0003
  elif layer_name == "displaywallpaper":
   node.position.y += 0.0006
  elif layer_name in ["displayisland", "lockclock", "lockdate", "gesturebar", "frontcamera", "facesensor"]:
   node.position.y += 0.0009
  if layer_name in ["displayactivearea", "displaywallpaper"]:
   var original := node.get_active_material(0) as StandardMaterial3D
   if original != null:
    var screen := original.duplicate() as StandardMaterial3D
    screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    node.material_override = screen
  meshes.append(node)
  node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 for child in node.get_children():
  _collect(child, meshes)
