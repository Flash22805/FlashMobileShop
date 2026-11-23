class_name ShopHUD
extends CanvasLayer

const SAFE_AREA_GUTTER: float = 24.0

signal bench_requested
signal back_requested
signal offer_accepted
signal offer_declined
signal battery_purchase_requested
signal issue_requested
signal inspection_requested
signal save_requested
signal load_requested
signal new_game_requested
signal cancel_order_requested
signal motion_changed(enabled: bool)
signal language_changed(language: String)

var root: Control
var title: Label
var time_label: Label
var hint: Label
var status: Label
var action: Button
var back: Button
var modal: PanelContainer
var pause_button: Button
var resume_button: Button
var motion_button: CheckButton
var language_button: Button
var phone_mode: bool = false
var repair_mode: bool = false
var status_key: String = "loading"
var safe: MarginContainer
var modal_safe: MarginContainer
var modal_blocker: Control
var safe_content_rect: Rect2
var balance_label: Label
var offer_card: PanelContainer
var offer_name: Label
var offer_detail: Label
var accept_button: Button
var decline_button: Button
var repair_controls: VBoxContainer
var purchase_button: Button
var inspect_button: Button
var issue_button: Button
var save_button: Button
var load_button: Button
var new_game_button: Button
var cancel_button: Button
var confirm_new_game: PanelContainer
var confirmation_layer: Control
var confirmation_text: Label
var confirmation_title: Label
var confirm_button: Button
var cancel_confirmation_button: Button
var current_state: Dictionary = {}
var selected_tool: String = ""
var last_save_ok: bool = true
var save_badge: Label

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 root = Control.new()
 root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 root.mouse_filter = Control.MOUSE_FILTER_IGNORE
 add_child(root)
 var theme := Theme.new()
 theme.default_font_size = 22
 theme.set_color("font_color", "Label", Color("f1f7ff"))
 var panel := StyleBoxFlat.new()
 panel.bg_color = Color(0.055, 0.105, 0.19, 0.90)
 panel.border_color = Color(0.48, 0.66, 0.87, 0.34)
 panel.set_border_width_all(1)
 panel.set_corner_radius_all(22)
 panel.content_margin_left = 22
 panel.content_margin_right = 22
 panel.content_margin_top = 14
 panel.content_margin_bottom = 14
 theme.set_stylebox("panel", "PanelContainer", panel)
 var button := panel.duplicate() as StyleBoxFlat
 button.bg_color = Color(0.13, 0.34, 0.66, 0.96)
 theme.set_stylebox("normal", "Button", button)
 var hover := button.duplicate() as StyleBoxFlat
 hover.bg_color = Color("3888ff")
 theme.set_stylebox("hover", "Button", hover)
 theme.set_stylebox("pressed", "Button", hover)
 theme.set_stylebox("disabled", "Button", panel)
 root.theme = theme
 safe = MarginContainer.new()
 safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
 root.add_child(safe)
 modal_blocker = Control.new()
 modal_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 modal_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
 root.add_child(modal_blocker)
 modal_blocker.hide()
 modal_safe = MarginContainer.new()
 modal_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 modal_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
 root.add_child(modal_safe)
 var layout := VBoxContainer.new()
 layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
 layout.add_theme_constant_override("separation", 10)
 safe.add_child(layout)
 var header := HBoxContainer.new()
 title = Label.new()
 title.add_theme_font_size_override("font_size", 20)
 title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 header.add_child(title)
 language_button = _button("EN", _toggle_language)
 language_button.custom_minimum_size.x = 64
 header.add_child(language_button)
 pause_button = _button("Ⅱ", _toggle_pause)
 header.add_child(pause_button)
 var header_panel := PanelContainer.new()
 header_panel.add_child(header)
 layout.add_child(header_panel)
 var info := PanelContainer.new()
 var info_layout := VBoxContainer.new()
 balance_label = Label.new()
 balance_label.text = "150 000 ₽"
 balance_label.add_theme_font_size_override("font_size", 26)
 info_layout.add_child(balance_label)
 time_label = Label.new()
 time_label.modulate = Color("a8b9cf")
 info_layout.add_child(time_label)
 save_badge = Label.new()
 save_badge.add_theme_font_size_override("font_size", 16)
 info_layout.add_child(save_badge)
 info.add_child(info_layout)
 layout.add_child(info)
 var spacer := Control.new()
 spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
 spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
 layout.add_child(spacer)
 offer_card = PanelContainer.new()
 var offer_layout := VBoxContainer.new()
 offer_layout.add_theme_constant_override("separation", 5)
 offer_name = Label.new()
 offer_name.add_theme_font_size_override("font_size", 24)
 offer_layout.add_child(offer_name)
 offer_detail = Label.new()
 offer_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 offer_layout.add_child(offer_detail)
 var offer_buttons := HBoxContainer.new()
 accept_button = _button("", func(): offer_accepted.emit())
 accept_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 decline_button = _button("", func(): offer_declined.emit())
 decline_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 offer_buttons.add_child(accept_button)
 offer_buttons.add_child(decline_button)
 offer_layout.add_child(offer_buttons)
 offer_card.add_child(offer_layout)
 layout.add_child(offer_card)
 offer_card.hide()
 var context := PanelContainer.new()
 var context_layout := VBoxContainer.new()
 context_layout.add_theme_constant_override("separation", 7)
 status = Label.new()
 status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 context_layout.add_child(status)
 hint = Label.new()
 hint.add_theme_font_size_override("font_size", 17)
 hint.modulate = Color("a8b9cf")
 hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 context_layout.add_child(hint)
 context.add_child(context_layout)
 layout.add_child(context)
 action = _button("", func(): bench_requested.emit())
 layout.add_child(action)
 repair_controls = VBoxContainer.new()
 repair_controls.add_theme_constant_override("separation", 6)
 purchase_button = _button("", func(): battery_purchase_requested.emit())
 repair_controls.add_child(purchase_button)
 var repair_row := HBoxContainer.new()
 inspect_button = _button("", func(): inspection_requested.emit())
 inspect_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 issue_button = _button("", func(): issue_requested.emit())
 issue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 repair_row.add_child(inspect_button)
 repair_row.add_child(issue_button)
 repair_controls.add_child(repair_row)
 layout.add_child(repair_controls)
 repair_controls.hide()
 back = _button("", func(): back_requested.emit())
 back.hide()
 layout.add_child(back)
 _build_modal()
 root.resized.connect(_queue_safe_area_update)
 get_viewport().size_changed.connect(_queue_safe_area_update)
 call_deferred("_safe_area")
 refresh()

