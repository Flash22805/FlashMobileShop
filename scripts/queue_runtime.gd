class_name QueueRuntime
extends RepairDomain

const TERMINAL_PHASES: Array[String] = ["complete", "cancelled", "declined"]

var records: Array[Dictionary] = []
var selected_order_id: String = ""
var incoming_order_id: String = ""
var next_intake_id: int = 1
var reservations: Array[Dictionary] = []

func reset() -> void:
	super.reset()
	records.clear()
	selected_order_id = ""
	incoming_order_id = ""
	next_intake_id = 1
	reservations.clear()
	_rebind_selected_order()
	_reconcile_reservation()

func make_offer(customer_name: String) -> bool:
	if incoming_order_id != "" or next_order_id >= QueueSnapshot.MAX_ID or customer_name.strip_edges().is_empty():
		return false
	var order_id: String = "battery-%d" % next_order_id
	var repair: Dictionary = {
		"id": order_id,
		"customer": customer_name,
		"family": FAMILY_ID,
		"fault": "battery",
		"quote": REPAIR_QUOTE,
		"phase": "offered",
		"removed_screws": 0,
		"tightened_screws": 0,
		"cover_removed": false,
		"flex_connected": true,
		"battery_removed": false,
		"battery_installed": false,
		"installed_family": "",
		"qc_passed": false,
		"paid": false,
		"damage": 0,
		"mistakes": 0,
		"quality_failures": 0,
		"reworking": false,
		"cancelled_from": ""
	}
	records.append({
		"repair": repair,
		"intake_id": 0,
		"customer_id": "customer-" + order_id,
		"handoff_state": "offered"
	})
	next_order_id += 1
	incoming_order_id = order_id
	_reconcile_reservation()
	return true

func can_accept_offer(order_id: String = "") -> String:
	if incoming_order_id.is_empty():
		return "wrong_order"
	if not order_id.is_empty() and order_id != incoming_order_id:
		return "wrong_order"
	if _active_accepted_count() >= 3:
		return "queue_full"
	return ""

func accept_offer() -> bool:
	return accept_offer_for(incoming_order_id)

func accept_offer_for(order_id: String) -> bool:
	if order_id.is_empty() or order_id != incoming_order_id or not can_accept_offer(order_id).is_empty() or next_intake_id >= QueueSnapshot.MAX_ID:
		return false
	var wrapper: Dictionary = _record_ref(incoming_order_id)
	if wrapper.is_empty():
		return false
	var accepted_id: String = incoming_order_id
	var repair: Dictionary = wrapper["repair"]
	repair["phase"] = "diagnose"
	wrapper["intake_id"] = next_intake_id
	wrapper["handoff_state"] = "in_repair"
	next_intake_id += 1
	incoming_order_id = ""
	if selected_order_id.is_empty():
		selected_order_id = accepted_id
	_rebind_selected_order()
	_reconcile_reservation()
	return true

func decline_offer() -> bool:
	return decline_offer_for(incoming_order_id)

func decline_offer_for(order_id: String) -> bool:
	if incoming_order_id.is_empty() or order_id != incoming_order_id:
		return false
	var wrapper: Dictionary = _record_ref(incoming_order_id)
	if wrapper.is_empty():
		return false
	var repair: Dictionary = wrapper["repair"]
	repair["phase"] = "declined"
	wrapper["handoff_state"] = "not_accepted"
	incoming_order_id = ""
	_reconcile_reservation()
	return true

func can_select_order(order_id: String) -> bool:
	if order_id.is_empty():
		return false
	var wrapper: Dictionary = _record_ref(order_id)
	if wrapper.is_empty() or int(wrapper.get("intake_id", 0)) <= 0:
		return false
	return _is_active_repair(wrapper["repair"])

func select_order(order_id: String) -> bool:
	if not can_select_order(order_id):
		return false
	if selected_order_id == order_id:
		return true
	selected_order_id = order_id
	_rebind_selected_order()
	return true

func cancel_order() -> bool:
	return cancel_order_for(selected_order_id)

