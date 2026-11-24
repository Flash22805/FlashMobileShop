class_name RepairController
extends Node

signal state_changed
signal feedback(message_key: String)
signal order_issued

var domain: RepairDomain = RepairDomain.new()
var save_slot: String = "profile"
var isolated: bool = false
var pending_action: Dictionary = {}
var last_save_ok: bool = true
var write_blocked: bool = false

func start(slot: String = "profile", fresh: bool = false) -> void:
 save_slot = ("isolated_" + slot.left(23)) if fresh else slot
 isolated = fresh
 pending_action.clear()
 last_save_ok = true
 write_blocked = false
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
   _block_writes_on_incompatible_save(loaded)
   feedback.emit("save_corrupt")
 state_changed.emit()

func accept_offer() -> bool:
 if not domain.accept_offer():
  feedback.emit("wrong_order")
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_accepted")
 return true

func decline_offer() -> bool:
 if not domain.decline_offer(): return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_declined")
 return true

func create_offer(customer_name: String) -> bool:
 if not domain.make_offer(customer_name): return false
 _changed_and_save()
 return true

func buy_battery() -> bool:
 var error: String = domain.buy_battery()
 if not error.is_empty():
  feedback.emit(error)
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("part_purchased")
 return true

func prepare_action(action: String, payload: Dictionary) -> bool:
 if not pending_action.is_empty():
  feedback.emit("action_busy")
  return false
 var error: String = domain.can_apply(action, payload)
 if not error.is_empty():
  domain.record_rejection(error, action)
  if error != "no_order": _changed_and_save()
  if last_save_ok: feedback.emit(error)
  return false
 pending_action = {"action": action, "payload": payload.duplicate(true), "state": domain.snapshot()}
 return true

func commit_pending() -> bool:
 if pending_action.is_empty(): return false
 if pending_action["state"] != domain.snapshot():
  pending_action.clear()
  feedback.emit("action_interrupted")
  return false
 var action: String = str(pending_action["action"])
 var payload: Dictionary = pending_action["payload"]
 pending_action.clear()
 if not domain.apply_action(action, payload):
  feedback.emit("action_interrupted")
  return false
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

func perform(action: String, payload: Dictionary = {}) -> bool:
 if not prepare_action(action, payload): return false
 return commit_pending()

func issue_order() -> bool:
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

func cancel_order() -> bool:
 cancel_pending()
 if not domain.cancel_order():
  feedback.emit("wrong_order")
  return false
 _changed_and_save()
 if last_save_ok: feedback.emit("order_cancelled")
 return true

func update_setting(key: String, value: Variant) -> void:
 if domain.set_setting(key, value): _changed_and_save()

func save_manual() -> bool:
 if write_blocked:
  last_save_ok = false
  state_changed.emit()
  feedback.emit("save_failed")
  return false
 var result: Dictionary = RepairSave.save_slot(save_slot, domain.snapshot())
 last_save_ok = bool(result.get("ok", false))
 _block_writes_on_incompatible_save(result)
 state_changed.emit()
 feedback.emit("saved" if last_save_ok else "save_failed")
 return last_save_ok

func load_manual() -> bool:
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
 cancel_pending()
 last_save_ok = true
 write_blocked = false
 state_changed.emit()
 feedback.emit("save_recovered" if bool(loaded.get("recovered", false)) else "loaded")
 return true

func new_game() -> void:
 cancel_pending()
 domain = RepairDomain.new()
 write_blocked = false
 _changed_and_save(true)
 if last_save_ok: feedback.emit("new_game_started")

func _changed_and_save(explicit_reset: bool = false) -> void:
 if write_blocked and not explicit_reset:
  last_save_ok = false
  state_changed.emit()
  feedback.emit("save_failed")
  return
 var result: Dictionary = RepairSave.save_slot(save_slot, domain.snapshot(), explicit_reset)
 last_save_ok = bool(result.get("ok", false))
 _block_writes_on_incompatible_save(result)
 state_changed.emit()
 if not last_save_ok:
  feedback.emit("save_failed")

func _block_writes_on_incompatible_save(result: Dictionary) -> void:
 var error: String = str(result.get("error", ""))
 if error in ["unsupported_version", "invalid_legacy_save", "no_valid_save", "corrupt_evidence_failed"]:
  write_blocked = true
