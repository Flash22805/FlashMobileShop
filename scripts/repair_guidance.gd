class_name RepairGuidance
extends Control

# Presentation only: input stays with ShopGestures and RepairWorkspace.
const PHASES: Array[String] = ["diagnose", "remove_cover", "remove_screws", "disconnect_flex", "remove_battery", "install_battery", "connect_flex", "tighten_screws", "replace_cover", "quality", "issue"]
const TOOLS: Dictionary = {"diagnose":"meter", "remove_cover":"plastic_pick", "rework":"plastic_pick", "remove_screws":"ph000", "disconnect_flex":"spudger", "remove_battery":"spudger", "install_battery":"tweezers", "connect_flex":"spudger", "tighten_screws":"ph000", "replace_cover":"plastic_pick", "quality":"meter"}
const RADIUS: float = 100.0
const WHEEL_TURN: float = TAU - 0.02
var label_style: StyleBoxFlat
var workspace: Node3D
var hud: CanvasLayer

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 label_style = StyleBoxFlat.new()
 label_style.bg_color = Color(0.025, 0.06, 0.12, 0.92)
 label_style.set_corner_radius_all(6)
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 clip_contents = true

static func tool_for(phase: String) -> String:
 return str(TOOLS.get(phase, ""))

static func title_for(order: Dictionary) -> String:
 var phase: String = str(order.get("phase", ""))
 var step: int = PHASES.find(phase) + 1
 if phase == "rework": step = 2
 var title: String = ShopLocale.text("guide_step") % [maxi(1, step), 11] + " · " + ShopLocale.text("guide_title_" + phase)
 if phase == "quality":
  var quality_title: String = "qc_pending"
  if not bool(order.get("qc_passed", false)):
   if int(order.get("damage", 0)) > 0: quality_title = "qc_pending_flex"
   elif bool(order.get("reworking", false)): quality_title = "qc_retest_pending"
  title = ShopLocale.text(quality_title) + "\n" + title
 elif phase == "issue": title = ShopLocale.text("qc_passed_issue_pending") + "\n" + title
 elif phase == "rework" and not bool(order.get("qc_passed", false)): title = ShopLocale.text("qc_failed_rework") % _order_number(str(order.get("id", "")))
 elif not bool(order.get("qc_passed", false)) and bool(order.get("reworking", false)):
  title = ShopLocale.text("connector_rework_step") % ShopLocale.text("guide_title_" + phase)
 elif not bool(order.get("qc_passed", false)) and int(order.get("damage", 0)) > 0:
  title = ShopLocale.text("connector_damage_step") % ShopLocale.text("guide_title_" + phase)
 return title

static func help_for(order: Dictionary, selected: String, stock: int = 1) -> String:
 var phase: String = str(order.get("phase", ""))
 var result: String = ShopLocale.text("guide_buy_battery" if phase == "install_battery" and stock <= 0 else "phase_" + phase)
 var tool: String = tool_for(phase)
 if not tool.is_empty():
  result += "\n" + ShopLocale.text("guide_tool_selected" if selected == tool else "guide_tool_required") % ShopLocale.text("guide_tool_" + tool)
 if phase in ["remove_screws", "tighten_screws"]:
  var mask: int = int(order.get("removed_screws" if phase == "remove_screws" else "tightened_screws", 0))
  var count: int = 0
  for index in range(8):
   if mask & (1 << index): count += 1
  result += "\n" + ShopLocale.text("guide_screws_removed" if phase == "remove_screws" else "guide_screws_tightened") % count
 return result

static func _order_number(order_id: String) -> String:
 var separator: int = order_id.rfind("-")
 var sequence: int = int(order_id.substr(separator + 1)) if separator >= 0 and separator + 1 < order_id.length() else 0
 return ("№%04d" if ShopLocale.language == "ru" else "#%04d") % sequence

