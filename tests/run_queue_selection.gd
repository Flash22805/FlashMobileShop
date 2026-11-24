extends SceneTree

const Q = preload("res://scripts/queue_snapshot.gd")

var game: Node
var checks: int = 0
var failures: int = 0
var capture_mode: bool = false
var queue_file_path: String = ""
var queue_slot: String = ""
var fixture_io_probe: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL QUEUE SELECTION: ", label)

func frames(count: int = 4) -> void:
	for index in range(count):
		await process_frame

func touch(position: Vector2, pressed: bool, index: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = root.get_screen_transform() * position
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame

func drag(position: Vector2, index: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = root.get_screen_transform() * position
	Input.parse_input_event(event)
	await process_frame

func tap_control(control: Control, label: String, wait_after: bool = true) -> void:
	check(control != null and control.is_visible_in_tree() and not (control is Button and control.disabled), label + " is touchable")
	if control == null or not control.is_visible_in_tree() or (control is Button and control.disabled):
		return
	var center: Vector2 = control.get_global_rect().get_center()
	await touch(center, true)
	await touch(center, false)
	if wait_after:
		await frames()

func tap_journal_row(order_id: String, label: String, wait_after: bool = true) -> void:
	var journal: OrderJournal = game.hud.order_journal
	if not journal.visible:
		await tap_control(game.hud.journal_button, "open journal for " + label)
		await frames(2)
	var button: Button = selection_button(order_id)
	if button != null:
		journal.active_scroll.ensure_control_visible(button)
		await frames(2)
	await tap_control(button, label, wait_after)

func tap_3d_node(node: Node3D, label: String) -> void:
	check(node != null and node.is_visible_in_tree(), label + " is visible in the 3D workspace")
	if node == null or not node.is_visible_in_tree():
		return
	var screen_position: Vector2 = game.camera.unproject_position(node.global_position)
	await touch(screen_position, true)
	await touch(screen_position, false)
	await frames()

func check_grounded_screw(node: Node3D, index: int, label: String) -> void:
	var tray_point: Vector3 = game.workspace._screw_tray_point(index)
	var bounds: AABB = game.workspace._world_bounds(node)
	check(Vector2(node.global_position.x, node.global_position.z).distance_to(Vector2(tray_point.x, tray_point.z)) < 0.001, label + " keeps its authored tray X/Z")
	check(absf(bounds.position.y - (game.workspace._mat_surface() + 0.001)) < 0.001, label + " rests on the mat surface")

func accept_order(domain: QueueRuntime, customer: String) -> String:
	check(domain.make_offer(customer), "offer created for " + customer)
	check(domain.accept_offer(), "offer accepted for " + customer)
	return "battery-%d" % (domain.next_order_id - 1)

func apply(domain: QueueRuntime, action: String, payload: Dictionary = {}) -> void:
	check(domain.apply_action(action, payload), "valid fixture action " + action + " for " + str(domain.order.get("id", "")))

func progress_to_partial_removal(domain: QueueRuntime, order_id: String, screw_indices: Array[int]) -> void:
	check(domain.select_order(order_id), "select partial-removal fixture " + order_id)
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in screw_indices:
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})

func progress_to_install(domain: QueueRuntime, order_id: String) -> void:
	check(domain.select_order(order_id), "select install fixture " + order_id)
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})

func progress_to_issue(domain: QueueRuntime, order_id: String) -> void:
	progress_to_install(domain, order_id)
	check(domain.buy_battery().is_empty(), "one battery is purchased for the older phone")
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})
	check(domain.order.get("phase", "") == "issue" and not bool(domain.order.get("paid", false)), "QC-ready phone remains unpaid and active")

func progress_to_partial_tightening(domain: QueueRuntime, order_id: String, tightened_indices: Array[int]) -> void:
	progress_to_install(domain, order_id)
	if not domain.reserved_for(order_id) and domain.available_stock() == 0:
		check(domain.buy_battery().is_empty(), "one battery is purchased when the repair has no reservation")
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in tightened_indices:
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})

