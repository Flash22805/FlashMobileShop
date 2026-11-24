class_name RepairController
extends Node

signal state_changed
signal supplier_changed
signal feedback(message_key: String)
signal order_issued
signal order_selection_will_change

var domain: RepairDomain = RepairDomain.new()
var save_slot: String = "profile"
var isolated: bool = false
var pending_action: Dictionary = {}
var last_save_ok: bool = true
var write_blocked: bool = false
var delivery_clock: SupplyClock = SupplyClock.new()
var _focused: bool = true
var _clock_was_active: bool = false
var _deferred_delivery_ms: int = 0
var _clock_since_save_ms: int = 0
var _clock_dirty: bool = false
var _queue_fixture_enabled: bool = false
var _queue_fixture_writer: Callable
var _queue_fixture_reader: Callable

func _ready() -> void:
 set_process(true)
 delivery_clock.reset(Time.get_ticks_msec())

func _process(_delta: float) -> void:
 _sample_delivery_clock(Time.get_ticks_msec(), _focused and not get_tree().paused)

func _notification(what: int) -> void:
 if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PAUSED]:
  var active_before: bool = _clock_was_active
  _sample_delivery_clock(Time.get_ticks_msec(), active_before)
  _focused = false if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] else _focused
  _clock_was_active = false
  _flush_delivery_clock(true)
 elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_UNPAUSED]:
  if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]: _focused = true
  delivery_clock.set_baseline(Time.get_ticks_msec())
  _clock_was_active = false

func _exit_tree() -> void:
 var active_before: bool = _clock_was_active
 _sample_delivery_clock(Time.get_ticks_msec(), active_before)
 _clock_was_active = false
 pending_action.clear()
 _flush_delivery_clock(true)

func start(slot: String = "profile", fresh: bool = false) -> void:
 save_slot = ("isolated_" + slot.left(23)) if fresh else slot
 isolated = fresh
 pending_action.clear()
 last_save_ok = true
 write_blocked = false
 _deferred_delivery_ms = 0
 _clock_since_save_ms = 0
 _clock_dirty = false
 _queue_fixture_enabled = false
 _queue_fixture_writer = Callable()
 _queue_fixture_reader = Callable()
 _focused = true
 _clock_was_active = false
 delivery_clock.reset(Time.get_ticks_msec())
 domain = RepairDomain.new()
 if not fresh:
  var loaded: Dictionary = RepairSave.load_slot(save_slot)
  if bool(loaded.get("ok", false)):
   if domain.restore(loaded["data"]):
    if bool(loaded.get("recovered", false)): feedback.emit("save_recovered")
   else:
    last_save_ok = false
    write_blocked = true
    feedback.emit("save_corrupt")
  elif not bool(loaded.get("not_found", false)):
   last_save_ok = false
   write_blocked = true
   feedback.emit("save_corrupt")
 state_changed.emit()

func is_queue_adapter() -> bool:
 return domain is QueueRuntime

func presentation_snapshot() -> Dictionary:
 if domain is QueueRuntime:
  return (domain as QueueRuntime).presentation_snapshot()
 return domain.snapshot()

func enable_queue_fixture(snapshot: Dictionary, writer: Callable, reader: Callable = Callable()) -> bool:
 if not isolated or not save_slot.begins_with("isolated_") or not writer.is_valid() or not pending_action.is_empty():
  feedback.emit("queue_storage_disabled")
  return false
 var candidate := QueueRuntime.new()
 if not candidate.restore(snapshot):
  feedback.emit("save_corrupt")
  return false
 var initial_write: Variant = writer.call(candidate.snapshot())
 if typeof(initial_write) != TYPE_DICTIONARY or not bool(initial_write.get("ok", false)):
  last_save_ok = false
  feedback.emit("save_failed")
  return false
 domain = candidate
 _queue_fixture_writer = writer
 _queue_fixture_reader = reader
 _queue_fixture_enabled = true
 write_blocked = false
 last_save_ok = true
 _deferred_delivery_ms = 0
 _clock_since_save_ms = 0
 _clock_dirty = false
 delivery_clock.reset(Time.get_ticks_msec())
 _clock_was_active = false
 state_changed.emit()
 supplier_changed.emit()
 return true

