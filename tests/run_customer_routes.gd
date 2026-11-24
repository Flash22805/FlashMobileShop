extends SceneTree
var game: Node
var checks: int = 0
var failures: int = 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL CUSTOMER: ", label)
func frames(count: int) -> void:
 for i in range(count): await physics_frame
func clear_player() -> void:
 for id in game.navigation.graph.get_point_ids():
  var point: Vector3 = game.navigation.graph.get_point_position(id)
  if point.distance_to(game.customer_destination) > 2.0 and point.distance_to(game.environment.entrance) > 2.0 and point.distance_to(game.customer.position) > 1.5:
   game.player.position = point
   return
func wait_talk() -> bool:
 for i in range(1800):
  await physics_frame
  if game.customer.talk: return true
 return false
func wait_offscreen() -> bool:
 for i in range(1800):
  await physics_frame
  if game.customer_waiting_offscreen: return true
 return false
func cooldown_then_return(label: String, terminal_order_id: String) -> void:
 var next_before: int = game.session.domain.next_order_id
 var cooldown_before: float = float(game.customer_cooldown_seconds)
 game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
 game._advance_customer_schedule(60.0)
 check(not game.application_focused and is_equal_approx(float(game.customer_cooldown_seconds), cooldown_before), label + " focus loss freezes the 60-second return delay")
 paused = true
 game.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
 game._advance_customer_schedule(60.0)
 check(game.application_focused and is_equal_approx(float(game.customer_cooldown_seconds), cooldown_before), label + " SceneTree pause freezes the return delay")
 paused = false
 var before_deadline: float = maxf(0.0, float(game.CUSTOMER_RETURN_DELAY_SECONDS) - float(game.customer_cooldown_seconds) - 0.01)
 game._advance_customer_schedule(before_deadline)
 check(game.customer_waiting_offscreen and not game.customer_reentering and game.session.domain.order.get("id") == terminal_order_id and game.session.domain.next_order_id == next_before, label + " remains waiting without a repeat offer before 60 focused seconds")
 game._advance_customer_schedule(0.02)
 check(not game.customer_waiting_offscreen and game.customer_reentering and game.session.domain.order.get("id") == terminal_order_id, label + " starts a physical return only after the delay")
 check(await wait_talk(), label + " customer physically walks back to the counter")
 var returned_order: Dictionary = game.session.domain.order
 var handoff_state: String = "phase=%s id=%s terminal=%s next=%d expected_next=%d talk=%s reentering=%s waiting=%s" % [str(returned_order.get("phase", "")), str(returned_order.get("id", "")), terminal_order_id, game.session.domain.next_order_id, next_before + 1, str(game.customer.talk), str(game.customer_reentering), str(game.customer_waiting_offscreen)]
 check(returned_order.get("phase") == "offered" and returned_order.get("id") != terminal_order_id and game.session.domain.next_order_id == next_before + 1, label + " offers one new order after counter arrival: " + handoff_state)