func complete_bulk_supply(domain: QueueRuntime, quantity: int) -> void:
	var placed: Dictionary = domain.place_supply_order("queue_selection_bulk_%d" % quantity, quantity)
	check(bool(placed.get("ok", false)), "real bulk supply order is charged through the supplier domain")
	if not bool(placed.get("ok", false)):
		return
	var supply_id: String = str(placed.get("supply_id", ""))
	check(domain.advance_delivery(30000).is_empty(), "bulk supplier delivery reaches the shop")
	check(domain.apply_parcel_action(supply_id, "tear_tape", {"part":"TapeSeal"}).is_empty(), "bulk parcel seal is opened through its real state")
	for part in ["FlapFront", "FlapBack", "FlapLeft", "FlapRight"]:
		check(domain.apply_parcel_action(supply_id, "open_flap", {"part":part}).is_empty(), "bulk parcel flap opens: " + part)
	check(domain.apply_parcel_action(supply_id, "inspect_receipt", {"part":"Receipt"}).is_empty(), "bulk parcel receipt is inspected")
	for index in range(quantity):
		check(domain.apply_parcel_action(supply_id, "store_pack", {"part":"BatteryPack", "target":"stock", "family":"astra_one", "index":index}).is_empty(), "bulk battery is credited exactly once: %d" % index)
	check(Q.validate_snapshot(domain.snapshot()).is_empty(), "fully received bulk supply passes canonical queue replay")

func queue_fixture() -> QueueRuntime:
	var domain := QueueRuntime.new()
	var archived_id: String = accept_order(domain, "Архив · Олег")
	progress_to_partial_removal(domain, archived_id, [0, 2])
	check(domain.cancel_order_for(archived_id), "accepted partial phone moves to read-only history")
	var ready_id: String = accept_order(domain, "Клиент без выдачи")
	progress_to_issue(domain, ready_id)
	var removing_id: String = accept_order(domain, "Мария · снятие")
	progress_to_partial_removal(domain, removing_id, [0, 2])
	var tightening_id: String = accept_order(domain, "Илья · винты")
	complete_bulk_supply(domain, 2)
	check(domain.reserved_for(removing_id) and domain.reserved_for(tightening_id), "bulk receipt reserves one FIFO battery to each unfinished phone")
	progress_to_partial_tightening(domain, tightening_id, [0, 1])
	check(domain.make_offer("Новый клиент"), "declined/unaccepted offers remain separate allocations")
	check(domain.decline_offer(), "declined offer is terminal and unaccepted")
	check(domain.make_offer("Отменён до приёма"), "unaccepted cancellation offer created")
	check(domain.cancel_order_for("battery-%d" % (domain.next_order_id - 1)), "offer cancelled before intake")
	check(domain.make_offer("Входящее предложение"), "incoming offer created beside three active phones")
	check(domain.select_order(tightening_id), "tightening phone selected for native workspace gesture")
	check(domain.presentation_snapshot()["active_orders"].size() == 3, "fixture has exactly three active accepted repairs")
	check(Q.validate_snapshot(domain.snapshot()).is_empty(), "three-job intake, terminal history, and pending offer fixture validates as v4")
	return domain

func waiting_fixture() -> QueueRuntime:
	var domain := QueueRuntime.new()
	var first_id: String = accept_order(domain, "Резерв 1")
	var second_id: String = accept_order(domain, "Ожидает аккумулятор")
	accept_order(domain, "Диагностика")
	progress_to_install(domain, first_id)
	progress_to_install(domain, second_id)
	check(domain.buy_battery().is_empty(), "one spare is available for two install-stage phones")
	check(domain.reserved_for(first_id) and not domain.reserved_for(second_id), "FIFO reserves the sole spare for the earlier phone")
	check(domain.select_order(second_id), "waiting phone selected in queue fixture")
	check(Q.validate_snapshot(domain.snapshot()).is_empty(), "reservation/waiting fixture validates as v4")
	return domain

func fixture_writer(path: String) -> Callable:
	return func(snapshot: Dictionary) -> Dictionary:
		fixture_io_probe["writer_path"] = path
		var validation: String = Q.validate_snapshot(snapshot)
		if not validation.is_empty():
			fixture_io_probe["writer_error"] = validation
			return {"ok":false, "error":validation}
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			fixture_io_probe["writer_error"] = "open_failed"
			return {"ok":false, "error":"open_failed"}
		file.store_string(JSON.stringify(snapshot))
		file.flush()
		var write_error: Error = file.get_error()
		file.close()
		if write_error != OK:
			fixture_io_probe["writer_error"] = "write_failed:%d" % write_error
			return {"ok":false, "error":"write_failed"}
		fixture_io_probe["writer_error"] = ""
		return {"ok":true}