func select_order(order_id: String) -> bool:
 if not domain is QueueRuntime:
  feedback.emit("queue_selection_failed")
  return false
 var queue: QueueRuntime = domain as QueueRuntime
 if not queue.can_select_order(order_id):
  feedback.emit("queue_selection_failed")
  return false
 if not _queue_storage_ready():
  last_save_ok = false
  feedback.emit("queue_storage_disabled")
  return false
 if queue.selected_order_id == order_id:
  return true
 order_selection_will_change.emit()
 if not pending_action.is_empty():
  cancel_pending()
 var active: bool = _focused and (not is_inside_tree() or not get_tree().paused)
 _sample_delivery_clock(Time.get_ticks_msec(), active)
 _flush_delivery_clock(true)
 if not queue.select_order(order_id):
  feedback.emit("queue_selection_failed")
  return false
 _changed_and_save()
 if last_save_ok:
  feedback.emit("queue_selected")
 return true

func accept_offer() -> bool:
 var offer_id: String = (domain as QueueRuntime).incoming_order_id if domain is QueueRuntime else str(domain.order.get("id", ""))
 return accept_offer_for(offer_id)

func accept_offer_for(order_id: String) -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 if order_id.is_empty():
  feedback.emit("wrong_order")
  return false
 if domain is QueueRuntime:
  var offer_error: String = (domain as QueueRuntime).can_accept_offer(order_id)
  if not offer_error.is_empty():
   feedback.emit(offer_error)
   return false
 elif str(domain.order.get("id", "")) != order_id or str(domain.order.get("phase", "")) != "offered":
  feedback.emit("wrong_order")
  return false
 if not domain.accept_offer():
  feedback.emit("wrong_order")
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_accepted")
 return true

func decline_offer() -> bool:
 var offer_id: String = (domain as QueueRuntime).incoming_order_id if domain is QueueRuntime else str(domain.order.get("id", ""))
 return decline_offer_for(offer_id)

func decline_offer_for(order_id: String) -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 if domain is QueueRuntime:
  if (domain as QueueRuntime).incoming_order_id != order_id or order_id.is_empty():
   feedback.emit("wrong_order")
   return false
 elif str(domain.order.get("id", "")) != order_id or str(domain.order.get("phase", "")) != "offered":
  feedback.emit("wrong_order")
  return false
 if not domain.decline_offer(): return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_declined")
 return true

func create_offer(customer_name: String) -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 if not domain.make_offer(customer_name): return false
 _changed_and_save()
 return true

func buy_battery() -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 var error: String = domain.buy_battery()
 if not error.is_empty():
  feedback.emit(error)
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("part_purchased")
 return true

func available_stock() -> int:
 return domain.available_stock()

func reserved_for(order_id: String) -> bool:
 return domain.reserved_for(order_id)

func place_supply_order(request_id: String, quantity: Variant) -> Dictionary:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return {"ok": false, "error": "queue_storage_disabled", "supply_id": ""}
 if not pending_action.is_empty():
  feedback.emit("action_busy")
  return {"ok": false, "error": "action_busy", "supply_id": ""}
 if write_blocked:
  last_save_ok = false
  feedback.emit("save_failed")
  return {"ok": false, "error": "save_blocked", "supply_id": ""}
 var next_supply_id_before: int = domain.next_supply_id
 var result: Dictionary = domain.place_supply_order(request_id, quantity)
 if not bool(result.get("ok", false)):
  feedback.emit(str(result.get("error", "invalid_supply_order")))
  return result
 if domain.next_supply_id != next_supply_id_before:
  delivery_clock.reset(Time.get_ticks_msec())
  _clock_was_active = false
 _supplier_changed_and_save()
 return result

func can_apply_parcel(supply_id: String, action: String, payload: Dictionary = {}) -> String:
 return domain.can_apply_parcel(supply_id, action, payload)

func apply_parcel_action(supply_id: String, action: String, payload: Dictionary = {}) -> String:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return "queue_storage_disabled"
 if not pending_action.is_empty():
  feedback.emit("action_busy")
  return "action_busy"
 if write_blocked:
  last_save_ok = false
  feedback.emit("save_failed")
  return "save_blocked"
 var error: String = domain.apply_parcel_action(supply_id, action, payload)
 if not error.is_empty():
  feedback.emit(error)
  return error
 _supplier_changed_and_save()
 return ""

