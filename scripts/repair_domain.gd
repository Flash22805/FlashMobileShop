class_name RepairDomain
extends RefCounted

const V1_SAVE_VERSION: int = 1
const V2_SAVE_VERSION: int = 2
const SAVE_VERSION: int = 3
const STARTING_CASH: int = 150000
const BATTERY_COST: int = 1500
const REPAIR_QUOTE: int = 4200
const BATTERY_ID: String = "astra_one_battery"
const FAMILY_ID: String = "astra_one"
const PHASES: Array[String] = ["offered", "diagnose", "remove_cover", "remove_screws", "disconnect_flex", "remove_battery", "install_battery", "connect_flex", "tighten_screws", "replace_cover", "quality", "rework", "issue", "complete", "cancelled", "declined"]

var cash: int = STARTING_CASH
var inventory: Dictionary = {BATTERY_ID: 0}
var order: Dictionary = {}
var ledger: Array[Dictionary] = []
var settings: Dictionary = {"language": "ru", "reduced_motion": false}
var history: Array[Dictionary] = []
var next_order_id: int = 1
var supplies: Array[Dictionary] = []
var next_supply_id: int = 1
var reservation: Dictionary = {}

func reset() -> void:
 cash = STARTING_CASH
 inventory = {BATTERY_ID: 0}
 order.clear()
 ledger.clear()
 history.clear()
 settings = {"language": "ru", "reduced_motion": false}
 next_order_id = 1
 supplies.clear()
 next_supply_id = 1
 reservation.clear()