func fixture_reader(path: String) -> Callable:
	return func() -> Dictionary:
		fixture_io_probe["reader_path"] = path
		if not FileAccess.file_exists(path):
			fixture_io_probe["reader_error"] = "not_found"
			return {"ok":false, "not_found":true}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			fixture_io_probe["reader_error"] = "invalid_json"
			return {"ok":false, "error":"invalid_json"}
		var validation: String = Q.validate_snapshot(parsed)
		if not validation.is_empty():
			fixture_io_probe["reader_error"] = validation
			return {"ok":false, "error":validation}
		fixture_io_probe["reader_error"] = ""
		return {"ok":true, "data":parsed}

func camera_snapshot() -> Dictionary:
	return {
		"target":game.camera.target,
		"transform":game.camera.transform,
		"yaw":game.camera.yaw,
		"pitch":game.camera.pitch,
		"distance":game.camera.distance,
		"size":game.camera.size,
		"min_distance":game.camera.min_distance,
		"max_distance":game.camera.max_distance,
		"projection":game.camera.projection
	}

func economy_snapshot() -> Dictionary:
	return {
		"cash":game.session.domain.cash,
		"inventory":game.session.domain.inventory.duplicate(true),
		"ledger":game.session.domain.ledger.duplicate(true),
		"reservations":(game.session.domain as QueueRuntime).reservations.duplicate(true)
	}

func selection_button(order_id: String) -> Button:
	var index: int = game.hud.order_journal.selection_order_ids.find(order_id)
	if index < 0 or index >= game.hud.order_journal.selection_buttons.size():
		return null
	return game.hud.order_journal.selection_buttons[index]

func capture_journal_frame(name: String) -> void:
	if not capture_mode or DisplayServer.get_name() == "headless":
		return
	await frames(2)
	await RenderingServer.frame_post_draw
	var directory: String = "user://captures/queue-adapter"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path: String = directory.path_join(name + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "queue adapter capture saved: " + name)
	print("QUEUE ADAPTER CAPTURE ", ProjectSettings.globalize_path(path))

func legacy_metadata_collision_checks() -> void:
	var legacy := RepairDomain.new()
	for customer in ["Legacy 1", "Legacy 2"]:
		check(legacy.make_offer(customer) and legacy.accept_offer(), "legacy collision fixture accepted")
		check(legacy.cancel_order(), "legacy collision fixture terminal")
	check(legacy.make_offer("Legacy current") and legacy.accept_offer(), "legacy collision fixture has current phone")
	for record in legacy.history:
		record["intake_id"] = {"invalid_for_queue_only":true}
		record["waiting_for_parts"] = true
		record["handoff_state"] = "ready_for_pickup"
	legacy.order["intake_id"] = {"invalid_for_queue_only":true}
	legacy.order["waiting_for_parts"] = true
	legacy.order["handoff_state"] = "ready_for_pickup"
	check(RepairDomain.validate_snapshot(legacy.snapshot()).is_empty(), "arbitrary v3 metadata collisions remain valid legacy data")
	var rows: Array[Dictionary] = OrderJournal.records_for_state(legacy.snapshot())
	check(rows.size() == 3 and str(rows[0].get("id", "")) == "battery-1" and str(rows[1].get("id", "")) == "battery-2" and str(rows[2].get("id", "")) == "battery-3", "v3 journal preserves allocated-order sorting despite colliding intake metadata")
	check(OrderJournal.status_for(rows[-1]) == ShopLocale.text("journal_in_progress"), "v3 journal ignores colliding queue waiting and handoff metadata")

func queue_snapshot_from_view() -> Dictionary:
	return game.session.domain.snapshot()