func advance_delivery(elapsed_ms: Variant) -> String:
 if not _queue_storage_ready():
  return "queue_storage_disabled"
 if not InventoryDomain.elapsed_valid(elapsed_ms):
  return "invalid_elapsed"
 var elapsed: int = int(elapsed_ms)
 if elapsed == 0:
  return ""
 if not pending_action.is_empty():
  _deferred_delivery_ms += elapsed
  return ""
 _apply_delivery_elapsed(elapsed, true, false)
 return ""

func _supplier_changed_and_save() -> void:
 if write_blocked:
  last_save_ok = false
  supplier_changed.emit()
  feedback.emit("save_failed")
  return
 var result: Dictionary = _write_snapshot()
 _record_save_result(result)
 supplier_changed.emit()
 if not last_save_ok:
  feedback.emit("save_failed")

func prepare_action(action: String, payload: Dictionary) -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 if not pending_action.is_empty():
  feedback.emit("action_busy")
  return false
 var error: String = domain.can_apply(action, payload)
 if not error.is_empty():
  domain.record_rejection(error, action)
  if error != "no_order": _changed_and_save()
  if last_save_ok: feedback.emit(error)
  return false
 pending_action = {"action": action, "payload": payload.duplicate(true), "state": domain.snapshot(), "order_id": _current_action_order_id()}
 return true

func commit_pending() -> bool:
 if pending_action.is_empty(): return false
 if pending_action["order_id"] != _current_action_order_id() or pending_action["state"] != domain.snapshot():
  pending_action.clear()
  _flush_delivery_clock(true)
  feedback.emit("action_interrupted")
  return false
 var action: String = str(pending_action["action"])
 var payload: Dictionary = pending_action["payload"]
 pending_action.clear()
 if not domain.apply_action(action, payload):
  _flush_delivery_clock(true)
  feedback.emit("action_interrupted")
  return false
 _apply_delivery_elapsed(_take_deferred_delivery_ms(), false, false)
 _changed_and_save()
 if not last_save_ok: return true
 if action == "quality_test" and str(domain.order.get("phase", "")) == "rework":
  feedback.emit("quality_failed")
 elif action == "quality_test":
  feedback.emit("quality_passed")
 elif action == "rework_flex":
  feedback.emit("rework_complete")
 else:
  feedback.emit("action_committed")
 return true

func cancel_pending() -> void:
 pending_action.clear()
 _flush_delivery_clock(true)

func perform(action: String, payload: Dictionary = {}) -> bool:
 if not prepare_action(action, payload): return false
 return commit_pending()

func issue_order() -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 if not pending_action.is_empty():
  feedback.emit("action_busy")
  return false
 var error: String = domain.can_apply("issue")
 if not error.is_empty():
  if error != "no_order": domain.record_rejection(error, "issue")
  feedback.emit(error)
  return false
 if not domain.apply_action("issue"):
  feedback.emit("action_interrupted")
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("payment_received")
 order_issued.emit()
 return true

func cancel_order(order_id: String = "") -> bool:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return false
 var target_id: String = order_id
 if domain is QueueRuntime:
  if target_id.is_empty(): target_id = (domain as QueueRuntime).selected_order_id
  var target: Dictionary = (domain as QueueRuntime).record_for(target_id)
  if target.is_empty() or str(target["repair"].get("phase", "")) in QueueRuntime.TERMINAL_PHASES:
   feedback.emit("wrong_order")
   return false
  if int(target.get("intake_id", 0)) > 0 and target_id != (domain as QueueRuntime).selected_order_id:
   feedback.emit("wrong_order")
   return false
  if int(target.get("intake_id", 0)) > 0:
   order_selection_will_change.emit()
  if not pending_action.is_empty(): cancel_pending()
 else:
  cancel_pending()
 var cancelled: bool = (domain as QueueRuntime).cancel_order_for(target_id) if domain is QueueRuntime else domain.cancel_order()
 if not cancelled:
  feedback.emit("wrong_order")
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_cancelled")
 return true