func paid_fixture() -> RepairDomain:
 # Domain calls construct a validated disk fixture, not pointer-flow evidence.
 var d := RepairDomain.new()
 d.make_offer("Paid fixture")
 d.accept_offer()
 d.buy_battery()
 d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
 d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
 for i in range(8): d.apply_action("remove_screw", {"tool":"ph000", "index":i, "rotation":TAU, "target":"tray"})
 d.apply_action("disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
 d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
 d.apply_action("install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":RepairDomain.FAMILY_ID, "target":"phone"})
 d.apply_action("connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
 for i in range(8): d.apply_action("tighten_screw", {"tool":"ph000", "index":i, "rotation":TAU, "target":"phone"})
 d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
 d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
 d.apply_action("issue")
 check(RepairDomain.validate_snapshot(d.snapshot()) == "" and d.cash == 152700 and d.order.get("paid"), "validated paid fixture")
 return d
func load_flow_checks(slot: String) -> void:
 var paid: RepairDomain = paid_fixture()
 var offered := RepairDomain.new()
 offered.restore(paid.snapshot())
 offered.make_offer("Loaded offer")
 var active := RepairDomain.new()
 active.restore(offered.snapshot())
 active.accept_offer()
 game.session.domain.restore(active.snapshot())
 game._on_session_changed()
 game.customer.talk = true
 game.enter_repair_workspace()
 check(RepairSave.save_slot(slot, paid.snapshot()).get("ok", false), "paid fixture persisted in actual isolated slot")
 game.hud.load_requested.emit()
 check(not game.workspace.active and not game.inspection and game.customer_going_out and game.session.domain.order.get("phase") == "complete", "loaded paid terminal closes active workspace and exits customer")
 var entrance: Vector3 = game.navigation.nearest_reachable(game.environment.entrance, game.customer.position)
 clear_player()
 var reached_exit: bool = false
 for i in range(1800):
  await physics_frame
  if not game.customer_going_out:
   reached_exit = game.customer.position.distance_to(entrance) < 0.18
   break
 check(reached_exit, "paid load customer physically exits to the entrance")
 check(await wait_offscreen(), "paid load begins cooldown only after physical exit")
 var terminal_id: String = str(game.session.domain.order.get("id", ""))
 check(game.session.domain.order.get("phase") == "complete" and game.session.domain.next_order_id == 2, "paid load leaves terminal order intact without an immediate repeat")
 await cooldown_then_return("loaded paid order", terminal_id)
 var revenue_count: int = 0
 for entry in game.session.domain.ledger:
  if entry.get("kind") == "revenue": revenue_count += 1
 check(game.session.domain.cash == 152700 and game.session.domain.inventory[RepairDomain.BATTERY_ID] == 0 and revenue_count == 1 and game.session.domain.order.get("id") == offered.order.get("id"), "paid history retained once and unique next offer created")
 var stable_next_id: int = game.session.domain.next_order_id
 await frames(40)
 check(game.session.domain.next_order_id == stable_next_id, "terminal load cannot duplicate next offer")
 game.session.domain.restore(active.snapshot())
 game._on_session_changed()
 game.enter_repair_workspace()
 check(RepairSave.save_slot(slot, offered.snapshot()).get("ok", false), "offered fixture persisted")
 game.hud.load_requested.emit()
 check(not game.workspace.active and not game.inspection and game.hud.offer_card.visible and game.hud.accept_button.visible, "offered load exits repair and exposes accept UI")
 # A valid active view must survive loading while the old physical exit intent exists.
 game.player.position = game.navigation.nearest_reachable(game.environment.entrance, game.customer.position)
 game._send_customer_out()
 game.session.domain.restore(active.snapshot())
 game._on_session_changed()
 game.enter_repair_workspace()
 check(game.customer_going_out and game.workspace.active, "active view starts with previous exit intent")
 check(RepairSave.save_slot(slot, active.snapshot()).get("ok", false), "active fixture persisted")
 game.hud.load_requested.emit()
 check(game.workspace.active and not game.customer_going_out and game.customer_reentering, "active load preserves valid view and routes old exiting customer back")
 game.exit_repair_workspace()
 clear_player()
 check(await wait_talk(), "active load physically returns customer to counter")
 check(game.session.domain.snapshot() == active.snapshot(), "active return creates no new offer or money mutation")
 # Offered snapshots also revoke an old exit route.
 game._send_customer_out()
 check(RepairSave.save_slot(slot, offered.snapshot()).get("ok", false), "offered return fixture persisted")
 game.hud.load_requested.emit()
 check(not game.customer_going_out and await wait_talk() and game.session.domain.snapshot() == offered.snapshot(), "offered load cancels exit without duplicate offers")
 var before: Dictionary = game.session.domain.snapshot()
 var flow_before: Array = [game.customer_going_out, game.customer_reentering, game.customer.talk]
 game.session.save_slot = "isolated_missing_" + str(Time.get_ticks_usec())
 game.hud.load_requested.emit()
 check(game.session.domain.snapshot() == before and [game.customer_going_out, game.customer_reentering, game.customer.talk] == flow_before, "failed missing-slot load leaves order and physical customer flow intact")
 game.session.save_slot = slot
func run() -> void:
 game = load("res://scenes/main.tscn").instantiate()
 game.configure_test_mode("routes_" + str(Time.get_ticks_usec()))
 root.add_child(game)
 for i in range(300):
  await process_frame
  if game.ready_for_play: break
 check(game.ready_for_play, "scene ready")
 var actual_slot: String = game.session.save_slot
 check(actual_slot.begins_with("isolated_") and actual_slot != "profile", "unique actual isolated save slot")
 check(not game.customer_waiting_offscreen and not game.customer_going_out and game.customer_cooldown_seconds == 0.0 and game.customer.visual.visible, "fresh empty game keeps its initial customer available without cooldown")
 var empty_snapshot: Dictionary = game.session.domain.snapshot()
 var fresh_flow: Array = [game.customer_going_out, game.customer_reentering, game.customer_waiting_offscreen, game.customer.talk]
 game.session.save_slot = "isolated_missing_" + str(Time.get_ticks_usec())
 game.hud.load_requested.emit()
 check(game.session.domain.snapshot() == empty_snapshot and not game.session.write_blocked and [game.customer_going_out, game.customer_reentering, game.customer_waiting_offscreen, game.customer.talk] == fresh_flow, "missing manual load preserves fresh empty state and customer availability")
 game.session.save_slot = actual_slot
 game.hud.new_game_requested.emit()
 check(game.session.domain.order.is_empty() and not game.session.write_blocked and not game.customer_waiting_offscreen and game.customer_cooldown_seconds == 0.0 and game.customer.visual.visible, "explicit new game preserves initial customer availability")
 game.player.set_physics_process(false)
 game.player.route_points.clear()
 # Keep the production actor speed and waypoint tolerance.
 game.customer.speed = 1.25
 game.player.position = game.customer_destination
 game._reroute_customer()
 check(game.customer.route_points.is_empty() and not game.customer.talk, "counter blocked empties route")
 await frames(70)
 check(game.customer.route_points.is_empty() and game.session.domain.order.is_empty(), "blocked counter creates no premature offer")
 var retry_before: float = game.customer_retry_seconds
 paused = true
 for i in range(8): await process_frame
 check(is_equal_approx(game.customer_retry_seconds, retry_before), "route retry freezes while paused")
 paused = false
 game.inspection = true
 retry_before = game.customer_retry_seconds
 await frames(30)
 check(is_equal_approx(game.customer_retry_seconds, retry_before), "route retry freezes during inspection")
 game.inspection = false
 clear_player()
 check(await wait_talk(), "counter clears: actual actor reaches counter")
 check(game.customer.position.distance_to(game.customer_destination) < 0.16 and game.session.domain.order.get("phase") == "offered", "physical counter arrival creates offer")
 var first_id: String = game.session.domain.order.get("id", "")
 var next_id: int = game.session.domain.next_order_id
 await frames(60)
 check(game.session.domain.next_order_id == next_id, "talking does not duplicate offer")
 var entrance_goal: Vector3 = game.navigation.nearest_reachable(game.environment.entrance, game.customer.position)
 game.player.position = entrance_goal
 game.hud.offer_declined.emit()
 check(game.customer_going_out and game.customer.route_points.is_empty(), "blocked entrance preserves exit intent")
 await frames(70)
 check(game.customer_going_out and not game.customer.talk and game.session.domain.order.get("phase") == "declined", "blocked exit cannot start next customer")
 clear_player()
 var observed_exit: bool = false
 for i in range(1800):
  await physics_frame
  if not game.customer_going_out:
   observed_exit = game.customer.position.distance_to(entrance_goal) < 0.18
   break
 check(observed_exit, "actual actor reaches entrance after player clears")
 check(await wait_offscreen(), "terminal customer starts cooldown only after physical exit")
 var declined_id: String = str(game.session.domain.order.get("id", ""))
 check(game.session.domain.order.get("phase") == "declined" and game.session.domain.next_order_id == next_id, "declined terminal state waits without creating a repeat offer")
 await cooldown_then_return("declined customer", declined_id)
 check(game.customer.position.distance_to(game.customer_destination) < 0.16 and game.session.domain.order.get("phase") == "offered" and game.session.domain.order.get("id") != first_id, "return arrival creates next unique offer")
 next_id = game.session.domain.next_order_id
 await frames(60)
 check(game.session.domain.next_order_id == next_id, "second offer issued once")
 await load_flow_checks(actual_slot)
 game.queue_free()
 await process_frame
 await process_frame
 for file in DirAccess.get_files_at(RepairSave.SAVE_DIR):
  if file.begins_with(actual_slot + ".json"): DirAccess.remove_absolute(RepairSave.SAVE_DIR.path_join(file))
 print("CUSTOMER ROUTE CHECKS: %d passed, %d failed" % [checks-failures, failures])
 quit(1 if failures else 0)
