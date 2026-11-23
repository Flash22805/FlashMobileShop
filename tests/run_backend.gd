extends SceneTree
var checks: int = 0
var failures: int = 0
var slots: Array[String] = []
var messages: Array[String] = []
var states: Array[Dictionary] = []
const D = preload("res://scripts/repair_domain.gd")
const S = preload("res://scripts/repair_save.gd")
const C = preload("res://scripts/repair_controller.gd")

func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL: ", label)

func stable(d: RepairDomain, label: String) -> void:
 var snap: Dictionary = d.snapshot()
 states.append(snap)
 check(D.validate_snapshot(snap) == "", label + " semantic " + D.validate_snapshot(snap))
 var parsed: Variant = JSON.parse_string(JSON.stringify(snap))
 var clone: RepairDomain = D.new()
 check(clone.restore(parsed) and clone.snapshot() == snap, label + " JSON roundtrip")
 var cancelled: RepairDomain = D.new()
 cancelled.restore(snap)
 if cancelled.cancel_order(): check(D.validate_snapshot(cancelled.snapshot()) == "", label + " cancellation validates")

func step(d: RepairDomain, action: String, payload: Dictionary = {}) -> void:
 check(d.apply_action(action, payload), "apply " + action + " at " + str(d.order.get("phase")))
 stable(d, action)

func meter() -> Dictionary: return {"tool": "meter", "target": "phone"}
func cover(target: String) -> Dictionary: return {"tool": "plastic_pick", "part": "back_cover", "target": target}
func flex(target: String) -> Dictionary: return {"tool": "spudger", "part": "flex_cable", "target": target}
func screw(i: Variant, target: String) -> Dictionary: return {"tool": "ph000", "index": i, "rotation": TAU, "target": target}
func battery(target: String = "phone") -> Dictionary: return {"tool": "tweezers", "part": "replacement_battery", "family": D.FAMILY_ID, "target": target}

