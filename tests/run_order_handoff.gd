extends SceneTree

var game: Node
var checks: int = 0
var failures: int = 0
var slot: String = ""
var capture_dir: String = ""
var world_taps: int = 0

func _initialize() -> void:
	call_deferred("_wait_until_root_is_ready")

func _wait_until_root_is_ready() -> void:
	while not root.is_inside_tree():
		await process_frame
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ORDER HANDOFF: ", label)

func settle(count: int = 6) -> void:
	for index in range(count):
		await process_frame

func touch(position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = root.get_screen_transform() * position
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame

func tap_button(button: Button, label: String) -> void:
	check(button != null and button.is_visible_in_tree() and not button.disabled, label + " is touchable")
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return
	var center: Vector2 = button.get_global_rect().get_center()
	await touch(center, true)
	await touch(center, false)
	await settle()

func apply(domain: RepairDomain, action: String, payload: Dictionary = {}) -> void:
	check(domain.apply_action(action, payload), "valid domain step: " + action)

func complete_order(domain: RepairDomain, customer_name: String) -> void:
	check(domain.make_offer(customer_name), "fixture offer created")
	check(domain.accept_offer(), "fixture order accepted")
	check(domain.buy_battery().is_empty(), "fixture battery purchased")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	check(domain.order.get("phase") == "quality" and int(domain.order.get("damage", 0)) == 0 and not bool(domain.order.get("reworking", false)) and not bool(domain.order.get("qc_passed", false)), "pristine repair reaches a valid pending power test")
	var pending_title: String = RepairGuidance.title_for(domain.order)
	check(pending_title.contains(ShopLocale.text("qc_pending")) and pending_title.contains(ShopLocale.text("guide_title_quality")), "pristine repair shows the normal pending power-test title")
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "pristine pending-QC fixture remains a valid domain state")
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})
	apply(domain, "issue")

func paid_fixture(customer_name: String) -> RepairDomain:
	var domain := RepairDomain.new()
	complete_order(domain, customer_name)
	check(domain.cash == 152700 and bool(domain.order.get("paid", false)), "paid fixture has real 4,200-ruble issue")
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "paid terminal fixture validates")
	return domain

func journal_fixture() -> RepairDomain:
	var domain := RepairDomain.new()
	for index in range(10):
		complete_order(domain, "Клиент %02d" % (index + 1))
	check(domain.make_offer("Отклонённый клиент") and domain.decline_offer(), "declined offer fixture created")
	check(domain.make_offer("Непринятый отменённый клиент") and domain.cancel_order(), "cancelled before acceptance fixture created")
	check(domain.make_offer("Отменённый клиент") and domain.accept_offer() and domain.cancel_order(), "accepted cancellation fixture created")
	check(domain.make_offer("Текущий клиент") and domain.accept_offer(), "one current accepted order fixture created")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(2):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "mixed FIFO journal fixture validates")
	return domain

func unaccepted_cancel_fixture() -> RepairDomain:
	var domain := RepairDomain.new()
	check(domain.make_offer("Отменён до принятия") and domain.cancel_order(), "unaccepted current cancellation fixture created")
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "unaccepted current cancellation fixture validates")
	return domain

func rework_fixture() -> RepairDomain:
	var domain := RepairDomain.new()
	check(domain.make_offer("Нина") and domain.accept_offer(), "rework order accepted")
	check(domain.buy_battery().is_empty(), "rework battery purchased")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	# This is the production rejection path for a wrong tool at the connector.
	check(not domain.can_apply("connect_flex", {"tool":"tweezers", "part":"flex_cable", "target":"connector"}).is_empty(), "wrong connector tool rejected")
	domain.record_rejection("wrong_tool", "connect_flex")
	check(int(domain.order.get("damage", 0)) == 1, "connector damage recorded on the same order")
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	check(domain.order.get("phase") == "quality" and int(domain.order.get("damage", 0)) == 1 and not bool(domain.order.get("reworking", false)) and not bool(domain.order.get("qc_passed", false)), "damaged same-order repair reaches its initial pending power test")
	var damaged_pending_title: String = RepairGuidance.title_for(domain.order)
	check(damaged_pending_title.contains(ShopLocale.text("qc_pending_flex")) and damaged_pending_title.contains(ShopLocale.text("guide_title_quality")), "pending power test keeps the flex damage reason visible")
	check(RepairDomain.validate_snapshot(domain.snapshot()).is_empty(), "damaged pending-QC fixture remains a valid domain state")
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})
	check(domain.order.get("phase") == "rework" and int(domain.order.get("quality_failures", 0)) == 1 and not bool(domain.order.get("qc_passed", false)), "damaged flex fails the power test into rework")
	return domain