func cancel_order_for(order_id: String) -> bool:
	var target_id: String = order_id
	var wrapper: Dictionary = _record_ref(target_id)
	if wrapper.is_empty():
		return false
	if int(wrapper.get("intake_id", 0)) > 0 and target_id != selected_order_id:
		return false
	var repair: Dictionary = wrapper["repair"]
	if str(repair.get("phase", "")) in TERMINAL_PHASES:
		return false
	repair["cancelled_from"] = str(repair["phase"])
	repair["phase"] = "cancelled"
	if int(wrapper.get("intake_id", 0)) > 0:
		wrapper["handoff_state"] = "returned_unpaid"
	else:
		wrapper["handoff_state"] = "not_accepted"
	if incoming_order_id == target_id:
		incoming_order_id = ""
	if selected_order_id == target_id:
		selected_order_id = _oldest_active_order_id(target_id)
	_rebind_selected_order()
	_reconcile_reservation()
	return true

func can_apply(action: String, payload: Dictionary = {}) -> String:
	if action == "issue" and not order.is_empty() and str(order.get("phase", "")) == "issue":
		return "queue_pickup_pending"
	return super.can_apply(action, payload)

func apply_action(action: String, payload: Dictionary = {}) -> bool:
	if action == "issue" and not can_apply(action, payload).is_empty():
		return false
	var applied: bool = super.apply_action(action, payload)
	if not applied:
		return false
	_sync_selected_handoff()
	if not order.is_empty() and str(order.get("phase", "")) in TERMINAL_PHASES:
		selected_order_id = _oldest_active_order_id(selected_order_id)
		_rebind_selected_order()
	_reconcile_reservation()
	return true

func record_rejection(reason: String, action: String) -> void:
	super.record_rejection(reason, action)
	_sync_selected_handoff()

func snapshot() -> Dictionary:
	return {
		"version": QueueSnapshot.VERSION,
		"cash": cash,
		"inventory": inventory.duplicate(true),
		"ledger": ledger.duplicate(true),
		"settings": settings.duplicate(true),
		"supplies": supplies.duplicate(true),
		"next_supply_id": next_supply_id,
		"next_order_id": next_order_id,
		"next_intake_id": next_intake_id,
		"records": records.duplicate(true),
		"selected_order_id": selected_order_id,
		"incoming_order_id": incoming_order_id,
		"reservations": reservations.duplicate(true)
	}

func restore(data: Dictionary) -> bool:
	var candidate: Dictionary = {}
	var version: Variant = data.get("version")
	if typeof(version) in [TYPE_INT, TYPE_FLOAT] and float(version) == 3.0:
		candidate = QueueSnapshot.migrate_v3_to_v4(data)
	else:
		candidate = QueueSnapshot.normalize_snapshot(data)
		if QueueSnapshot.validate_snapshot(candidate) != "":
			return false
	if candidate.is_empty() or QueueSnapshot.validate_snapshot(candidate) != "":
		return false
	cash = int(candidate["cash"])
	inventory = candidate["inventory"].duplicate(true)
	ledger.clear()
	for entry in candidate["ledger"]:
		ledger.append(entry.duplicate(true))
	settings = candidate["settings"].duplicate(true)
	supplies.clear()
	for supply in candidate["supplies"]:
		supplies.append(supply.duplicate(true))
	next_supply_id = int(candidate["next_supply_id"])
	next_order_id = int(candidate["next_order_id"])
	next_intake_id = int(candidate["next_intake_id"])
	records.clear()
	for wrapper in candidate["records"]:
		records.append(wrapper.duplicate(true))
	selected_order_id = str(candidate["selected_order_id"])
	incoming_order_id = str(candidate["incoming_order_id"])
	history.clear()
	_rebind_selected_order()
	_reconcile_reservation()
	return true