func opened(d: RepairDomain) -> void:
 check(d.make_offer("Customer"), "offer")
 stable(d, "offered")
 check(d.accept_offer(), "accept")
 stable(d, "diagnose")
 check(not d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"}), "order enforced")
 check(not d.apply_action("diagnose", {"tool":"meter", "target":"tray"}), "diagnostic target")
 step(d, "diagnose", meter())
 check(not d.apply_action("remove_cover", {"tool":"ph000", "part":"back_cover", "target":"tray"}), "cover wrong tool")
 step(d, "remove_cover", cover("tray"))
 for bad in [true, false, "0", 0.25, -1, 8, NAN, INF, null]:
  check(not d.apply_action("remove_screw", screw(bad, "tray")), "invalid index " + str(bad))
 for bad in [true, "9", NAN, INF, -1, 0.2, null]:
  var payload: Dictionary = screw(0, "tray")
  payload["rotation"] = bad
  check(not d.apply_action("remove_screw", payload), "invalid rotation " + str(bad))
 for i in range(8):
  step(d, "remove_screw", screw(i, "tray"))
  check(not d.apply_action("remove_screw", screw(i, "tray")), "duplicate screw")
 step(d, "disconnect_flex", flex("tray"))
 step(d, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
 check(not d.apply_action("install_battery", battery()), "no spare")
 check(d.buy_battery() == "", "purchase")
 check(d.buy_battery() == "stock_owned", "duplicate buy")
 var wrong: Dictionary = battery()
 wrong["family"] = "other"
 check(not d.apply_action("install_battery", wrong), "wrong family")
 wrong = battery()
 wrong["part"] = "battery"
 check(not d.apply_action("install_battery", wrong), "wrong part")
 check(not d.apply_action("install_battery", battery("tray")), "wrong install target")
 step(d, "install_battery", battery())
 check(not d.apply_action("install_battery", battery()), "duplicate install")

func close_phone(d: RepairDomain) -> void:
 step(d, "connect_flex", flex("connector"))
 check(not d.apply_action("tighten_screw", screw(0, "tray")), "tighten wrong target")
 for bad in [true, "0", 0.1, INF, NAN, -1, 8]:
  check(not d.apply_action("tighten_screw", screw(bad, "phone")), "tighten invalid index")
 for i in range(8): step(d, "tighten_screw", screw(i, "phone"))
 step(d, "replace_cover", cover("phone"))
 check(not d.order["cover_removed"], "cover closed")

func reject(snap: Dictionary, label: String) -> void:
 check(D.validate_snapshot(snap) != "", "reject " + label)
 var d: RepairDomain = D.new()
 var before: Dictionary = d.snapshot()
 check(not d.restore(snap) and d.snapshot() == before, "restore atomic " + label)

func malformed(base: Dictionary) -> void:
 for key in ["version", "cash", "next_order_id"]:
  for bad in [true, false, "1", 1.25, NAN, INF, null, {}, []]:
   var snap: Dictionary = base.duplicate(true)
   snap[key] = bad
   reject(snap, key + "=" + str(bad))
 for key in base:
  var snap: Dictionary = base.duplicate(true)
  snap.erase(key)
  reject(snap, "missing " + key)
 for key in ["removed_screws", "tightened_screws", "quote", "damage", "mistakes", "quality_failures"]:
  for bad in [true, "1", 0.5, NAN, INF, null]:
   var snap: Dictionary = base.duplicate(true)
   snap["order"][key] = bad
   reject(snap, "job " + key)
 for key in ["cover_removed", "flex_connected", "battery_installed", "battery_removed", "qc_passed", "paid", "reworking"]:
  var snap: Dictionary = base.duplicate(true)
  snap["order"][key] = not snap["order"][key]
  reject(snap, "flip " + key)
 for key in ["amount", "balance", "item", "order_id", "kind"]:
  var snap: Dictionary = base.duplicate(true)
  snap["ledger"][-1][key] = "crafted"
  reject(snap, "ledger " + key)
 var snap: Dictionary = base.duplicate(true)
 snap["ledger"].pop_back()
 snap["cash"] -= D.REPAIR_QUOTE
 reject(snap, "missing paid revenue balanced")
 snap = base.duplicate(true)
 snap["ledger"].append(snap["ledger"][-1].duplicate())
 snap["cash"] += D.REPAIR_QUOTE
 snap["ledger"][-1]["balance"] = snap["cash"]
 reject(snap, "duplicate paid revenue balanced")
 for phase in ["issue", "quality", "complete", "tighten_screws", "rework"]:
  snap = D.new().snapshot()
  var initial: RepairDomain = D.new()
  initial.make_offer("Craft")
  snap = initial.snapshot()
  snap["order"]["phase"] = phase
  snap["order"]["qc_passed"] = phase in ["issue", "complete"]
  snap["order"]["paid"] = phase == "complete"
  reject(snap, "crafted phase " + phase)

func unique_slot(label: String) -> String:
 var slot: String = label + "_" + str(Time.get_ticks_usec())
 check(slot != "profile" and not slots.has(slot), "fixture unique and never profile")
 slots.append(slot)
 return slot
func path(slot: String) -> String: return S._path(slot)
func put(file_path: String, data: Dictionary) -> void:
 check(S._write_file(file_path, JSON.stringify(data)).get("ok", false), "fixture write")
func raw(file_path: String, bytes: PackedByteArray) -> void:
 var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
 f.store_buffer(bytes)
 f.close()
func load_is(slot: String, data: Dictionary, source: String) -> void:
 var result: Dictionary = S.load_slot(slot)
 check(result.get("ok", false) and result.get("data", {}) == data and result.get("source", "") == source, "recover " + source + " " + str(result.get("error", "")))

func persistence(base: Dictionary) -> void:
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(S.SAVE_DIR))
 var slot: String = unique_slot("roundtrip")
 check(S.save_slot(slot, base).get("ok", false), "first disk save")
 load_is(slot, base, "primary")
 var newer: Dictionary = base.duplicate(true)
 newer["settings"]["language"] = "en"
 check(S.save_slot(slot, newer).get("ok", false), "second disk save")
 load_is(slot, newer, "primary")
 check(S._read_snapshot(path(slot) + ".bak").get("data", {}) == base, "valid older backup")
 var bytes := PackedByteArray([255, 254, 0, 123, 128, 13, 10])
 raw(path(slot), bytes)
 load_is(slot, base, "backup")
 var evidence_found: bool = false
 for filename in DirAccess.get_files_at(ProjectSettings.globalize_path(S.SAVE_DIR)):
  if filename.begins_with(slot + ".json.corrupt."):
   evidence_found = FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(S.SAVE_DIR).path_join(filename)) == bytes
 check(evidence_found, "corrupt evidence exact bytes")
 for corrupt in [false, true]:
  slot = unique_slot("rollback")
  put(path(slot) + ".bak", base)
  put(path(slot) + ".rollback", newer)
  put(path(slot) + ".tmp", base)
  if corrupt: raw(path(slot), bytes)
  load_is(slot, newer, "rollback")
  check(S.save_slot(slot, newer).get("ok", false), "save after recovery")
 slot = unique_slot("save_recover")
 put(path(slot) + ".rollback", newer)
 put(path(slot) + ".bak", base)
 check(S.save_slot(slot, base).get("ok", false), "save recovers missing primary before overwrite")
 check(S._read_snapshot(path(slot) + ".bak").get("data", {}) == newer, "backup retains latest rollback")
 slot = unique_slot("first_temp")
 put(path(slot) + ".tmp", newer)
 load_is(slot, newer, "temporary")
 slot = unique_slot("both_corrupt")
 raw(path(slot), bytes)
 raw(path(slot) + ".bak", bytes)
 put(path(slot) + ".tmp", newer)
 check(not S.load_slot(slot).get("ok", false), "corrupt committed states do not promote uncommitted temp")
 slot = unique_slot("missing")
 check(S.load_slot(slot).get("not_found", false), "missing start")
 slot = unique_slot("bad_temp")
 raw(path(slot) + ".tmp", bytes)
 check(not S.load_slot(slot).get("ok", false), "bad first temp")
 for invalid in ["", "../profile", "a/b", "a.b", "a".repeat(33)]:
  check(not S.save_slot(invalid, base).get("ok", false), "invalid save slot")
  check(not S.load_slot(invalid).get("ok", false), "invalid load slot")
 slot = unique_slot("writefail")
 DirAccess.make_dir_absolute(path(slot) + ".tmp")
 raw(path(slot) + ".tmp/obstruction", PackedByteArray([1]))
 check(not S.save_slot(slot, base).get("ok", false), "write failure directory at temp")
 DirAccess.remove_absolute(path(slot) + ".tmp/obstruction")
 DirAccess.remove_absolute(path(slot) + ".tmp")