func band() -> Rect2:
 var viewport: Vector2 = get_viewport_rect().size
 var top: float = 270.0
 var bottom: float = viewport.y - 340.0
 if is_instance_valid(hud):
  top = hud.balance_label.get_parent().get_parent().get_global_rect().end.y + 12.0
  bottom = hud.status.get_parent().get_parent().get_global_rect().position.y - 12.0
 return Rect2(12, top, viewport.x - 24, maxf(0, bottom - top))

func wheel_center() -> Vector2:
 var area: Rect2 = band()
 return Vector2(area.end.x - RADIUS - 14.0, clampf(area.get_center().y, area.position.y + RADIUS + 4, area.end.y - RADIUS - 4))

func wheel_hit(point: Vector2) -> bool:
 var distance: float = point.distance_to(wheel_center())
 return workspace.pending_screw() >= 0 and distance <= RADIUS + 30 and band().has_point(point)

func _process(_delta: float) -> void:
 visible = is_instance_valid(workspace) and workspace.active and not get_tree().paused
 if visible:
  var area: Rect2 = band()
  position = area.position
  size = area.size
  queue_redraw()

func label_at(point: Vector2, value: String, color: Color = Color("eaf6ff")) -> void:
 var font: Font = ThemeDB.fallback_font
 var area: Rect2 = band()
 var paragraph := TextParagraph.new()
 paragraph.width = minf(area.size.x - 14, font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x)
 paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
 paragraph.add_string(value, font, 26)
 var text_size: Vector2 = paragraph.get_size()
 point.x = clampf(point.x, area.position.x + 5, maxf(area.position.x + 5, area.end.x - text_size.x - 5))
 point.y = clampf(point.y - 22, area.position.y + 2, maxf(area.position.y + 2, area.end.y - text_size.y - 4))
 draw_style_box(label_style, Rect2(point - Vector2(5,0), text_size + Vector2(10,4)))
 paragraph.draw(get_canvas_item(), point, color)

static func screw_percent(rotation: float) -> int:
 return mini(100, floori(absf(rotation) / WHEEL_TURN * 100))

func ring(point: Vector2, radius: float, color: Color) -> void:
 draw_arc(point, radius, 0, TAU, 64, color, 3, true)

