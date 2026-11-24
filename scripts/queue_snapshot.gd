class_name QueueSnapshot
extends RefCounted

const VERSION: int = 4
const STARTING_CASH: int = 150000
const MAX_BALANCE: int = 100000000
const MAX_ID: int = 1000000
const BATTERY_ID: String = "astra_one_battery"
const REPAIR_ITEM: String = "astra_one_battery_repair"
const WRAPPER_FIELDS: Array[String] = ["repair", "intake_id", "customer_id", "handoff_state"]
const SNAPSHOT_FIELDS: Array[String] = [
	"version", "cash", "inventory", "ledger", "settings", "supplies",
	"next_supply_id", "next_order_id", "next_intake_id", "records",
	"selected_order_id", "incoming_order_id", "reservations"
]
const HANDOFF_STATES: Array[String] = ["offered", "not_accepted", "in_repair", "ready_for_pickup", "picked_up", "returned_unpaid"]

static func normalize_snapshot(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var result: Dictionary = raw.duplicate(true)
	for key in ["version", "cash", "next_supply_id", "next_order_id", "next_intake_id"]:
		_normalize_number(result, key, 0, MAX_BALANCE)
	if typeof(result.get("inventory")) == TYPE_DICTIONARY:
		_normalize_number(result["inventory"], BATTERY_ID, 0, InventoryDomain.STOCK_CAPACITY)
	if typeof(result.get("ledger")) == TYPE_ARRAY:
		for value in result["ledger"]:
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = value
			_normalize_number(entry, "amount", -MAX_BALANCE, MAX_BALANCE)
			_normalize_number(entry, "balance", -MAX_BALANCE, MAX_BALANCE)
			if entry.get("kind") == "supply_cost":
				_normalize_number(entry, "quantity", 1, 3)
			elif entry.get("kind") == "stock_receipt":
				_normalize_number(entry, "pack_index", 0, 2)
	if typeof(result.get("supplies")) == TYPE_ARRAY:
		for value in result["supplies"]:
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var supply: Dictionary = value
			_normalize_number(supply, "quantity", 1, 3)
			_normalize_number(supply, "unit_cost", 0, MAX_BALANCE)
			_normalize_number(supply, "total_cost", 0, MAX_BALANCE)
			_normalize_number(supply, "remaining_ms", 0, 30000)
			_normalize_number(supply, "flaps_opened", 0, 15)
			_normalize_number(supply, "stored_mask", 0, 7)
	if typeof(result.get("reservations")) == TYPE_ARRAY:
		for value in result["reservations"]:
			if typeof(value) == TYPE_DICTIONARY:
				_normalize_number(value, "quantity", 1, 1)
	if typeof(result.get("records")) == TYPE_ARRAY:
		for value in result["records"]:
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var wrapper: Dictionary = value
			_normalize_number(wrapper, "intake_id", 0, MAX_BALANCE)
			if typeof(wrapper.get("repair")) != TYPE_DICTIONARY:
				continue
			var repair: Dictionary = wrapper["repair"]
			for key in ["quote", "removed_screws", "tightened_screws", "damage", "mistakes", "quality_failures"]:
				_normalize_number(repair, key, 0, MAX_BALANCE)
	return result

static func validate_snapshot(raw: Variant) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "invalid_save_shape"
	var source: Dictionary = raw
	if _is_future_version(source):
		return "unsupported_version"
	var data: Dictionary = normalize_snapshot(source)
	for field in SNAPSHOT_FIELDS:
		if not data.has(field):
			return "incomplete_save"
	if not _exact_keys(data, SNAPSHOT_FIELDS):
		return "invalid_v4_shape"
	if typeof(data["version"]) != TYPE_INT or data["version"] != VERSION:
		return "unsupported_version"
	if typeof(data["cash"]) != TYPE_INT or not _integer(data["cash"], 0, MAX_BALANCE):
		return "invalid_cash"
	if typeof(data["next_order_id"]) != TYPE_INT or not _integer(data["next_order_id"], 1, MAX_ID):
		return "invalid_order_counter"
	if typeof(data["next_intake_id"]) != TYPE_INT or not _integer(data["next_intake_id"], 1, MAX_ID):
		return "invalid_intake_counter"
	if typeof(data["next_supply_id"]) != TYPE_INT or not _integer(data["next_supply_id"], 1, MAX_ID):
		return "invalid_supply_counter"
	if typeof(data["inventory"]) != TYPE_DICTIONARY or data["inventory"].size() != 1:
		return "invalid_inventory"
	if typeof(data["inventory"].get(BATTERY_ID)) != TYPE_INT or not _integer(data["inventory"][BATTERY_ID], 0, InventoryDomain.STOCK_CAPACITY):
		return "invalid_inventory"
	if typeof(data["ledger"]) != TYPE_ARRAY or typeof(data["settings"]) != TYPE_DICTIONARY:
		return "invalid_save_shape"
	if not data["settings"].has_all(["language", "reduced_motion"]):
		return "invalid_settings"
	if typeof(data["settings"]["language"]) != TYPE_STRING or data["settings"]["language"] not in ["ru", "en"] or typeof(data["settings"]["reduced_motion"]) != TYPE_BOOL:
		return "invalid_settings"
	if typeof(data["supplies"]) != TYPE_ARRAY or typeof(data["records"]) != TYPE_ARRAY:
		return "invalid_save_shape"
	if typeof(data["selected_order_id"]) != TYPE_STRING or typeof(data["incoming_order_id"]) != TYPE_STRING:
		return "invalid_order_reference"

	var records: Array = data["records"]
	if records.size() != int(data["next_order_id"]) - 1:
		return "invalid_order_counter"
	var by_id: Dictionary = {}
	var accepted_count: int = 0
	var active_count: int = 0
	var offered_ids: Array[String] = []
	var active_ids: Dictionary = {}
	for index in range(records.size()):
		if typeof(records[index]) != TYPE_DICTIONARY:
			return "invalid_record"
		var wrapper: Dictionary = records[index]
		if not _exact_keys(wrapper, WRAPPER_FIELDS):
			return "invalid_record_shape"
		if typeof(wrapper["repair"]) != TYPE_DICTIONARY:
			return "invalid_order"
		var repair: Dictionary = wrapper["repair"]
		var repair_error: String = RepairDomain._validate_job(repair)
		if not repair_error.is_empty():
			return repair_error
		var expected_id: String = "battery-%d" % (index + 1)
		if repair["id"] != expected_id:
			return "invalid_order_counter"
		if by_id.has(expected_id):
			return "invalid_order_counter"
		by_id[expected_id] = wrapper
		if typeof(wrapper["intake_id"]) != TYPE_INT or not _integer(wrapper["intake_id"], 0, MAX_ID):
			return "invalid_intake_counter"
		if typeof(wrapper["customer_id"]) != TYPE_STRING or wrapper["customer_id"] != _customer_id(expected_id):
			return "invalid_customer_id"
		if typeof(wrapper["handoff_state"]) != TYPE_STRING or wrapper["handoff_state"] not in HANDOFF_STATES:
			return "invalid_handoff_state"
		var accepted: bool = _is_accepted_repair(repair)
		if accepted:
			accepted_count += 1
			if int(wrapper["intake_id"]) != accepted_count:
				return "invalid_intake_counter"
		else:
			if int(wrapper["intake_id"]) != 0:
				return "invalid_intake_counter"
		if wrapper["handoff_state"] != _expected_handoff_state(repair):
			return "invalid_handoff_state"
		if str(repair["phase"]) == "offered":
			offered_ids.append(expected_id)
		if accepted and _is_active_repair(repair):
			active_count += 1
			active_ids[expected_id] = true
	if data["next_order_id"] != records.size() + 1:
		return "invalid_order_counter"
	if data["next_intake_id"] != accepted_count + 1:
		return "invalid_intake_counter"
	if active_count > 3:
		return "queue_capacity_exceeded"
	if offered_ids.size() > 1:
		return "multiple_incoming_offers"
	if not offered_ids.is_empty() and offered_ids[0] != str(records.back()["repair"]["id"]):
		return "invalid_incoming_offer"
	var expected_incoming: String = offered_ids[0] if not offered_ids.is_empty() else ""
	if data["incoming_order_id"] != expected_incoming:
		return "invalid_order_reference"
	var selected_id: String = data["selected_order_id"]
	if active_count == 0:
		if not selected_id.is_empty():
			return "invalid_order_reference"
	elif selected_id.is_empty() or not active_ids.has(selected_id):
		return "invalid_order_reference"

	var supplies_error: String = InventoryDomain._validate_supplies(data["supplies"], int(data["next_supply_id"]))
	if not supplies_error.is_empty():
		return supplies_error
	var expected: Array[Dictionary] = expected_reservations(records, data["inventory"])
	if typeof(data["reservations"]) != TYPE_ARRAY:
		return "invalid_reservation"
	for reservation in data["reservations"]:
		if typeof(reservation) != TYPE_DICTIONARY or not _exact_keys(reservation, ["order_id", "item", "quantity"]):
			return "invalid_reservation"
		if typeof(reservation["order_id"]) != TYPE_STRING or typeof(reservation["item"]) != TYPE_STRING or typeof(reservation["quantity"]) != TYPE_INT:
			return "invalid_reservation"
		if reservation["item"] != BATTERY_ID or reservation["quantity"] != 1:
			return "invalid_reservation"
	if data["reservations"] != expected:
		return "invalid_reservation"
	return _validate_ledger(data, by_id)

static func migrate_v3_to_v4(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var source_raw: Dictionary = raw
	if _is_future_version(source_raw):
		return {}
	if RepairDomain.validate_snapshot(source_raw) != "":
		return {}
	var source: Dictionary = InventoryDomain.normalize_v3_snapshot(source_raw)
	if typeof(source.get("version")) != TYPE_INT or source["version"] != 3:
		return {}
	var migrated: Dictionary = {
		"version": VERSION,
		"cash": source["cash"],
		"inventory": source["inventory"].duplicate(true),
		"ledger": source["ledger"].duplicate(true),
		"settings": source["settings"].duplicate(true),
		"supplies": source["supplies"].duplicate(true),
		"next_supply_id": source["next_supply_id"],
		"next_order_id": source["next_order_id"],
		"next_intake_id": 1,
		"records": [],
		"selected_order_id": "",
		"incoming_order_id": "",
		"reservations": []
	}
	var legacy_records: Array = source["history"].duplicate(true)
	var current_order: Dictionary = source["order"]
	if not current_order.is_empty():
		legacy_records.append(current_order)
	var migrated_records: Array[Dictionary] = []
	var accepted_count: int = 0
	for legacy_value in legacy_records:
		var repair: Dictionary = legacy_value.duplicate(true)
		var accepted: bool = _is_accepted_repair(repair)
		var intake_id: int = 0
		if accepted:
			accepted_count += 1
			intake_id = accepted_count
		var record_id: String = str(repair["id"])
		migrated_records.append({
			"repair": repair,
			"intake_id": intake_id,
			"customer_id": _customer_id(record_id),
			"handoff_state": _expected_handoff_state(repair)
		})
		if record_id == str(current_order.get("id", "")):
			if str(repair["phase"]) == "offered":
				migrated["incoming_order_id"] = record_id
			elif accepted and _is_active_repair(repair):
				migrated["selected_order_id"] = record_id
	migrated["records"] = migrated_records
	migrated["next_intake_id"] = accepted_count + 1
	migrated["reservations"] = expected_reservations(migrated_records, migrated["inventory"])
	if not validate_snapshot(migrated).is_empty():
		return {}
	return migrated

static func expected_reservations(records: Array, inventory: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var stock: int = int(inventory.get(BATTERY_ID, 0))
	if stock <= 0:
		return result
	var eligible: Array[Dictionary] = []
	for value in records:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var wrapper: Dictionary = value
		if typeof(wrapper.get("repair")) != TYPE_DICTIONARY:
			continue
		var repair: Dictionary = wrapper["repair"]
		if int(wrapper.get("intake_id", 0)) <= 0 or not _is_active_repair(repair) or bool(repair.get("battery_installed", false)):
			continue
		eligible.append(wrapper)
	eligible.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return int(left["intake_id"]) < int(right["intake_id"]))
	for wrapper in eligible:
		var repair: Dictionary = wrapper["repair"]
		result.append({"order_id": str(repair.get("id", "")), "item": BATTERY_ID, "quantity": 1})
		stock -= 1
		if stock == 0:
			break
	return result

static func _validate_ledger(data: Dictionary, known: Dictionary) -> String:
	var balance: int = STARTING_CASH
	var stock: int = 0
	var outstanding_packs: int = 0
	var consumed: Dictionary = {}
	var revenues: Dictionary = {}
	var supply_cost_count: int = 0
	var received_masks: Dictionary = {}
	var supply_indices: Dictionary = {}
	for index in range(data["supplies"].size()):
		var supply: Dictionary = data["supplies"][index]
		supply_indices[supply["id"]] = index
		received_masks[supply["id"]] = 0
	for value in data["ledger"]:
		if typeof(value) != TYPE_DICTIONARY:
			return "invalid_ledger"
		var entry: Dictionary = value
		if not entry.has_all(InventoryDomain.LEDGER_BASE_FIELDS):
			return "invalid_ledger"
		if typeof(entry["kind"]) != TYPE_STRING or typeof(entry["item"]) != TYPE_STRING or typeof(entry["order_id"]) != TYPE_STRING or typeof(entry["amount"]) != TYPE_INT or typeof(entry["balance"]) != TYPE_INT:
			return "invalid_ledger"
		if not _integer(entry["amount"], -MAX_BALANCE, MAX_BALANCE) or not _integer(entry["balance"], -MAX_BALANCE, MAX_BALANCE):
			return "invalid_ledger"
		var order_id: String = entry["order_id"]
		match entry["kind"]:
			"cost":
				if entry["item"] != BATTERY_ID or entry["amount"] != -InventoryDomain.BATTERY_COST or order_id != "" or stock != 0:
					return "invalid_purchase"
				if stock + outstanding_packs + 1 > InventoryDomain.STOCK_CAPACITY:
					return "invalid_inventory"
				stock += 1
			"consume":
				if entry["item"] != BATTERY_ID or entry["amount"] != 0 or not known.has(order_id) or consumed.has(order_id) or stock < 1:
					return "invalid_consumption"
				consumed[order_id] = true
				stock -= 1
			"revenue":
				if entry["item"] != REPAIR_ITEM or entry["amount"] != RepairDomain.REPAIR_QUOTE or not known.has(order_id) or revenues.has(order_id) or not consumed.has(order_id):
					return "invalid_revenue"
				revenues[order_id] = true
			"supply_cost":
				if not _exact_keys(entry, ["kind", "item", "amount", "balance", "order_id", "supply_id", "quantity"]):
					return "invalid_supply_ledger"
				if entry["item"] != BATTERY_ID or order_id != "" or typeof(entry["supply_id"]) != TYPE_STRING or typeof(entry["quantity"]) != TYPE_INT:
					return "invalid_supply_ledger"
				if entry["quantity"] < 1 or entry["quantity"] > 3 or supply_cost_count >= data["supplies"].size():
					return "invalid_supply_ledger"
				var supply: Dictionary = data["supplies"][supply_cost_count]
				if entry["supply_id"] != supply["id"] or entry["quantity"] != supply["quantity"] or entry["amount"] != -int(supply["total_cost"]):
					return "invalid_supply_ledger"
				if supply_cost_count > 0:
					var previous: Dictionary = data["supplies"][supply_cost_count - 1]
					var previous_full: int = (1 << int(previous["quantity"])) - 1
					if previous["phase"] != "stored" or int(received_masks[previous["id"]]) != previous_full:
						return "invalid_supply_order"
				if stock + outstanding_packs + int(supply["quantity"]) > InventoryDomain.STOCK_CAPACITY:
					return "invalid_inventory"
				outstanding_packs += int(supply["quantity"])
				supply_cost_count += 1
			"stock_receipt":
				if not _exact_keys(entry, ["kind", "item", "amount", "balance", "order_id", "supply_id", "pack_index"]):
					return "invalid_supply_receipt"
				if entry["item"] != BATTERY_ID or entry["amount"] != 0 or order_id != "" or typeof(entry["supply_id"]) != TYPE_STRING or typeof(entry["pack_index"]) != TYPE_INT:
					return "invalid_supply_receipt"
				if not supply_indices.has(entry["supply_id"]):
					return "invalid_supply_receipt"
				var supply_index: int = int(supply_indices[entry["supply_id"]])
				var receipt_supply: Dictionary = data["supplies"][supply_index]
				var pack_index: int = entry["pack_index"]
				if supply_index >= supply_cost_count or pack_index < 0 or pack_index >= int(receipt_supply["quantity"]):
					return "invalid_supply_receipt"
				if receipt_supply["phase"] not in ["receipt_checked", "stored"] or int(receipt_supply["flaps_opened"]) != 15:
					return "invalid_supply_receipt"
				var bit: int = 1 << pack_index
				if (int(receipt_supply["stored_mask"]) & bit) == 0 or (int(received_masks[entry["supply_id"]]) & bit) != 0:
					return "invalid_supply_receipt"
				if outstanding_packs < 1 or stock + outstanding_packs > InventoryDomain.STOCK_CAPACITY:
					return "invalid_supply_receipt"
				received_masks[entry["supply_id"]] = int(received_masks[entry["supply_id"]]) | bit
				outstanding_packs -= 1
				stock += 1
			_:
				return "invalid_ledger"
		balance += int(entry["amount"])
		if balance < 0 or balance > MAX_BALANCE or int(entry["balance"]) != balance:
			return "invalid_balance"
		if stock < 0 or stock > InventoryDomain.STOCK_CAPACITY or stock + outstanding_packs > InventoryDomain.STOCK_CAPACITY:
			return "invalid_inventory"
	if supply_cost_count != data["supplies"].size():
		return "invalid_supply_ledger"
	for supply in data["supplies"]:
		if int(received_masks[supply["id"]]) != int(supply["stored_mask"]):
			return "invalid_supply_receipt"
	if balance != data["cash"] or stock != int(data["inventory"][BATTERY_ID]):
		return "invalid_accounting"
	for order_id in known:
		var repair: Dictionary = known[order_id]["repair"]
		if consumed.has(order_id) != bool(repair["battery_installed"]):
			return "invalid_consumption"
		if revenues.has(order_id) != bool(repair["paid"]):
			return "invalid_revenue"
	return ""

static func _is_accepted_repair(repair: Dictionary) -> bool:
	var phase: String = str(repair.get("phase", ""))
	if phase in ["offered", "declined"]:
		return false
	if phase == "cancelled" and str(repair.get("cancelled_from", "")) == "offered":
		return false
	return true

static func _is_active_repair(repair: Dictionary) -> bool:
	return str(repair.get("phase", "")) not in ["offered", "complete", "cancelled", "declined"]

static func _expected_handoff_state(repair: Dictionary) -> String:
	var phase: String = str(repair.get("phase", ""))
	match phase:
		"offered":
			return "offered"
		"declined":
			return "not_accepted"
		"cancelled":
			return "not_accepted" if str(repair.get("cancelled_from", "")) == "offered" else "returned_unpaid"
		"complete":
			return "picked_up"
		"issue":
			return "ready_for_pickup"
		_:
			return "in_repair"

static func _customer_id(order_id: String) -> String:
	return "customer-" + order_id

static func _normalize_number(data: Dictionary, key: String, low: int, high: int) -> void:
	if not data.has(key):
		return
	var value: Variant = data[key]
	if typeof(value) == TYPE_INT:
		return
	if typeof(value) != TYPE_FLOAT:
		return
	var number: float = value
	if not is_finite(number) or number < low or number > high or floor(number) != number:
		return
	data[key] = int(number)

static func _integer(value: Variant, low: int, high: int) -> bool:
	if typeof(value) == TYPE_INT:
		return value >= low and value <= high
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = value
	return is_finite(number) and number >= low and number <= high and floor(number) == number

static func _is_future_version(raw: Dictionary) -> bool:
	if not raw.has("version") or typeof(raw["version"]) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var number: float = float(raw["version"])
	return is_finite(number) and floor(number) == number and number > VERSION

static func _exact_keys(data: Dictionary, keys: Array) -> bool:
	if data.size() != keys.size():
		return false
	for key in keys:
		if not data.has(key):
			return false
	return true