func test_primary_native_selection() -> void:
	var view: Dictionary = game.session.presentation_snapshot()
	var accepted_ids: Array[String] = []
	for record in OrderJournal.records_for_state(view):
		accepted_ids.append(str(record.get("id", "")))
	check(accepted_ids == ["battery-1", "battery-2", "battery-3", "battery-4"], "journal derives only accepted phones in intake order")
	check(game.hud.order_journal.active_records.size() == 3 and game.hud.order_journal.archive_records.size() == 1, "journal separates three active cards from accepted archive")
	check(not accepted_ids.has("battery-5") and not accepted_ids.has("battery-6") and not accepted_ids.has("battery-7"), "declined, unaccepted-cancelled, and offered records stay outside phone rows")
	check(OrderJournal.model_name(game.hud.order_journal.active_record) == ShopLocale.text("model_astra_one"), "selected Astra One identity comes from canonical repair")
	check(OrderJournal.status_for(game.hud.order_journal.active_records[0], true) == ShopLocale.text("queue_pickup_pending"), "ready unpaid phone shows waiting-owner status")
	check(OrderJournal.status_for(game.hud.order_journal.active_records[1], true) != ShopLocale.text("queue_waiting_parts"), "partial removal keeps its real repair-step status")
	check(game.hud.offer_card.visible and game.hud.offer_name.text.contains("Входящее предложение"), "incoming customer card uses the separate pending offer")
	check(game.hud.offer_detail.text.contains("№0007") and not game.hud.offer_detail.text.contains("№0004"), "offer detail shows incoming order ID instead of selected repair ID")
	check(game.hud.selected_order_id == "battery-4", "selected marker starts on the controller-selected phone")
	check(game.hud.journal_button.visible, "queue journal remains available at the repair bench")
	check(not game.session.select_order("battery-999"), "controller refuses an unknown journal ID")
	check(not game.session.select_order("battery-1"), "controller refuses accepted terminal history")
	check(not game.session.select_order("battery-5") and not game.session.select_order("battery-6") and not game.session.select_order("battery-7"), "controller refuses declined, unaccepted-cancelled, and offered allocations")

	var shop_position: Vector3 = game.player.position
	await tap_control(game.hud.journal_button, "open journal from shop")
	check(game.hud.order_journal.visible, "native touch opens the queue journal")
	var archive_row: Control = game.hud.order_journal.archive_rows.get_child(0) as Control
	var before_archive_touch: Dictionary = queue_snapshot_from_view()
	await tap_control(archive_row, "read-only accepted archive row")
	check(game.hud.order_journal.visible and queue_snapshot_from_view() == before_archive_touch, "touching archived cancellation does not select or mutate a phone")
	await tap_journal_row("battery-3", "select partial-removal phone from shop")
	check(not game.hud.order_journal.visible and (game.session.domain as QueueRuntime).selected_order_id == "battery-3", "native row selection binds the requested accepted phone")
	check(game.player.position == shop_position and not game.workspace.active and not game.player.route_points.is_empty(), "shop selection uses the existing bench approach without teleporting")

	game.player.route_points = PackedVector3Array()
	game.player.position = game.bench_destination
	game._bench_action()
	await frames(4)
	check(game.workspace.active and game.hud.repair_mode, "selected repair opens in the actual 3D workbench")
	check(game.hud.title.text.contains("Astra One") and game.hud.title.text.contains("№0003"), "bench header uses selected model and order number")
	var removed_00: Node3D = game.phone.find_part("Screw_00")
	var removed_02: Node3D = game.phone.find_part("Screw_02")
	var removed_00_pose: Transform3D = removed_00.global_transform
	var removed_02_pose: Transform3D = removed_02.global_transform
	check_grounded_screw(removed_00, 0, "initial phone 3 screw 00")
	check_grounded_screw(removed_02, 2, "initial phone 3 screw 02")
	await capture_journal_frame("bench-partial-removal")
	await tap_journal_row("battery-4", "switch to partially tightened phone at bench")
	check(game.workspace.active and (game.session.domain as QueueRuntime).selected_order_id == "battery-4", "bench selection rebuilds the current workspace without exiting")
	await capture_journal_frame("bench-partial-tightening")
	var tightened_00_home: Transform3D = game.workspace.original_part_transforms["Screw_00"]
	var tightened_02_pose: Transform3D = game.phone.find_part("Screw_02").global_transform
	check(tightened_00_home.is_equal_approx(game.phone.find_part("Screw_00").global_transform), "installed phone 4 screw 00 is at its full authored home transform")
	check_grounded_screw(game.phone.find_part("Screw_02"), 2, "phone 4 pending screw 02")

	await tap_3d_node(game.workspace.tool_nodes["ph000"], "select PH000 through native touch")
	check(game.workspace.selected_tool == "ph000", "physical global tool is selected")
	var camera_before: Dictionary = camera_snapshot()
	var economy_before: Dictionary = economy_snapshot()
	var tighten_record: Dictionary = (game.session.domain as QueueRuntime).record_for("battery-4")["repair"]
	var screw: Node3D = game.phone.find_part("Screw_02")
	var screw_before: Transform3D = screw.global_transform
	var center: Vector2 = game.camera.unproject_position(screw.global_position)
	var start: Vector2 = center + Vector2(12, 0)
	await touch(start, true)
	check(game.workspace.pointer_candidate.get("kind", "") == "screw" and game.workspace.pointer_index == 0, "native touch owns the direct partial-tightening gesture")
	for index in range(1, 33):
		await drag(center + Vector2.from_angle(TAU * float(index) / 32.0) * 12.0)
	await touch(start, false)
	check(game.workspace.busy and str(game.session.pending_action.get("action", "")) == "tighten_screw", "released native screw begins its pending animation")
	check(int((game.session.domain as QueueRuntime).order.get("tightened_screws", 0)) == int(tighten_record.get("tightened_screws", 0)), "partial tightening remains uncommitted during the animation")
	await tap_control(game.hud.journal_button, "open journal during pending screw tween", false)
	check(game.workspace.active and game.hud.order_journal.visible, "journal opens without exiting the 3D workspace")
	check(not game.workspace.busy and game.session.pending_action.is_empty(), "journal open cancels the pending tween and bound action")
	check(screw.global_transform.is_equal_approx(screw_before), "aborted screw tween restores the old phone mesh")
	check(economy_snapshot() == economy_before, "aborted selection gesture leaves money, stock, reservations, and ledger unchanged")
	await tap_journal_row("battery-3", "select another phone before the pending action can commit", false)
	check((game.session.domain as QueueRuntime).selected_order_id == "battery-3" and game.workspace.active, "new canonical phone is selected at the same repair bench")
	check(game.workspace.selected_tool == "ph000" and camera_snapshot() == camera_before, "selection preserves the global tool and repair camera")
	check(economy_snapshot() == economy_before, "new phone selection has no cash, stock, reservation, or ledger effect")
	check(int((game.session.domain as QueueRuntime).record_for("battery-4")["repair"].get("tightened_screws", 0)) == int(tighten_record.get("tightened_screws", 0)), "old phone has no stale tightening commit")
	check((int(game.session.domain.order.get("removed_screws", 0)) & 5) == 5, "selected phone restores its partial removal mask")
	check(removed_00.global_transform.is_equal_approx(removed_00_pose) and removed_02.global_transform.is_equal_approx(removed_02_pose), "selected phone restores its exact 3D screw poses")
	check_grounded_screw(removed_00, 0, "reselected phone 3 screw 00")
	check_grounded_screw(removed_02, 2, "reselected phone 3 screw 02")
	await tap_control(game.hud.journal_button, "reopen journal to return to tightened phone")
	await tap_journal_row("battery-4", "return to previous phone from bench")
	check((game.session.domain as QueueRuntime).selected_order_id == "battery-4" and int(game.session.domain.order.get("tightened_screws", 0)) == 3, "selecting back restores the saved tightening mask")
	check(game.phone.find_part("Screw_00").global_transform.is_equal_approx(tightened_00_home) and game.phone.find_part("Screw_02").global_transform.is_equal_approx(tightened_02_pose), "return selection restores exact tightened and pending screw transforms")
	check(game.phone.find_part("Screw_00").global_transform.is_equal_approx(game.workspace.original_part_transforms["Screw_00"]), "tightened screw matches its original global transform")
	check_grounded_screw(game.phone.find_part("Screw_02"), 2, "reselected phone 4 screw 02")
	check(game.workspace.selected_tool == "ph000" and camera_snapshot() == camera_before, "return selection preserves tool and camera again")

	await tap_control(game.hud.journal_button, "open journal to inspect ready phone")
	await tap_journal_row("battery-2", "select ready-for-pickup phone")
	check(game.hud.status.text == ShopLocale.text("queue_pickup_pending") and game.hud.hint.text == ShopLocale.text("queue_pickup_hint"), "ready phone shows distinct owner-waiting title and handoff guidance")
	check(not game.hud.issue_button.visible, "queue adapter does not expose ownerless payment as an issue button")
	var issue_before: Dictionary = queue_snapshot_from_view()
	check(not game.session.issue_order() and queue_snapshot_from_view() == issue_before, "ownerless issue cannot pay or alter accepted phone history")
	game.exit_repair_workspace()
	game.player.set_physics_process(false)
	game.customer.set_physics_process(false)

