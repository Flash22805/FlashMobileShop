class_name InventoryDomain
extends RefCounted

const BATTERY_ID: String = "astra_one_battery"
const FAMILY_ID: String = "astra_one"
const SUPPLIER_ID: String = "astra_parts"
const BATTERY_COST: int = 1500
const STOCK_CAPACITY: int = 20
const MAX_BALANCE: int = 100000000
const MAX_ID: int = 1000000

const SNAPSHOT_FIELDS: Array[String] = ["version", "cash", "inventory", "order", "ledger", "settings", "history", "next_order_id", "next_supply_id", "supplies", "reservation"]
const SUPPLY_FIELDS: Array[String] = ["id", "request_id", "supplier", "item", "quantity", "unit_cost", "total_cost", "remaining_ms", "phase", "flaps_opened", "stored_mask"]
const LEDGER_BASE_FIELDS: Array[String] = ["kind", "item", "amount", "balance", "order_id"]
const SUPPLY_PHASES: Array[String] = ["in_transit", "arrived", "tape_removed", "flaps_open", "receipt_checked", "stored"]
const FLAP_PARTS: Array[String] = ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]

static func normalize_v3_snapshot(raw: Dictionary) -> Dictionary:
 var result: Dictionary = raw.duplicate(true)
 for key in ["version", "cash", "next_order_id", "next_supply_id"]:
  _normalize_number(result, key, 0, MAX_BALANCE)
 if typeof(result.get("inventory")) == TYPE_DICTIONARY:
  _normalize_number(result["inventory"], BATTERY_ID, 0, STOCK_CAPACITY)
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
 if typeof(result.get("reservation")) == TYPE_DICTIONARY:
  _normalize_number(result["reservation"], "quantity", 1, 1)
 var jobs: Array = []
 if typeof(result.get("order")) == TYPE_DICTIONARY:
  jobs.append(result["order"])
 if typeof(result.get("history")) == TYPE_ARRAY:
  jobs.append_array(result["history"])
 for value in jobs:
  if typeof(value) != TYPE_DICTIONARY:
   continue
  var job: Dictionary = value
  for key in ["quote", "removed_screws", "tightened_screws", "damage", "mistakes", "quality_failures"]:
   _normalize_number(job, key, 0, MAX_BALANCE)
 return result