func _button(text_value: String, callback: Callable) -> Button:
 var button := Button.new()
 button.text = text_value
 button.custom_minimum_size = Vector2(64, 58)
 button.pressed.connect(callback)
 return button

func _build_modal() -> void:
 modal = PanelContainer.new()
 modal.mouse_filter = Control.MOUSE_FILTER_STOP
 modal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 modal.size_flags_vertical = Control.SIZE_EXPAND_FILL
 modal_safe.add_child(modal)
 var center := CenterContainer.new()
 center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 center.size_flags_vertical = Control.SIZE_EXPAND_FILL
 modal.add_child(center)
 var list := VBoxContainer.new()
 list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_theme_constant_override("separation", 12)
 center.add_child(list)
 resume_button = _button("", _toggle_pause)
 resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_child(resume_button)
 save_button = _button("", func(): save_requested.emit())
 save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_child(save_button)
 load_button = _button("", func(): load_requested.emit())
 load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_child(load_button)
 cancel_button = _button("", func(): cancel_order_requested.emit())
 cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_child(cancel_button)
 new_game_button = _button("", _ask_new_game)
 new_game_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 list.add_child(new_game_button)
 motion_button = CheckButton.new()
 motion_button.custom_minimum_size.y = 54
 motion_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 motion_button.toggled.connect(func(value: bool): motion_changed.emit(value))
 list.add_child(motion_button)
 confirmation_layer = Control.new()
 confirmation_layer.mouse_filter = Control.MOUSE_FILTER_STOP
 confirmation_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 confirmation_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
 modal_safe.add_child(confirmation_layer)
 var shade := ColorRect.new()
 shade.color = Color(0.005, 0.015, 0.035, 0.78)
 shade.mouse_filter = Control.MOUSE_FILTER_STOP
 shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 confirmation_layer.add_child(shade)
 var confirm_center := CenterContainer.new()
 confirm_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 confirmation_layer.add_child(confirm_center)
 confirm_new_game = PanelContainer.new()
 confirm_new_game.custom_minimum_size.x = 280
 confirm_center.add_child(confirm_new_game)
 var confirmation_list := VBoxContainer.new()
 confirmation_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 confirmation_list.add_theme_constant_override("separation", 10)
 confirm_new_game.add_child(confirmation_list)
 confirmation_title = Label.new()
 confirmation_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 confirmation_list.add_child(confirmation_title)
 confirmation_text = Label.new()
 confirmation_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 confirmation_list.add_child(confirmation_text)
 confirm_button = _button("", _confirm_new_game)
 confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 confirmation_list.add_child(confirm_button)
 cancel_confirmation_button = _button("", _dismiss_new_game_confirmation)
 cancel_confirmation_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 confirmation_list.add_child(cancel_confirmation_button)
 confirmation_layer.hide()
 modal.hide()