func finish_rework(domain: RepairDomain) -> void:
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	check(domain.order.get("phase") == "quality" and int(domain.order.get("damage", 0)) == 0 and bool(domain.order.get("reworking", false)) and not bool(domain.order.get("qc_passed", false)), "same order reaches its validated retest state")
	var retest_pending_title: String = RepairGuidance.title_for(domain.order)
	check(retest_pending_title.contains(ShopLocale.text("qc_retest_pending")) and retest_pending_title.contains(ShopLocale.text("guide_title_quality")), "restored flex shows the concise retest-pending title")
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})

func wait_for_customer(flag_name: String, limit: int = 1800) -> bool:
	for index in range(limit):
		await physics_frame
		if bool(game.get(flag_name)):
			return true
	return false

func wait_for_talk(limit: int = 1800) -> bool:
	for index in range(limit):
		await physics_frame
		if game.customer.talk:
			return true
	return false

func cooldown_boundary_checks(label: String) -> void:
	var order_id: String = str(game.session.domain.order.get("id", ""))
	var start: float = float(game.customer_cooldown_seconds)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._advance_customer_schedule(90.0)
	check(not game.application_focused and is_equal_approx(float(game.customer_cooldown_seconds), start), label + " focus loss freezes timer")
	paused = true
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	game._advance_customer_schedule(90.0)
	check(game.application_focused and is_equal_approx(float(game.customer_cooldown_seconds), start), label + " pause freezes timer")
	paused = false
	var remaining: float = maxf(0.0, float(game.CUSTOMER_RETURN_DELAY_SECONDS) - float(game.customer_cooldown_seconds) - 0.01)
	game._advance_customer_schedule(remaining)
	check(game.customer_waiting_offscreen and str(game.session.domain.order.get("id", "")) == order_id, label + " still offscreen just before 60 seconds")
	game._advance_customer_schedule(0.02)
	check(not game.customer_waiting_offscreen and game.customer_reentering and str(game.session.domain.order.get("id", "")) == order_id, label + " returns after 60 focused seconds without accepting an order")

func capture_image(filename: String) -> void:
	if not ("--capture-order-handoff" in OS.get_cmdline_user_args()) or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path: String = capture_dir.path_join(filename)
	var error: Error = root.get_texture().get_image().save_png(path)
	check(error == OK, "portrait capture saved: " + filename)
	if error == OK:
		print("ORDER HANDOFF CAPTURE: ", path)

func cleanup_slot() -> void:
	for file in DirAccess.get_files_at(RepairSave.SAVE_DIR):
		if file.begins_with(slot + ".json"):
			DirAccess.remove_absolute(RepairSave.SAVE_DIR.path_join(file))