func update_setting(key: String, value: Variant) -> void:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return
 if domain.set_setting(key, value): _changed_and_save()

func save_manual() -> bool:
 var paused: bool = is_inside_tree() and get_tree().paused
 _sample_delivery_clock(Time.get_ticks_msec(), _focused and not paused)
 if write_blocked:
  last_save_ok = false
  _emit_save_feedback_without_rebuild()
  feedback.emit("save_failed")
  return false
 if is_queue_adapter() and not _queue_storage_ready():
  last_save_ok = false
  feedback.emit("queue_storage_disabled")
  return false
 var result: Dictionary = _write_snapshot()
 _record_save_result(result)
 if pending_action.is_empty(): state_changed.emit()
 else: supplier_changed.emit()
 feedback.emit("saved" if last_save_ok else "save_failed")
 return last_save_ok

func load_manual() -> bool:
 if is_queue_adapter():
  return _load_queue_fixture()
 var loaded: Dictionary = RepairSave.load_slot(save_slot)
 if not bool(loaded.get("ok", false)):
  last_save_ok = false
  if not bool(loaded.get("not_found", false)):
   _block_writes_on_incompatible_save(loaded)
  state_changed.emit()
  feedback.emit("save_not_found" if bool(loaded.get("not_found", false)) else "save_corrupt")
  return false
 if not domain.restore(loaded["data"]):
  last_save_ok = false
  write_blocked = true
  state_changed.emit()
  feedback.emit("save_corrupt")
  return false
 pending_action.clear()
 _deferred_delivery_ms = 0
 _clock_since_save_ms = 0
 _clock_dirty = false
 delivery_clock.reset(Time.get_ticks_msec())
 _clock_was_active = false
 last_save_ok = true
 write_blocked = false
 state_changed.emit()
 feedback.emit("save_recovered" if bool(loaded.get("recovered", false)) else "loaded")
 return true

func new_game() -> void:
 if not _queue_storage_ready():
  feedback.emit("queue_storage_disabled")
  return
 pending_action.clear()
 _deferred_delivery_ms = 0
 _clock_since_save_ms = 0
 _clock_dirty = false
 delivery_clock.reset(Time.get_ticks_msec())
 _clock_was_active = false
 domain = QueueRuntime.new() if is_queue_adapter() else RepairDomain.new()
 write_blocked = false
 _changed_and_save(true)
 if last_save_ok: feedback.emit("new_game_started")

func _changed_and_save(explicit_reset: bool = false) -> void:
 if write_blocked and not explicit_reset:
  last_save_ok = false
  state_changed.emit()
  supplier_changed.emit()
  feedback.emit("save_failed")
  return
 var result: Dictionary = _write_snapshot(explicit_reset)
 _record_save_result(result)
 state_changed.emit()
 supplier_changed.emit()
 if not last_save_ok:
  feedback.emit("save_failed")

func _write_snapshot(explicit_reset: bool = false) -> Dictionary:
 if domain is QueueRuntime:
  if not _queue_storage_ready():
   return {"ok": false, "error": "queue_storage_disabled"}
  var snapshot: Dictionary = domain.snapshot()
  var validation: String = QueueSnapshot.validate_snapshot(snapshot)
  if not validation.is_empty():
   return {"ok": false, "error": validation}
  var result: Variant = _queue_fixture_writer.call(snapshot)
  if typeof(result) == TYPE_DICTIONARY:
   return result
  return {"ok": false, "error": "queue_storage_disabled"}
 return RepairSave.save_slot(save_slot, domain.snapshot(), explicit_reset)

func _record_save_result(result: Dictionary) -> void:
 last_save_ok = bool(result.get("ok", false))
 _block_writes_on_incompatible_save(result)
 if last_save_ok:
  _clock_since_save_ms = 0
  _clock_dirty = false

func _emit_save_feedback_without_rebuild() -> void:
 supplier_changed.emit()

func _block_writes_on_incompatible_save(result: Dictionary) -> void:
 var error: String = str(result.get("error", ""))
 if error in ["unsupported_version", "invalid_legacy_save", "no_valid_save", "corrupt_evidence_failed"]:
  write_blocked = true

