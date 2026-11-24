extends SceneTree

const D = preload("res://scripts/repair_domain.gd")
const Q = preload("res://scripts/queue_snapshot.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL INDEPENDENT QUEUE: ", label)

func rejected(snapshot: Variant, label: String, expected: String = "") -> void:
	var error: String = Q.validate_snapshot(snapshot)
	check(not error.is_empty() and (expected.is_empty() or error == expected), label + " (" + error + ")")

func run() -> void:
	_metadata_integral_float()
	_out_of_order_and_balanced_duplicates()
	_missing_ledger_equivalence()
	_partial_receipt_duplicate()
	_malformed_nested_shapes()
	print("INDEPENDENT QUEUE CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
	quit(1 if failures else 0)

func _metadata_integral_float() -> void:
	var domain: RepairDomain = D.new()
	domain.make_offer("Metadata collision")
	domain.accept_offer()
	domain.order["intake_id"] = 7.0
	domain.order["customer_id"] = {"legacy":true}
	domain.order["handoff_state"] = ["old", "value"]
	domain.order["legacy_integral_float"] = 2.0
	domain.order["legacy_fraction"] = 1.75
	domain.order["quote"] = float(domain.order["quote"])
	var raw: Dictionary = domain.snapshot()
	check(RepairDomain.validate_snapshot(raw).is_empty(), "v3 accepts unrelated repair metadata and integral JSON fields")
	var migrated: Dictionary = Q.migrate_v3_to_v4(raw)
	check(not migrated.is_empty() and Q.validate_snapshot(migrated).is_empty(), "collision fixture migrates without invalidating old repair")
	if migrated.is_empty():
		return
	var wrapper: Dictionary = migrated["records"][0]
	var repair: Dictionary = wrapper["repair"]
	check(repair["intake_id"] == 7.0 and typeof(repair["intake_id"]) == TYPE_FLOAT and repair["customer_id"] == {"legacy":true} and repair["handoff_state"] == ["old", "value"], "old colliding keys remain unchanged inside nested repair")
	check(repair["legacy_integral_float"] == 2.0 and typeof(repair["legacy_integral_float"]) == TYPE_FLOAT and repair["legacy_fraction"] == 1.75, "unrelated integral float stays a float while unknown metadata survives")
	check(typeof(repair["quote"]) == TYPE_INT and typeof(wrapper["intake_id"]) == TYPE_INT and wrapper["intake_id"] == 1 and wrapper["customer_id"] == "customer-battery-1", "declared quote/intake and external customer fields use their own schema paths")

func _out_of_order_and_balanced_duplicates() -> void:
	var fixture: Dictionary = _complete_two_source(2)
	var legacy: Dictionary = fixture["legacy"]
	var reordered: Dictionary = fixture["reordered"]
	check(RepairDomain.validate_snapshot(legacy).is_empty() and Q.validate_snapshot(fixture["migrated"]).is_empty(), "two-pack legacy and migrated ledgers start valid")
	check(Q.validate_snapshot(reordered).is_empty(), "fully received bulk-two supply permits job two to finish before job one")
	var old_reader_copy: Dictionary = legacy.duplicate(true)
	old_reader_copy["ledger"] = reordered["ledger"].duplicate(true)
	check(RepairDomain.validate_snapshot(old_reader_copy) == "invalid_ledger_order", "frozen v3 replay still rejects the equivalent completion order")
	var bad_prefix: Dictionary = reordered.duplicate(true)
	bad_prefix["ledger"][0]["balance"] = int(bad_prefix["ledger"][0]["balance"]) + 1
	rejected(bad_prefix, "replay checks every balance prefix", "invalid_balance")
	var bad_revenue_order: Dictionary = reordered.duplicate(true)
	var consume_index: int = _event_index(bad_revenue_order["ledger"], "consume", "battery-2")
	var revenue_index: int = _event_index(bad_revenue_order["ledger"], "revenue", "battery-2")
	var revenue: Dictionary = bad_revenue_order["ledger"].pop_at(revenue_index)
	bad_revenue_order["ledger"].insert(consume_index, revenue)
	bad_revenue_order["cash"] = _rebalance(bad_revenue_order["ledger"])
	rejected(bad_revenue_order, "job revenue cannot precede its own consume", "invalid_revenue")
	var three_pack: Dictionary = _complete_two_source(3)["reordered"]
	var duplicate_consume: Dictionary = three_pack.duplicate(true)
	var consume: Dictionary = duplicate_consume["ledger"][_event_index(duplicate_consume["ledger"], "consume", "battery-2")].duplicate(true)
	duplicate_consume["ledger"].append(consume)
	duplicate_consume["inventory"][D.BATTERY_ID] = 0
	duplicate_consume["cash"] = _rebalance(duplicate_consume["ledger"])
	rejected(duplicate_consume, "duplicate consume is rejected with spare stock and coherent final inventory", "invalid_consumption")
	var duplicate_revenue: Dictionary = three_pack.duplicate(true)
	var revenue_copy: Dictionary = duplicate_revenue["ledger"][_event_index(duplicate_revenue["ledger"], "revenue", "battery-2")].duplicate(true)
	duplicate_revenue["ledger"].append(revenue_copy)
	duplicate_revenue["cash"] = _rebalance(duplicate_revenue["ledger"])
	rejected(duplicate_revenue, "duplicate revenue is rejected after all balances and cash are reconciled", "invalid_revenue")

func _missing_ledger_equivalence() -> void:
	var supply: RepairDomain = _supply_domain(1, 1)
	var base: Dictionary = Q.migrate_v3_to_v4(supply.snapshot())
	var issue_repair: Dictionary = _issue_repair("battery-1", "Unpaid issue")
	var issue: Dictionary = base.duplicate(true)
	issue["records"] = [_wrap(issue_repair, 1, "ready_for_pickup")]
	issue["next_order_id"] = 2
	issue["next_intake_id"] = 2
	issue["selected_order_id"] = "battery-1"
	issue["inventory"][D.BATTERY_ID] = 0
	issue["ledger"].append({"kind":"consume", "item":D.BATTERY_ID, "amount":0, "balance":issue["cash"], "order_id":"battery-1"})
	issue["reservations"] = []
	check(Q.validate_snapshot(issue).is_empty(), "unpaid issue baseline has one exact consume and no revenue")
	var missing_consume: Dictionary = issue.duplicate(true)
	missing_consume["ledger"].pop_back()
	missing_consume["inventory"][D.BATTERY_ID] = 1
	missing_consume["cash"] = _rebalance(missing_consume["ledger"])
	rejected(missing_consume, "installed unpaid issue rejects missing consume despite coherent stock/cash", "invalid_consumption")
	var paid_repair: Dictionary = _complete_repair("battery-1", "Paid complete")
	var paid: Dictionary = base.duplicate(true)
	paid["records"] = [_wrap(paid_repair, 1, "picked_up")]
	paid["next_order_id"] = 2
	paid["next_intake_id"] = 2
	paid["inventory"][D.BATTERY_ID] = 0
	paid["ledger"].append({"kind":"consume", "item":D.BATTERY_ID, "amount":0, "balance":paid["cash"], "order_id":"battery-1"})
	var paid_cash: int = int(paid["cash"]) + RepairDomain.REPAIR_QUOTE
	paid["ledger"].append({"kind":"revenue", "item":QueueSnapshot.REPAIR_ITEM, "amount":RepairDomain.REPAIR_QUOTE, "balance":paid_cash, "order_id":"battery-1"})
	paid["cash"] = paid_cash
	paid["reservations"] = []
	check(Q.validate_snapshot(paid).is_empty(), "paid complete baseline has replayed consume and revenue")
	var missing_revenue: Dictionary = paid.duplicate(true)
	missing_revenue["ledger"].pop_back()
	missing_revenue["cash"] = _rebalance(missing_revenue["ledger"])
	rejected(missing_revenue, "paid complete rejects missing revenue with cash and balances rebased", "invalid_revenue")

func _partial_receipt_duplicate() -> void:
	var partial: RepairDomain = _supply_domain(2, 1)
	var migrated: Dictionary = Q.migrate_v3_to_v4(partial.snapshot())
	check(not migrated.is_empty() and Q.validate_snapshot(migrated).is_empty(), "partial two-pack supply with one received pack validates")
	if migrated.is_empty():
		return
	var duplicate: Dictionary = migrated.duplicate(true)
	var receipt_index: int = _event_index(duplicate["ledger"], "stock_receipt", "")
	var receipt: Dictionary = duplicate["ledger"][receipt_index].duplicate(true)
	duplicate["ledger"].append(receipt)
	duplicate["inventory"][D.BATTERY_ID] = 2
	duplicate["cash"] = _rebalance(duplicate["ledger"])
	rejected(duplicate, "duplicate stored-pack receipt is rejected despite reconciled stock and ledger", "invalid_supply_receipt")

func _malformed_nested_shapes() -> void:
	var empty: Dictionary = Q.migrate_v3_to_v4(D.new().snapshot())
	rejected("not a dictionary", "non-dictionary root is rejected", "invalid_save_shape")
	var bad: Dictionary = empty.duplicate(true)
	bad["reservations"] = [null]
	rejected(bad, "malformed reservation element is rejected", "invalid_reservation")
	bad = empty.duplicate(true)
	bad["ledger"] = [null]
	rejected(bad, "malformed ledger element is rejected", "invalid_ledger")
	bad = empty.duplicate(true)
	bad["supplies"] = [null]
	bad["next_supply_id"] = 2
	rejected(bad, "malformed supply element is rejected", "invalid_supply")
	var active: RepairDomain = D.new()
	active.make_offer("Malformed record")
	active.accept_offer()
	var active_v4: Dictionary = Q.migrate_v3_to_v4(active.snapshot())
	bad = active_v4.duplicate(true)
	bad["records"] = ["not a wrapper"]
	rejected(bad, "malformed wrapper element is rejected without an engine type error", "invalid_record")
	bad = active_v4.duplicate(true)
	bad["records"][0]["repair"] = ["not", "a", "dictionary"]
	rejected(bad, "malformed nested repair is rejected without an engine type error", "invalid_order")

func _supply_domain(quantity: int, packs_to_store: int) -> RepairDomain:
	var domain: RepairDomain = D.new()
	var placed: Dictionary = domain.place_supply_order("independent_%d_%d" % [quantity, packs_to_store], quantity)
	check(bool(placed.get("ok", false)), "fixture supply order is created")
	var supply_id: String = str(placed.get("supply_id", ""))
	domain.advance_delivery(30000)
	domain.apply_parcel_action(supply_id, "tear_tape", {"part":"TapeSeal"})
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		domain.apply_parcel_action(supply_id, "open_flap", {"part":part})
	domain.apply_parcel_action(supply_id, "inspect_receipt", {"part":"Receipt"})
	for index in range(packs_to_store):
		domain.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":RepairDomain.FAMILY_ID, "index":index})
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "fixture supplier state has a valid v3 replay")
	return domain