func run() -> void:
	ShopLocale.language = "ru"
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size = Vector2i(390, 844)
	slot = "isolated_order_handoff_" + str(Time.get_ticks_usec())
	var paid: RepairDomain = paid_fixture("Первый клиент")
	check(bool(RepairSave.save_slot(slot, paid.snapshot()).get("ok", false)), "completed terminal profile saved to isolated slot")
	capture_dir = ProjectSettings.globalize_path("user://captures/order-handoff")
	if "--capture-order-handoff" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game = load("res://scenes/main.tscn").instantiate()
	game.configure_test_mode(slot, true)
	root.add_child(game)
	for index in range(300):
		await process_frame
		if game.ready_for_play:
			break
	check(game.ready_for_play, "game loaded completed isolated profile")
	await settle()
	game.gestures.tapped.connect(func(_position: Vector2) -> void: world_taps += 1)
	check(game.session.domain.order.get("phase") == "complete" and bool(game.session.domain.order.get("paid", false)), "completed order survives startup load")
	check(game.customer_waiting_offscreen and not game.customer.talk and not game.customer.visual.visible, "completed profile starts customer offscreen with fresh delay")
	check(game.session.domain.next_order_id == 2, "startup does not create an immediate repeat offer")
	var startup_revenue: int = 0
	for entry in game.session.domain.ledger:
		if str(entry.get("kind", "")) == "revenue": startup_revenue += 1
	check(game.session.domain.cash == 152700 and startup_revenue == 1, "terminal profile loads one ₽4,200 payment without duplication")
	check(game.hud.completion_card.visible and game.hud.completion_label.text.contains("№0001") and game.hud.completion_label.text.contains("Astra One") and game.hud.completion_label.text.contains("Первый клиент") and game.hud.completion_label.text.contains("4 200"), "startup receipt shows real order, model, customer and payment")
	await capture_image("completed-390x844.png")
	cooldown_boundary_checks("startup completed profile")
	check(await wait_for_talk(), "startup delay ends with physical return to counter")
	check(game.session.domain.order.get("phase") == "offered" and game.session.domain.next_order_id == 3, "new offer appears only after delayed counter arrival")
	check(game.hud.completion_card.visible and game.hud.completion_label.text.contains("№0001"), "paid receipt remains visible beside a new offer")
	await tap_button(game.hud.accept_button, "accept new offer")
	check(game.session.domain.order.get("phase") == "diagnose" and not game.hud.completion_card.visible, "accepted new order replaces the previous completion banner")
	check(game.session.buy_battery(), "current order battery purchase succeeds")
	apply_controller_action("diagnose", {"tool":"meter", "target":"phone"})
	apply_controller_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply_controller_action("remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply_controller_action("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply_controller_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	apply_controller_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
	apply_controller_action("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply_controller_action("tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply_controller_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	apply_controller_action("quality_test", {"tool":"meter", "target":"phone"})
	check(game.session.domain.order.get("phase") == "issue" and bool(game.session.domain.order.get("qc_passed", false)), "passed power test waits for issue and payment")
	game.player.position = game.bench_destination
	game.hud.action.set_meta("near_bench", true)
	game._bench_action()
	await settle()
	check(game.workspace.active and game.hud.issue_button.is_visible_in_tree(), "passed current repair exposes issue action at workbench")
	check(game.hud.status.text.contains("ПРОВЕРКА ПИТАНИЯ ПРОЙДЕНА") and game.hud.title.text.contains("№0002"), "repair header and passed-test status identify current order")
	var live_id: String = str(game.session.domain.order.get("id", ""))
	var live_customer: String = str(game.session.domain.order.get("customer", ""))
	await tap_button(game.hud.issue_button, "issue repaired phone")
	check(game.session.domain.order.get("phase") == "complete" and bool(game.session.domain.order.get("paid", false)), "touch issues and pays the completed order")
	var revenue_entries: int = 0
	for entry in game.session.domain.ledger:
		if str(entry.get("kind", "")) == "revenue": revenue_entries += 1
	check(game.session.domain.cash == 155400 and revenue_entries == 2, "native issue touch credits the second ₽4,200 payment exactly once")
	check(int(game.session.domain.order.get("removed_screws", 0)) == 255 and int(game.session.domain.order.get("tightened_screws", 0)) == 255 and bool(game.session.domain.order.get("cover_removed", false)) == false and bool(game.session.domain.order.get("battery_installed", false)) and bool(game.session.domain.order.get("qc_passed", false)), "paid terminal order retains completed repair masks and quality state")
	check(game.hud.status_key == "payment_received", "payment result survives workspace exit")
	check(game.hud.completion_card.visible and game.hud.completion_label.text.contains("№0002") and game.hud.completion_label.text.contains("Astra One") and game.hud.completion_label.text.contains(live_customer) and game.hud.completion_label.text.contains("4 200"), "paid result names the exact issued phone and payment")
	check(str(game.session.domain.order.get("id", "")) == live_id and game.session.domain.next_order_id == 3, "payment does not replace the completed order")
	var declined_current: RepairDomain = unaccepted_cancel_fixture()
	check(OrderJournal.records_for_state(declined_current.snapshot()).is_empty(), "journal excludes a currently cancelled-before-acceptance offer")
	check(await wait_for_customer("customer_waiting_offscreen"), "paid customer physically exits before cooldown")
	check(float(game.customer_cooldown_seconds) == 0.0 and game.hud.completion_card.visible, "60-second delay starts after exit while receipt remains")
	cooldown_boundary_checks("paid issue")
	check(await wait_for_talk(), "delayed customer physically returns")
	check(game.session.domain.order.get("phase") == "offered" and game.session.domain.order.get("id") != live_id, "a new offer appears after return without automatic acceptance")
	check(game.hud.completion_card.visible and game.hud.completion_label.text.contains("№0002"), "latest receipt remains visible until another order is accepted")
	await tap_button(game.hud.accept_button, "accept next real offer")
	check(game.session.domain.order.get("phase") == "diagnose" and not game.hud.completion_card.visible, "new active repair has distinct identity from last receipt")

	var journal_domain: RepairDomain = journal_fixture()
	game.session.domain.restore(journal_domain.snapshot())
	game._on_session_changed()
	var snapshot_before: Dictionary = game.session.domain.snapshot()
	var original_player_position: Vector3 = game.player.position
	var journal_records: Array[Dictionary] = OrderJournal.records_for_state(snapshot_before)
	var expected_ids: Array[String] = []
	for sequence in range(1, 11): expected_ids.append("battery-%d" % sequence)
	expected_ids.append("battery-13")
	expected_ids.append("battery-14")
	var actual_ids: Array[String] = []
	for record in journal_records: actual_ids.append(str(record.get("id", "")))
	check(journal_records.size() == 12 and actual_ids == expected_ids, "journal uses only current/terminal accepted orders in FIFO intake order")
	var unaccepted_cancel_id: String = ""
	var accepted_cancel_id: String = ""
	for record in snapshot_before.get("history", []):
		if str(record.get("phase", "")) != "cancelled": continue
		if str(record.get("cancelled_from", "")) == "offered": unaccepted_cancel_id = str(record.get("id", ""))
		else: accepted_cancel_id = str(record.get("id", ""))
	check(unaccepted_cancel_id == "battery-12" and not actual_ids.has(unaccepted_cancel_id), "offer cancelled before acceptance is excluded from phone records")
	check(accepted_cancel_id == "battery-13" and actual_ids.has(accepted_cancel_id), "accepted cancellation remains in phone history")
	check(OrderJournal.latest_completed(snapshot_before).get("id") == "battery-10", "latest paid result comes from the newest real completed order")
	await tap_button(game.hud.journal_button, "open phones journal")
	check(game.hud.order_journal.visible, "touch opens journal")
	check(game.hud.order_journal.records.size() == 12 and game.hud.order_journal.active_record.get("id") == "battery-14", "journal shows one current accepted job and real history")
	check(game.hud.order_journal.archive_records.size() == 11 and game.hud.order_journal.archive_records[0].get("id") == "battery-1" and game.hud.order_journal.archive_records[-1].get("id") == accepted_cancel_id, "archive is FIFO and includes accepted cancellation but excludes declined/unaccepted records")
	check(game.hud.order_journal.archive_rows.get_child_count() == OrderJournal.PAGE_SIZE and game.hud.order_journal.selection_buttons.size() == 1, "journal renders a bounded page and only current job is selectable")
	var archive_buttons: Array[Node] = []
	for row in game.hud.order_journal.archive_rows.get_children(): archive_buttons.append_array(row.find_children("*", "Button", true, false))
	check(archive_buttons.is_empty(), "terminal archive rows are read-only and have no selection buttons")
	var first_row_labels: Array[Node] = game.hud.order_journal.archive_rows.get_child(0).find_children("*", "Label", true, false)
	var first_heading: Label = first_row_labels[0] as Label if first_row_labels.size() > 0 else null
	var first_customer: Label = first_row_labels[1] as Label if first_row_labels.size() > 1 else null
	var first_status: Label = first_row_labels[2] as Label if first_row_labels.size() > 2 else null
	check(first_heading != null and first_heading.text.contains("№0001") and first_heading.text.contains("Astra One"), "first archived row shows actual model and intake number")
	check(first_customer != null and first_customer.text.contains("Клиент 01") and first_status != null and first_status.text.contains("4 200"), "archived row displays the real customer and paid status")
	check(OrderJournal.status_for(game.hud.order_journal.archive_records[0]) == ShopLocale.text("journal_paid") % "4 200", "unit status formatter identifies a paid terminal order")
	check(OrderJournal.status_for(game.hud.order_journal.archive_records[-1]) == ShopLocale.text("journal_cancelled"), "unit status formatter distinguishes accepted cancellation")
	check(OrderJournal.status_for(game.hud.order_journal.active_record) == ShopLocale.text("journal_in_progress"), "unit status formatter identifies the active repair")
	check(game.session.domain.snapshot() == snapshot_before and game.player.position == original_player_position, "opening journal leaves repair state and player position unchanged")
	var taps_before_gutter: int = world_taps
	var route_before_gutter: PackedVector3Array = game.player.route_points.duplicate()
	var first_row: Control = game.hud.order_journal.archive_rows.get_child(0) as Control
	var first_row_rect: Rect2 = first_row.get_global_rect()
	await touch(first_row_rect.get_center(), true)
	await touch(first_row_rect.get_center(), false)
	await settle()
	check(game.hud.order_journal.visible and world_taps == taps_before_gutter and game.player.route_points == route_before_gutter and game.session.domain.snapshot() == snapshot_before, "terminal row touch neither selects nor propagates into world")
	await touch(Vector2(2, 2), true)
	await touch(Vector2(2, 2), false)
	await settle()
	check(game.hud.order_journal.visible and world_taps == taps_before_gutter and game.player.route_points == route_before_gutter, "safe gutter touch does not click through the journal")
	await capture_image("phones-390x844.png")
	for dimensions in [Vector2i(390, 844), Vector2i(320, 740)]:
		root.size = dimensions
		await settle()
		game.hud._safe_area()
		for language in ["ru", "en"]:
			ShopLocale.language = language
			game.hud.set_session(snapshot_before, int(game.session.domain.inventory.get(RepairDomain.BATTERY_ID, 0)), game.session.domain.profit())
			await settle()
			var safe_rect: Rect2 = game.hud.safe_content_rect
			check(safe_rect.grow(0.1).encloses(game.hud.order_journal.safe_center.get_global_rect()), str(dimensions) + " " + language + " journal card inside converted safe area")
			for control in [game.hud.order_journal.close_button, game.hud.order_journal.previous_button, game.hud.order_journal.next_button, game.hud.order_journal.selection_buttons[0]]:
				if control.is_visible_in_tree(): check(safe_rect.grow(0.1).encloses(control.get_global_rect()), str(dimensions) + " " + language + " journal action remains safe")
	root.size = Vector2i(390, 844)
	await settle()
	game.hud._safe_area()
	check(game.hud.order_journal.archive_rows.get_child_count() <= OrderJournal.PAGE_SIZE, "page bounds archive controls on narrow screen")
	await tap_button(game.hud.order_journal.next_button, "show next archive page")
	check(game.hud.order_journal.page_index == 1 and game.hud.order_journal.rendered_order_ids.has("battery-9") and game.hud.order_journal.rendered_order_ids.has("battery-13") and not game.hud.order_journal.rendered_order_ids.has("battery-1"), "archive pagination preserves FIFO and accepted cancellations within each page")
	await tap_button(game.hud.order_journal.previous_button, "return to first archive page")
	await tap_button(game.hud.order_journal.close_button, "close phones journal")
	check(not game.hud.order_journal.visible and game.session.domain.snapshot() == snapshot_before, "closing journal does not reset the current repair")
	await tap_button(game.hud.journal_button, "reopen phones journal")
	var selected_phone_ids: Array[String] = []
	game.hud.phone_selection_requested.connect(func(order_id: String) -> void: selected_phone_ids.append(order_id))
	await tap_button(game.hud.order_journal.selection_buttons[0], "select current phone")
	check(not game.hud.order_journal.visible and selected_phone_ids == ["battery-14"] and game.session.domain.snapshot() == snapshot_before and game.player.position == original_player_position, "selecting current phone closes journal and preserves id, progress and position")
	await settle()
	var active_header_number: String = OrderJournal.order_number("battery-14")
	check(game.workspace.active and game.hud.title.text.contains("Astra One") and game.hud.title.text.contains(active_header_number), "selecting current phone continues at the existing repair bench")
	await capture_image("current-repair-390x844.png")
	game.exit_repair_workspace()

	var damaged: RepairDomain = rework_fixture()
	check(RepairDomain.validate_snapshot(damaged.snapshot()).is_empty(), "failed-test rework fixture validates")
	game.session.domain.restore(damaged.snapshot())
	game._on_session_changed()
	ShopLocale.language = "ru"
	game.hud.repair_mode = true
	game.hud.set_session(damaged.snapshot(), int(damaged.inventory.get(RepairDomain.BATTERY_ID, 0)), damaged.profit())
	var damaged_order_id: String = str(damaged.order.get("id", ""))
	var failed_title: String = ShopLocale.text("qc_failed_rework") % OrderJournal.order_number(damaged_order_id)
	check(game.hud.status.text == failed_title and game.hud.status.text.contains("контакт шлейфа") and game.hud.status.text.contains(OrderJournal.order_number(damaged_order_id)), "failed test title identifies flex damage and the same accepted order")
	check(game.hud.hint.text.contains(ShopLocale.text("phase_rework")), "rework hint guides the player through same-order disassembly")
	var rework_order: Dictionary = damaged.order.duplicate(true)
	finish_rework(damaged)
	check(damaged.order.get("phase") == "issue" and bool(damaged.order.get("qc_passed", false)) and bool(damaged.order.get("reworking", false)) and int(damaged.order.get("quality_failures", 0)) == 1, "successful retest retains historical failure fields but is ready to issue")
	game.session.domain.restore(damaged.snapshot())
	game._on_session_changed()
	game.hud.repair_mode = true
	game.hud.set_session(damaged.snapshot(), int(damaged.inventory.get(RepairDomain.BATTERY_ID, 0)), damaged.profit())
	check(game.hud.status.text.contains("ПРОВЕРКА ПИТАНИЯ ПРОЙДЕНА") and game.hud.status.text.contains("ВЫДАЙТЕ ТЕЛЕФОН"), "successful retest clearly awaits issue/payment")
	var failed_title_prefix: String = ShopLocale.text("qc_failed_rework").split("%s")[0].strip_edges()
	check(not game.hud.status.text.contains(failed_title_prefix) and not game.hud.hint.text.contains("Откройте тот же телефон") and not game.hud.hint.text.contains("повреждён"), "successful retest no longer shows the failed-test reopen warning")
	check(OrderJournal.status_for(damaged.order) == ShopLocale.text("journal_qc_issue"), "journal status distinguishes passed test from rework")
	check(not rework_order.get("id").is_empty(), "rework keeps original accepted order identity")
	await settle()
	await capture_image("successful-retest-390x844.png")
	game.hud.repair_mode = false
	game.queue_free()
	await process_frame
	cleanup_slot()
	print("ORDER HANDOFF CHECKS: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)

func apply_controller_action(action: String, payload: Dictionary) -> void:
	check(game.session.perform(action, payload), "controller repair action: " + action)