func extra_cases(base: Dictionary) -> void:
 var newer: Dictionary = base.duplicate(true)
 newer["settings"]["language"] = "en"
 for fields in [[".tmp"], [".bak.tmp", ".tmp"], [".bak", ".tmp"], [".rollback", ".bak", ".tmp"], [".rollback", ".bak"]]:
  var slot: String = unique_slot("crash_primary")
  put(path(slot), newer)
  for suffix in fields: put(path(slot) + suffix, base)
  load_is(slot, newer, "primary")
 var slot: String = unique_slot("first_restore")
 put(path(slot) + ".restore.tmp", base)
 load_is(slot, base, "temporary")
 slot = unique_slot("bad_rollback")
 raw(path(slot) + ".rollback", PackedByteArray([123]))
 put(path(slot) + ".bak", base)
 load_is(slot, base, "backup")
 slot = unique_slot("save_corrupt_primary")
 raw(path(slot), PackedByteArray([255, 0]))
 put(path(slot) + ".bak", base)
 check(S.save_slot(slot, newer).get("ok", false), "save with corrupt primary")
 check(S._read_snapshot(path(slot) + ".bak").get("data", {}) == base, "corrupt primary does not replace valid backup")
 for key in ["cash", "next_order_id"]:
  var bad: Dictionary = base.duplicate(true)
  bad[key] += 1
  reject(bad, "inconsistent " + key)
 for value in [true, "0", 0.5, -1, 2, INF, NAN]:
  var bad: Dictionary = base.duplicate(true)
  bad["inventory"][D.BATTERY_ID] = value
  reject(bad, "stock type/bounds")
 for key in ["amount", "balance"]:
  for value in [true, "1", 1.5, INF, NAN]:
   var bad: Dictionary = base.duplicate(true)
   bad["ledger"][0][key] = value
   reject(bad, "ledger number " + key)
 for key in ["kind", "item", "order_id", "amount", "balance"]:
  var bad: Dictionary = base.duplicate(true)
  bad["ledger"][0][key] = {"kind":"revenue", "item":"other", "order_id":"battery-1", "amount":-1, "balance":0}[key]
  reject(bad, "illegal cost " + key)
 var unpaid: Dictionary = base.duplicate(true)
 unpaid["ledger"] = []
 unpaid["cash"] = D.STARTING_CASH
 reject(unpaid, "battery without purchasing consuming revenue")
 var c: RepairController = C.new()
 c.feedback.connect(func(key: String): messages.append(key))
 c.start(unique_slot("controller_pay"))
 var qc: Dictionary = base.duplicate(true)
 qc["order"]["phase"] = "issue"
 qc["order"]["paid"] = false
 qc["ledger"].pop_back()
 qc["cash"] -= D.REPAIR_QUOTE
 check(c.domain.restore(qc), "controller QC setup")
 check(c.issue_order() and c.domain.cash == 152700, "controller payment")
 check(not c.issue_order() and c.domain.cash == 152700, "controller payment once")
 c.domain.restore(qc)
 c.save_slot = "../invalid"
 messages.clear()
 check(c.issue_order(), "payment commits with write error")
 check(not c.last_save_ok and messages[-1] == "save_failed", "payment cannot overwrite save failure")
 check(not c.issue_order() and c.domain.cash == 152700, "failed save cannot duplicate payment")
 c.free()