func test_layout_matrix() -> void:
	var journal: OrderJournal = game.hud.order_journal
	await tap_control(game.hud.journal_button, "open journal for portrait layout checks")
	for dimensions in [Vector2i(390, 844), Vector2i(320, 740), Vector2i(720, 1280)]:
		root.size = dimensions
		await frames(4)
		game.hud._safe_area()
		for language in ["ru", "en"]:
			ShopLocale.language = language
			game.hud.set_session(game.session.presentation_snapshot(), int(game.session.domain.inventory[RepairDomain.BATTERY_ID]), game.session.domain.profit())
			await frames(3)
			var safe_rect: Rect2 = game.hud.safe_content_rect
			check(journal.active_records.size() == 3 and journal.archive_records.size() == 1 and journal.selection_buttons.size() == 3, str(dimensions) + " " + language + " renders three accepted cards and archive")
			check(safe_rect.grow(0.1).encloses(journal.safe_center.get_global_rect()), str(dimensions) + " " + language + " journal remains in safe area")
			for control in [game.hud.language_button, journal.close_button, journal.previous_button, journal.next_button, journal.active_scroll, journal.archive_scroll]:
				check(safe_rect.grow(0.1).encloses(control.get_global_rect()), str(dimensions) + " " + language + " journal/navigation control remains safe")
			check(journal.summary_label.text == ShopLocale.text("queue_journal_summary"), str(dimensions) + " " + language + " summary localizes")
			check(journal.close_button.text == ShopLocale.text("journal_close"), str(dimensions) + " " + language + " close control localizes")
			check(game.hud.language_button.text == ("EN" if language == "ru" else "RU"), str(dimensions) + " " + language + " language control stays readable")
			if dimensions.x < 400:
				journal.active_scroll.scroll_vertical = journal.active_scroll.get_v_scroll_bar().max_value
				await frames(2)
				check(journal.active_rows.get_child_count() == 3 and journal.active_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, str(dimensions) + " " + language + " active cards remain reachable in bounded scroll")
			await capture_journal_frame("journal-%dx%d-%s" % [dimensions.x, dimensions.y, language])
	root.size = Vector2i(390, 844)
	await frames(4)
	game.hud._safe_area()
	await tap_control(journal.close_button, "close layout journal")