func _ask_new_game() -> void:
 confirmation_layer.show()

func _confirm_new_game() -> void:
 confirmation_layer.hide()
 new_game_requested.emit()

func _dismiss_new_game_confirmation() -> void:
 confirmation_layer.hide()

func _queue_safe_area_update() -> void:
 call_deferred("_safe_area")

func _safe_area() -> void:
 if not is_instance_valid(root) or not is_instance_valid(safe) or not is_instance_valid(modal_safe): return
 var viewport_rect: Rect2 = get_viewport().get_visible_rect()
 if viewport_rect.size.x <= 0.0 or viewport_rect.size.y <= 0.0: return
 var safe_rect: Rect2 = viewport_rect
 if OS.has_feature("mobile"):
  var area: Rect2i = DisplayServer.get_display_safe_area()
  if area.size.x > 0 and area.size.y > 0:
   var screen: int = DisplayServer.window_get_current_screen()
   var screen_origin: Vector2i = DisplayServer.screen_get_position(screen)
   safe_rect = logical_safe_rect(area, screen_origin, DisplayServer.window_get_position(), get_viewport().get_screen_transform(), viewport_rect)
 var left: int = ceili(maxf(0.0, safe_rect.position.x - viewport_rect.position.x) + SAFE_AREA_GUTTER)
 var top: int = ceili(maxf(0.0, safe_rect.position.y - viewport_rect.position.y) + SAFE_AREA_GUTTER)
 var right: int = ceili(maxf(0.0, viewport_rect.end.x - safe_rect.end.x) + SAFE_AREA_GUTTER)
 var bottom: int = ceili(maxf(0.0, viewport_rect.end.y - safe_rect.end.y) + SAFE_AREA_GUTTER)
 safe_content_rect = Rect2(viewport_rect.position + Vector2(left, top), viewport_rect.size - Vector2(left + right, top + bottom))
 for margins in [safe, modal_safe]:
  margins.add_theme_constant_override("margin_left", left)
  margins.add_theme_constant_override("margin_top", top)
  margins.add_theme_constant_override("margin_right", right)
  margins.add_theme_constant_override("margin_bottom", bottom)
 if confirm_new_game != null:
  confirm_new_game.custom_minimum_size.x = minf(420.0, maxf(0.0, safe_content_rect.size.x))