static func validate_v3_snapshot(raw: Dictionary, validate_job: Callable, expected_reservation: Callable) -> String:
 if _is_future_version(raw, 3):
  return "unsupported_version"
 var data: Dictionary = normalize_v3_snapshot(raw)
 for field in SNAPSHOT_FIELDS:
  if not data.has(field):
   return "incomplete_save"
 if data.size() != SNAPSHOT_FIELDS.size():
  return "invalid_v3_shape"
 if typeof(data["version"]) != TYPE_INT or data["version"] != 3:
  return "unsupported_version"
 if typeof(data["cash"]) != TYPE_INT or not _integer(data["cash"], 0, MAX_BALANCE):
  return "invalid_cash"
 if typeof(data["next_order_id"]) != TYPE_INT or not _integer(data["next_order_id"], 1, MAX_ID):
  return "invalid_order_counter"
 if typeof(data["next_supply_id"]) != TYPE_INT or not _integer(data["next_supply_id"], 1, MAX_ID):
  return "invalid_supply_counter"
 if typeof(data["inventory"]) != TYPE_DICTIONARY or data["inventory"].size() != 1 or not _integer(data["inventory"].get(BATTERY_ID), 0, STOCK_CAPACITY):
  return "invalid_inventory"
 if typeof(data["ledger"]) != TYPE_ARRAY or typeof(data["settings"]) != TYPE_DICTIONARY or typeof(data["order"]) != TYPE_DICTIONARY or typeof(data["history"]) != TYPE_ARRAY or typeof(data["supplies"]) != TYPE_ARRAY:
  return "invalid_save_shape"
 var cfg: Dictionary = data["settings"]
 if not cfg.has_all(["language", "reduced_motion"]) or typeof(cfg["language"]) != TYPE_STRING or cfg["language"] not in ["ru", "en"] or typeof(cfg["reduced_motion"]) != TYPE_BOOL:
  return "invalid_settings"
 if not validate_job.is_valid() or not expected_reservation.is_valid():
  return "invalid_save_shape"

 var jobs: Array = data["history"].duplicate()
 for job in jobs:
  if typeof(job) != TYPE_DICTIONARY or job.get("phase") not in ["complete", "cancelled", "declined"]:
   return "invalid_history"
 if not data["order"].is_empty():
  jobs.append(data["order"])
 elif not jobs.is_empty():
  return "invalid_order_counter"
 if data["next_order_id"] != jobs.size() + 1:
  return "invalid_order_counter"
 var known: Dictionary = {}
 for i in range(jobs.size()):
  if typeof(jobs[i]) != TYPE_DICTIONARY:
   return "invalid_order"
  var job: Dictionary = jobs[i]
  if job.get("id") != "battery-%d" % (i + 1):
   return "invalid_order_counter"
  var job_error: String = str(validate_job.call(job))
  if not job_error.is_empty():
   return job_error
  known[job["id"]] = job

 var supplies_error: String = _validate_supplies(data["supplies"], data["next_supply_id"])
 if not supplies_error.is_empty():
  return supplies_error
 var reservation: Variant = data["reservation"]
 if typeof(reservation) != TYPE_DICTIONARY:
  return "invalid_reservation"
 if not reservation.is_empty() and not _exact_keys(reservation, ["order_id", "item", "quantity"]):
  return "invalid_reservation"
 if not reservation.is_empty() and (typeof(reservation.get("order_id")) != TYPE_STRING or typeof(reservation.get("item")) != TYPE_STRING or typeof(reservation.get("quantity")) != TYPE_INT or reservation["item"] != BATTERY_ID or reservation["quantity"] != 1):
  return "invalid_reservation"
 var expected: Variant = expected_reservation.call(data["order"], data["inventory"])
 if typeof(expected) != TYPE_DICTIONARY or reservation != expected:
  return "invalid_reservation"

 var balance: int = 150000
 var stock: int = 0
 var outstanding_packs: int = 0
 var latest_consumed: int = 0
 var latest_revenue: int = 0
 var consumed: Dictionary = {}
 var revenues: Dictionary = {}
 var supply_cost_count: int = 0
 var received_masks: Dictionary = {}
 var supply_indices: Dictionary = {}
 for i in range(data["supplies"].size()):
  var record: Dictionary = data["supplies"][i]
  supply_indices[record["id"]] = i
  received_masks[record["id"]] = 0
 for value in data["ledger"]:
  if typeof(value) != TYPE_DICTIONARY:
   return "invalid_ledger"
  var entry: Dictionary = value
  if not entry.has_all(LEDGER_BASE_FIELDS):
   return "invalid_ledger"
  if typeof(entry["kind"]) != TYPE_STRING or typeof(entry["item"]) != TYPE_STRING or typeof(entry["order_id"]) != TYPE_STRING or typeof(entry["amount"]) != TYPE_INT or typeof(entry["balance"]) != TYPE_INT or not _integer(entry["amount"], -MAX_BALANCE, MAX_BALANCE) or not _integer(entry["balance"], -MAX_BALANCE, MAX_BALANCE):
   return "invalid_ledger"
  var kind: String = entry["kind"]
  var order_id: String = entry["order_id"]
  match kind:
   "cost":
    if entry["item"] != BATTERY_ID or entry["amount"] != -BATTERY_COST or order_id != "" or stock != 0:
     return "invalid_purchase"
    if stock + outstanding_packs + 1 > STOCK_CAPACITY:
     return "invalid_inventory"
    stock += 1
   "consume":
    if entry["item"] != BATTERY_ID or entry["amount"] != 0 or not known.has(order_id) or consumed.has(order_id) or stock < 1:
     return "invalid_consumption"
    var serial: int = int(order_id.trim_prefix("battery-"))
    if serial <= latest_consumed:
     return "invalid_ledger_order"
    latest_consumed = serial
    consumed[order_id] = true
    stock -= 1
   "revenue":
    if entry["item"] != "astra_one_battery_repair" or entry["amount"] != 4200 or not known.has(order_id) or revenues.has(order_id) or not consumed.has(order_id):
     return "invalid_revenue"
    var serial: int = int(order_id.trim_prefix("battery-"))
    if serial < latest_consumed or serial <= latest_revenue:
     return "invalid_ledger_order"
    latest_revenue = serial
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
    if stock + outstanding_packs + int(supply["quantity"]) > STOCK_CAPACITY:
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
    var full_mask: int = (1 << int(receipt_supply["quantity"])) - 1
    var pack_index: int = int(entry["pack_index"])
    if supply_index >= supply_cost_count or pack_index < 0 or pack_index >= int(receipt_supply["quantity"]):
     return "invalid_supply_receipt"
    if receipt_supply["phase"] not in ["receipt_checked", "stored"] or int(receipt_supply["flaps_opened"]) != 15:
     return "invalid_supply_receipt"
    var bit: int = 1 << pack_index
    if (int(receipt_supply["stored_mask"]) & bit) == 0 or (int(received_masks[entry["supply_id"]]) & bit) != 0:
     return "invalid_supply_receipt"
    if outstanding_packs < 1 or stock + outstanding_packs > STOCK_CAPACITY:
     return "invalid_supply_receipt"
    received_masks[entry["supply_id"]] = int(received_masks[entry["supply_id"]]) | bit
    outstanding_packs -= 1
    stock += 1
   _:
    return "invalid_ledger"
  balance += int(entry["amount"])
  if balance < 0 or balance > MAX_BALANCE or int(entry["balance"]) != balance:
   return "invalid_balance"
  if stock < 0 or stock > STOCK_CAPACITY or stock + outstanding_packs > STOCK_CAPACITY:
   return "invalid_inventory"
 if supply_cost_count != data["supplies"].size():
  return "invalid_supply_ledger"
 for supply in data["supplies"]:
  if int(received_masks[supply["id"]]) != int(supply["stored_mask"]):
   return "invalid_supply_receipt"
 if balance != data["cash"] or stock != int(data["inventory"][BATTERY_ID]):
  return "invalid_accounting"
 for job in jobs:
  if consumed.has(job["id"]) != bool(job["battery_installed"]):
   return "invalid_consumption"
  if revenues.has(job["id"]) != bool(job["paid"]):
   return "invalid_revenue"
 return ""