func test_waiting_reservation_fixture() -> void:
	var waiting: QueueRuntime = waiting_fixture()
	var waiting_snapshot: Dictionary = waiting.snapshot()
	check((waiting.presentation_snapshot()["waiting_for_parts"] as Array).has("battery-2"), "presentation marks the later install-stage phone waiting for its reserved part")
	var writer: Callable = fixture_writer(queue_file_path)
	check(game.session.enable_queue_fixture(waiting_snapshot, writer, fixture_reader(queue_file_path)), "explicit second isolated fixture is accepted through the same JSON checkpoint")
	check(game.session.presentation_snapshot()["reservations"] == waiting.reservations, "fixture reseed preserves the canonical FIFO reservation")
	check(game.session.domain.cash == waiting.cash and game.session.domain.inventory == waiting.inventory and game.session.domain.ledger == waiting.ledger, "selection setup preserves fixture economy")
	game.player.position = game.bench_destination
	game.player.route_points = PackedVector3Array()
	await tap_control(game.hud.journal_button, "open waiting fixture journal")
	await tap_journal_row("battery-2", "select later phone whose spare belongs to another")
	check((game.session.domain as QueueRuntime).selected_order_id == "battery-2" and game.workspace.active, "native journal selection opens the waiting phone at the bench")
	check(game.session.reserved_for("battery-1") and not game.session.reserved_for("battery-2"), "selection cannot move the sole reservation to the selected phone")
	check(game.workspace.replacement_battery != null and not game.workspace.replacement_battery.visible, "unreserved replacement battery stays hidden in the real workspace")
	check(game.hud.hint.text == ShopLocale.text("queue_waiting_parts"), "install-stage waiting phone gets the concise parts hint")
	var before_install: Dictionary = queue_snapshot_from_view()
	check((game.session.domain as QueueRuntime).can_apply("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"}) == "no_spare", "reserved part cannot be installed into the later phone")
	check(not (game.session.domain as QueueRuntime).apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"}) and queue_snapshot_from_view() == before_install, "blocked install leaves parts reservation and both repairs unchanged")
	await tap_control(game.hud.journal_button, "reopen journal to check earlier instruction")
	await tap_journal_row("battery-3", "select earlier diagnose-stage phone")
	check(game.session.domain.order.get("phase", "") == "diagnose" and not game.hud.hint.text.contains(ShopLocale.text("queue_waiting_parts")), "pre-install diagnostics remain visible before battery is needed")
	check(game.hud.hint.text.contains(ShopLocale.text("phase_diagnose")), "diagnose instruction remains intact while another phone waits for stock")
	var after_switch: Dictionary = economy_snapshot()
	check(after_switch["cash"] == waiting.cash and after_switch["inventory"] == waiting.inventory and after_switch["ledger"] == waiting.ledger, "switching repair never spends or steals the reserved battery")

func run() -> void:
	capture_mode = OS.get_cmdline_user_args().has("--capture-queue-selection")
	root.size = Vector2i(390, 844)
	queue_slot = "queue-ui-%d-%d" % [OS.get_process_id() % 100000, Time.get_ticks_usec() % 10000000]
	var queue_directory: String = "user://queue-selection-fixtures"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(queue_directory))
	queue_file_path = queue_directory.path_join(queue_slot + ".json")
	var source: QueueRuntime = queue_fixture()
	check(Q.validate_snapshot(source.snapshot()).is_empty(), "source queue fixture is canonical before UI startup")
	var source_snapshot: Dictionary = source.snapshot()
	var writer: Callable = fixture_writer(queue_file_path)
	var reader: Callable = fixture_reader(queue_file_path)
	game = load("res://scenes/main.tscn").instantiate()
	game.configure_queue_test_mode(source_snapshot, writer, reader, queue_slot)
	root.add_child(game)
	for index in range(2400):
		await process_frame
		if game.ready_for_play:
			break
	check(game.ready_for_play, "native shop and 3D workspace become ready")
	check(game.queue_fixture_enabled and game.session.is_queue_adapter(), "queue fixture is explicitly enabled only in isolated test mode")
	check(str(game.session.save_slot).begins_with("isolated_"), "queue fixture uses an isolated save namespace")
	check(game.session.domain.snapshot() == source_snapshot, "controller seeds the exact validated canonical fixture before first HUD snapshot")
	var roundtrip: Dictionary = reader.call()
	var roundtrip_value: Variant = roundtrip.get("data", {})
	var roundtrip_data: Dictionary = roundtrip_value if typeof(roundtrip_value) == TYPE_DICTIONARY else {}
	var canonical_roundtrip: Dictionary = Q.normalize_snapshot(roundtrip_data)
	var roundtrip_ok: bool = bool(roundtrip.get("ok", false)) and canonical_roundtrip == source_snapshot
	if not roundtrip_ok:
		var mismatched_keys: Array[String] = []
		for key in source_snapshot:
			if canonical_roundtrip.get(key) != source_snapshot[key]:
				mismatched_keys.append(str(key))
		print("QUEUE SELECTION ROUNDTRIP PROBE ", fixture_io_probe, " mismatched keys=", mismatched_keys)
	check(roundtrip_ok, "checkpoint writer JSON-serializes and reader validates a v4 roundtrip")
	check(game.hud.current_state.get("queue_mode", false) and game.hud.current_state.get("selected_order_id", "") == "battery-4", "first HUD snapshot comes from queue presentation adapter")
	game.player.set_physics_process(false)
	game.customer.set_physics_process(false)
	legacy_metadata_collision_checks()
	await test_primary_native_selection()
	await test_layout_matrix()
	await test_waiting_reservation_fixture()
	var default_controller := RepairController.new()
	root.add_child(default_controller)
	default_controller.start("queue_adapter_v3_boundary_" + str(Time.get_ticks_usec()), true)
	check(not default_controller.is_queue_adapter() and default_controller.presentation_snapshot().get("version") == 3, "unconfigured isolated game controller retains schema v3")
	default_controller.queue_free()
	await frames(2)
	if game != null and is_instance_valid(game):
		game.queue_free()
	await frames(2)
	if FileAccess.file_exists(queue_file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(queue_file_path))
	print("QUEUE SELECTION: ", checks, " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