func controllers() -> void:
 var c: RepairController = C.new()
 c.feedback.connect(func(key: String): messages.append(key))
 var slot: String = unique_slot("controller")
 c.start(slot)
 check(c.create_offer("Controller"), "controller offer")
 check(c.accept_offer(), "controller accept")
 check(c.prepare_action("diagnose", meter()), "prepare")
 check(c.save_manual(), "save pending stores committed state")
 var loaded: Dictionary = S.load_slot(slot)
 check(loaded.get("data", {}).get("order", {}).get("phase") == "diagnose", "pending absent on disk")
 check(c.load_manual(), "manual load")
 check(not c.commit_pending(), "loaded pending cannot commit")
 check(c.prepare_action("diagnose", meter()), "prepare after load")
 c.cancel_pending()
 check(not c.commit_pending(), "cancelled pending cannot commit")
 check(c.prepare_action("diagnose", meter()), "prepare again")
 c.domain.set_setting("language", "en")
 check(not c.commit_pending(), "stale prepared snapshot rejected")
 check(c.prepare_action("diagnose", meter()), "prepare before cancel order")
 check(c.cancel_order() and not c.commit_pending(), "order cancellation invalidates pending")
 c.start("../invalid")
 messages.clear()
 check(c.create_offer("No disk"), "mutation despite save failure")
 check(not c.last_save_ok and messages[-1] == "save_failed", "persistent write failure")
 check(c.accept_offer(), "accept despite save failure")
 check(not c.last_save_ok and messages[-1] == "save_failed", "no success overwrites save failure")
 check(c.perform("diagnose", meter()), "commit despite save failure")
 check(not c.last_save_ok and messages[-1] == "save_failed", "commit feedback retains failure")
 check(not c.perform("remove_cover", {"tool":"bad"}), "invalid action failure")
 check(messages[-1] == "save_failed", "rejection autosave retains failure")
 c.new_game()
 check(messages[-1] == "save_failed" and not c.last_save_ok, "new game retains failure")
 c.start(unique_slot("fresh"), true)
 check(c.save_slot.begins_with("isolated_") and c.save_slot != "profile" and not slots.has(c.save_slot), "fresh fixture unique isolated slot")
 slots.append(c.save_slot)
 # Real project userdata is impossible: this miniature project has a custom userdata root.
 c.free()

