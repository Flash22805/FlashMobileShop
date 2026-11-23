class_name ShopHUD
extends CanvasLayer
signal bench_requested
signal back_requested
signal motion_changed(enabled: bool)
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
var status_key: String = "loading"
var safe: MarginContainer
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
 panel.bg_color = Color(0.055, 0.105, 0.19, 0.88)
 panel.border_color = Color(0.48, 0.66, 0.87, 0.3)
 panel.set_border_width_all(1)
 panel.set_corner_radius_all(22)
 panel.content_margin_left = 22
 panel.content_margin_right = 22
 panel.content_margin_top = 14
 panel.content_margin_bottom = 14
 theme.set_stylebox("panel", "PanelContainer", panel)
 var button := panel.duplicate() as StyleBoxFlat
 button.bg_color = Color(0.13, 0.34, 0.66, 0.94)
 theme.set_stylebox("normal", "Button", button)
 var hover := button.duplicate() as StyleBoxFlat
 hover.bg_color = Color("3888ff")
 theme.set_stylebox("hover", "Button", hover)
 theme.set_stylebox("pressed", "Button", hover)
 root.theme = theme
 safe = MarginContainer.new()
 safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
 root.add_child(safe)
 var layout := VBoxContainer.new()
 layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
 layout.add_theme_constant_override("separation", 12)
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
 layout.add_child(header)
 var info := PanelContainer.new()
 var info_layout := VBoxContainer.new()
 var balance := Label.new()
 balance.text = "150 000 ₽"
 balance.add_theme_font_size_override("font_size", 34)
 info_layout.add_child(balance)
 time_label = Label.new()
 time_label.modulate = Color("a8b9cf")
 info_layout.add_child(time_label)
 info.add_child(info_layout)
 layout.add_child(info)
 var spacer := Control.new()
 spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
 spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
 layout.add_child(spacer)
 var context := PanelContainer.new()
 var context_layout := VBoxContainer.new()
 context_layout.add_theme_constant_override("separation", 8)
 status = Label.new()
 status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 context_layout.add_child(status)
 hint = Label.new()
 hint.add_theme_font_size_override("font_size", 19)
 hint.modulate = Color("a8b9cf")
 hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 context_layout.add_child(hint)
 context.add_child(context_layout)
 layout.add_child(context)
 action = _button("", func(): bench_requested.emit())
 layout.add_child(action)
 back = _button("", func(): back_requested.emit())
 back.visible = false
 layout.add_child(back)
 _build_modal()
 get_viewport().size_changed.connect(_safe_area)
 _safe_area()
 refresh()
func _button(text: String, callback: Callable) -> Button:
 var b := Button.new()
 b.text = text
 b.custom_minimum_size = Vector2(64, 64)
 b.pressed.connect(callback)
 return b
func _build_modal() -> void:
 modal = PanelContainer.new()
 modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 root.add_child(modal)
 var center := CenterContainer.new()
 modal.add_child(center)
 var list := VBoxContainer.new()
 list.custom_minimum_size.x = 420
 list.add_theme_constant_override("separation", 24)
 center.add_child(list)
 resume_button = _button("", _toggle_pause)
 list.add_child(resume_button)
 motion_button = CheckButton.new()
 motion_button.custom_minimum_size.y = 70
 motion_button.toggled.connect(func(value: bool): motion_changed.emit(value))
 list.add_child(motion_button)
 modal.hide()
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
 refresh()
func _toggle_pause() -> void:
 get_tree().paused = not get_tree().paused
 modal.visible = get_tree().paused
 refresh()
func _unhandled_key_input(event: InputEvent) -> void:
 if event.is_action_pressed("ui_cancel"):
  _toggle_pause()
  get_viewport().set_input_as_handled()
func refresh() -> void:
 title.text = ShopLocale.text("phone" if phone_mode else "shop")
 time_label.text = ShopLocale.text("time")
 hint.text = ShopLocale.text("phone_hint" if phone_mode else "hint")
 status.text = ShopLocale.text(status_key)
 action.text = ShopLocale.text("inspect" if action.has_meta("near_bench") else "bench")
 action.visible = not phone_mode
 back.visible = phone_mode
 back.text = ShopLocale.text("back")
 pause_button.tooltip_text = ShopLocale.text("pause")
 resume_button.text = ShopLocale.text("resume")
 motion_button.text = ShopLocale.text("motion")
 language_button.text = "EN" if ShopLocale.language == "ru" else "RU"
func show_status(key: String) -> void:
 status_key = key
 refresh()