func presentation_snapshot() -> Dictionary:
	var selected_repair: Dictionary = _repair_copy(selected_order_id)
	var incoming_repair: Dictionary = _repair_copy(incoming_order_id)
	var accepted_records: Array[Dictionary] = []
	var active_orders: Array[Dictionary] = []
	var terminal_history: Array[Dictionary] = []
	var waiting_for_parts: Array[String] = []
	var reserved_ids: Dictionary = {}
	for value in reservations:
		reserved_ids[str(value.get("order_id", ""))] = true
	for wrapper in records:
		if int(wrapper.get("intake_id", 0)) <= 0:
			continue
		var wrapper_copy: Dictionary = wrapper.duplicate(true)
		var repair: Dictionary = wrapper_copy["repair"]
		accepted_records.append(wrapper_copy)
		if _is_active_repair(repair):
			active_orders.append(repair.duplicate(true))
			if not bool(repair.get("battery_installed", false)) and not reserved_ids.has(str(repair.get("id", ""))):
				waiting_for_parts.append(str(repair.get("id", "")))
		elif str(repair.get("phase", "")) in ["complete", "cancelled"]:
			terminal_history.append(repair.duplicate(true))
	var selected_reservation: Dictionary = {}
	for value in reservations:
		if str(value.get("order_id", "")) == selected_order_id:
			selected_reservation = value.duplicate(true)
			break
	return {
		"version": SAVE_VERSION,
		"cash": cash,
		"inventory": inventory.duplicate(true),
		"order": selected_repair,
		"ledger": ledger.duplicate(true),
		"settings": settings.duplicate(true),
		"history": terminal_history,
		"next_order_id": next_order_id,
		"next_supply_id": next_supply_id,
		"supplies": supplies.duplicate(true),
		"reservation": selected_reservation,
		"queue_mode": true,
		"selected_order_id": selected_order_id,
		"incoming_order_id": incoming_order_id,
		"incoming_offer": incoming_repair,
		"active_orders": active_orders,
		"queue_records": accepted_records,
		"waiting_for_parts": waiting_for_parts,
		"reservations": reservations.duplicate(true)
	}

func record_for(order_id: String) -> Dictionary:
	return _record_ref(order_id).duplicate(true)

func available_stock() -> int:
	return maxi(0, int(inventory.get(BATTERY_ID, 0)) - reservations.size())

func reserved_for(order_id: String) -> bool:
	for value in reservations:
		if str(value.get("order_id", "")) == order_id and str(value.get("item", "")) == BATTERY_ID and int(value.get("quantity", 0)) == 1:
			return true
	return false

func reservation_for(order_id: String) -> Dictionary:
	for value in reservations:
		if str(value.get("order_id", "")) == order_id:
			return value.duplicate(true)
	return {}

func _reconcile_reservation() -> void:
	reservations = QueueSnapshot.expected_reservations(records, inventory)
	reservation = reservations[0].duplicate(true) if not reservations.is_empty() else {}

func _record_ref(order_id: String) -> Dictionary:
	for wrapper in records:
		if typeof(wrapper.get("repair")) == TYPE_DICTIONARY and str(wrapper["repair"].get("id", "")) == order_id:
			return wrapper
	return {}

func _repair_copy(order_id: String) -> Dictionary:
	var wrapper: Dictionary = _record_ref(order_id)
	return wrapper["repair"].duplicate(true) if not wrapper.is_empty() else {}

func _rebind_selected_order() -> void:
	var wrapper: Dictionary = _record_ref(selected_order_id)
	if wrapper.is_empty():
		order = {}
		return
	order = wrapper["repair"]

func _sync_selected_handoff() -> void:
	if order.is_empty():
		return
	var wrapper: Dictionary = _record_ref(str(order.get("id", "")))
	if wrapper.is_empty():
		return
	var phase: String = str(order.get("phase", ""))
	match phase:
		"offered":
			wrapper["handoff_state"] = "offered"
		"declined":
			wrapper["handoff_state"] = "not_accepted"
		"cancelled":
			wrapper["handoff_state"] = "returned_unpaid" if int(wrapper.get("intake_id", 0)) > 0 else "not_accepted"
		"complete":
			wrapper["handoff_state"] = "picked_up"
		"issue":
			wrapper["handoff_state"] = "ready_for_pickup"
		_:
			wrapper["handoff_state"] = "in_repair"

func _active_accepted_count() -> int:
	var count: int = 0
	for wrapper in records:
		if int(wrapper.get("intake_id", 0)) > 0 and _is_active_repair(wrapper["repair"]):
			count += 1
	return count

func _oldest_active_order_id(exclude_id: String = "") -> String:
	var oldest_intake: int = QueueSnapshot.MAX_ID
	var result: String = ""
	for wrapper in records:
		if int(wrapper.get("intake_id", 0)) <= 0 or str(wrapper["repair"].get("id", "")) == exclude_id:
			continue
		if not _is_active_repair(wrapper["repair"]):
			continue
		var intake: int = int(wrapper["intake_id"])
		if intake < oldest_intake:
			oldest_intake = intake
			result = str(wrapper["repair"].get("id", ""))
	return result

static func _is_active_repair(repair: Dictionary) -> bool:
	return str(repair.get("phase", "")) not in ["offered", "complete", "cancelled", "declined"]