func _initialize() -> void:
 var d: RepairDomain = D.new()
 stable(d, "new")
 check(d.buy_battery() == "", "purchase independent of order")
 stable(d, "standalone purchase")
 check(d.buy_battery() == "stock_owned", "standalone duplicate purchase")
 d.reset()
 check(not d.make_offer("  "), "empty customer")
 opened(d)
 close_phone(d)
 step(d, "quality_test", meter())
 var after_qc: RepairDomain = D.new()
 after_qc.restore(d.snapshot())
 check(after_qc.cancel_order(), "cancel after QC")
 stable(after_qc, "cancel after QC")
 check(not after_qc.apply_action("issue"), "cancelled QC cannot pay")
 step(d, "issue")
 check(d.cash == 152700 and d.inventory[D.BATTERY_ID] == 0, "normal 24 step economics")
 check(not d.apply_action("issue") and d.cash == 152700, "payment exactly once")
 malformed(d.snapshot())
 persistence(d.snapshot())
 extra_cases(d.snapshot())
 opened(d)
 close_phone(d)
 step(d, "quality_test", meter())
 step(d, "issue")
 check(d.cash == 155400, "two completed orders economics")
 check(d.make_offer("Decline") and d.decline_offer(), "decline order")
 stable(d, "declined")
 check(d.make_offer("Cancel") and d.cancel_order(), "cancel fresh")
 stable(d, "cancelled")
 var broken: RepairDomain = D.new()
 opened(broken)
 broken.record_rejection("wrong_tool", "connect_flex")
 stable(broken, "damage")
 close_phone(broken)
 step(broken, "quality_test", meter())
 check(broken.order["phase"] == "rework", "QC failure")
 check(not broken.apply_action("rework_flex", flex("connector")), "no flex access through cover")
 var before: Dictionary = broken.snapshot()
 step(broken, "remove_cover", cover("tray"))
 for i in range(8): step(broken, "remove_screw", screw(i, "tray"))
 check(not broken.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"}), "existing battery retained")
 step(broken, "disconnect_flex", flex("tray"))
 step(broken, "rework_flex", flex("connector"))
 for i in range(8): step(broken, "tighten_screw", screw(i, "phone"))
 step(broken, "replace_cover", cover("phone"))
 step(broken, "quality_test", meter())
 step(broken, "issue")
 check(broken.cash == 152700 and broken.inventory[D.BATTERY_ID] == 0, "rework consumes no second battery")
 check(broken.ledger.size() == before["ledger"].size() + 1, "rework only adds revenue")
 for snap in states:
  if snap["order"].is_empty(): continue
  var bad: Dictionary = snap.duplicate(true)
  bad["order"]["removed_screws"] = 256
  reject(bad, "mask range every phase")
 controllers()
 for file in DirAccess.get_files_at(S.SAVE_DIR):
  for slot in slots:
   if file.begins_with(slot + ".json"):
    DirAccess.remove_absolute(S.SAVE_DIR.path_join(file))
 print("BACKEND CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
 quit(1 if failures else 0)