func _sample_delivery_clock(now_msec: int, active: bool) -> void:
 var elapsed: int = delivery_clock.sample(now_msec, active)
 _clock_was_active = active
 if elapsed <= 0:
  return
 if not pending_action.is_empty():
  _deferred_delivery_ms += elapsed
  return
 _apply_delivery_elapsed(elapsed, true, false)

func _flush_delivery_clock(force_save: bool) -> void:
 if not pending_action.is_empty():
  return
 var elapsed: int = _take_deferred_delivery_ms()
 var changed: bool = _apply_delivery_elapsed(elapsed, false, false)
 if changed and (force_save or _clock_since_save_ms >= 5000):
  _persist_clock_checkpoint()
 elif force_save and _clock_dirty:
  _persist_clock_checkpoint()

func _take_deferred_delivery_ms() -> int:
 var elapsed: int = _deferred_delivery_ms
 _deferred_delivery_ms = 0
 return elapsed

func _apply_delivery_elapsed(elapsed_ms: int, persist: bool, force_save: bool) -> bool:
 if domain is QueueRuntime and not _queue_storage_ready():
  return false
 if elapsed_ms <= 0:
  return false
 var active_supply: Dictionary = {}
 for supply in domain.supplies:
  if str(supply.get("phase", "")) == "in_transit":
   active_supply = supply
   break
 if active_supply.is_empty():
  return false
 var original_remaining: int = int(active_supply.get("remaining_ms", 0))
 var elapsed_left: int = elapsed_ms
 while elapsed_left > 0:
  var step_ms: int = mini(elapsed_left, 30000)
  var error: String = domain.advance_delivery(step_ms)
  if not error.is_empty():
   return false
  elapsed_left -= step_ms
  if str(active_supply.get("phase", "")) != "in_transit":
   break
 if int(active_supply.get("remaining_ms", original_remaining)) == original_remaining:
  return false
 var credited_elapsed: int = mini(elapsed_ms, original_remaining)
 _clock_since_save_ms += credited_elapsed
 _clock_dirty = true
 var arrived: bool = str(active_supply.get("phase", "")) == "arrived"
 if persist and (arrived or force_save or _clock_since_save_ms >= 5000):
  _persist_clock_checkpoint()
 return true

func _persist_clock_checkpoint() -> void:
 if write_blocked:
  last_save_ok = false
  supplier_changed.emit()
  feedback.emit("save_failed")
  return
 var result: Dictionary = _write_snapshot()
 _record_save_result(result)
 supplier_changed.emit()
 if not last_save_ok:
  feedback.emit("save_failed")

func _queue_storage_ready() -> bool:
 if not domain is QueueRuntime:
  return true
 return _queue_fixture_enabled and isolated and save_slot.begins_with("isolated_") and _queue_fixture_writer.is_valid()

func _current_action_order_id() -> String:
 if domain is QueueRuntime:
  return (domain as QueueRuntime).selected_order_id
 return str(domain.order.get("id", ""))

func _load_queue_fixture() -> bool:
 if not _queue_storage_ready() or not _queue_fixture_reader.is_valid():
  last_save_ok = false
  feedback.emit("queue_storage_disabled")
  return false
 var loaded: Variant = _queue_fixture_reader.call()
 if typeof(loaded) != TYPE_DICTIONARY or not bool(loaded.get("ok", false)) or typeof(loaded.get("data")) != TYPE_DICTIONARY:
  last_save_ok = false
  feedback.emit("save_not_found" if typeof(loaded) == TYPE_DICTIONARY and bool(loaded.get("not_found", false)) else "save_corrupt")
  return false
 var candidate := QueueRuntime.new()
 if not candidate.restore(loaded["data"]):
  last_save_ok = false
  feedback.emit("save_corrupt")
  return false
 domain = candidate
 pending_action.clear()
 _deferred_delivery_ms = 0
 _clock_since_save_ms = 0
 _clock_dirty = false
 delivery_clock.reset(Time.get_ticks_msec())
 _clock_was_active = false
 last_save_ok = true
 write_blocked = false
 state_changed.emit()
 feedback.emit("loaded")
 return true