func _complete_two_source(quantity: int) -> Dictionary:
	var domain: RepairDomain = _supply_domain(quantity, quantity)
	_complete_order(domain, "Owner one")
	_complete_order(domain, "Owner two")
	var legacy: Dictionary = domain.snapshot()
	var migrated: Dictionary = Q.migrate_v3_to_v4(legacy)
	var reordered: Dictionary = migrated.duplicate(true)
	var supply_events: Array[Dictionary] = []
	var first_events: Array[Dictionary] = []
	var second_events: Array[Dictionary] = []
	for value in reordered["ledger"]:
		var entry: Dictionary = value
		if entry["kind"] in ["supply_cost", "stock_receipt"]:
			supply_events.append(entry)
		elif entry["order_id"] == "battery-2":
			second_events.append(entry)
		elif entry["order_id"] == "battery-1":
			first_events.append(entry)
	reordered["ledger"] = []
	reordered["ledger"].append_array(supply_events)
	reordered["ledger"].append_array(second_events)
	reordered["ledger"].append_array(first_events)
	reordered["cash"] = _rebalance(reordered["ledger"])
	return {"legacy":legacy, "migrated":migrated, "reordered":reordered}

func _complete_order(domain: RepairDomain, customer: String) -> void:
	domain.make_offer(customer)
	domain.accept_offer()
	domain.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	domain.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): domain.apply_action("remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	domain.apply_action("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	domain.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	domain.apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	domain.apply_action("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8): domain.apply_action("tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	domain.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	domain.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	domain.apply_action("issue")

func _issue_repair(order_id: String, customer: String) -> Dictionary:
	var domain: RepairDomain = D.new()
	domain.make_offer(customer)
	domain.accept_offer()
	domain.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	domain.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): domain.apply_action("remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	domain.apply_action("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	domain.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	domain.buy_battery()
	domain.apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	domain.apply_action("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8): domain.apply_action("tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	domain.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	domain.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	var repair: Dictionary = domain.order.duplicate(true)
	repair["id"] = order_id
	return repair

func _complete_repair(order_id: String, customer: String) -> Dictionary:
	var domain: RepairDomain = D.new()
	domain.make_offer(customer)
	domain.accept_offer()
	domain.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	domain.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): domain.apply_action("remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	domain.apply_action("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	domain.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	domain.buy_battery()
	domain.apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	domain.apply_action("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8): domain.apply_action("tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	domain.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	domain.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	domain.apply_action("issue")
	var repair: Dictionary = domain.order.duplicate(true)
	repair["id"] = order_id
	return repair

func _wrap(repair: Dictionary, intake_id: int, state: String) -> Dictionary:
	return {"repair":repair.duplicate(true), "intake_id":intake_id, "customer_id":"customer-" + str(repair.get("id", "")), "handoff_state":state}

func _event_index(ledger: Array, kind: String, order_id: String) -> int:
	for index in range(ledger.size()):
		var entry: Dictionary = ledger[index]
		if entry.get("kind") == kind and (order_id.is_empty() or entry.get("order_id") == order_id):
			return index
	return -1

func _rebalance(ledger: Array) -> int:
	var balance: int = Q.STARTING_CASH
	for value in ledger:
		var entry: Dictionary = value
		balance += int(entry.get("amount", 0))
		entry["balance"] = balance
	return balance