static func logical_safe_rect(area: Rect2i, screen_origin: Vector2i, window_position: Vector2i, viewport_to_window: Transform2D, viewport_rect: Rect2) -> Rect2:
 if area.size.x <= 0 or area.size.y <= 0 or absf(viewport_to_window.determinant()) < 0.0001:
  return viewport_rect
 var window_origin_on_screen: Vector2 = Vector2(window_position - screen_origin)
 var safe_in_window := Rect2(Vector2(area.position) - window_origin_on_screen, Vector2(area.size))
 var window_to_viewport: Transform2D = viewport_to_window.affine_inverse()
 var corners: Array[Vector2] = [
  window_to_viewport * safe_in_window.position,
  window_to_viewport * Vector2(safe_in_window.end.x, safe_in_window.position.y),
  window_to_viewport * safe_in_window.end,
  window_to_viewport * Vector2(safe_in_window.position.x, safe_in_window.end.y)
 ]
 var min_corner: Vector2 = corners[0]
 var max_corner: Vector2 = corners[0]
 for corner in corners:
  min_corner = min_corner.min(corner)
  max_corner = max_corner.max(corner)
 var clipped_min: Vector2 = min_corner.max(viewport_rect.position)
 var clipped_max: Vector2 = max_corner.min(viewport_rect.end)
 return Rect2(clipped_min, (clipped_max - clipped_min).max(Vector2.ZERO))

func _toggle_language() -> void:
 ShopLocale.language = "en" if ShopLocale.language == "ru" else "ru"
 language_changed.emit(ShopLocale.language)
 refresh()

func _toggle_pause() -> void:
 get_tree().paused = not get_tree().paused
 modal.visible = get_tree().paused
 modal_blocker.visible = get_tree().paused
 confirmation_layer.hide()
 refresh()

func _unhandled_key_input(event: InputEvent) -> void:
 if event.is_action_pressed("ui_cancel"):
  if confirmation_layer.visible: _dismiss_new_game_confirmation()
  else: _toggle_pause()
  get_viewport().set_input_as_handled()

func set_session(snapshot: Dictionary, stock: int, profit_value: int) -> void:
 current_state = snapshot.duplicate(true)
 if balance_label != null:
  balance_label.text = "%s ₽" % _format_money(int(snapshot.get("cash", 150000))) if ShopLocale.language == "ru" else "₽%s" % _format_money(int(snapshot.get("cash", 150000)))
 if time_label != null:
  var cost: int = 0
  var revenue: int = 0
  for entry in snapshot.get("ledger", []):
   var amount: int = int(entry.get("amount", 0))
   if amount < 0: cost -= amount
   else: revenue += amount
  time_label.text = (("Расход %d / Доход %d / Прибыль %d" if ShopLocale.language == "ru" else "Cost %d / Revenue %d / Profit %d") % [cost, revenue, profit_value]) + "   |   " + str(stock) + (" шт." if ShopLocale.language == "ru" else " pcs")

 refresh()

