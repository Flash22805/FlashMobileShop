class_name ShopHUD
extends CanvasLayer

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
var confirm_new_game: ConfirmationDialog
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
 _build_modal(layout)
 get_viewport().size_changed.connect(_safe_area)
 _safe_area()
 refresh()

func _button(text_value: String, callback: Callable) -> Button:
 var button := Button.new()
 button.text = text_value
 button.custom_minimum_size = Vector2(64, 58)
 button.pressed.connect(callback)
 return button

func _build_modal(layout: VBoxContainer) -> void:
 modal = PanelContainer.new()
 modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 root.add_child(modal)
 var center := CenterContainer.new()
 modal.add_child(center)
 var list := VBoxContainer.new()
 list.custom_minimum_size.x = 420
 list.add_theme_constant_override("separation", 12)
 center.add_child(list)
 resume_button = _button("", _toggle_pause)
 list.add_child(resume_button)
 save_button = _button("", func(): save_requested.emit())
 list.add_child(save_button)
 load_button = _button("", func(): load_requested.emit())
 list.add_child(load_button)
 cancel_button = _button("", func(): cancel_order_requested.emit())
 list.add_child(cancel_button)
 new_game_button = _button("", _ask_new_game)
 list.add_child(new_game_button)
 motion_button = CheckButton.new()
 motion_button.custom_minimum_size.y = 54
 motion_button.toggled.connect(func(value: bool): motion_changed.emit(value))
 list.add_child(motion_button)
 confirm_new_game = ConfirmationDialog.new()
 confirm_new_game.title = ShopLocale.text("confirm_new_game_title")
 confirm_new_game.dialog_text = ShopLocale.text("confirm_new_game")
 confirm_new_game.ok_button_text = ShopLocale.text("confirm")
 confirm_new_game.cancel_button_text = ShopLocale.text("cancel")
 confirm_new_game.confirmed.connect(func(): new_game_requested.emit())
 add_child(confirm_new_game)
 modal.hide()

func _ask_new_game() -> void:
 confirm_new_game.popup_centered()

func _safe_area() -> void:
 var inset_top: int = 36
 var inset_bottom: int = 28
 if OS.has_feature("mobile"):
  var area: Rect2i = DisplayServer.get_display_safe_area()
  var screen_size := DisplayServer.screen_get_size()
  if area.size.y > 0 and screen_size.y > 0:
   var scale_y: float = root.size.y / float(screen_size.y)
   inset_top = maxi(inset_top, int(area.position.y * scale_y))
   inset_bottom = maxi(inset_bottom, int((screen_size.y - area.end.y) * scale_y))
 safe.add_theme_constant_override("margin_left", 24)
 safe.add_theme_constant_override("margin_right", 24)
 safe.add_theme_constant_override("margin_top", inset_top)
 safe.add_theme_constant_override("margin_bottom", inset_bottom)

func _toggle_language() -> void:
 ShopLocale.language = "en" if ShopLocale.language == "ru" else "ru"
 language_changed.emit(ShopLocale.language)
 refresh()

func _toggle_pause() -> void:
 get_tree().paused = not get_tree().paused
 modal.visible = get_tree().paused
 refresh()

func _unhandled_key_input(event: InputEvent) -> void:
 if event.is_action_pressed("ui_cancel"):
  _toggle_pause()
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