func _draw() -> void:
 if not is_instance_valid(workspace) or not workspace.active: return
 draw_set_transform(-band().position)
 var order: Dictionary = workspace.controller.domain.order
 var phase: String = str(order.get("phase", ""))
 var cyan := Color("7edcff")
 var green := Color("72f0a4")
 var tool: String = tool_for(phase)
 if workspace.tool_nodes.has(tool) and workspace.pointer_candidate.get("tool", "") != tool:
  var node: Node3D = workspace.tool_nodes[tool]
  var bounds: Rect2 = workspace._projected_bounds(node).grow(8)
  draw_rect(bounds, cyan, false, 2)
  label_at(bounds.position + Vector2(0,-10), ShopLocale.text("guide_tool_" + tool))
 if is_instance_valid(hud) and workspace.pointer_candidate.is_empty() and hud.status_key in ["wrong_tool", "wrong_order", "wrong_part", "wrong_family", "out_of_stock", "drop_on_phone", "drop_in_tray", "turn_screw", "drag_part", "insufficient_turn", "save_failed", "save_corrupt", "action_interrupted", "quality_failed"]:
  label_at(band().position + Vector2(12,30), ShopLocale.text(hud.status_key), Color("ffb69e"))
 var pending: int = workspace.pending_screw()
 if pending >= 0:
  for index in range(8):
   if not workspace.screw_pending(index): continue
   var node: Node3D = workspace.phone.find_part("Screw_%02d" % index)
   var point: Vector2 = workspace.camera.unproject_position(node.global_position)
   ring(point, 18, cyan)
   draw_string(ThemeDB.fallback_font, point + Vector2(-5,6), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, cyan)
  var center: Vector2 = wheel_center()
  draw_circle(center, RADIUS + 9, Color(0.025,0.06,0.12,0.88))
  ring(center, RADIUS, cyan)
  var progress: float = clampf(absf(workspace.screw_rotation) / WHEEL_TURN, 0, 1)
  var turn_allowed: bool = workspace.controller.domain.can_apply("tighten_screw" if phase == "tighten_screws" else "remove_screw", {"tool":workspace.selected_tool, "index":workspace.focused_screw, "rotation":WHEEL_TURN, "target":"phone" if phase == "tighten_screws" else "tray"}).is_empty()
  if progress > 0: draw_arc(center, RADIUS, -PI/2, -PI/2 + TAU * progress, 64, green if turn_allowed else Color("ff9b84"), 9, true)
  var index: int = workspace.focused_screw if workspace.screw_pending(workspace.focused_screw) else pending
  label_at(center + Vector2(-70,-12), ShopLocale.text("guide_screw_number") % (index + 1))
  label_at(center + Vector2(-35,24), "%d%%" % screw_percent(workspace.screw_rotation))
  if progress >= 1: label_at(center + Vector2(-75,65), ShopLocale.text("guide_valid_drop" if turn_allowed else "wrong_tool"), green if turn_allowed else Color("ff9b84"))
  var actual: Vector2 = workspace.camera.unproject_position(workspace.phone.find_part("Screw_%02d" % index).global_position)
  draw_line(center.direction_to(actual) * (RADIUS + 12) + center, actual, cyan, 2, true)
  return
 var phone_target: bool = phase in ["diagnose", "quality", "install_battery", "connect_flex", "replace_cover"]
 var target: Rect2 = workspace.phone_drop_rect() if phone_target else workspace.drop_rect(workspace._tray_point(0), 64.0)
 var source: Node3D = visible_source(phase)
 if phase in ["disconnect_flex", "remove_battery"]:
  target = workspace.drop_rect(workspace._tray_point(2 if phase == "disconnect_flex" else 3), 64.0)
 if phase == "connect_flex": target = workspace.drop_rect(workspace._connector_position(), 46.0)
 var held: bool = not workspace.pointer_candidate.is_empty()
 var valid: bool = workspace.guided_drop_valid(workspace.pointer_last)
 var color: Color = (green if valid else Color("ff9b84")) if held else cyan
 if phase != "issue":
  draw_rect(target, color, false, 3)
  label_at(target.position + Vector2(0,-8), ShopLocale.text("guide_target_phone" if phone_target else "guide_target_tray"), color)
 if source != null and source.is_visible_in_tree():
  var start: Vector2 = workspace.camera.unproject_position(source.global_position)
  ring(start, 26, cyan)
  var end: Vector2 = target.get_center()
  if start.distance_to(end) > 40:
   draw_line(start, end, cyan, 2, true)
   var direction: Vector2 = end.direction_to(start)
   draw_line(end, end + direction.rotated(0.5) * 18, cyan, 3, true)
   draw_line(end, end + direction.rotated(-0.5) * 18, cyan, 3, true)
 if held:
  var message: String = held_message()
  if workspace.pointer_candidate.get("tool", "") == "meter":
   message = ShopLocale.text("guide_meter_held")
   if valid: message += " · " + ShopLocale.text("guide_valid_drop")
  label_at(band().position + Vector2(12,30), message, color)

func held_message() -> String:
 return ShopLocale.text(workspace.guided_drop_reason(workspace.pointer_last))

func visible_source(phase: String) -> Node3D:
 var source: Node3D
 match phase:
  "remove_cover", "rework", "replace_cover": source = workspace.phone.find_part("BackCover")
  "remove_battery": source = workspace.phone.find_part("Battery")
  "disconnect_flex", "connect_flex": source = workspace.phone.find_part("FlexCable")
  "install_battery": source = workspace.replacement_battery
 return source if is_instance_valid(source) and source.is_visible_in_tree() else null