func refresh() -> void:
 if title == null: return
 var order: Dictionary = current_state.get("order", {})
 var phase: String = str(order.get("phase", ""))
 save_badge.text = ("Сохранено" if last_save_ok else "Ошибка сохранения") if ShopLocale.language == "ru" else ("Saved" if last_save_ok else "Save failed")
 save_badge.modulate = Color("86e6b4") if last_save_ok else Color("ff857f")
 title.text = ShopLocale.text("repair_workspace" if repair_mode else ("phone" if phone_mode else "shop"))
 status.text = ShopLocale.text(status_key)
 status.visible = not (repair_mode and status_key in ["repair_select_tool", "repair_step_updated"])
 if repair_mode:
  hint.text = ShopLocale.text("phase_" + phase) if not phase.is_empty() else ShopLocale.text("repair_hint")
  var tools_ru: Dictionary = {"ph000":"PH000 отвёртка", "spudger":"Нейлоновая лопатка", "plastic_pick":"Медиатор", "tweezers":"Пинцет", "meter":"Мультиметр"}
  var tools_en: Dictionary = {"ph000":"PH000 driver", "spudger":"Nylon spudger", "plastic_pick":"Plastic pick", "tweezers":"Tweezers", "meter":"Multimeter"}
  hint.text += "\n" + ("Инструмент: " if ShopLocale.language == "ru" else "Tool: ") + str((tools_ru if ShopLocale.language == "ru" else tools_en).get(selected_tool, "—"))
 else:
  hint.text = ShopLocale.text("phone_hint" if phone_mode else "hint")
 action.text = ShopLocale.text("enter_repair" if action.has_meta("near_bench") and _has_active_order() else ("inspect" if action.has_meta("near_bench") else "bench"))
 action.visible = not phone_mode and not repair_mode
 back.visible = phone_mode or repair_mode
 back.text = ShopLocale.text("back")
 pause_button.tooltip_text = ShopLocale.text("pause")
 resume_button.text = ShopLocale.text("resume")
 motion_button.text = ShopLocale.text("motion")
 language_button.text = "EN" if ShopLocale.language == "ru" else "RU"
 offer_card.visible = not phone_mode and not repair_mode and phase == "offered"
 offer_name.text = "%s · %s" % [ShopLocale.text("offer_title"), str(order.get("customer", ShopLocale.text("customer_name")))]
 if ShopLocale.language == "en":
  for ru_name in ["Алексей", "Нина", "Марк", "Майя"]:
   offer_name.text = offer_name.text.replace(ru_name, {"Алексей":"Alex", "Нина":"Nina", "Марк":"Mark", "Майя":"Maya"}[ru_name])
 offer_detail.text = ShopLocale.text("offer_detail")
 accept_button.text = ShopLocale.text("accept")
 decline_button.text = ShopLocale.text("decline")
 repair_controls.visible = repair_mode
 var stock_count: int = int(current_state.get("inventory", {}).get(RepairDomain.BATTERY_ID, 0))
 purchase_button.text = ShopLocale.text("purchase_battery") if stock_count == 0 else ShopLocale.text("battery_in_tray")
 purchase_button.disabled = stock_count > 0
 purchase_button.visible = phase in ["diagnose", "remove_cover", "remove_screws", "disconnect_flex", "remove_battery", "install_battery"]
 inspect_button.visible = not repair_mode
 inspect_button.text = ShopLocale.text("inspect_from_repair")
 issue_button.text = ShopLocale.text("issue_order")
 issue_button.visible = phase == "issue" and bool(order.get("qc_passed", false)) and not bool(order.get("paid", false))
 cancel_button.text = ShopLocale.text("cancel_order")
 cancel_button.visible = _has_active_order()
 save_button.text = ShopLocale.text("manual_save")
 load_button.text = ShopLocale.text("manual_load")
 new_game_button.text = ShopLocale.text("new_game")
 confirmation_title.text = ShopLocale.text("confirm_new_game_title")
 confirmation_text.text = ShopLocale.text("confirm_new_game")
 confirm_button.text = ShopLocale.text("confirm")
 cancel_confirmation_button.text = ShopLocale.text("cancel")

func _has_active_order() -> bool:
 var order: Dictionary = current_state.get("order", {})
 return not order.is_empty() and str(order.get("phase", "")) not in ["complete", "cancelled", "declined"]

func _format_money(value: int) -> String:
 var digits: String = str(value)
 var result: String = ""
 for index in range(digits.length()):
  if index > 0 and (digits.length() - index) % 3 == 0: result += " "
  result += digits.substr(index, 1)
 return result

func show_status(key: String) -> void:
 status_key = key
 refresh()
