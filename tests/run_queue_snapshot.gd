extends SceneTree

const D = preload("res://scripts/repair_domain.gd")
const I = preload("res://scripts/inventory_domain.gd")
const Q = preload("res://scripts/queue_snapshot.gd")

var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	_test_phase_migrations()
	_test_terminal_mappings()
	_test_all_masks_and_rework()
	_test_partial_supply_migration()
	_test_metadata_and_normalization()
	_test_counter_reference_and_reservation_rejections()
	_test_capacity_and_fifo_reservations()
	_test_out_of_order_ledger()
	_test_ledger_rejections_and_stock_capacity()
	_test_future_and_legacy_readers()
	print("QUEUE SNAPSHOT CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
	quit(1 if failures else 0)

func _test_phase_migrations() -> void:
	var d: D = D.new()
	d.make_offer("Phase customer")
	_check_migration("offered", d.snapshot())
	d.accept_offer()
	_check_migration("diagnose", d.snapshot())
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	_check_migration("remove_cover", d.snapshot())
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	_check_migration("remove_screws", d.snapshot())
	for index in range(8):
		d.apply_action("remove_screw", _screw(index, "tray"))
	_check_migration("disconnect_flex", d.snapshot())
	d.apply_action("disconnect_flex", _flex("tray"))
	_check_migration("remove_battery", d.snapshot())
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	d.buy_battery()
	_check_migration("install_battery", d.snapshot())
	d.apply_action("install_battery", _battery())
	_check_migration("connect_flex", d.snapshot())
	d.apply_action("connect_flex", _flex("connector"))
	_check_migration("tighten_screws", d.snapshot())
	for index in range(8):
		d.apply_action("tighten_screw", _screw(index, "phone"))
	_check_migration("replace_cover", d.snapshot())
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	_check_migration("quality", d.snapshot())
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	_check_migration("issue_unpaid", d.snapshot())
	d.apply_action("issue")
	_check_migration("complete_paid", d.snapshot())

func _test_terminal_mappings() -> void:
	var complete: D = D.new()
	_complete_order(complete, "Paid owner")
	var complete_source: Dictionary = complete.snapshot()
	var complete_v4: Dictionary = Q.migrate_v3_to_v4(complete_source)
	check(not complete_v4.is_empty() and Q.validate_snapshot(complete_v4).is_empty(), "Current paid terminal record migrates")
	if not complete_v4.is_empty():
		check(complete_v4["records"][0]["intake_id"] == 1 and complete_v4["records"][0]["handoff_state"] == "picked_up", "Paid complete maps to accepted intake and picked_up")

	var paid_history: D = D.new()
	_complete_order(paid_history, "Paid history owner")
	paid_history.make_offer("Next offer")
	var history_v4: Dictionary = Q.migrate_v3_to_v4(paid_history.snapshot())
	check(not history_v4.is_empty() and history_v4["records"].size() == 2, "Current offer and prior paid history become separate records")
	if not history_v4.is_empty():
		check(history_v4["records"][0]["handoff_state"] == "picked_up" and history_v4["records"][0]["intake_id"] == 1, "Paid history record keeps its original acceptance")
		check(history_v4["incoming_order_id"] == "battery-2" and history_v4["selected_order_id"] == "", "Offer reference does not occupy the selected repair slot")

	var declined: D = D.new()
	declined.make_offer("Declined owner")
	declined.decline_offer()
	var declined_v4: Dictionary = Q.migrate_v3_to_v4(declined.snapshot())
	check(not declined_v4.is_empty() and declined_v4["records"][0]["intake_id"] == 0 and declined_v4["records"][0]["handoff_state"] == "not_accepted", "Declined order has no intake")
	check(declined_v4["incoming_order_id"] == "" and declined_v4["selected_order_id"] == "", "Declined order is neither pending nor selected")

	var unaccepted_cancel: D = D.new()
	unaccepted_cancel.make_offer("Unaccepted cancellation")
	unaccepted_cancel.cancel_order()
	var unaccepted_v4: Dictionary = Q.migrate_v3_to_v4(unaccepted_cancel.snapshot())
	check(not unaccepted_v4.is_empty() and unaccepted_v4["records"][0]["intake_id"] == 0 and unaccepted_v4["records"][0]["handoff_state"] == "not_accepted", "Cancellation from offered has no intake")

	var accepted_cancel: D = D.new()
	accepted_cancel.make_offer("Accepted cancellation")
	accepted_cancel.accept_offer()
	accepted_cancel.cancel_order()
	var accepted_v4: Dictionary = Q.migrate_v3_to_v4(accepted_cancel.snapshot())
	check(not accepted_v4.is_empty() and accepted_v4["records"][0]["intake_id"] == 1 and accepted_v4["records"][0]["handoff_state"] == "returned_unpaid", "Accepted cancellation retains intake and maps returned_unpaid")

	var mixed: D = D.new()
	mixed.make_offer("Declined first")
	mixed.decline_offer()
	mixed.make_offer("Unaccepted cancellation second")
	mixed.cancel_order()
	mixed.make_offer("Accepted cancellation third")
	mixed.accept_offer()
	mixed.cancel_order()
	mixed.make_offer("Active fourth")
	mixed.accept_offer()
	var mixed_v4: Dictionary = Q.migrate_v3_to_v4(mixed.snapshot())
	check(not mixed_v4.is_empty() and mixed_v4["next_intake_id"] == 3, "Unaccepted offers do not consume FIFO intake IDs")
	if not mixed_v4.is_empty():
		check(mixed_v4["records"][0]["intake_id"] == 0 and mixed_v4["records"][1]["intake_id"] == 0, "Decline and unaccepted cancellation remain outside intake FIFO")
		check(mixed_v4["records"][2]["intake_id"] == 1 and mixed_v4["records"][3]["intake_id"] == 2 and mixed_v4["selected_order_id"] == "battery-4", "Accepted cancellation and active repair retain acceptance order")

func _test_all_masks_and_rework() -> void:
	var removing: D = D.new()
	removing.make_offer("Mask removal")
	removing.accept_offer()
	removing.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	removing.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	var remove_base: Dictionary = removing.snapshot()
	for mask in range(255):
		var removal: Dictionary = remove_base.duplicate(true)
		removal["order"]["removed_screws"] = mask
		check(D.validate_snapshot(removal).is_empty(), "Legacy removal mask %d remains v3-valid" % mask)
		var migrated: Dictionary = Q.migrate_v3_to_v4(removal)
		check(not migrated.is_empty() and Q.validate_snapshot(migrated).is_empty(), "Removal mask %d migrates without loss" % mask)

	var tightening: D = D.new()
	_open_until_install(tightening)
	tightening.apply_action("install_battery", _battery())
	tightening.apply_action("connect_flex", _flex("connector"))
	var tighten_base: Dictionary = tightening.snapshot()
	for mask in range(255):
		var tightened: Dictionary = tighten_base.duplicate(true)
		tightened["order"]["tightened_screws"] = mask
		check(D.validate_snapshot(tightened).is_empty(), "Legacy tightening mask %d remains v3-valid" % mask)
		var migrated: Dictionary = Q.migrate_v3_to_v4(tightened)
		check(not migrated.is_empty() and Q.validate_snapshot(migrated).is_empty(), "Tightening mask %d migrates without loss" % mask)

	var rework: D = D.new()
	_open_until_install(rework)
	rework.record_rejection("wrong_tool", "connect_flex")
	rework.apply_action("install_battery", _battery())
	rework.apply_action("connect_flex", _flex("connector"))
	for index in range(8):
		rework.apply_action("tighten_screw", _screw(index, "phone"))
	rework.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	rework.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	check(rework.order["phase"] == "rework" and D.validate_snapshot(rework.snapshot()).is_empty(), "Rework fixture remains valid v3")
	var rework_v4: Dictionary = Q.migrate_v3_to_v4(rework.snapshot())
	check(not rework_v4.is_empty() and rework_v4["records"][0]["repair"] == rework.order, "Rework progress and masks migrate intact")

func _test_partial_supply_migration() -> void:
	var d: D = D.new()
	var placed: Dictionary = d.place_supply_order("queue_partial", 3)
	check(placed["ok"], "Supplier partial-progress fixture is created")
	_check_migration("parcel in transit", d.snapshot())
	d.advance_delivery(30000)
	_check_migration("parcel arrived", d.snapshot())
	d.apply_parcel_action(placed["supply_id"], "tear_tape", {"part":"TapeSeal"})
	_check_migration("parcel tape removed", d.snapshot())
	d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":"FlapFront"})
	_check_migration("parcel one outer flap", d.snapshot())
	d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":"FlapBack"})
	d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":"FlapLeft"})
	d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":"FlapRight"})
	_check_migration("parcel all flaps", d.snapshot())
	d.apply_parcel_action(placed["supply_id"], "inspect_receipt", {"part":"Receipt"})
	_check_migration("parcel receipt checked", d.snapshot())
	d.apply_parcel_action(placed["supply_id"], "store_pack", {"part":"BatteryPack", "target":"stock", "family":D.FAMILY_ID, "index":0})
	_check_migration("parcel partially stored", d.snapshot())
	var partial_v4: Dictionary = Q.migrate_v3_to_v4(d.snapshot())
	check(not partial_v4.is_empty() and partial_v4["inventory"][D.BATTERY_ID] == 1, "Partial receipts and stock survive migration")
	check(partial_v4["supplies"] == d.supplies and partial_v4["ledger"] == d.ledger, "Supplier records and ledger metadata survive migration unchanged")

func _test_metadata_and_normalization() -> void:
	var d: D = D.new()
	d.make_offer("Metadata owner")
	d.accept_offer()
	d.order["intake_id"] = "legacy-key"
	d.order["customer_id"] = {"legacy":true}
	d.order["handoff_state"] = 1.75
	d.order["unrelated_float"] = 2.5
	d.buy_battery()
	d.ledger[0]["quantity"] = 1.5
	d.ledger[0]["legacy_metadata"] = {"ordinal":1}
	d.settings["legacy_note"] = "preserve"
	var legacy: Dictionary = d.snapshot()
	legacy["cash"] = float(legacy["cash"])
	legacy["next_order_id"] = float(legacy["next_order_id"])
	legacy["order"]["quote"] = float(legacy["order"]["quote"])
	var input_before: Dictionary = legacy.duplicate(true)
	check(D.validate_snapshot(legacy).is_empty(), "Frozen v3 validator accepts old extra job metadata")
	var migrated: Dictionary = Q.migrate_v3_to_v4(legacy)
	check(not migrated.is_empty() and legacy == input_before, "Migration leaves its input unchanged")
	if migrated.is_empty():
		return
	var wrapper: Dictionary = migrated["records"][0]
	check(wrapper["repair"]["intake_id"] == "legacy-key" and wrapper["repair"]["customer_id"] == {"legacy":true}, "Colliding legacy metadata stays inside the untouched repair record")
	check(wrapper["repair"]["handoff_state"] == 1.75 and wrapper["repair"]["unrelated_float"] == 2.5, "Unknown legacy numbers are preserved without normalization")
	check(wrapper["intake_id"] == 1 and wrapper["customer_id"] == "customer-battery-1" and wrapper["handoff_state"] == "in_repair", "Wrapper has independent deterministic metadata")
	check(migrated["ledger"] == legacy["ledger"] and migrated["settings"]["legacy_note"] == "preserve", "Legacy ledger and settings metadata survive migration")
	check(typeof(migrated["cash"]) == TYPE_INT and typeof(wrapper["repair"]["quote"]) == TYPE_INT, "Migration uses the frozen v3 normalizer for declared JSON numbers")

	var numeric: Dictionary = migrated.duplicate(true)
	numeric["version"] = 4.0
	numeric["cash"] = float(numeric["cash"])
	numeric["next_order_id"] = float(numeric["next_order_id"])
	numeric["next_intake_id"] = float(numeric["next_intake_id"])
	numeric["next_supply_id"] = float(numeric["next_supply_id"])
	numeric["inventory"][D.BATTERY_ID] = float(numeric["inventory"][D.BATTERY_ID])
	numeric["records"][0]["intake_id"] = 1.0
	numeric["records"][0]["repair"]["quote"] = 4200.0
	var normalized: Dictionary = Q.normalize_snapshot(numeric)
	check(typeof(normalized["version"]) == TYPE_INT and typeof(normalized["cash"]) == TYPE_INT and typeof(normalized["records"][0]["repair"]["quote"]) == TYPE_INT, "Declared integral JSON numbers normalize to integers")
	check(typeof(normalized["records"][0]["repair"]["unrelated_float"]) == TYPE_FLOAT and Q.validate_snapshot(normalized).is_empty(), "Normalizer leaves unrelated metadata untouched")
	check(numeric["version"] == 4.0 and numeric["records"][0]["repair"]["quote"] == 4200.0, "Normalization does not mutate its source")
	for invalid_value in [true, "150000", 150000.5, INF, NAN]:
		var invalid: Dictionary = migrated.duplicate(true)
		invalid["cash"] = invalid_value
		check(not Q.validate_snapshot(invalid).is_empty(), "Cash rejects non-integral/non-finite or wrong-type value %s" % str(invalid_value))
	var bad_version: Dictionary = migrated.duplicate(true)
	bad_version["version"] = 4.5
	check(not Q.validate_snapshot(bad_version).is_empty(), "Fractional v4 version is rejected")
	check(Q.validate_snapshot({"version":5}) == "unsupported_version", "Future version is refused before shape checks")
	check(Q.validate_snapshot({"version":99.0}) == "unsupported_version", "Integral JSON future version is refused before shape checks")
	var nonfinite_version: Dictionary = {"version":INF}
	check(not Q.validate_snapshot(nonfinite_version).is_empty(), "Infinite version fails closed")
	check(not Q.validate_snapshot({}).is_empty() and not Q.validate_snapshot([]).is_empty(), "Empty and non-dictionary snapshots fail closed")

func _test_counter_reference_and_reservation_rejections() -> void:
	var baseline: Dictionary = _active_fixture(1, 1)
	check(Q.validate_snapshot(baseline).is_empty(), "Single accepted job with one reservation is valid")
	var bad: Dictionary = baseline.duplicate(true)
	bad["next_order_id"] += 1
	check(not Q.validate_snapshot(bad).is_empty(), "Forged order counter increment rejects")
	bad = baseline.duplicate(true)
	bad["next_intake_id"] += 1
	check(not Q.validate_snapshot(bad).is_empty(), "Forged intake counter increment rejects")
	bad = baseline.duplicate(true)
	bad["records"][0]["repair"]["id"] = "battery-2"
	check(not Q.validate_snapshot(bad).is_empty(), "Allocated ID gap or misordering rejects")
	bad = baseline.duplicate(true)
	bad["records"].append(bad["records"][0].duplicate(true))
	bad["next_order_id"] = 3
	check(not Q.validate_snapshot(bad).is_empty(), "Duplicate allocated record rejects")
	bad = baseline.duplicate(true)
	bad["selected_order_id"] = "battery-99"
	check(not Q.validate_snapshot(bad).is_empty(), "Unknown selected reference rejects")
	bad = baseline.duplicate(true)
	bad["selected_order_id"] = ""
	check(not Q.validate_snapshot(bad).is_empty(), "Active accepted set requires a selected reference")
	bad = baseline.duplicate(true)
	bad["incoming_order_id"] = "battery-1"
	check(not Q.validate_snapshot(bad).is_empty(), "Accepted job cannot be incoming offer")
	bad = baseline.duplicate(true)
	bad["records"][0]["customer_id"] = "same-name-is-not-identity"
	check(not Q.validate_snapshot(bad).is_empty(), "Owner ID must derive from allocated ID")
	bad = baseline.duplicate(true)
	bad["records"][0]["handoff_state"] = "picked_up"
	check(not Q.validate_snapshot(bad).is_empty(), "Forged handoff state rejects")
	bad = baseline.duplicate(true)
	bad["records"][0]["unapproved_wrapper_key"] = true
	check(not Q.validate_snapshot(bad).is_empty(), "Wrapper shape is exact while repair extras remain preserved")
	bad = baseline.duplicate(true)
	bad["reservations"] = []
	check(not Q.validate_snapshot(bad).is_empty(), "Missing deterministic reservation rejects")
	bad = baseline.duplicate(true)
	bad["reservations"][0]["order_id"] = "battery-99"
	check(not Q.validate_snapshot(bad).is_empty(), "Tampered reservation owner rejects")
	bad = baseline.duplicate(true)
	bad["reservations"][0]["quantity"] = 2
	check(not Q.validate_snapshot(bad).is_empty(), "Tampered reservation quantity rejects")
	bad = baseline.duplicate(true)
	bad["reservations"].append(bad["reservations"][0].duplicate(true))
	check(not Q.validate_snapshot(bad).is_empty(), "Duplicate reservation rejects")
	bad = baseline.duplicate(true)
	bad["unexpected_top_field"] = 1
	check(not Q.validate_snapshot(bad).is_empty(), "V4 top-level shape is exact")

	var two: Dictionary = _active_fixture(2, 1)
	bad = two.duplicate(true)
	bad["records"][1]["intake_id"] = 1
	check(not Q.validate_snapshot(bad).is_empty(), "Duplicate FIFO intake ID rejects")
	bad = two.duplicate(true)
	bad["records"][1]["intake_id"] = 3
	check(not Q.validate_snapshot(bad).is_empty(), "Skipped FIFO intake ID rejects")
	var changed_selection: Dictionary = two.duplicate(true)
	changed_selection["selected_order_id"] = "battery-2"
	check(Q.validate_snapshot(changed_selection).is_empty(), "Either active job may be selected without changing reservations")
	check(changed_selection["reservations"] == two["reservations"] and changed_selection["ledger"] == two["ledger"] and changed_selection["cash"] == two["cash"], "Selection reference has no financial or reservation side effect")
	check(changed_selection["records"][0]["repair"]["removed_screws"] == two["records"][0]["repair"]["removed_screws"], "Selection reference preserves repair masks")

	var offered_later: Dictionary = two.duplicate(true)
	var offer: Dictionary = _offered_repair("battery-3")
	offer["customer"] = "New incoming"
	offered_later["records"].append(_wrapper(offer, 0, "offered"))
	offered_later["next_order_id"] = 4
	offered_later["incoming_order_id"] = "battery-3"
	check(Q.validate_snapshot(offered_later).is_empty(), "Incoming offer coexists with active selected repair")
	var forged_old_offer: Dictionary = two.duplicate(true)
	var old_offer: Dictionary = _offered_repair("battery-1")
	forged_old_offer["records"][0] = _wrapper(old_offer, 0, "offered")
	forged_old_offer["records"][1]["intake_id"] = 1
	forged_old_offer["records"][1]["customer_id"] = "customer-battery-2"
	forged_old_offer["records"][1]["handoff_state"] = "in_repair"
	forged_old_offer["selected_order_id"] = "battery-2"
	forged_old_offer["incoming_order_id"] = "battery-1"
	check(not Q.validate_snapshot(forged_old_offer).is_empty(), "Single unresolved offer must be the latest allocated ID")

func _test_capacity_and_fifo_reservations() -> void:
	var three_current: Dictionary = _capacity_fixture(3)
	check(Q.validate_snapshot(three_current).is_empty(), "Three active repairs including unpaid issue and prior accepted history are valid")
	var four_current: Dictionary = _capacity_fixture(4)
	check(not Q.validate_snapshot(four_current).is_empty(), "Four current nonterminal accepted repairs exceed final capacity")
	var one_stock: Dictionary = _active_fixture(2, 1)
	check(one_stock["reservations"] == [{"order_id":"battery-1", "item":D.BATTERY_ID, "quantity":1}], "Only oldest accepted job reserves the one battery")
	var reverse_records: Array = [one_stock["records"][1], one_stock["records"][0]]
	check(Q.expected_reservations(reverse_records, one_stock["inventory"]) == one_stock["reservations"], "Reservation helper sorts eligible jobs by immutable intake ID")
	var selected_later: Dictionary = one_stock.duplicate(true)
	selected_later["selected_order_id"] = "battery-2"
	check(Q.validate_snapshot(selected_later).is_empty() and selected_later["reservations"] == one_stock["reservations"], "Selecting a later unreserved job does not steal FIFO reservation")
	var installed_oldest: Dictionary = one_stock.duplicate(true)
	var install_job: Dictionary = _issue_repair("battery-1")
	installed_oldest["records"][0] = _wrapper(install_job, 1, "ready_for_pickup")
	installed_oldest["ledger"] = [one_stock["ledger"][0].duplicate(true), {"kind":"consume", "item":D.BATTERY_ID, "amount":0, "balance":148500, "order_id":"battery-1"}]
	installed_oldest["cash"] = 148500
	installed_oldest["inventory"][D.BATTERY_ID] = 0
	installed_oldest["records"][1]["intake_id"] = 2
	installed_oldest["records"][1]["customer_id"] = "customer-battery-2"
	installed_oldest["selected_order_id"] = "battery-1"
	installed_oldest["next_order_id"] = 3
	installed_oldest["next_intake_id"] = 3
	installed_oldest["reservations"] = Q.expected_reservations(installed_oldest["records"], installed_oldest["inventory"])
	check(Q.validate_snapshot(installed_oldest).is_empty(), "Installed issue job is not eligible for another reservation")

func _test_out_of_order_ledger() -> void:
	var d: D = D.new()
	var placed: Dictionary = d.place_supply_order("queue_out_of_order", 3)
	check(placed["ok"], "Three-pack out-of-order ledger fixture order succeeds")
	d.advance_delivery(30000)
	d.apply_parcel_action(placed["supply_id"], "tear_tape", {"part":"TapeSeal"})
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":part})
	d.apply_parcel_action(placed["supply_id"], "inspect_receipt", {"part":"Receipt"})
	for index in range(3):
		d.apply_parcel_action(placed["supply_id"], "store_pack", {"part":"BatteryPack", "target":"stock", "family":D.FAMILY_ID, "index":index})
	_complete_order(d, "First FIFO phone")
	d.make_offer("Second FIFO phone")
	d.accept_offer()
	_complete_order_current(d)
	var v3: Dictionary = d.snapshot()
	check(D.validate_snapshot(v3).is_empty(), "Equivalent serial v3 completion remains valid")
	var v4: Dictionary = Q.migrate_v3_to_v4(v3)
	check(not v4.is_empty(), "Two paid accepted records migrate for replay test")
	if v4.is_empty():
		return
	var original_entries: Array = v4["ledger"].duplicate(true)
	var prefix: Array = []
	for index in range(4): prefix.append(original_entries[index].duplicate(true))
	var by_kind_id: Dictionary = {}
	for entry in original_entries:
		if entry["kind"] in ["consume", "revenue"]:
			by_kind_id["%s:%s" % [entry["kind"], entry["order_id"]]] = entry.duplicate(true)
	var reordered: Array = prefix
	reordered.append(by_kind_id["consume:battery-2"])
	reordered.append(by_kind_id["revenue:battery-2"])
	reordered.append(by_kind_id["consume:battery-1"])
	reordered.append(by_kind_id["revenue:battery-1"])
	v4["ledger"] = reordered
	_rebalance(v4)
	check(Q.validate_snapshot(v4).is_empty(), "V4 allows job 2 consume and revenue before job 1 with every stock/cash prefix valid")
	var v3_reordered: Dictionary = v3.duplicate(true)
	v3_reordered["ledger"] = reordered.duplicate(true)
	_rebalance(v3_reordered)
	check(not D.validate_snapshot(v3_reordered).is_empty(), "Frozen v3 still rejects equivalent out-of-order completion")
	check(v4["records"][0]["repair"]["paid"] and v4["records"][1]["repair"]["paid"], "Out-of-order replay preserves paid equivalence for both jobs")

func _test_ledger_rejections_and_stock_capacity() -> void:
	var d: D = D.new()
	var placed: Dictionary = d.place_supply_order("queue_ledger_bad", 3)
	d.advance_delivery(30000)
	d.apply_parcel_action(placed["supply_id"], "tear_tape", {"part":"TapeSeal"})
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		d.apply_parcel_action(placed["supply_id"], "open_flap", {"part":part})
	d.apply_parcel_action(placed["supply_id"], "inspect_receipt", {"part":"Receipt"})
	for index in range(3):
		d.apply_parcel_action(placed["supply_id"], "store_pack", {"part":"BatteryPack", "target":"stock", "family":D.FAMILY_ID, "index":index})
	_complete_order(d, "Ledger test one")
	d.make_offer("Ledger test two")
	d.accept_offer()
	_complete_order_current(d)
	var base: Dictionary = Q.migrate_v3_to_v4(d.snapshot())
	check(not base.is_empty() and Q.validate_snapshot(base).is_empty(), "Ledger corruption fixture is valid before mutation")
	if base.is_empty():
		return
	var bad: Dictionary = base.duplicate(true)
	bad["ledger"].remove_at(0)
	check(not Q.validate_snapshot(bad).is_empty(), "Replay requires cost for every supply record")
	bad = base.duplicate(true)
	bad["ledger"].append(bad["ledger"][1].duplicate(true))
	bad["inventory"][D.BATTERY_ID] += 1
	check(not Q.validate_snapshot(bad).is_empty(), "Replay rejects duplicate pack receipt")
	bad = base.duplicate(true)
	bad["ledger"][0]["balance"] += 1
	check(not Q.validate_snapshot(bad).is_empty(), "Replay verifies each intermediate cash balance")
	bad = base.duplicate(true)
	var consume: Dictionary = {}
	for entry in bad["ledger"]:
		if entry["kind"] == "consume":
			consume = entry.duplicate(true)
			break
	bad["ledger"].append(consume)
	bad["inventory"][D.BATTERY_ID] -= 1
	_rebalance(bad)
	check(not Q.validate_snapshot(bad).is_empty(), "Replay rejects duplicate consume")
	bad = base.duplicate(true)
	var revenue: Dictionary = {}
	for entry in bad["ledger"]:
		if entry["kind"] == "revenue":
			revenue = entry.duplicate(true)
			break
	bad["ledger"].append(revenue)
	_rebalance(bad)
	check(not Q.validate_snapshot(bad).is_empty(), "Replay rejects duplicate revenue")
	bad = base.duplicate(true)
	bad["records"][0]["repair"]["battery_installed"] = false
	check(not Q.validate_snapshot(bad).is_empty(), "Installed flag must match exactly-once consumption")
	bad = base.duplicate(true)
	bad["records"][0]["repair"]["paid"] = false
	check(not Q.validate_snapshot(bad).is_empty(), "Paid flag must match exactly-once revenue")
	var no_stock_domain: D = D.new()
	var single_pack: Dictionary = no_stock_domain.place_supply_order("queue_stock_prefix", 1)
	_complete_parcel(no_stock_domain, single_pack["supply_id"], 1)
	var no_stock: Dictionary = Q.migrate_v3_to_v4(no_stock_domain.snapshot())
	var issue_one: Dictionary = _issue_repair("battery-1")
	var issue_two: Dictionary = _issue_repair("battery-2")
	no_stock["records"] = [_wrapper(issue_one, 1, "ready_for_pickup"), _wrapper(issue_two, 2, "ready_for_pickup")]
	no_stock["next_order_id"] = 3
	no_stock["next_intake_id"] = 3
	no_stock["selected_order_id"] = "battery-1"
	no_stock["ledger"].append({"kind":"consume", "item":D.BATTERY_ID, "amount":0, "balance":148500, "order_id":"battery-1"})
	no_stock["ledger"].append({"kind":"consume", "item":D.BATTERY_ID, "amount":0, "balance":148500, "order_id":"battery-2"})
	no_stock["inventory"][D.BATTERY_ID] = 0
	no_stock["reservations"] = []
	check(not Q.validate_snapshot(no_stock).is_empty(), "Replay rejects a stock-prefix underflow across distinct installed jobs")

	var full_stock_domain: D = D.new()
	var quantities: Array[int] = [3, 3, 3, 3, 3, 3, 2]
	for index in range(quantities.size()):
		var order: Dictionary = full_stock_domain.place_supply_order("cap_%d" % index, quantities[index])
		if not order["ok"]:
			check(false, "Capacity fixture purchase %d succeeds" % index)
			return
		_complete_parcel(full_stock_domain, order["supply_id"], quantities[index])
	check(full_stock_domain.inventory[D.BATTERY_ID] == 20 and D.validate_snapshot(full_stock_domain.snapshot()).is_empty(), "Twenty-pack ledger prefix fixture is valid v3")
	var full_v4: Dictionary = Q.migrate_v3_to_v4(full_stock_domain.snapshot())
	check(not full_v4.is_empty() and Q.validate_snapshot(full_v4).is_empty(), "Full stock migrates without exceeding capacity")
	if full_v4.is_empty():
		return
	var overflowing: Dictionary = full_v4.duplicate(true)
	overflowing["supplies"].append({
		"id":"supply-8", "request_id":"cap_overflow", "supplier":I.SUPPLIER_ID, "item":D.BATTERY_ID,
		"quantity":1, "unit_cost":1500, "total_cost":1500, "remaining_ms":30000,
		"phase":"in_transit", "flaps_opened":0, "stored_mask":0
	})
	overflowing["next_supply_id"] = 9
	overflowing["ledger"].append({"kind":"supply_cost", "item":D.BATTERY_ID, "amount":-1500, "balance":full_v4["cash"] - 1500, "order_id":"", "supply_id":"supply-8", "quantity":1})
	overflowing["cash"] -= 1500
	check(not Q.validate_snapshot(overflowing).is_empty(), "Replay rejects an over-capacity stock/outstanding-pack prefix")

func _test_future_and_legacy_readers() -> void:
	var v4: Dictionary = _active_fixture(1, 0)
	check(D.validate_v2_snapshot(v4) == "unsupported_version", "Frozen v2 reader refuses the v4 version")
	check(D.validate_snapshot(v4) == "unsupported_version", "Frozen v3 runtime reader refuses the v4 version")
	check(Q.migrate_v3_to_v4({"version":5}).is_empty(), "Migration refuses future version before shape checks")
	check(Q.migrate_v3_to_v4({"version":4}).is_empty(), "Migration accepts only a validated v3 source")

func _check_migration(label: String, v3: Dictionary) -> Dictionary:
	check(D.validate_snapshot(v3).is_empty(), "Legacy fixture is v3-valid: " + label)
	var source_before: Dictionary = v3.duplicate(true)
	var migrated: Dictionary = Q.migrate_v3_to_v4(v3)
	check(not migrated.is_empty(), "Valid v3 fixture migrates: " + label)
	check(v3 == source_before, "Migration leaves the source unchanged: " + label)
	if not migrated.is_empty():
		check(Q.validate_snapshot(migrated).is_empty(), "Migrated fixture validates: " + label)
	return migrated

func _active_fixture(count: int, stock: int) -> Dictionary:
	var empty_domain: D = D.new()
	var snapshot: Dictionary = Q.migrate_v3_to_v4(empty_domain.snapshot())
	var template: Dictionary = _diagnose_repair("battery-1")
	var records: Array[Dictionary] = []
	for index in range(count):
		var repair: Dictionary = template.duplicate(true)
		repair["id"] = "battery-%d" % (index + 1)
		repair["customer"] = "Active %d" % (index + 1)
		records.append(_wrapper(repair, index + 1, "in_repair"))
	snapshot["records"] = records
	snapshot["next_order_id"] = count + 1
	snapshot["next_intake_id"] = count + 1
	snapshot["selected_order_id"] = "battery-1" if count > 0 else ""
	if stock > 0:
		snapshot["cash"] = 150000 - stock * I.BATTERY_COST
		snapshot["inventory"][D.BATTERY_ID] = stock
		var ledger: Array[Dictionary] = []
		for index in range(stock):
			ledger.append({"kind":"cost", "item":D.BATTERY_ID, "amount":-I.BATTERY_COST, "balance":150000 - I.BATTERY_COST * (index + 1), "order_id":""})
		snapshot["ledger"] = ledger
	snapshot["reservations"] = Q.expected_reservations(records, snapshot["inventory"])
	return snapshot

func _capacity_fixture(active_count: int) -> Dictionary:
	var completed: D = D.new()
	_complete_order(completed, "Historical paid")
	var issue: D = D.new()
	_open_until_install(issue)
	issue.apply_action("install_battery", _battery())
	issue.apply_action("connect_flex", _flex("connector"))
	for index in range(8): issue.apply_action("tighten_screw", _screw(index, "phone"))
	issue.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	issue.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	var v4: Dictionary = Q.migrate_v3_to_v4(D.new().snapshot())
	var records: Array[Dictionary] = []
	var paid_repair: Dictionary = completed.order.duplicate(true)
	records.append(_wrapper(paid_repair, 1, "picked_up"))
	var issue_repair: Dictionary = issue.order.duplicate(true)
	issue_repair["id"] = "battery-2"
	issue_repair["customer"] = "Unpaid issue"
	records.append(_wrapper(issue_repair, 2, "ready_for_pickup"))
	var template: Dictionary = _diagnose_repair("battery-3")
	for intake in range(3, active_count + 2):
		var repair: Dictionary = template.duplicate(true)
		repair["id"] = "battery-%d" % intake
		repair["customer"] = "Active %d" % intake
		records.append(_wrapper(repair, intake, "in_repair"))
	var entries: Array[Dictionary] = []
	for entry in completed.ledger: entries.append(entry.duplicate(true))
	for entry in issue.ledger:
		var copied: Dictionary = entry.duplicate(true)
		if copied.get("kind") == "consume": copied["order_id"] = "battery-2"
		entries.append(copied)
	v4["records"] = records
	v4["next_order_id"] = records.size() + 1
	v4["next_intake_id"] = records.size() + 1
	v4["selected_order_id"] = "battery-2"
	v4["ledger"] = entries
	v4["inventory"][D.BATTERY_ID] = 0
	_rebalance(v4)
	v4["reservations"] = Q.expected_reservations(records, v4["inventory"])
	return v4

func _diagnose_repair(order_id: String) -> Dictionary:
	var d: D = D.new()
	d.make_offer("Template customer")
	d.accept_offer()
	var repair: Dictionary = d.order.duplicate(true)
	repair["id"] = order_id
	return repair

func _offered_repair(order_id: String) -> Dictionary:
	var repair: Dictionary = _diagnose_repair(order_id)
	repair["phase"] = "offered"
	return repair

func _issue_repair(order_id: String) -> Dictionary:
	var d: D = D.new()
	_open_until_install(d)
	d.apply_action("install_battery", _battery())
	d.apply_action("connect_flex", _flex("connector"))
	for index in range(8): d.apply_action("tighten_screw", _screw(index, "phone"))
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	var repair: Dictionary = d.order.duplicate(true)
	repair["id"] = order_id
	return repair

func _wrapper(repair: Dictionary, intake_id: int, state: String) -> Dictionary:
	return {"repair":repair.duplicate(true), "intake_id":intake_id, "customer_id":"customer-%s" % repair.get("id", ""), "handoff_state":state}

func _complete_order(d: D, customer: String) -> void:
	d.make_offer(customer)
	d.accept_offer()
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	if d.inventory[D.BATTERY_ID] < 1:
		d.buy_battery()
	d.apply_action("install_battery", _battery())
	d.apply_action("connect_flex", _flex("connector"))
	for index in range(8): d.apply_action("tighten_screw", _screw(index, "phone"))
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	d.apply_action("issue")

func _complete_order_current(d: D) -> void:
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	if d.inventory[D.BATTERY_ID] < 1:
		d.buy_battery()
	d.apply_action("install_battery", _battery())
	d.apply_action("connect_flex", _flex("connector"))
	for index in range(8): d.apply_action("tighten_screw", _screw(index, "phone"))
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	d.apply_action("issue")

func _open_until_install(d: D) -> void:
	d.make_offer("Work")
	d.accept_offer()
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	d.buy_battery()

func _complete_parcel(d: D, supply_id: String, quantity: int) -> void:
	d.advance_delivery(30000)
	d.apply_parcel_action(supply_id, "tear_tape", {"part":"TapeSeal"})
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		d.apply_parcel_action(supply_id, "open_flap", {"part":part})
	d.apply_parcel_action(supply_id, "inspect_receipt", {"part":"Receipt"})
	for index in range(quantity):
		d.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":D.FAMILY_ID, "index":index})

func _rebalance(snapshot: Dictionary) -> void:
	var balance: int = 150000
	for entry in snapshot["ledger"]:
		balance += int(entry["amount"])
		entry["balance"] = balance
	snapshot["cash"] = balance

func _screw(index: int, target: String) -> Dictionary:
	return {"tool":"ph000", "index":index, "rotation":TAU, "target":target}

func _flex(target: String) -> Dictionary:
	return {"tool":"spudger", "part":"flex_cable", "target":target}

func _battery() -> Dictionary:
	return {"tool":"tweezers", "part":"replacement_battery", "family":D.FAMILY_ID, "target":"phone"}