static func request_id_valid(value: Variant) -> bool:
 if typeof(value) != TYPE_STRING:
  return false
 var key: String = value
 if key.is_empty() or key.length() > 64:
  return false
 for i in range(key.length()):
  var character: String = key.substr(i, 1)
  if not ((character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9") or character in ["_", "-"]):
   return false
 return true

static func elapsed_valid(value: Variant) -> bool:
 if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
  return false
 var amount: float = float(value)
 return is_finite(amount) and floor(amount) == amount and amount >= 0.0 and amount <= 30000.0 and int(amount) % 100 == 0

static func outstanding_packs(supplies: Array[Dictionary]) -> int:
 var count: int = 0
 for supply in supplies:
  var quantity: int = int(supply.get("quantity", 0))
  var mask: int = int(supply.get("stored_mask", 0))
  count += quantity - _bit_count(mask)
 return count

static func normalize_request_key(value: String) -> bool:
 return request_id_valid(value)

static func _validate_supplies(supplies: Array, next_supply_id: int) -> String:
 if next_supply_id != supplies.size() + 1:
  return "invalid_supply_counter"
 var requests: Dictionary = {}
 for i in range(supplies.size()):
  if typeof(supplies[i]) != TYPE_DICTIONARY:
   return "invalid_supply"
  var supply: Dictionary = supplies[i]
  if not _exact_keys(supply, SUPPLY_FIELDS):
   return "invalid_supply_shape"
  for key in ["id", "request_id", "supplier", "item", "phase"]:
   if typeof(supply[key]) != TYPE_STRING:
    return "invalid_supply"
  for key in ["quantity", "unit_cost", "total_cost", "remaining_ms", "flaps_opened", "stored_mask"]:
   if typeof(supply[key]) != TYPE_INT:
    return "invalid_supply"
  if supply["id"] != "supply-%d" % (i + 1) or not request_id_valid(supply["request_id"]) or requests.has(supply["request_id"]):
   return "invalid_supply_id"
  if supply["supplier"] != SUPPLIER_ID or supply["item"] != BATTERY_ID or supply["quantity"] < 1 or supply["quantity"] > 3 or supply["unit_cost"] != BATTERY_COST or supply["total_cost"] != int(supply["quantity"]) * BATTERY_COST:
   return "invalid_supply_purchase"
  requests[supply["request_id"]] = true
  var quantity: int = supply["quantity"]
  var full_mask: int = (1 << quantity) - 1
  var remaining: int = supply["remaining_ms"]
  var flaps: int = supply["flaps_opened"]
  var stored: int = supply["stored_mask"]
  if remaining < 0 or remaining > 30000 or flaps < 0 or flaps > 15 or stored < 0 or stored > full_mask or supply["phase"] not in SUPPLY_PHASES:
   return "invalid_supply_progress"
  if (flaps & 12) != 0 and (flaps & 3) != 3:
   return "invalid_supply_progress"
  if i < supplies.size() - 1 and supply["phase"] != "stored":
   return "invalid_supply_order"
  match supply["phase"]:
   "in_transit":
    if remaining < 1 or remaining % 100 != 0 or flaps != 0 or stored != 0:
     return "invalid_supply_progress"
   "arrived":
    if remaining != 0 or flaps != 0 or stored != 0:
     return "invalid_supply_progress"
   "tape_removed":
    if remaining != 0 or flaps == 15 or stored != 0:
     return "invalid_supply_progress"
   "flaps_open":
    if remaining != 0 or flaps != 15 or stored != 0:
     return "invalid_supply_progress"
   "receipt_checked":
    if remaining != 0 or flaps != 15 or stored == full_mask:
     return "invalid_supply_progress"
   "stored":
    if remaining != 0 or flaps != 15 or stored != full_mask:
     return "invalid_supply_progress"
 return ""

static func _normalize_number(data: Dictionary, key: String, low: int, high: int) -> void:
 if data.has(key) and _integer(data[key], low, high):
  data[key] = int(data[key])

static func _integer(value: Variant, low: int, high: int) -> bool:
 if typeof(value) == TYPE_INT:
  return value >= low and value <= high
 if typeof(value) != TYPE_FLOAT:
  return false
 return is_finite(value) and value >= low and value <= high and floor(value) == value

static func _is_future_version(raw: Dictionary, current_version: int) -> bool:
 if not raw.has("version") or typeof(raw["version"]) not in [TYPE_INT, TYPE_FLOAT]:
  return false
 var version: float = float(raw["version"])
 return is_finite(version) and floor(version) == version and version > current_version

static func _exact_keys(data: Dictionary, keys: Array[String]) -> bool:
 if data.size() != keys.size():
  return false
 for key in keys:
  if not data.has(key):
   return false
 return true

static func _bit_count(mask: int) -> int:
 var count: int = 0
 var remaining: int = mask
 while remaining > 0:
  count += remaining & 1
  remaining >>= 1
 return count
