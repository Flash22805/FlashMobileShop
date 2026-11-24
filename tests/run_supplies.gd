extends SceneTree

const D = preload("res://scripts/repair_domain.gd")
const I = preload("res://scripts/inventory_domain.gd")
const K = preload("res://scripts/supply_clock.gd")
const C = preload("res://scripts/repair_controller.gd")
const S = preload("res://scripts/repair_save.gd")

var checks: int = 0
var failures: int = 0
var slots: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	await process_frame
	_request_and_order_checks()
	_parcel_sequence_checks()
	_ledger_replay_checks()
	_capacity_and_reservation_checks()
	_clock_checks()
	_controller_retry_and_exit_checks()
	_cleanup_all()
	print("SUPPLIER CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
	quit(1 if failures else 0)

func _request_and_order_checks() -> void:
	var d: RepairDomain = D.new()
	for invalid_id in ["", "bad key", "x".repeat(65), "café", "has.dot"]:
		var before: Dictionary = d.snapshot()
		var result: Dictionary = d.place_supply_order(invalid_id, 1)
		check(not result["ok"] and result["error"] == "invalid_request_id", "Invalid retry key is rejected: %s" % invalid_id.left(12))
		check(d.snapshot() == before, "Invalid retry key does not mutate state")
	for invalid_quantity in [0, 4, -1, 1.5, true, "2", null]:
		var before: Dictionary = d.snapshot()
		var result: Dictionary = d.place_supply_order("valid_key", invalid_quantity)
		check(not result["ok"] and result["error"] == "invalid_quantity", "Invalid quantity type or range is rejected")
		check(d.snapshot() == before, "Invalid quantity does not mutate state")
	check(I.request_id_valid("A-z_09") and I.request_id_valid("a".repeat(64)), "Retry key accepts ASCII letters, digits, underscore and hyphen")
	check(not I.request_id_valid("a".repeat(65)) and not I.request_id_valid("bad key"), "Retry key enforces length and character set")

	var poor: RepairDomain = D.new()
	poor.cash = 4499
	var poor_before: Dictionary = poor.snapshot()
	var poor_order: Dictionary = poor.place_supply_order("poor_order", 3)
	check(not poor_order["ok"] and poor_order["error"] == "insufficient_funds", "Three-pack order requires the full ₽4,500")
	check(poor.snapshot() == poor_before, "Unaffordable order changes neither balance nor ledger")

	for quantity in [1, 2, 3]:
		var quantity_domain: RepairDomain = D.new()
		var request_id: String = "quantity_%d" % quantity
		var result: Dictionary = quantity_domain.place_supply_order(request_id, quantity)
		var supply_id: String = str(result.get("supply_id", ""))
		check(result["ok"] and result["error"].is_empty() and supply_id == "supply-1", "Quantity %d creates one supplier record" % quantity)
		check(quantity_domain.cash == 150000 - 1500 * quantity and quantity_domain.inventory[D.BATTERY_ID] == 0, "Quantity %d debits once without early stock credit" % quantity)
		check(quantity_domain.ledger.size() == 1 and quantity_domain.ledger[0]["kind"] == "supply_cost" and quantity_domain.ledger[0]["amount"] == -1500 * quantity, "Quantity %d records the exact supplier cost" % quantity)
		var before_retry: Dictionary = quantity_domain.snapshot()
		var retry: Dictionary = quantity_domain.place_supply_order(request_id, quantity)
		check(retry["ok"] and retry["supply_id"] == supply_id and quantity_domain.snapshot() == before_retry, "Identical request retry is idempotent")
		var conflict: Dictionary = quantity_domain.place_supply_order(request_id, 1 if quantity != 1 else 2)
		check(not conflict["ok"] and conflict["error"] == "request_conflict" and quantity_domain.snapshot() == before_retry, "Retry key cannot change quantity")
		var copy: Dictionary = quantity_domain.supply_record(supply_id)
		copy["phase"] = "stored"
		check(quantity_domain.supply_record(supply_id)["phase"] == "in_transit", "Supplier records are returned as deep copies")
		var busy: Dictionary = quantity_domain.place_supply_order("second_%d" % quantity, 1)
		check(not busy["ok"] and busy["error"] == "supply_busy", "Only one non-stored supplier order can exist")
		_complete_parcel(quantity_domain, supply_id, quantity)
		check(quantity_domain.inventory[D.BATTERY_ID] == quantity and quantity_domain.cash == 150000 - 1500 * quantity, "Quantity %d receipts credit exactly the ordered packs" % quantity)
		check(D.validate_snapshot(quantity_domain.snapshot()).is_empty(), "Quantity %d completed ledger replays" % quantity)
		var stored_before_retry: Dictionary = quantity_domain.snapshot()
		var completed_retry: Dictionary = quantity_domain.place_supply_order(request_id, quantity)
		check(completed_retry["ok"] and completed_retry["supply_id"] == supply_id and quantity_domain.snapshot() == stored_before_retry, "Completed request remains retry-safe")
		var roundtrip: RepairDomain = D.new()
		check(roundtrip.restore(JSON.parse_string(JSON.stringify(quantity_domain.snapshot()))) and roundtrip.snapshot() == quantity_domain.snapshot(), "Every completed supplier snapshot survives JSON restore")

	var counter: RepairDomain = D.new()
	counter.next_supply_id = I.MAX_ID
	var counter_before: Dictionary = counter.snapshot()
	var counter_result: Dictionary = counter.place_supply_order("counter_limit", 1)
	check(not counter_result["ok"] and counter_result["error"] == "supply_counter_limit" and counter.snapshot() == counter_before, "Supplier counter limit rejects without mutation")

func _parcel_sequence_checks() -> void:
	var d: RepairDomain = D.new()
	var result: Dictionary = d.place_supply_order("outer_gate", 2)
	var supply_id: String = str(result["supply_id"])
	var before: Dictionary = d.snapshot()
	check(d.can_apply_parcel(supply_id, "tear_tape", {"part":"TapeSeal"}) == "wrong_order", "Transit parcel cannot be opened")
	check(d.apply_parcel_action(supply_id, "tear_tape", {"part":"TapeSeal"}) == "wrong_order" and d.snapshot() == before, "Rejected parcel action is side-effect free")
	check(d.advance_delivery(29900).is_empty() and d.supply_record(supply_id)["remaining_ms"] == 100, "Delivery countdown keeps its last 100ms")
	check(d.supply_record(supply_id)["phase"] == "in_transit", "Arrival waits for zero remaining time")
	check(d.advance_delivery(100).is_empty() and d.supply_record(supply_id)["phase"] == "arrived", "Delivery reaches arrived once at zero")
	check(d.advance_delivery(100).is_empty() and d.supply_record(supply_id)["phase"] == "arrived", "Arrival does not repeat or change after completion")
	check(d.advance_delivery(1) == "invalid_elapsed", "Delivery time must use 100ms quanta")
	check(d.advance_delivery(30001) == "invalid_elapsed", "Delivery time rejects a call above 30 seconds")
	var arrived_snapshot: Dictionary = d.snapshot()
	check(d.apply_parcel_action(supply_id, "tear_tape", {"part":"BatteryPack"}) == "wrong_target", "Tape action requires the seal target")
	check(d.apply_parcel_action(supply_id, "unknown", {"part":"TapeSeal"}) == "unknown_action", "Unknown parcel action is rejected")
	check(d.apply_parcel_action("supply-999", "tear_tape", {"part":"TapeSeal"}) == "unknown_supply", "Unknown supply ID is rejected")
	check(d.snapshot() == arrived_snapshot, "Wrong target, action and supply ID have no effect")
	check(d.apply_parcel_action(supply_id, "tear_tape", {"part":"TapeSeal"}).is_empty(), "Seal tear advances arrived parcel")
	check(d.supply_record(supply_id)["phase"] == "tape_removed", "Seal transition is durable")
	var before_inner: Dictionary = d.snapshot()
	check(d.can_apply_parcel(supply_id, "open_flap", {"part":"FlapLeft"}) == "wrong_order", "Inner left flap waits for both outer lids")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapRight"}) == "wrong_order" and d.snapshot() == before_inner, "Inner right flap cannot forge outer progress")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapBack"}).is_empty(), "Back outer flap opens first")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapLeft"}) == "wrong_order", "One outer lid is not enough to open an inner lid")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapFront"}).is_empty(), "Front outer flap opens second")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapLeft"}).is_empty(), "Left inner flap opens after both outer lids")
	var duplicate_flap: Dictionary = d.snapshot()
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapLeft"}) == "repeated_action" and d.snapshot() == duplicate_flap, "A flap can only open once")
	check(d.apply_parcel_action(supply_id, "open_flap", {"part":"FlapRight"}).is_empty(), "Right inner flap completes the four-lid sequence")
	check(d.supply_record(supply_id)["phase"] == "flaps_open" and d.supply_record(supply_id)["flaps_opened"] == 15, "Four flaps advance to flaps_open")
	var open_snapshot: Dictionary = d.snapshot()
	check(d.apply_parcel_action(supply_id, "inspect_receipt", {"part":"BatteryPack"}) == "wrong_target", "Receipt inspection requires Receipt target")
	check(d.snapshot() == open_snapshot, "Wrong receipt target has no effect")
	check(d.apply_parcel_action(supply_id, "inspect_receipt", {"part":"Receipt"}).is_empty(), "Receipt can be inspected after all flaps")
	check(d.supply_record(supply_id)["phase"] == "receipt_checked", "Receipt inspection advances parcel phase")
	var wrong_pack: Dictionary = d.snapshot()
	check(d.can_apply_parcel(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"other", "index":0}) == "wrong_family", "Storage requires the Astra One family")
	check(d.can_apply_parcel(supply_id, "store_pack", {"part":"BatteryPack", "target":"phone", "family":"astra_one", "index":0}) == "wrong_target", "Storage requires stock destination")
	check(d.can_apply_parcel(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":2}) == "unknown_part", "Storage index must exist in the order")
	check(d.can_apply_parcel(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":true}) == "unknown_part", "Storage index must be an integer")
	check(d.snapshot() == wrong_pack, "Invalid pack targets do not credit stock")
	check(d.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":1}).is_empty(), "Pack 1 stores successfully")
	check(d.inventory[D.BATTERY_ID] == 1 and d.supply_record(supply_id)["phase"] == "receipt_checked", "Partial storage credits one battery and keeps receipt_checked")
	var duplicate_pack: Dictionary = d.snapshot()
	check(d.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":1}) == "repeated_action", "A stored pack cannot credit twice")
	check(d.snapshot() == duplicate_pack, "Duplicate pack storage is side-effect free")
	check(d.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":0}).is_empty(), "Pack 0 stores independently")
	check(d.inventory[D.BATTERY_ID] == 2 and d.supply_record(supply_id)["phase"] == "stored", "Final pack completes storage")
	check(D.validate_snapshot(d.snapshot()).is_empty(), "Ordered parcel has a valid replayable snapshot")
	var json_roundtrip: RepairDomain = D.new()
	check(json_roundtrip.restore(JSON.parse_string(JSON.stringify(d.snapshot()))) and json_roundtrip.snapshot() == d.snapshot(), "Partial and completed parcel progress is JSON safe")

	var forged_outer: Dictionary = d.snapshot()
	forged_outer["supplies"][0]["phase"] = "tape_removed"
	forged_outer["supplies"][0]["flaps_opened"] = 4
	forged_outer["supplies"][0]["stored_mask"] = 0
	check(not D.validate_snapshot(forged_outer).is_empty(), "Replay rejects a forged inner-first flap mask")
	var forged_outer_only: Dictionary = d.snapshot()
	forged_outer_only["supplies"][0]["flaps_opened"] = 5
	check(not D.validate_snapshot(forged_outer_only).is_empty(), "Replay rejects an inner flap before both outer lids")

func _ledger_replay_checks() -> void:
	var d: RepairDomain = D.new()
	var id: String = str(d.place_supply_order("ledger_base", 3)["supply_id"])
	_complete_parcel(d, id, 3)
	var valid: Dictionary = d.snapshot()
	check(D.validate_snapshot(valid).is_empty(), "Three-pack supplier ledger is valid")
	var missing_cost: Dictionary = valid.duplicate(true)
	missing_cost["ledger"].remove_at(0)
	check(not D.validate_snapshot(missing_cost).is_empty(), "Replay requires a cost for each supplier record")
	var wrong_cost: Dictionary = valid.duplicate(true)
	wrong_cost["ledger"][0]["amount"] = -4499
	check(not D.validate_snapshot(wrong_cost).is_empty(), "Replay checks supplier debit amount against ordered quantity")
	var duplicate_receipt: Dictionary = valid.duplicate(true)
	duplicate_receipt["ledger"].append(duplicate_receipt["ledger"].back().duplicate(true))
	check(not D.validate_snapshot(duplicate_receipt).is_empty(), "Replay rejects duplicate pack receipts")
	var reordered: Dictionary = valid.duplicate(true)
	var cost: Dictionary = reordered["ledger"].pop_at(0)
	reordered["ledger"].insert(0, reordered["ledger"].pop_at(0))
	reordered["ledger"].insert(1, cost)
	check(not D.validate_snapshot(reordered).is_empty(), "Replay requires each receipt after its supplier cost")
	var bad_index: Dictionary = valid.duplicate(true)
	bad_index["ledger"][1]["pack_index"] = 3
	check(not D.validate_snapshot(bad_index).is_empty(), "Replay bounds pack index by ordered quantity")
	var missing_receipt: Dictionary = valid.duplicate(true)
	missing_receipt["ledger"].remove_at(1)
	check(not D.validate_snapshot(missing_receipt).is_empty(), "Stored mask cannot claim a pack without a receipt")
	var wrong_balance: Dictionary = valid.duplicate(true)
	wrong_balance["ledger"][0]["balance"] += 1
	check(not D.validate_snapshot(wrong_balance).is_empty(), "Supplier replay verifies every intermediate balance")
	var extra_new_key: Dictionary = valid.duplicate(true)
	extra_new_key["ledger"][0]["unrecognized"] = true
	check(not D.validate_snapshot(extra_new_key).is_empty(), "New supplier ledger records reject undeclared fields")
	var future: Dictionary = {"version":4}
	check(D.validate_snapshot(future) == "unsupported_version", "Future version is identified before shape checks")
	var valid_float: Dictionary = valid.duplicate(true)
	valid_float["supplies"][0]["quantity"] = 3.0
	valid_float["supplies"][0]["remaining_ms"] = 0.0
	check(D.validate_snapshot(valid_float).is_empty(), "Integral JSON floats normalize only declared numeric fields")
	var bool_numeric: Dictionary = valid.duplicate(true)
	bool_numeric["supplies"][0]["quantity"] = true
	check(not D.validate_snapshot(bool_numeric).is_empty(), "Boolean is never normalized as an integer")
	var legacy_purchase: RepairDomain = D.new()
	legacy_purchase.buy_battery()
	legacy_purchase.ledger[0]["quantity"] = 1.5
	legacy_purchase.ledger[0]["legacy_note"] = {"source":"fixture"}
	var unrelated_extra: Dictionary = legacy_purchase.snapshot()
	var normalized_extra: Dictionary = D.normalize_snapshot(unrelated_extra)
	check(normalized_extra["ledger"][0]["quantity"] == 1.5 and normalized_extra["ledger"][0]["legacy_note"] == {"source":"fixture"} and D.validate_snapshot(normalized_extra).is_empty(), "Legacy-only metadata is not normalized as a supplier field")
	var wrong_phase: Dictionary = valid.duplicate(true)
	wrong_phase["supplies"][0]["phase"] = "arrived"
	check(not D.validate_snapshot(wrong_phase).is_empty(), "Replay rejects phase and stored-mask disagreement")

func _capacity_and_reservation_checks() -> void:
	var d: RepairDomain = D.new()
	for batch in range(6):
		var id: String = str(d.place_supply_order("capacity_%d" % batch, 3)["supply_id"])
		_complete_parcel(d, id, 3)
	check(d.inventory[D.BATTERY_ID] == 18 and D.validate_snapshot(d.snapshot()).is_empty(), "Six supplier batches replay to 18 batteries")
	var final_id: String = str(d.place_supply_order("capacity_20", 2)["supply_id"])
	_complete_parcel(d, final_id, 2)
	check(d.inventory[D.BATTERY_ID] == 20 and D.validate_snapshot(d.snapshot()).is_empty(), "Capacity accepts exactly 20 on-hand batteries")
	var before_overflow: Dictionary = d.snapshot()
	var overflow: Dictionary = d.place_supply_order("capacity_21", 1)
	check(not overflow["ok"] and overflow["error"] == "capacity_full", "Capacity rejects the 21st battery")
	check(d.snapshot() == before_overflow, "Capacity rejection does not debit or append supply")

	var mixed: RepairDomain = D.new()
	var mixed_id: String = str(mixed.place_supply_order("mixed_ledger", 3)["supply_id"])
	check(mixed.buy_battery().is_empty(), "Legacy local purchase remains available during delivery")
	check(mixed.cash == 144000 and mixed.inventory[D.BATTERY_ID] == 1, "Legacy purchase debits ₽1,500 and adds one on-hand battery")
	check(D.validate_snapshot(mixed.snapshot()).is_empty(), "Local purchase and paid outstanding packs share the capacity replay")
	check(mixed.buy_battery() == "stock_owned" and mixed.cash == 144000, "Legacy purchase remains single-battery and preserves old error semantics")
	_complete_parcel(mixed, mixed_id, 3)
	check(mixed.inventory[D.BATTERY_ID] == 4 and D.validate_snapshot(mixed.snapshot()).is_empty(), "Receipt adds packs without losing a local purchase")

	var reserved: RepairDomain = D.new()
	reserved.make_offer("Supply reservation")
	reserved.accept_offer()
	var reserved_id: String = str(reserved.place_supply_order("reservation", 2)["supply_id"])
	_complete_parcel(reserved, reserved_id, 2)
	check(reserved.reserved_for("battery-1") and reserved.available_stock() == 1, "Delivery reserves one battery for the accepted job")
	var stock_before: int = int(reserved.inventory[D.BATTERY_ID])
	check(reserved.cancel_order() and reserved.inventory[D.BATTERY_ID] == stock_before and reserved.reservation.is_empty(), "Cancel releases a reservation without consuming stock")
	reserved.make_offer("Second reservation")
	reserved.accept_offer()
	check(reserved.reserved_for("battery-2") and reserved.available_stock() == 1, "Next accepted job deterministically reserves one unit")
	check(D.validate_snapshot(reserved.snapshot()).is_empty(), "Reservation and multiple on-hand units replay cleanly")

func _clock_checks() -> void:
	OS.delay_msec(1600)
	var clock: SupplyClock = K.new()
	clock.reset(1000)
	check(clock.sample(1099, true) == 0 and clock.sample(1100, true) == 100, "Supply clock quantizes active time to 100ms")
	check(clock.sample(5100, false) == 0, "Inactive clock sample advances baseline without delivery time")
	check(clock.sample(5190, true) == 0 and clock.sample(5200, true) == 100, "Clock resumes without counting paused or unfocused duration")

	var slot: String = _slot("clock")
	var controller: RepairController = C.new()
	root.add_child(controller)
	controller.start(slot)
	var supplier_events: Array[bool] = []
	var repair_events: Array[int] = []
	controller.supplier_changed.connect(func() -> void: supplier_events.append(controller.last_save_ok))
	controller.state_changed.connect(func() -> void: repair_events.append(1))
	var order: Dictionary = controller.place_supply_order("clocked", 1)
	check(order["ok"] and supplier_events == [true] and repair_events.is_empty(), "Supplier save emits its separate signal after success")
	check(controller.advance_delivery(4900).is_empty() and supplier_events.size() == 1, "Clock does not write before the 5-second checkpoint")
	check(controller.advance_delivery(100).is_empty() and supplier_events.size() == 2 and supplier_events.back(), "Five active seconds persist and report final save status")
	check(controller.domain.supply_record(order["supply_id"])["remaining_ms"] == 25000 and repair_events.is_empty(), "Clock checkpoint does not rebuild repair state")
	check(controller.advance_delivery(25000).is_empty() and controller.domain.supply_record(order["supply_id"])["phase"] == "arrived", "Clock arrival persists at zero")
	check(supplier_events.size() == 3 and repair_events.is_empty(), "Arrival emits only supplier_changed")
	check(controller.advance_delivery(5000).is_empty() and supplier_events.size() == 3, "Arrived parcel receives no duplicate clock write")
	controller.free()
	_cleanup_slot(slot)

	var residual_slot: String = _slot("residual")
	var residual: RepairController = C.new()
	root.add_child(residual)
	residual.start(residual_slot)
	var idle_now: int = Time.get_ticks_msec()
	residual.delivery_clock.reset(idle_now - 50)
	residual._sample_delivery_clock(idle_now, true)
	var residual_order: Dictionary = residual.place_supply_order("no_idle_time", 1)
	var residual_id: String = str(residual_order["supply_id"])
	var order_baseline: int = residual.delivery_clock._last_sample_ms
	residual._sample_delivery_clock(order_baseline + 50, true)
	check(residual.domain.supply_record(residual_id)["remaining_ms"] == 30000, "A new order does not inherit idle pre-order clock remainder")
	var same_retry: Dictionary = residual.place_supply_order("no_idle_time", 1)
	check(same_retry["supply_id"] == residual_id and residual.domain.supply_record(residual_id)["remaining_ms"] == 30000, "Idempotent retry leaves the delivery clock baseline intact")
	residual.free()
	_cleanup_slot(residual_slot)

	var focus_slot: String = _slot("focus")
	var focus_controller: RepairController = C.new()
	root.add_child(focus_controller)
	focus_controller.start(focus_slot)
	var focus_order: Dictionary = focus_controller.place_supply_order("focus_order", 1)
	var focus_id: String = str(focus_order["supply_id"])
	focus_controller.delivery_clock.reset(Time.get_ticks_msec() - 1500)
	focus_controller._clock_was_active = true
	focus_controller._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var after_focus_out: int = int(focus_controller.domain.supply_record(focus_id)["remaining_ms"])
	check(after_focus_out <= 28600 and after_focus_out >= 28400, "Focus-out commits only the active focused interval: %d" % after_focus_out)
	OS.delay_msec(120)
	focus_controller._process(0.12)
	check(focus_controller.domain.supply_record(focus_id)["remaining_ms"] == after_focus_out, "Unfocused time does not advance delivery")
	focus_controller._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	focus_controller._process(0.01)
	var before_pause: int = int(focus_controller.domain.supply_record(focus_id)["remaining_ms"])
	focus_controller.delivery_clock.reset(Time.get_ticks_msec() - 1000)
	focus_controller._clock_was_active = true
	paused = true
	var after_pause: int = int(focus_controller.domain.supply_record(focus_id)["remaining_ms"])
	OS.delay_msec(120)
	paused = false
	check(after_pause <= before_pause - 900 and after_pause >= before_pause - 1100, "Pause notification saves active time at pause entry: %d -> %d" % [before_pause, after_pause])
	check(focus_controller.domain.supply_record(focus_id)["remaining_ms"] == after_pause, "Paused time is excluded after resume baseline reset")
	focus_controller.free()
	_cleanup_slot(focus_slot)

func _controller_retry_and_exit_checks() -> void:
	var slot: String = _slot("retry")
	var controller: RepairController = C.new()
	root.add_child(controller)
	controller.start(slot)
	var observed_status: Array[bool] = []
	controller.supplier_changed.connect(func() -> void: observed_status.append(controller.last_save_ok))
	controller.save_slot = "../invalid"
	var purchase: Dictionary = controller.place_supply_order("retry_after_save_failure", 1)
	check(purchase["ok"] and not controller.last_save_ok and observed_status == [false], "Failed supplier write still commits once and signals failure status")
	var cash_after_first: int = controller.domain.cash
	var ledger_after_first: int = controller.domain.ledger.size()
	var retry: Dictionary = controller.place_supply_order("retry_after_save_failure", 1)
	check(retry["ok"] and retry["supply_id"] == purchase["supply_id"] and controller.domain.cash == cash_after_first and controller.domain.ledger.size() == ledger_after_first, "Failed save retry cannot debit the same request twice")
	check(observed_status.size() == 2 and not observed_status.back(), "Retry observers see the updated failure status")
	controller.advance_delivery(30000)
	check(controller.domain.supply_record(purchase["supply_id"])["phase"] == "arrived" and not controller.last_save_ok and not observed_status.back(), "Arrival save failure reports final status after supplier signal")
	var before_tear: Dictionary = controller.domain.snapshot()
	check(controller.apply_parcel_action(purchase["supply_id"], "tear_tape", {"part":"TapeSeal"}).is_empty(), "Parcel action commits in memory when its save fails")
	var after_tear: Dictionary = controller.domain.snapshot()
	check(after_tear != before_tear and not controller.last_save_ok and not observed_status.back(), "Parcel write failure is observable after state commit")
	var ledger_count: int = controller.domain.ledger.size()
	check(not controller.apply_parcel_action(purchase["supply_id"], "tear_tape", {"part":"TapeSeal"}).is_empty() and controller.domain.ledger.size() == ledger_count, "Repeated parcel action after failed save cannot duplicate accounting")
	controller.save_slot = slot
	check(controller.save_manual() and controller.last_save_ok, "Manual retry persists the already-committed supplier state")
	var loaded: Dictionary = S.load_slot(slot)
	check(loaded.get("ok", false) and loaded["data"] == controller.domain.snapshot(), "Retry save reloads the committed parcel state")
	controller.free()
	_cleanup_slot(slot)

	var pending_slot: String = _slot("pending")
	var pending: RepairController = C.new()
	root.add_child(pending)
	pending.start(pending_slot)
	pending.create_offer("Pending delivery")
	pending.accept_offer()
	var pending_order: Dictionary = pending.place_supply_order("pending_arrival", 1)
	var pending_id: String = str(pending_order["supply_id"])
	check(pending.prepare_action("diagnose", {"tool":"meter", "target":"phone"}), "Repair gesture fixture prepares a pending action")
	var before_advance: Dictionary = pending.domain.snapshot()
	pending.advance_delivery(30000)
	check(pending.domain.snapshot() == before_advance and pending.domain.supply_record(pending_id)["phase"] == "in_transit", "Arrival is deferred while a repair gesture is pending")
	check(pending.commit_pending() and pending.domain.order["phase"] == "remove_cover" and pending.domain.supply_record(pending_id)["phase"] == "arrived", "Repair commit and deferred arrival persist together")
	check(D.validate_snapshot(pending.domain.snapshot()).is_empty(), "Combined repair and delivery transaction replays")
	pending.free()
	_cleanup_slot(pending_slot)

	var stale_slot: String = _slot("stale")
	var stale: RepairController = C.new()
	root.add_child(stale)
	stale.start(stale_slot)
	stale.create_offer("Stale repair")
	stale.accept_offer()
	var stale_order: Dictionary = stale.place_supply_order("stale_arrival", 1)
	var stale_id: String = str(stale_order["supply_id"])
	var stale_state_events: Array[int] = []
	var stale_supplier_events: Array[int] = []
	stale.state_changed.connect(func() -> void: stale_state_events.append(1))
	stale.supplier_changed.connect(func() -> void: stale_supplier_events.append(1))
	check(stale.prepare_action("diagnose", {"tool":"meter", "target":"phone"}), "Stale fixture prepares a repair action")
	stale.advance_delivery(30000)
	check(stale.buy_battery(), "A separate legacy mutation makes the prepared gesture stale")
	var state_count_before_stale_commit: int = stale_state_events.size()
	var supplier_count_before_stale_commit: int = stale_supplier_events.size()
	check(not stale.commit_pending(), "Stale prepared repair action is rejected")
	check(stale.domain.order["phase"] == "diagnose" and stale.domain.supply_record(stale_id)["phase"] == "arrived", "Stale rejection flushes delivery without committing the repair action")
	check(stale_state_events.size() == state_count_before_stale_commit and stale_supplier_events.size() == supplier_count_before_stale_commit + 1, "Stale clock flush emits supplier_changed only")
	var stale_snapshot: Dictionary = stale.domain.snapshot()
	check(not stale.commit_pending() and stale.domain.snapshot() == stale_snapshot, "Repeated stale commit cannot replay deferred delivery")
	var stale_loaded: Dictionary = S.load_slot(stale_slot)
	check(stale_loaded.get("ok", false) and stale_loaded["data"] == stale_snapshot, "Stale rejection persists exactly one arrival")
	stale.free()
	_cleanup_slot(stale_slot)

	var exit_slot: String = _slot("exit")
	var exiting: RepairController = C.new()
	root.add_child(exiting)
	exiting.start(exit_slot)
	var exit_order: Dictionary = exiting.place_supply_order("exit_pending", 1)
	var exit_id: String = str(exit_order["supply_id"])
	exiting.create_offer("Exit pending")
	exiting.accept_offer()
	check(exiting.prepare_action("diagnose", {"tool":"meter", "target":"phone"}), "Exit fixture prepares an uncommitted repair action")
	exiting.advance_delivery(10000)
	exiting.free()
	var exit_loaded: Dictionary = S.load_slot(exit_slot)
	check(exit_loaded.get("ok", false) and exit_loaded["data"]["order"]["phase"] == "diagnose", "Exit flush never commits a pending repair action")
	check(exit_loaded["data"]["supplies"][0]["id"] == exit_id and exit_loaded["data"]["supplies"][0]["remaining_ms"] == 20000, "Exit flush persists deferred active delivery time")
	_cleanup_slot(exit_slot)

func _complete_parcel(d: RepairDomain, supply_id: String, quantity: int) -> void:
	check(d.advance_delivery(30000).is_empty(), "Supply arrival clock advances")
	check(_apply(d, supply_id, "tear_tape", {"part":"TapeSeal"}), "Parcel seal is removed")
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		check(_apply(d, supply_id, "open_flap", {"part":part}), "Parcel flap opens: " + part)
	check(_apply(d, supply_id, "inspect_receipt", {"part":"Receipt"}), "Parcel receipt is checked")
	for index in range(quantity):
		check(_apply(d, supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":index}), "Battery pack is credited once: %d" % index)

func _apply(d: RepairDomain, supply_id: String, action: String, payload: Dictionary) -> bool:
	var before: Dictionary = d.snapshot()
	check(d.can_apply_parcel(supply_id, action, payload).is_empty(), "Parcel preview accepts " + action)
	var error: String = d.apply_parcel_action(supply_id, action, payload)
	var committed: bool = error.is_empty()
	check(committed and D.validate_snapshot(d.snapshot()).is_empty(), "Parcel commit revalidates " + action)
	if committed:
		var restored: RepairDomain = D.new()
		check(restored.restore(JSON.parse_string(JSON.stringify(d.snapshot()))) and restored.snapshot() == d.snapshot(), "Parcel step roundtrips after " + action)
	else:
		check(d.snapshot() == before, "Rejected " + action + " does not mutate supplier state")
	return committed

func _slot(label: String) -> String:
	var slot: String = "sup_%s_%d" % [label.left(8), int(Time.get_ticks_usec() % 10000000)]
	while slots.has(slot): slot = "sup_%s_%d" % [label.left(8), int(Time.get_ticks_usec() % 10000000)]
	slots.append(slot)
	return slot

func _cleanup_all() -> void:
	for slot in slots:
		_cleanup_slot(slot)

func _cleanup_slot(slot: String) -> void:
	for directory in [S.SAVE_DIR, S.LEGACY_SAVE_DIR]:
		var absolute: String = ProjectSettings.globalize_path(directory)
		if not DirAccess.dir_exists_absolute(absolute): continue
		for name in DirAccess.get_files_at(absolute):
			if str(name).begins_with(slot + ".json"):
				DirAccess.remove_absolute(absolute.path_join(str(name)))

