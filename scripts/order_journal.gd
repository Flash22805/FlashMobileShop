class_name OrderJournal
extends Control

signal closed
signal phone_selected(order_id: String)

const PAGE_SIZE: int = 8

var title_label: Label
var summary_label: Label
var safe_center: Control
var safe_content_rect: Rect2
var active_title: Label
var active_rows: VBoxContainer
var archive_title: Label
var archive_rows: VBoxContainer
var empty_label: Label
var page_label: Label
var previous_button: Button
var next_button: Button
var close_button: Button
var records: Array[Dictionary] = []
var archive_records: Array[Dictionary] = []
var active_record: Dictionary = {}
var selection_buttons: Array[Button] = []
var rendered_order_ids: Array[String] = []
var page_index: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.006, 0.018, 0.04, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	safe_center = Control.new()
	safe_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe_center)
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 8)
	margins.add_theme_constant_override("margin_top", 8)
	margins.add_theme_constant_override("margin_right", 8)
	margins.add_theme_constant_override("margin_bottom", 8)
	safe_center.add_child(margins)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margins.add_child(card)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	card.add_child(layout)
	var header := HBoxContainer.new()
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 25)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	close_button = Button.new()
	close_button.custom_minimum_size = Vector2(64, 54)
	close_button.pressed.connect(func(): closed.emit())
	header.add_child(close_button)
	layout.add_child(header)
	summary_label = Label.new()
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.modulate = Color("b9cce4")
	layout.add_child(summary_label)
	active_title = Label.new()
	active_title.add_theme_font_size_override("font_size", 19)
	active_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(active_title)
	active_rows = VBoxContainer.new()
	active_rows.add_theme_constant_override("separation", 7)
	layout.add_child(active_rows)
	archive_title = Label.new()
	archive_title.add_theme_font_size_override("font_size", 19)
	archive_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(archive_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 180
	layout.add_child(scroll)
	archive_rows = VBoxContainer.new()
	archive_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	archive_rows.add_theme_constant_override("separation", 7)
	scroll.add_child(archive_rows)
	empty_label = Label.new()
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_label.modulate = Color("b9cce4")
	layout.add_child(empty_label)
	var paging := HBoxContainer.new()
	previous_button = Button.new()
	previous_button.custom_minimum_size = Vector2(72, 54)
	previous_button.pressed.connect(_previous_page)
	paging.add_child(previous_button)
	page_label = Label.new()
	page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paging.add_child(page_label)
	next_button = Button.new()
	next_button.custom_minimum_size = Vector2(72, 54)
	next_button.pressed.connect(_next_page)
	paging.add_child(next_button)
	layout.add_child(paging)
	hide()
	_apply_text()
	_render()
	if safe_content_rect.size.x <= 0.0 or safe_content_rect.size.y <= 0.0:
		set_safe_content_rect(get_viewport_rect())

func set_safe_content_rect(value: Rect2) -> void:
	safe_content_rect = value
	if safe_center == null:
		return
	safe_center.position = safe_content_rect.position
	safe_center.size = safe_content_rect.size

func set_state(snapshot: Dictionary) -> void:
	records = records_for_state(snapshot)
	archive_records.clear()
	active_record.clear()
	var current: Dictionary = snapshot.get("order", {})
	if _selectable(current):
		active_record = current.duplicate(true)
	for record in records:
		var phase: String = str(record.get("phase", ""))
		if phase in ["complete", "cancelled"]:
			archive_records.append(record)
	var page_count: int = maxi(1, ceili(float(archive_records.size()) / float(PAGE_SIZE)))
	page_index = clampi(page_index, 0, page_count - 1)
	_apply_text()
	_render()

func _apply_text() -> void:
	if title_label == null:
		return
	title_label.text = ShopLocale.text("journal_title")
	close_button.text = ShopLocale.text("journal_close")
	summary_label.text = ShopLocale.text("journal_summary")
	active_title.text = ShopLocale.text("journal_current_section")
	archive_title.text = ShopLocale.text("journal_history_section")
	empty_label.text = ShopLocale.text("journal_empty_history")
	previous_button.text = "‹"
	next_button.text = "›"
	var page_count: int = maxi(1, ceili(float(archive_records.size()) / float(PAGE_SIZE)))
	page_label.text = ShopLocale.text("journal_page") % [page_index + 1, page_count]
	previous_button.disabled = page_index <= 0
	next_button.disabled = page_index + 1 >= page_count

func _render() -> void:
	if active_rows == null:
		return
	for row in active_rows.get_children():
		row.queue_free()
	for row in archive_rows.get_children():
		row.queue_free()
	selection_buttons.clear()
	rendered_order_ids.clear()
	if not active_record.is_empty():
		var active_row: Control = _build_row(active_record, true)
		active_rows.add_child(active_row)
		rendered_order_ids.append(str(active_record.get("id", "")))
	var start: int = page_index * PAGE_SIZE
	var finish: int = mini(start + PAGE_SIZE, archive_records.size())
	for index in range(start, finish):
		var record: Dictionary = archive_records[index]
		archive_rows.add_child(_build_row(record, false))
		rendered_order_ids.append(str(record.get("id", "")))
	empty_label.visible = archive_records.is_empty()
	_apply_text()

func _build_row(record: Dictionary, selectable: bool) -> Control:
	var card := PanelContainer.new()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	card.add_child(content)
	var heading := Label.new()
	heading.text = "%s · %s" % [order_number(str(record.get("id", ""))), model_name(record)]
	heading.add_theme_font_size_override("font_size", 18)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(heading)
	var customer := Label.new()
	customer.text = ShopLocale.text("journal_customer") % localized_customer_name(str(record.get("customer", "")))
	customer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(customer)
	var status := Label.new()
	status.text = status_for(record)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.modulate = Color("9ce8ba") if str(record.get("phase", "")) == "complete" else Color("c4d2e5")
	content.add_child(status)
	if selectable:
		var button := Button.new()
		button.text = ShopLocale.text("journal_select_current")
		button.custom_minimum_size.y = 50
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var order_id: String = str(record.get("id", ""))
		button.pressed.connect(func(): phone_selected.emit(order_id))
		content.add_child(button)
		selection_buttons.append(button)
	return card

func _previous_page() -> void:
	page_index = maxi(0, page_index - 1)
	_render()

func _next_page() -> void:
	var page_count: int = maxi(1, ceili(float(archive_records.size()) / float(PAGE_SIZE)))
	page_index = mini(page_count - 1, page_index + 1)
	_render()

func _selectable(record: Dictionary) -> bool:
	return not record.is_empty() and str(record.get("id", "")) != "" and str(record.get("phase", "")) not in ["offered", "declined", "complete", "cancelled"]

static func records_for_state(snapshot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	for value in snapshot.get("history", []):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = value
		var phase: String = str(record.get("phase", ""))
		var order_id: String = str(record.get("id", ""))
		if order_id.is_empty() or phase not in ["complete", "cancelled"] or (phase == "cancelled" and str(record.get("cancelled_from", "")) == "offered") or seen.has(order_id):
			continue
		seen[order_id] = true
		result.append(record.duplicate(true))
	var current: Dictionary = snapshot.get("order", {})
	var current_id: String = str(current.get("id", ""))
	var current_phase: String = str(current.get("phase", ""))
	var cancelled_before_acceptance: bool = current_phase == "cancelled" and str(current.get("cancelled_from", "")) == "offered"
	if not current_id.is_empty() and current_phase not in ["offered", "declined"] and not cancelled_before_acceptance and not seen.has(current_id):
		result.append(current.duplicate(true))
	result.sort_custom(_record_before)
	return result

static func latest_completed(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for record in records_for_state(snapshot):
		if str(record.get("phase", "")) == "complete" and bool(record.get("paid", false)):
			if result.is_empty() or order_sequence(record) > order_sequence(result):
				result = record
	return result.duplicate(true)

static func status_for(record: Dictionary) -> String:
	var phase: String = str(record.get("phase", ""))
	if phase == "complete" and bool(record.get("paid", false)):
		var amount: String = format_money(int(record.get("quote", 0)))
		return ShopLocale.text("journal_paid") % amount
	if phase == "cancelled":
		return ShopLocale.text("journal_cancelled")
	if phase == "quality":
		return ShopLocale.text("journal_qc_pending")
	if phase == "issue":
		return ShopLocale.text("journal_qc_issue")
	if phase == "rework":
		return ShopLocale.text("journal_qc_rework") % order_number(str(record.get("id", "")))
	if bool(record.get("reworking", false)) and not bool(record.get("qc_passed", false)):
		return ShopLocale.text("journal_rework_progress") % order_number(str(record.get("id", "")))
	if int(record.get("damage", 0)) > 0 and not bool(record.get("qc_passed", false)):
		return ShopLocale.text("journal_damage_recorded") % order_number(str(record.get("id", "")))
	return ShopLocale.text("journal_in_progress")

static func model_name(record: Dictionary) -> String:
	if str(record.get("family", "")) == RepairDomain.FAMILY_ID:
		return ShopLocale.text("model_astra_one")
	return ShopLocale.text("unknown_model")

static func order_number(order_id: String) -> String:
	var value: int = order_sequence({"id": order_id})
	return ("№%04d" if ShopLocale.language == "ru" else "#%04d") % value

static func order_sequence(record: Dictionary) -> int:
	var value: String = str(record.get("id", ""))
	var separator: int = value.rfind("-")
	if separator < 0 or separator + 1 >= value.length():
		return 0
	var suffix: String = value.substr(separator + 1)
	if not suffix.is_valid_int():
		return 0
	return int(suffix)

static func localized_customer_name(value: String) -> String:
	if ShopLocale.language == "en":
		var translated: Dictionary = {"Алексей":"Alex", "Нина":"Nina", "Марк":"Mark", "Майя":"Maya"}
		return str(translated.get(value, value))
	return value

static func format_money(value: int) -> String:
	var digits: String = str(value)
	var result: String = ""
	for index in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += " "
		result += digits.substr(index, 1)
	return result

static func _record_before(first: Dictionary, second: Dictionary) -> bool:
	return order_sequence(first) < order_sequence(second)