func make_offer(customer_name: String) -> bool:
 if next_order_id >= 1000000: return false
 if not order.is_empty() and str(order.get("phase", "")) not in ["complete", "cancelled", "declined"]:
  return false
 if customer_name.strip_edges().is_empty(): return false
 if not order.is_empty(): history.append(order.duplicate(true))
 order = {
  "id": "battery-%d" % next_order_id,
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
 next_order_id += 1
 _reconcile_reservation()
 return true

func accept_offer() -> bool:
 if str(order.get("phase", "")) != "offered":
  return false
 order["phase"] = "diagnose"
 _reconcile_reservation()
 return true

func decline_offer() -> bool:
 if str(order.get("phase", "")) != "offered":
  return false
 order["phase"] = "declined"
 _reconcile_reservation()
 return true

func buy_battery() -> String:
 if int(inventory.get(BATTERY_ID, 0)) > 0:
  return "stock_owned"
 if cash < BATTERY_COST:
  return "insufficient_funds"
 if int(inventory.get(BATTERY_ID, 0)) + InventoryDomain.outstanding_packs(supplies) + 1 > InventoryDomain.STOCK_CAPACITY:
  return "capacity_full"
 cash -= BATTERY_COST
 inventory[BATTERY_ID] = 1
 ledger.append({"kind": "cost", "item": BATTERY_ID, "amount": -BATTERY_COST, "balance": cash, "order_id": ""})
 _reconcile_reservation()
 return ""

func place_supply_order(request_id: String, quantity: Variant) -> Dictionary:
 if not InventoryDomain.request_id_valid(request_id):
  return _supply_order_result(false, "invalid_request_id", "")
 if not _integer(quantity, 1, 3):
  return _supply_order_result(false, "invalid_quantity", "")
 var requested_quantity: int = int(quantity)
 for supply in supplies:
  if str(supply.get("request_id", "")) != request_id:
   continue
  if int(supply.get("quantity", 0)) != requested_quantity:
   return _supply_order_result(false, "request_conflict", "")
  return _supply_order_result(true, "", str(supply["id"]))
 for supply in supplies:
  if str(supply.get("phase", "")) != "stored":
   return _supply_order_result(false, "supply_busy", "")
 if next_supply_id >= 1000000:
  return _supply_order_result(false, "supply_counter_limit", "")
 var total_cost: int = requested_quantity * BATTERY_COST
 if cash < total_cost:
  return _supply_order_result(false, "insufficient_funds", "")
 if int(inventory.get(BATTERY_ID, 0)) + InventoryDomain.outstanding_packs(supplies) + requested_quantity > 20:
  return _supply_order_result(false, "capacity_full", "")
 if ledger.size() >= 1000000 or cash - total_cost < 0:
  return _supply_order_result(false, "accounting_limit", "")
 var supply_id: String = "supply-%d" % next_supply_id
 var record: Dictionary = {
  "id": supply_id,
  "request_id": request_id,
  "supplier": "astra_parts",
  "item": BATTERY_ID,
  "quantity": requested_quantity,
  "unit_cost": BATTERY_COST,
  "total_cost": total_cost,
  "remaining_ms": 30000,
  "phase": "in_transit",
  "flaps_opened": 0,
  "stored_mask": 0
 }
 cash -= total_cost
 supplies.append(record)
 ledger.append({"kind": "supply_cost", "item": BATTERY_ID, "amount": -total_cost, "balance": cash, "order_id": "", "supply_id": supply_id, "quantity": requested_quantity})
 next_supply_id += 1
 return _supply_order_result(true, "", supply_id)

func advance_delivery(elapsed_ms: Variant) -> String:
 if not InventoryDomain.elapsed_valid(elapsed_ms):
  return "invalid_elapsed"
 if int(elapsed_ms) == 0:
  return ""
 for supply in supplies:
  if str(supply.get("phase", "")) != "in_transit":
   continue
  var remaining: int = maxi(0, int(supply["remaining_ms"]) - int(elapsed_ms))
  supply["remaining_ms"] = remaining
  if remaining == 0:
   supply["phase"] = "arrived"
  return ""
 return ""

func can_apply_parcel(supply_id: String, action: String, payload: Dictionary = {}) -> String:
 var supply: Dictionary = _find_supply(supply_id)
 if supply.is_empty():
  return "unknown_supply"
 var part: String = str(payload.get("part", ""))
 match action:
  "tear_tape":
   if part != "TapeSeal": return "wrong_target"
   if str(supply.get("phase", "")) != "arrived": return "wrong_order"
  "open_flap":
   if part not in InventoryDomain.FLAP_PARTS: return "wrong_target"
   if str(supply.get("phase", "")) != "tape_removed": return "wrong_order"
   var flap_bit: int = 1 << InventoryDomain.FLAP_PARTS.find(part)
   if (int(supply.get("flaps_opened", 0)) & flap_bit) != 0: return "repeated_action"
   if flap_bit >= 4 and (int(supply.get("flaps_opened", 0)) & 3) != 3: return "wrong_order"
  "inspect_receipt":
   if part != "Receipt": return "wrong_target"
   if str(supply.get("phase", "")) != "flaps_open": return "wrong_order"
  "store_pack":
   if part != "BatteryPack" or str(payload.get("target", "")) != "stock": return "wrong_target"
   if str(payload.get("family", "")) != FAMILY_ID: return "wrong_family"
   if not _integer(payload.get("index"), 0, int(supply.get("quantity", 0)) - 1): return "unknown_part"
   if str(supply.get("phase", "")) != "receipt_checked": return "wrong_order"
   if (int(supply.get("stored_mask", 0)) & (1 << int(payload["index"]))) != 0: return "repeated_action"
  _:
   return "unknown_action"
 return ""

func apply_parcel_action(supply_id: String, action: String, payload: Dictionary = {}) -> String:
 var error: String = can_apply_parcel(supply_id, action, payload)
 if not error.is_empty():
  return error
 var supply: Dictionary = _find_supply(supply_id)
 match action:
  "tear_tape":
   supply["phase"] = "tape_removed"
  "open_flap":
   var flap_bit: int = 1 << InventoryDomain.FLAP_PARTS.find(str(payload["part"]))
   supply["flaps_opened"] = int(supply["flaps_opened"]) | flap_bit
   if int(supply["flaps_opened"]) == 15: supply["phase"] = "flaps_open"
  "inspect_receipt":
   supply["phase"] = "receipt_checked"
  "store_pack":
   var index: int = int(payload["index"])
   var bit: int = 1 << index
   supply["stored_mask"] = int(supply["stored_mask"]) | bit
   inventory[BATTERY_ID] = int(inventory.get(BATTERY_ID, 0)) + 1
   ledger.append({"kind": "stock_receipt", "item": BATTERY_ID, "amount": 0, "balance": cash, "order_id": "", "supply_id": supply_id, "pack_index": index})
   if int(supply["stored_mask"]) == (1 << int(supply["quantity"])) - 1: supply["phase"] = "stored"
   _reconcile_reservation()
 return ""

func supply_record(supply_id: String) -> Dictionary:
 return _find_supply(supply_id).duplicate(true)

func _find_supply(supply_id: String) -> Dictionary:
 for value in supplies:
  if str(value.get("id", "")) == supply_id:
   return value
 return {}

static func _supply_order_result(ok: bool, error: String, supply_id: String) -> Dictionary:
 return {"ok": ok, "error": error, "supply_id": supply_id}

func can_apply(action: String, payload: Dictionary = {}) -> String:
 if action == "issue":
  if order.is_empty(): return "no_order"
  if str(order.get("phase", "")) == "complete" or bool(order.get("paid", false)): return "already_paid"
  if cash > 100000000 - REPAIR_QUOTE: return "accounting_limit"
  return "" if str(order.get("phase", "")) == "issue" and bool(order.get("qc_passed", false)) else "wrong_order"
 if order.is_empty(): return "no_order"
 var phase: String = str(order.get("phase", ""))
 var tool: String = str(payload.get("tool", ""))
 var part: String = str(payload.get("part", ""))
 var target: String = str(payload.get("target", ""))
 match action:
  "diagnose":
   if phase != "diagnose": return "wrong_order"
   if tool != "meter": return "wrong_tool"
   if target != "phone": return "wrong_target"
  "remove_cover":
   if phase not in ["remove_cover", "rework"]: return "wrong_order"
   if tool != "plastic_pick": return "wrong_tool"
   if part != "back_cover" or target != "tray": return "wrong_target"
  "remove_screw":
   if phase != "remove_screws": return "wrong_order"
   if tool != "ph000": return "wrong_tool"
   if not _integer(payload.get("index"), 0, 7): return "unknown_part"
   var index: int = int(payload["index"])
   if index < 0 or index > 7: return "unknown_part"
   if (int(order.get("removed_screws", 0)) & (1 << index)) != 0: return "repeated_action"
   if target != "tray": return "wrong_target"
   if not _turn(payload.get("rotation")): return "insufficient_turn"
  "disconnect_flex":
   if phase != "disconnect_flex": return "wrong_order"
   if tool != "spudger": return "wrong_tool"
   if part != "flex_cable" or target != "tray": return "wrong_target"
  "remove_battery":
   if phase != "remove_battery": return "wrong_order"
   if tool != "spudger": return "wrong_tool"
   if part != "battery" or target != "tray": return "wrong_target"
  "install_battery":
   if phase != "install_battery": return "wrong_order"
   if tool != "tweezers": return "wrong_tool"
   if str(payload.get("family", "")) != FAMILY_ID or part != "replacement_battery": return "wrong_family"
   if target != "phone": return "wrong_target"
   if int(inventory.get(BATTERY_ID, 0)) < 1: return "no_spare"
   if not reserved_for(str(order.get("id", ""))): return "no_spare"
  "connect_flex":
   if phase != "connect_flex": return "wrong_order"
   if tool != "spudger": return "wrong_tool"
   if part != "flex_cable" or target != "connector": return "wrong_target"
  "tighten_screw":
   if phase != "tighten_screws": return "wrong_order"
   if tool != "ph000": return "wrong_tool"
   if not _integer(payload.get("index"), 0, 7): return "unknown_part"
   var index: int = int(payload["index"])
   if index < 0 or index > 7: return "unknown_part"
   if (int(order.get("tightened_screws", 0)) & (1 << index)) != 0: return "repeated_action"
   if target != "phone": return "wrong_target"
   if not _turn(payload.get("rotation")): return "insufficient_turn"
  "replace_cover":
   if phase != "replace_cover": return "wrong_order"
   if tool != "plastic_pick": return "wrong_tool"
   if part != "back_cover" or target != "phone": return "wrong_target"
  "quality_test":
   if phase != "quality": return "wrong_order"
   if tool != "meter": return "wrong_tool"
   if target != "phone": return "wrong_target"
  "rework_flex":
   if phase != "connect_flex" or not order["reworking"]: return "wrong_order"
   if tool != "spudger": return "wrong_tool"
   if part != "flex_cable" or target != "connector": return "wrong_target"
  _:
   return "unknown_action"
 return ""

func apply_action(action: String, payload: Dictionary = {}) -> bool:
 if not can_apply(action, payload).is_empty():
  return false
 match action:
  "diagnose": order["phase"] = "remove_cover"
  "remove_cover":
   if order["phase"] == "rework":
    order["removed_screws"] = 0
    order["tightened_screws"] = 0
   order["cover_removed"] = true
   order["phase"] = "remove_screws"
  "remove_screw":
   order["removed_screws"] = int(order["removed_screws"]) | (1 << int(payload["index"]))
   if int(order["removed_screws"]) == 255: order["phase"] = "disconnect_flex"
  "disconnect_flex":
   order["flex_connected"] = false
   order["phase"] = "connect_flex" if order["reworking"] else "remove_battery"
  "remove_battery":
   order["battery_removed"] = true
   order["phase"] = "install_battery"
  "install_battery":
   inventory[BATTERY_ID] = int(inventory[BATTERY_ID]) - 1
   ledger.append({"kind": "consume", "item": BATTERY_ID, "amount": 0, "balance": cash, "order_id": order["id"]})
   order["battery_installed"] = true
   order["installed_family"] = FAMILY_ID
   order["phase"] = "connect_flex"
   _reconcile_reservation()
  "connect_flex", "rework_flex":
   if order["reworking"]: order["damage"] = 0
   order["flex_connected"] = true
   order["phase"] = "tighten_screws"
  "tighten_screw":
   order["tightened_screws"] = int(order["tightened_screws"]) | (1 << int(payload["index"]))
   if int(order["tightened_screws"]) == 255: order["phase"] = "replace_cover"
  "replace_cover":
   order["cover_removed"] = false
   order["phase"] = "quality"
  "quality_test":
   if int(order["damage"]) > 0:
    order["quality_failures"] = mini(1000, int(order["quality_failures"]) + 1)
    order["reworking"] = true
    order["phase"] = "rework"
   else:
    order["qc_passed"] = true
    order["phase"] = "issue"
  "issue":
   cash += REPAIR_QUOTE
   order["paid"] = true
   order["phase"] = "complete"
   ledger.append({"kind": "revenue", "item": "astra_one_battery_repair", "amount": REPAIR_QUOTE, "balance": cash, "order_id": order["id"]})
 return true

func record_rejection(reason: String, action: String) -> void:
 if order.is_empty() or order["phase"] in ["issue", "complete", "cancelled", "declined"]: return
 if reason in ["wrong_tool", "wrong_target", "wrong_family", "wrong_order", "repeated_action", "insufficient_turn"]:
  order["mistakes"] = mini(1000, int(order.get("mistakes", 0)) + 1)
 if reason == "wrong_tool" and action in ["disconnect_flex", "connect_flex", "rework_flex"]:
  order["damage"] = mini(3, int(order.get("damage", 0)) + 1)

func cancel_order() -> bool:
 if order.is_empty() or str(order.get("phase", "")) in ["complete", "cancelled", "declined"]:
  return false
 order["cancelled_from"] = order["phase"]
 order["phase"] = "cancelled"
 _reconcile_reservation()
 return true

func set_setting(key: String, value: Variant) -> bool:
 if key == "language" and typeof(value) == TYPE_STRING and value in ["ru", "en"]:
  settings[key] = str(value)
  return true
 if key == "reduced_motion" and typeof(value) == TYPE_BOOL:
  settings[key] = value
  return true
 return false

func profit() -> int:
 var total: int = 0
 for entry in ledger:
  total += int(entry.get("amount", 0))
 return total

func snapshot() -> Dictionary:
 return {
  "version": SAVE_VERSION,
  "cash": cash,
  "inventory": inventory.duplicate(true),
  "order": order.duplicate(true),
  "ledger": ledger.duplicate(true),
  "settings": settings.duplicate(true),
  "history": history.duplicate(true),
  "next_order_id": next_order_id,
  "next_supply_id": next_supply_id,
  "supplies": supplies.duplicate(true),
  "reservation": reservation.duplicate(true)
 }

func restore(data: Dictionary) -> bool:
 var normalized: Dictionary = normalize_snapshot(data)
 var validation: String = validate_snapshot(normalized)
 if not validation.is_empty(): return false
 if int(normalized["version"]) == V1_SAVE_VERSION:
  normalized = migrate_v1_to_v2(normalized)
  if normalized.is_empty(): return false
 if int(normalized["version"]) == V2_SAVE_VERSION:
  normalized = migrate_v2_to_v3(normalized)
  if normalized.is_empty(): return false
 data = normalized
 cash = int(data["cash"])
 inventory = data["inventory"].duplicate(true)
 order = data["order"].duplicate(true)
 ledger.clear()
 for entry in data["ledger"]: ledger.append(entry.duplicate(true))
 settings = data["settings"].duplicate(true)
 history.clear()
 for job in data["history"]: history.append(job.duplicate(true))
 next_order_id = int(data["next_order_id"])
 supplies.clear()
 for supply in data["supplies"]: supplies.append(supply.duplicate(true))
 next_supply_id = int(data["next_supply_id"])
 reservation = data["reservation"].duplicate(true)
 return true

func available_stock() -> int:
 return maxi(0, int(inventory.get(BATTERY_ID, 0)) - int(reservation.get("quantity", 0)))

func reserved_for(order_id: String) -> bool:
 return not reservation.is_empty() and str(reservation.get("order_id", "")) == order_id and str(reservation.get("item", "")) == BATTERY_ID and int(reservation.get("quantity", 0)) == 1

func _reconcile_reservation() -> void:
 reservation = _expected_reservation(order, inventory)

static func _integer(value: Variant, low: int, high: int) -> bool:
 if typeof(value) == TYPE_INT: return value >= low and value <= high
 if typeof(value) != TYPE_FLOAT: return false
 return is_finite(value) and value >= low and value <= high and floor(value) == value

static func _turn(value: Variant) -> bool:
 return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= PI * 1.5 and float(value) <= 1000.0

# JSON numbers are floats. Normalize only schema numeric fields, never arbitrary values.
static func normalize_v1_snapshot(data: Dictionary) -> Dictionary:
 var result: Dictionary = data.duplicate(true)
 for key in ["version", "cash", "next_order_id"]:
  if _integer(result.get(key), 0, 100000000): result[key] = int(result[key])
 if typeof(result.get("inventory")) == TYPE_DICTIONARY:
  if _integer(result["inventory"].get(BATTERY_ID), 0, 1): result["inventory"][BATTERY_ID] = int(result["inventory"][BATTERY_ID])
 if typeof(result.get("ledger")) == TYPE_ARRAY:
  for entry in result["ledger"]:
   if typeof(entry) != TYPE_DICTIONARY: continue
   for key in ["amount", "balance"]:
    if _integer(entry.get(key), -100000000, 100000000): entry[key] = int(entry[key])
 var jobs: Array = []
 if typeof(result.get("order")) == TYPE_DICTIONARY: jobs.append(result["order"])
 if typeof(result.get("history")) == TYPE_ARRAY: jobs.append_array(result["history"])
 for job in jobs:
  if typeof(job) != TYPE_DICTIONARY: continue
  for key in ["quote", "removed_screws", "tightened_screws", "damage", "mistakes", "quality_failures"]:
   if _integer(job.get(key), 0, 100000000): job[key] = int(job[key])
 return result

static func validate_v1_snapshot(raw: Dictionary) -> String:
 var data: Dictionary = normalize_v1_snapshot(raw)
 if not data.has_all(["version", "cash", "inventory", "order", "ledger", "settings", "next_order_id", "history"]): return "incomplete_save"
 if typeof(data["version"]) != TYPE_INT or data["version"] != V1_SAVE_VERSION: return "unsupported_version"
 if typeof(data["cash"]) != TYPE_INT or not _integer(data["cash"], 0, 100000000): return "invalid_cash"
 if typeof(data["next_order_id"]) != TYPE_INT or not _integer(data["next_order_id"], 1, 1000000): return "invalid_order_counter"
 if typeof(data["inventory"]) != TYPE_DICTIONARY or data["inventory"].size() != 1 or not _integer(data["inventory"].get(BATTERY_ID), 0, 1): return "invalid_inventory"
 if typeof(data["ledger"]) != TYPE_ARRAY or typeof(data["settings"]) != TYPE_DICTIONARY or typeof(data["order"]) != TYPE_DICTIONARY or typeof(data["history"]) != TYPE_ARRAY: return "invalid_save_shape"
 var cfg: Dictionary = data["settings"]
 if not cfg.has_all(["language", "reduced_motion"]) or typeof(cfg["language"]) != TYPE_STRING or cfg["language"] not in ["ru", "en"] or typeof(cfg["reduced_motion"]) != TYPE_BOOL: return "invalid_settings"
 var jobs: Array = data["history"].duplicate()
 for job in jobs:
  if typeof(job) != TYPE_DICTIONARY or job.get("phase") not in ["complete", "cancelled", "declined"]: return "invalid_history"
 if not data["order"].is_empty(): jobs.append(data["order"])
 elif not jobs.is_empty(): return "invalid_order_counter"
 if data["next_order_id"] != jobs.size() + 1: return "invalid_order_counter"
 var consumed: Dictionary = {}
 var revenues: Dictionary = {}
 var known: Dictionary = {}
 for i in range(jobs.size()):
  if typeof(jobs[i]) != TYPE_DICTIONARY: return "invalid_order"
  var job: Dictionary = jobs[i]
  if job.get("id") != "battery-%d" % (i + 1): return "invalid_order_counter"
  var error: String = _validate_job(job)
  if not error.is_empty(): return error
  known[job["id"]] = job
 var balance: int = STARTING_CASH
 var stock: int = 0
 var latest_consumed: int = 0
 var latest_revenue: int = 0
 for entry in data["ledger"]:
  if typeof(entry) != TYPE_DICTIONARY or not entry.has_all(["kind", "item", "amount", "balance", "order_id"]): return "invalid_ledger"
  if typeof(entry["amount"]) != TYPE_INT or typeof(entry["balance"]) != TYPE_INT or typeof(entry["order_id"]) != TYPE_STRING: return "invalid_ledger"
  var id: String = entry["order_id"]
  match entry["kind"]:
   "cost":
    if entry["item"] != BATTERY_ID or entry["amount"] != -BATTERY_COST or id != "" or stock != 0: return "invalid_purchase"
    stock += 1
   "consume":
    if entry["item"] != BATTERY_ID or entry["amount"] != 0 or not known.has(id) or consumed.has(id) or stock != 1: return "invalid_consumption"
    var serial: int = int(id.trim_prefix("battery-"))
    if serial <= latest_consumed: return "invalid_ledger_order"
    latest_consumed = serial
    consumed[id] = true
    stock -= 1
   "revenue":
    if entry["item"] != "astra_one_battery_repair" or entry["amount"] != REPAIR_QUOTE or not known.has(id) or revenues.has(id) or not consumed.has(id): return "invalid_revenue"
    var serial: int = int(id.trim_prefix("battery-"))
    if serial < latest_consumed or serial <= latest_revenue: return "invalid_ledger_order"
    latest_revenue = serial
    revenues[id] = true
   _: return "invalid_ledger"
  balance += entry["amount"]
  if balance < 0 or balance > 100000000 or entry["balance"] != balance: return "invalid_balance"
 if balance != data["cash"] or stock != data["inventory"][BATTERY_ID]: return "invalid_accounting"
 for job in jobs:
  if consumed.has(job["id"]) != job["battery_installed"]: return "invalid_consumption"
  if revenues.has(job["id"]) != job["paid"]: return "invalid_revenue"
 return ""

static func normalize_snapshot(raw: Dictionary) -> Dictionary:
 var result: Dictionary = raw.duplicate(true)
 if typeof(result.get("version")) == TYPE_FLOAT and _integer(result["version"], 0, 100000000):
  result["version"] = int(result["version"])
 if typeof(result.get("version")) == TYPE_INT and result["version"] == SAVE_VERSION:
  return InventoryDomain.normalize_v3_snapshot(result)
 if typeof(result.get("version")) == TYPE_INT and result["version"] == V2_SAVE_VERSION:
  return normalize_v2_snapshot(result)
 return normalize_v1_snapshot(result)

static func normalize_v2_snapshot(raw: Dictionary) -> Dictionary:
 # Frozen copy of the published foundation normalizer; stock remains 0..1.
 var result: Dictionary = raw.duplicate(true)
 if typeof(result.get("version")) == TYPE_FLOAT and _integer(result["version"], 0, 100000000):
  result["version"] = int(result["version"])
 if typeof(result.get("version")) != TYPE_INT or result["version"] != V2_SAVE_VERSION:
  return normalize_v1_snapshot(result)
 result["version"] = V1_SAVE_VERSION
 result = normalize_v1_snapshot(result)
 result["version"] = V2_SAVE_VERSION
 if _integer(result.get("next_supply_id"), 1, 1000000): result["next_supply_id"] = int(result["next_supply_id"])
 if typeof(result.get("reservation")) == TYPE_DICTIONARY and _integer(result["reservation"].get("quantity"), 1, 1):
  result["reservation"]["quantity"] = int(result["reservation"]["quantity"])
 return result

static func validate_snapshot(raw: Dictionary) -> String:
 if is_future_version(raw): return "unsupported_version"
 var data: Dictionary = normalize_snapshot(raw)
 if not data.has_all(["version", "cash", "inventory", "order", "ledger", "settings", "next_order_id", "history"]):
  return validate_v1_snapshot(data)
 if typeof(data.get("version")) != TYPE_INT: return "unsupported_version"
 if int(data["version"]) == V1_SAVE_VERSION: return validate_v1_snapshot(data)
 if int(data["version"]) == V2_SAVE_VERSION: return validate_v2_snapshot(data)
 if int(data["version"]) == SAVE_VERSION:
  return InventoryDomain.validate_v3_snapshot(data, func(job: Dictionary) -> String: return _validate_job(job), func(current_order: Dictionary, current_inventory: Dictionary) -> Dictionary: return _expected_reservation(current_order, current_inventory))
 return "unsupported_version"

static func validate_v2_snapshot(raw: Dictionary) -> String:
 if _is_future_version_for(raw, V2_SAVE_VERSION): return "unsupported_version"
 var data: Dictionary = normalize_v2_snapshot(raw)
 if not data.has_all(["version", "cash", "inventory", "order", "ledger", "settings", "next_order_id", "history"]): return "incomplete_save"
 if typeof(data.get("version")) != TYPE_INT or data.get("version") != V2_SAVE_VERSION: return "unsupported_version"
 var legacy_error: String = ""
 var legacy: Dictionary = data.duplicate(true)
 legacy["version"] = V1_SAVE_VERSION
 legacy_error = validate_v1_snapshot(legacy)
 if not legacy_error.is_empty(): return legacy_error
 var required: Array[String] = ["version", "cash", "inventory", "order", "ledger", "settings", "history", "next_order_id", "next_supply_id", "supplies", "reservation"]
 if data.size() != required.size() or not data.has_all(required): return "invalid_v2_shape"
 if typeof(data["next_supply_id"]) != TYPE_INT or data["next_supply_id"] != 1: return "invalid_supply_counter"
 if typeof(data["supplies"]) != TYPE_ARRAY or not data["supplies"].is_empty(): return "unsupported_supplies"
 if typeof(data["reservation"]) != TYPE_DICTIONARY: return "invalid_reservation"
 var expected: Dictionary = _expected_reservation(data["order"], data["inventory"])
 if data["reservation"] != expected: return "invalid_reservation"
 return ""

static func is_future_version(raw: Dictionary) -> bool:
 return _is_future_version_for(raw, SAVE_VERSION)

static func _is_future_version_for(raw: Dictionary, current_version: int) -> bool:
 if not raw.has("version"): return false
 var version: Variant = raw["version"]
 if typeof(version) not in [TYPE_INT, TYPE_FLOAT]: return false
 var numeric_version: float = float(version)
 return is_finite(numeric_version) and floor(numeric_version) == numeric_version and numeric_version > current_version

static func migrate_v1_to_v2(raw: Dictionary) -> Dictionary:
 var validation: String = validate_v1_snapshot(raw)
 if not validation.is_empty(): return {}
 var source: Dictionary = normalize_v1_snapshot(raw)
 var migrated: Dictionary = {
  "version": V2_SAVE_VERSION,
  "cash": source["cash"],
  "inventory": source["inventory"].duplicate(true),
  "order": source["order"].duplicate(true),
  "ledger": source["ledger"].duplicate(true),
  "settings": source["settings"].duplicate(true),
  "history": source["history"].duplicate(true),
  "next_order_id": source["next_order_id"],
  "next_supply_id": 1,
  "supplies": [],
  "reservation": _expected_reservation(source["order"], source["inventory"])
 }
 if not validate_v2_snapshot(migrated).is_empty(): return {}
 return migrated

static func migrate_v2_to_v3(raw: Dictionary) -> Dictionary:
 if not validate_v2_snapshot(raw).is_empty(): return {}
 var migrated: Dictionary = normalize_v2_snapshot(raw)
 migrated["version"] = SAVE_VERSION
 if not validate_snapshot(migrated).is_empty(): return {}
 return migrated

static func _expected_reservation(current_order: Dictionary, current_inventory: Dictionary) -> Dictionary:
 if current_order.is_empty() or typeof(current_order.get("phase")) != TYPE_STRING: return {}
 var phase: String = str(current_order["phase"])
 if phase in ["offered", "complete", "cancelled", "declined"]: return {}
 if bool(current_order.get("battery_installed", false)) or int(current_inventory.get(BATTERY_ID, 0)) < 1: return {}
 return {"order_id": str(current_order.get("id", "")), "item": BATTERY_ID, "quantity": 1}

static func _validate_job(job: Dictionary) -> String:
 if not job.has_all(["id", "customer", "family", "fault", "quote", "phase", "removed_screws", "tightened_screws", "cover_removed", "flex_connected", "battery_removed", "battery_installed", "installed_family", "qc_passed", "paid", "damage", "mistakes", "quality_failures", "reworking", "cancelled_from"]): return "incomplete_order"
 for key in ["id", "customer", "family", "fault", "phase", "installed_family", "cancelled_from"]:
  if typeof(job[key]) != TYPE_STRING: return "invalid_order"
 if job["customer"].strip_edges().is_empty() or job["family"] != FAMILY_ID or job["fault"] != "battery" or typeof(job["quote"]) != TYPE_INT or job["quote"] != REPAIR_QUOTE or job["phase"] not in PHASES: return "invalid_order"
 for key in ["removed_screws", "tightened_screws"]:
  if typeof(job[key]) != TYPE_INT or not _integer(job[key], 0, 255): return "invalid_order_progress"
 for key in ["damage", "mistakes", "quality_failures"]:
  if typeof(job[key]) != TYPE_INT or not _integer(job[key], 0, 1000): return "invalid_order_progress"
 if job["damage"] > 3 or job["damage"] > job["mistakes"] or job["quality_failures"] > job["mistakes"]: return "invalid_damage"
 for key in ["cover_removed", "flex_connected", "battery_removed", "battery_installed", "qc_passed", "paid", "reworking"]:
  if typeof(job[key]) != TYPE_BOOL: return "invalid_order_progress"
 var phase: String = job["phase"]
 if phase == "cancelled":
  phase = job["cancelled_from"]
  if phase not in PHASES or phase in ["complete", "cancelled", "declined"]: return "invalid_cancel"
 elif job["cancelled_from"] != "": return "invalid_cancel"
 if job["paid"] != (phase == "complete"): return "invalid_payment_state"
 if job["qc_passed"] != (phase in ["issue", "complete"]): return "invalid_qc_state"
 if job["qc_passed"] and job["damage"] != 0: return "invalid_qc_state"
 var reworking: bool = job["reworking"]
 if reworking != (job["quality_failures"] > 0): return "invalid_rework"
 if reworking and (phase in ["offered", "declined", "diagnose", "remove_cover", "remove_battery", "install_battery"] or not job["battery_installed"]): return "invalid_rework"
 if phase == "rework" and (not reworking or job["damage"] == 0): return "invalid_rework"
 var installed: bool = phase in ["connect_flex", "tighten_screws", "replace_cover", "quality", "rework", "issue", "complete"] or reworking
 var removed: bool = installed or phase == "install_battery"
 if job["battery_installed"] != installed or job["battery_removed"] != removed: return "invalid_part_state"
 if job["installed_family"] != (FAMILY_ID if installed else ""): return "invalid_part_state"
 var cover: bool = phase in ["remove_screws", "disconnect_flex", "remove_battery", "install_battery", "connect_flex", "tighten_screws", "replace_cover"]
 if job["cover_removed"] != cover: return "invalid_cover_state"
 var flex: bool = phase not in ["remove_battery", "install_battery", "connect_flex"]
 if job["flex_connected"] != flex: return "invalid_flex_state"
 var rm: int = job["removed_screws"]
 var tm: int = job["tightened_screws"]
 if phase in ["offered", "declined", "diagnose", "remove_cover"]:
  if rm != 0 or tm != 0: return "invalid_masks"
 elif phase == "remove_screws":
  if rm == 255 or tm != 0: return "invalid_masks"
 else:
  if rm != 255: return "invalid_masks"
  if phase == "tighten_screws":
   if tm == 255: return "invalid_masks"
  elif phase in ["replace_cover", "quality", "rework", "issue", "complete"]:
   if tm != 255: return "invalid_masks"
  elif tm != 0: return "invalid_masks"
 return ""
