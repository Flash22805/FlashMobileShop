extends SceneTree

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL QUEUE RUNTIME: ", label)

func accept_new_order(domain: QueueRuntime, customer: String) -> String:
	var accepted: bool = domain.make_offer(customer) and domain.accept_offer()
	check(accepted, "offer and accept " + customer)
	return "battery-%d" % (domain.next_order_id - 1)

func apply(domain: RepairDomain, action: String, payload: Dictionary = {}) -> bool:
	var ok: bool = domain.apply_action(action, payload)
	check(ok, "apply " + action + " to " + str(domain.order.get("id", "")))
	return ok

func snapshot_valid(domain: QueueRuntime, label: String) -> void:
	check(QueueSnapshot.validate_snapshot(domain.snapshot()).is_empty(), label)

func prepare_install(domain: QueueRuntime, order_id: String) -> void:
	check(domain.select_order(order_id), "select for install " + order_id)
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})

func finish_install(domain: QueueRuntime, order_id: String) -> void:
	check(domain.select_order(order_id), "select for replacement install " + order_id)
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})

func complete_legacy_repair() -> RepairDomain:
	var legacy := RepairDomain.new()
	check(legacy.make_offer("Исторический клиент") and legacy.accept_offer(), "legacy accepted fixture starts")
	check(legacy.buy_battery().is_empty(), "legacy battery purchase recorded")
	apply(legacy, "diagnose", {"tool":"meter", "target":"phone"})
	apply(legacy, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(legacy, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(legacy, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(legacy, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	apply(legacy, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply(legacy, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(legacy, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(legacy, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	apply(legacy, "quality_test", {"tool":"meter", "target":"phone"})
	apply(legacy, "issue")
	legacy.order["legacy_receipt_note"] = {"source":"v3", "sequence":7}
	return legacy

func test_alias_and_offer() -> void:
	var domain := QueueRuntime.new()
	var first_id: String = accept_new_order(domain, "Первый")
	domain.order["mistakes"] = 4
	check(int(domain.records[0]["repair"]["mistakes"]) == 4, "selected order is the canonical wrapper repair dictionary")
	check(domain.make_offer("Входящий"), "incoming offer is created beside selected repair")
	var selected_before: Dictionary = domain.order.duplicate(true)
	check(str(domain.incoming_order_id) == "battery-2" and str(domain.order.get("id", "")) == first_id and domain.order == selected_before, "incoming offer never replaces selected repair")
	snapshot_valid(domain, "selected repair plus incoming offer validates")
	var pending_before: Dictionary = domain.snapshot()
	check(not domain.accept_offer_for("") and domain.snapshot() == pending_before, "empty exact acceptance ID is rejected without mutation")
	check(not domain.accept_offer_for("battery-999") and domain.snapshot() == pending_before, "stale exact acceptance ID is rejected without mutation")
	check(domain.accept_offer(), "separate incoming offer accepts")
	check(domain.selected_order_id == first_id and str(domain.order.get("id", "")) == first_id, "accepting later phone preserves selected repair")
	check(int(domain.records[1]["intake_id"]) == 2, "accepted intake ID allocates once")
	snapshot_valid(domain, "accepted queue snapshot validates")

func test_capacity_and_fifo() -> void:
	var domain := QueueRuntime.new()
	for index in range(3):
		accept_new_order(domain, "Клиент %d" % index)
	check(domain.make_offer("Четвёртый"), "offer remains separate at accepted capacity")
	var before: Dictionary = domain.snapshot()
	check(domain.can_accept_offer() == "queue_full", "fourth current accepted order is refused")
	check(not domain.accept_offer() and domain.snapshot() == before, "full-shop rejection leaves offer and accounting unchanged")
	check(domain.incoming_order_id == "battery-4" and str(domain.record_for("battery-4")["repair"]["phase"]) == "offered", "full-shop offer remains pending")
	var fifo: Array = domain.presentation_snapshot()["active_orders"]
	check(fifo.size() == 3 and str(fifo[0]["id"]) == "battery-1" and str(fifo[2]["id"]) == "battery-3", "active jobs project in intake FIFO order")
	snapshot_valid(domain, "three accepted jobs and a pending offer validate")

func test_reservation_switching_and_unpaid_issue() -> void:
	var domain := QueueRuntime.new()
	var first_id: String = accept_new_order(domain, "Один")
	var second_id: String = accept_new_order(domain, "Два")
	check(domain.select_order(first_id), "first phone selected for partial removal")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	apply(domain, "remove_screw", {"tool":"ph000", "index":0, "rotation":TAU, "target":"tray"})
	apply(domain, "remove_screw", {"tool":"ph000", "index":2, "rotation":TAU, "target":"tray"})
	var partial_remove: int = int(domain.order["removed_screws"])
	prepare_install(domain, second_id)
	check(domain.buy_battery().is_empty(), "one battery purchased under single-item policy")
	check(domain.reserved_for(first_id) and not domain.reserved_for(second_id), "oldest eligible repair owns the scarce part reservation")
	check(domain.available_stock() == 0, "reserved stock is not shown as available")
	var blocked_install: Dictionary = domain.snapshot()
	check(domain.can_apply("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"}) == "no_spare", "later phone cannot take the first reservation")
	check(not domain.apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"}) and domain.snapshot() == blocked_install, "failed reserved install changes no state")
	check(domain.select_order(first_id), "return to oldest partial repair")
	check(domain.make_offer("Третий") and domain.accept_offer(), "third accepted phone coexists with two in-progress repairs")
	check(domain.presentation_snapshot()["active_orders"].size() == 3, "three accepted jobs genuinely occupy capacity before the fourth offer")
	var third_id: String = "battery-3"
	check(domain.select_order(third_id), "switch to third phone")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	apply(domain, "remove_screw", {"tool":"ph000", "index":0, "rotation":TAU, "target":"tray"})
	apply(domain, "remove_screw", {"tool":"ph000", "index":2, "rotation":TAU, "target":"tray"})
	var third_partial: int = int(domain.order["removed_screws"])
	check(domain.make_offer("Չորրորդ"), "fourth offer can wait while three repairs are active")
	var full_before: Dictionary = domain.snapshot()
	check(domain.can_accept_offer() == "queue_full" and not domain.accept_offer() and domain.snapshot() == full_before, "fourth acceptance fails without changing selected repair or queue")
	check(domain.select_order(first_id), "return to oldest partial repair for cancellation")
	check(domain.cancel_order_for(first_id), "cancel selected oldest repair")
	check(domain.selected_order_id == second_id and domain.reserved_for(second_id), "cancellation releases reservation to next FIFO repair")
	check(not domain.can_select_order(first_id) and not domain.select_order(first_id), "cancelled history cannot be selected")
	check(int(domain.record_for(first_id)["repair"]["removed_screws"]) == partial_remove, "cancelled partial mask remains in history")
	finish_install(domain, second_id)
	for index in [0, 3]:
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	var partial_tighten: int = int(domain.order["tightened_screws"])
	check(domain.select_order(third_id) and int(domain.order["removed_screws"]) == third_partial, "third phone keeps its removal mask after reservation release")
	check(domain.select_order(second_id), "switch back to partially tightened phone")
	check(int(domain.order["tightened_screws"]) == partial_tighten, "tightening mask survives both-direction selection")
	check(domain.select_order(third_id) and int(domain.order["removed_screws"]) == third_partial, "removal mask survives switch back")
	check(domain.select_order(second_id), "select repair for final QC")
	for index in range(8):
		if (partial_tighten & (1 << index)) == 0:
			apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})
	check(domain.order.get("phase") == "issue" and not bool(domain.order.get("paid", false)), "successful QC remains unpaid and ready for exact-owner pickup")
	var issue_before: Dictionary = domain.snapshot()
	check(domain.can_apply("issue") == "queue_pickup_pending" and not domain.apply_action("issue"), "ownerless payment is rejected")
	check(domain.snapshot() == issue_before and not bool(domain.order.get("paid", true)), "ownerless payment does not change phase, ledger, or cash")
	check(not domain.cancel_order_for(second_id + "-wrong") and domain.snapshot() == issue_before, "unknown exact cancellation ID is a no-op")
	snapshot_valid(domain, "partial masks, one consume, ready-for-pickup and spare offer validate")
	var view: Dictionary = domain.presentation_snapshot()
	check(view["selected_order_id"] == second_id and view["incoming_order_id"] == "battery-4", "presentation keeps selected phone and incoming offer separate")
	check(view["history"].size() == 1 and view["history"][0]["phase"] == "cancelled", "cancelled accepted repair remains read-only history")
	check(view["waiting_for_parts"] == [third_id], "waiting status follows reservation rather than selected phone")

func test_legacy_paid_history() -> void:
	var legacy: RepairDomain = complete_legacy_repair()
	check(RepairDomain.validate_snapshot(legacy.snapshot()).is_empty(), "paid legacy fixture passes frozen v3 validator")
	var before: Dictionary = legacy.snapshot()
	var queue := QueueRuntime.new()
	check(queue.restore(before), "validated v3 profile migrates through queue runtime")
	check(legacy.snapshot() == before, "runtime migration leaves v3 source untouched")
	var view: Dictionary = queue.presentation_snapshot()
	check(view["history"].size() == 1 and bool(view["history"][0]["paid"]), "paid historical phone is projected read-only")
	check(view["history"][0].get("legacy_receipt_note") == {"source":"v3", "sequence":7}, "migration preserves legacy repair metadata")
	var migrated_before: Dictionary = queue.snapshot()
	check(not queue.can_select_order("battery-1") and not queue.select_order("battery-1"), "paid history cannot be selected")
	check(not queue.cancel_order_for("battery-1") and queue.snapshot() == migrated_before, "paid history cancellation attempt is a no-op")
	snapshot_valid(queue, "migrated paid history remains canonical v4")

func _fixture_writer(path: String) -> Callable:
	return func(snapshot: Dictionary) -> Dictionary:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return {"ok": false, "error": "open_failed"}
		file.store_string(JSON.stringify(snapshot))
		file.flush()
		var write_error: Error = file.get_error()
		file.close()
		if write_error != OK:
			return {"ok": false, "error": "write_failed"}
		return {"ok": true}

func _fixture_reader(path: String) -> Callable:
	return func() -> Dictionary:
		if not FileAccess.file_exists(path):
			return {"ok": false, "not_found": true}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			return {"ok": false, "error": "invalid_json"}
		return {"ok": true, "data": parsed}

func test_controller_fixture_and_binding() -> void:
	var fixture := QueueRuntime.new()
	accept_new_order(fixture, "Контроллер один")
	accept_new_order(fixture, "Контроллер два")
	var slot: String = "user://queue-runtime-fixtures/" + str(Time.get_ticks_usec()) + ".json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(slot.get_base_dir()))
	var controller := RepairController.new()
	root.add_child(controller)
	controller.start("queue_runtime_fixture_" + str(Time.get_ticks_usec()), true)
	var write_failure: Dictionary = {"enabled": false}
	var file_writer: Callable = _fixture_writer(slot)
	var writer: Callable = func(snapshot: Dictionary) -> Dictionary:
		if bool(write_failure["enabled"]):
			return {"ok": false, "error": "fixture_write_failed"}
		return file_writer.call(snapshot)
	var reader: Callable = _fixture_reader(slot)
	check(controller.enable_queue_fixture(fixture.snapshot(), writer, reader), "explicit isolated fixture enables queue runtime with real JSON writer")
	check(controller.is_queue_adapter() and FileAccess.file_exists(slot), "queue fixture is stored as an isolated JSON file")
	var serialized: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot))
	check(typeof(serialized) == TYPE_DICTIONARY and QueueSnapshot.validate_snapshot(serialized).is_empty(), "fixture writer stores a valid canonical snapshot")
	var observed_selection: Dictionary = {"from": ""}
	controller.order_selection_will_change.connect(func(): observed_selection["from"] = (controller.domain as QueueRuntime).selected_order_id)
	var action_payload: Dictionary = {"tool":"meter", "target":"phone"}
	check(controller.prepare_action("diagnose", action_payload), "controller prepares action for selected ID")
	var pending_before: Dictionary = controller.pending_action.duplicate(true)
	var domain_before: Dictionary = controller.domain.snapshot()
	check(not controller.select_order("battery-999"), "controller rejects unknown selection")
	check(controller.pending_action == pending_before and controller.domain.snapshot() == domain_before, "invalid selection leaves valid pending action and queue untouched")
	check(controller.select_order("battery-2"), "controller selects a valid different phone")
	check(observed_selection["from"] == "battery-1", "workspace abort signal fires before selected record changes")
	check(controller.pending_action.is_empty() and not controller.commit_pending(), "selection cancels gesture prepared for previous order")
	check((controller.domain as QueueRuntime).selected_order_id == "battery-2" and controller.domain.order.get("phase") == "diagnose", "selection does not commit stale repair action")
	var persisted: Dictionary = controller.domain.snapshot()
	check(controller.save_manual(), "queue manual checkpoint uses injected isolated JSON writer")
	check(QueueSnapshot.validate_snapshot(persisted).is_empty(), "saved fixture remains strict canonical v4")
	(controller.domain as QueueRuntime).make_offer("Кандидат на восстановление")
	check(controller.load_manual(), "queue manual load uses injected isolated JSON reader")
	check(controller.domain.snapshot() == persisted, "canonical JSON reload restores selected ID and records")
	var preserved: Dictionary = controller.domain.snapshot()
	var corrupt_file := FileAccess.open(slot, FileAccess.WRITE)
	corrupt_file.store_string("{\"version\":5}")
	corrupt_file.close()
	check(not controller.load_manual() and controller.domain.snapshot() == preserved, "invalid fixture load preserves live queue state")
	write_failure["enabled"] = true
	check(controller.select_order("battery-1"), "valid selection commits in memory when the checkpoint writer fails")
	check((controller.domain as QueueRuntime).selected_order_id == "battery-1" and not controller.last_save_ok, "failed checkpoint reports save error without reverting valid selection")
	write_failure["enabled"] = false
	check(controller.save_manual() and controller.domain.snapshot()["selected_order_id"] == "battery-1", "later successful checkpoint persists the in-memory selection")
	controller.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))

func test_unconfigured_storage_refusal() -> void:
	var controller := RepairController.new()
	var before: Dictionary = controller.domain.snapshot()
	var called: Dictionary = {"value": false}
	var writer: Callable = func(_snapshot: Dictionary) -> Dictionary:
		called["value"] = true
		return {"ok": true}
	check(not controller.enable_queue_fixture(QueueRuntime.new().snapshot(), writer), "queue fixture refuses default non-isolated profile slot")
	check(not controller.is_queue_adapter() and controller.domain.snapshot() == before and not bool(called["value"]), "unsafe queue setup preserves default v3 profile")
	controller.free()
	var failed_controller := RepairController.new()
	failed_controller.start("queue_fixture_failed_writer", true)
	var v3_before: Dictionary = failed_controller.domain.snapshot()
	var failing_writer: Callable = func(_snapshot: Dictionary) -> Dictionary:
		return {"ok": false, "error": "fixture_write_failed"}
	check(not failed_controller.enable_queue_fixture(QueueRuntime.new().snapshot(), failing_writer), "failed fixture checkpoint refuses queue activation")
	check(not failed_controller.is_queue_adapter() and failed_controller.domain.snapshot() == v3_before, "failed fixture write preserves the existing v3 runtime")
	failed_controller.free()

func run() -> void:
	test_alias_and_offer()
	test_capacity_and_fifo()
	test_reservation_switching_and_unpaid_issue()
	test_legacy_paid_history()
	await test_controller_fixture_and_binding()
	test_unconfigured_storage_refusal()
	print("QUEUE RUNTIME CHECKS: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)
