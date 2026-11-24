extends SceneTree

const D = preload("res://scripts/repair_domain.gd")
const Q = preload("res://scripts/queue_runtime.gd")
const S = preload("res://scripts/repair_save.gd")
const SNAPSHOT = preload("res://scripts/queue_snapshot.gd")

var checks: int = 0
var failures: int = 0
var slots: Array[String] = []
var created_paths: Array[String] = []
var suite_nonce: String = ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL QUEUE SAVE: ", label)

func apply(domain: RepairDomain, action: String, payload: Dictionary = {}) -> bool:
	var ok: bool = domain.apply_action(action, payload)
	check(ok, "valid domain action " + action + " for " + str(domain.order.get("id", "")))
	return ok

func accept(domain: QueueRuntime, customer: String) -> String:
	check(domain.make_offer(customer), "offer created for " + customer)
	check(domain.accept_offer(), "offer accepted for " + customer)
	return "battery-%d" % (domain.next_order_id - 1)

func _remove_partial(domain: QueueRuntime, order_id: String, screws: Array[int]) -> void:
	check(domain.select_order(order_id), "select partial-removal order " + order_id)
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in screws:
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})

func _remove_to_install(domain: QueueRuntime, order_id: String) -> void:
	check(domain.select_order(order_id), "select order for battery installation " + order_id)
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8):
		apply(domain, "remove_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"tray"})
	apply(domain, "disconnect_flex", {"tool":"spudger", "part":"flex_cable", "target":"tray"})
	apply(domain, "remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})

func _finish_qc_without_payment(domain: QueueRuntime, order_id: String) -> void:
	_remove_to_install(domain, order_id)
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":D.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in range(8):
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	apply(domain, "replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	apply(domain, "quality_test", {"tool":"meter", "target":"phone"})

func _complex_queue_snapshot() -> Dictionary:
	var domain: QueueRuntime = Q.new()
	var removed_id: String = accept(domain, "Сохранённый клиент")
	var tightening_id: String = accept(domain, "Частичная затяжка")
	var qc_id: String = accept(domain, "Ожидает выдачи")
	_remove_partial(domain, removed_id, [0, 3])
	var supply: Dictionary = domain.place_supply_order("queue-save-%s" % suite_nonce, 2)
	check(bool(supply.get("ok", false)), "supplier order created through domain accounting")
	check(domain.advance_delivery(12700).is_empty(), "supplier countdown advances through domain API")
	check(int(domain.supply_record(str(supply.get("supply_id", ""))).get("remaining_ms", 0)) == 17300, "supplier keeps nonzero remaining delivery time")
	check(domain.buy_battery().is_empty(), "first compatible battery purchase succeeds")
	_remove_to_install(domain, tightening_id)
	check(domain.select_order(removed_id), "return to the exact partial-removal order before cancellation")
	check(domain.cancel_order_for(removed_id), "selected partial-removal record is cancelled into history")
	check(domain.selected_order_id == tightening_id and domain.reserved_for(tightening_id), "cancel releases scarce battery reservation to next FIFO order")
	apply(domain, "install_battery", {"tool":"tweezers", "part":"replacement_battery", "family":D.FAMILY_ID, "target":"phone"})
	apply(domain, "connect_flex", {"tool":"spudger", "part":"flex_cable", "target":"connector"})
	for index in [1, 4]:
		apply(domain, "tighten_screw", {"tool":"ph000", "index":index, "rotation":TAU, "target":"phone"})
	check(int(domain.record_for(tightening_id)["repair"]["tightened_screws"]) == ((1 << 1) | (1 << 4)), "different accepted order retains a partial tightening mask")
	check(domain.buy_battery().is_empty(), "second compatible battery purchase succeeds")
	_finish_qc_without_payment(domain, qc_id)
	check(domain.order.get("phase") == "issue" and not bool(domain.order.get("paid", false)), "QC passes while exact-owner pickup remains unpaid")
	check(domain.make_offer("Ожидает запчасть") and domain.accept_offer(), "fourth allocated record accepts after terminal cancellation")
	var waiting_id: String = "battery-%d" % (domain.next_order_id - 1)
	check(domain.buy_battery().is_empty(), "third compatible battery purchase succeeds")
	check(domain.reserved_for(waiting_id), "remaining battery is reserved to the oldest eligible order")
	_remove_partial(domain, waiting_id, [0, 3])
	check(domain.select_order(qc_id), "selected QC-ready phone remains distinct from partial-removal phone")
	check(domain.set_setting("language", "en") and domain.set_setting("reduced_motion", true), "language and reduced-motion settings update through domain API")
	check(domain.selected_order_id == qc_id, "accepting another order preserves the selected QC phone")
	check(SNAPSHOT.validate_snapshot(domain.snapshot()).is_empty(), "complex fixture passes canonical queue validation")
	return domain.snapshot()

func _legacy_v3_snapshot() -> Dictionary:
	var domain: RepairDomain = D.new()
	check(domain.make_offer("Метаданные миграции") and domain.accept_offer(), "legacy v3 migration fixture uses real offer actions")
	apply(domain, "diagnose", {"tool":"meter", "target":"phone"})
	apply(domain, "remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	apply(domain, "remove_screw", {"tool":"ph000", "index":2, "rotation":TAU, "target":"tray"})
	domain.order["legacy_queue_note"] = {"origin":"repair", "integral_float":7.0}
	var result: Dictionary = domain.snapshot()
	check(D.validate_snapshot(result).is_empty(), "metadata v3 migration fixture passes frozen v3 validator")
	return result

func _legacy_v1(v3: Dictionary) -> Dictionary:
	var result: Dictionary = v3.duplicate(true)
	result["version"] = D.V1_SAVE_VERSION
	result.erase("next_supply_id")
	result.erase("supplies")
	result.erase("reservation")
	return result

func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if FileAccess.file_exists(path):
		check(false, "test setup never overwrites an existing fixture: " + path.get_file())
		return false
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if directory_error != OK:
		check(false, "fixture parent directory is created: " + path.get_base_dir())
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check(false, "fixture file opens for write: " + path.get_file())
		return false
	file.store_buffer(bytes)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK

func _replace_bytes(path: String, bytes: PackedByteArray) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check(false, "test-owned file opens for controlled replacement: " + path.get_file())
		return false
	file.store_buffer(bytes)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK

func _write_text(path: String, text: String) -> bool:
	return _write_bytes(path, text.to_utf8_buffer())

func _slot(label: String) -> String:
	var slot: String = "qs_%s_%s_%d" % [suite_nonce, label, slots.size()]
	while FileAccess.file_exists(S._path(slot)) or FileAccess.file_exists(S._legacy_path(slot)):
		slot += "x"
	slots.append(slot)
	return slot

func _collect_created_slot_artifacts(slot: String) -> void:
	for directory in [S.SAVE_DIR, S.LEGACY_SAVE_DIR]:
		var absolute: String = ProjectSettings.globalize_path(directory)
		if not DirAccess.dir_exists_absolute(absolute):
			continue
		var prefix: String = slot + ".json"
		for filename in DirAccess.get_files_at(absolute):
			if str(filename).begins_with(prefix):
				var path: String = absolute.path_join(str(filename))
				if not created_paths.has(path):
					created_paths.append(path)

func _assert_v4_write_load_roundtrip(snapshot: Dictionary) -> void:
	var slot: String = _slot("roundtrip")
	var wrong_version: Dictionary = snapshot.duplicate(true)
	wrong_version["version"] = D.SAVE_VERSION
	check(not S.save_queue_slot(slot, wrong_version).get("ok", false), "queue writer rejects v3 input instead of converting or writing it")
	check(not S.save_queue_slot(slot, wrong_version, true).get("ok", false), "explicit reset does not bypass the strict v4 writer contract")
	check(not FileAccess.file_exists(S._path(slot)), "rejected v3 input creates no authoritative save")
	var saved: Dictionary = S.save_queue_slot(slot, snapshot)
	check(bool(saved.get("ok", false)), "canonical v4 queue snapshot writes atomically")
	var primary_path: String = S._path(slot)
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(primary_path)) if FileAccess.file_exists(primary_path) else null
	check(typeof(raw) == TYPE_DICTIONARY and int(raw.get("version", 0)) == SNAPSHOT.VERSION, "authoritative primary contains schema v4")
	var loaded: Dictionary = S.load_queue_slot(slot)
	check(bool(loaded.get("ok", false)) and loaded.get("source", "") == "primary", "queue API reloads a canonical v4 primary")
	if bool(loaded.get("ok", false)):
		check(loaded["data"] == snapshot, "v4 load preserves repair masks, selected ID, supplier, economy, settings and history")
		var loaded_records: Array = loaded["data"]["records"]
		var tightening: Dictionary = {}
		var partial_remove: Dictionary = {}
		for wrapper in loaded_records:
			if str(wrapper["repair"].get("id", "")) == "battery-2":
				tightening = wrapper["repair"]
			elif str(wrapper["repair"].get("id", "")) == "battery-4":
				partial_remove = wrapper["repair"]
		check(int(tightening.get("tightened_screws", 0)) == ((1 << 1) | (1 << 4)), "loaded record preserves partial tightening independently")
		check(int(partial_remove.get("removed_screws", 0)) == ((1 << 0) | (1 << 3)), "loaded record preserves active partial removal independently")
		check(str(loaded["data"]["selected_order_id"]) == "battery-3", "loaded snapshot preserves selected order separately from other records")
		check(loaded["data"]["reservations"] == [{"order_id":"battery-4", "item":D.BATTERY_ID, "quantity":1}], "loaded snapshot preserves FIFO battery reservation")
		check(loaded["data"]["supplies"][0]["remaining_ms"] == 17300, "loaded snapshot preserves supplier remaining time")
		check(int(loaded["data"]["cash"]) == 150000 - 3000 - 1500 - 1500 - 1500, "purchases and supplier cost preserve exact cash")
		check(loaded["data"]["settings"] == {"language":"en", "reduced_motion":true}, "queue save preserves user settings")
		check(loaded_records[0]["repair"]["phase"] == "cancelled", "terminal accepted record remains in queue history")
		check(loaded_records[2]["repair"]["phase"] == "issue" and not bool(loaded_records[2]["repair"]["paid"]), "QC-ready record stays unpaid in the canonical snapshot")
	var future_legacy: Dictionary = S.load_slot(slot)
	check(not future_legacy.get("ok", false) and future_legacy.get("error", "") == "unsupported_version", "existing v3 reader refuses canonical v4 primary")
	var legacy_v3: Dictionary = _legacy_v3_snapshot()
	var before_bytes: PackedByteArray = FileAccess.get_file_as_bytes(primary_path)
	var old_writer: Dictionary = S.save_slot(slot, legacy_v3)
	check(not old_writer.get("ok", false) and old_writer.get("error", "") == "unsupported_version", "existing v3 writer cannot downgrade an authoritative v4 profile")
	check(FileAccess.get_file_as_bytes(primary_path) == before_bytes, "rejected old-writer downgrade preserves exact v4 primary bytes")
	_collect_created_slot_artifacts(slot)

func _test_migrations(v3: Dictionary) -> void:
	var v1_slot: String = _slot("v1")
	var v1: Dictionary = _legacy_v1(v3)
	var v1_bytes: PackedByteArray = JSON.stringify(v1).to_utf8_buffer()
	check(D.validate_v1_snapshot(v1).is_empty(), "v1 migration fixture passes frozen v1 validation")
	check(_write_bytes(S._legacy_path(v1_slot), v1_bytes), "v1 source is written to the read-only legacy namespace")
	var migrated_v1: Dictionary = S.load_queue_slot(v1_slot)
	check(bool(migrated_v1.get("ok", false)) and migrated_v1.get("migrated", false), "queue loader migrates validated v1 source to v4")
	check(migrated_v1.get("data", {}).get("version", 0) == SNAPSHOT.VERSION, "v1 migration returns canonical v4")
	check(FileAccess.get_file_as_bytes(S._legacy_path(v1_slot)) == v1_bytes, "v1 legacy source bytes remain untouched")
	if bool(migrated_v1.get("ok", false)):
		var v1_record: Dictionary = migrated_v1["data"]["records"][0]["repair"]
		check(int(v1_record["removed_screws"]) == (1 << 2), "v1 partial repair state survives direct v4 migration")
		check(v1_record.get("legacy_queue_note") == {"origin":"repair", "integral_float":7.0}, "v1 migration preserves unknown repair metadata")
	_collect_created_slot_artifacts(v1_slot)

	var v2_slot: String = _slot("v2")
	var v2: Dictionary = v3.duplicate(true)
	v2["version"] = D.V2_SAVE_VERSION
	check(D.validate_v2_snapshot(v2).is_empty(), "v2 migration fixture passes frozen v2 validation")
	var v2_bytes: PackedByteArray = JSON.stringify(v2).to_utf8_buffer()
	check(_write_bytes(S._path(v2_slot), v2_bytes), "v2 source is written to the authoritative family")
	var migrated_v2: Dictionary = S.load_queue_slot(v2_slot)
	check(bool(migrated_v2.get("ok", false)) and migrated_v2.get("migrated", false), "queue loader migrates validated v2 source to v4")
	check(migrated_v2.get("data", {}).get("version", 0) == SNAPSHOT.VERSION, "v2 migration returns canonical v4")
	if bool(migrated_v2.get("ok", false)):
		var v2_record: Dictionary = migrated_v2["data"]["records"][0]["repair"]
		check(v2_record.get("legacy_queue_note") == {"origin":"repair", "integral_float":7.0}, "v2 migration preserves unknown repair metadata")
		check(typeof(v2_record["legacy_queue_note"].get("integral_float")) == TYPE_FLOAT, "v2 migration preserves integral-float metadata type")
	_collect_created_slot_artifacts(v2_slot)

	var v3_slot: String = _slot("v3")
	var v3_bytes: PackedByteArray = JSON.stringify(v3).to_utf8_buffer()
	check(_write_bytes(S._path(v3_slot), v3_bytes), "v3 source is written to the authoritative family")
	var migrated_v3: Dictionary = S.load_queue_slot(v3_slot)
	check(bool(migrated_v3.get("ok", false)) and migrated_v3.get("migrated", false), "queue loader migrates validated v3 source to v4")
	check(migrated_v3.get("data", {}).get("version", 0) == SNAPSHOT.VERSION, "v3 migration returns canonical v4")
	if bool(migrated_v3.get("ok", false)):
		var note: Dictionary = migrated_v3["data"]["records"][0]["repair"].get("legacy_queue_note", {})
		check(note == {"origin":"repair", "integral_float":7.0}, "v3 migration preserves unknown repair metadata")
		check(typeof(note.get("integral_float")) == TYPE_FLOAT, "integral-float repair metadata retains its numeric type")
		var primary: Variant = JSON.parse_string(FileAccess.get_file_as_string(S._path(v3_slot)))
		check(typeof(primary) == TYPE_DICTIONARY and int(primary.get("version", 0)) == SNAPSHOT.VERSION, "v3 migration is durably committed as v4 primary")
		check(typeof(JSON.parse_string(FileAccess.get_file_as_string(S._path(v3_slot) + ".bak"))) == TYPE_DICTIONARY, "v3 source remains available as an atomic backup during migration")
	check(FileAccess.get_file_as_bytes(S._path(v3_slot) + ".bak") == v3_bytes, "v3 atomic backup preserves exact source bytes")
	_collect_created_slot_artifacts(v3_slot)

func _test_corruption_and_recovery(snapshot: Dictionary) -> void:
	var backup_slot: String = _slot("backup")
	var older: Dictionary = snapshot.duplicate(true)
	older["settings"]["language"] = "ru"
	check(S.save_queue_slot(backup_slot, older).get("ok", false), "backup recovery baseline writes")
	var newer: Dictionary = older.duplicate(true)
	newer["settings"]["language"] = "en"
	check(S.save_queue_slot(backup_slot, newer).get("ok", false), "second queue write records backup atomically")
	var expected_backup: PackedByteArray = FileAccess.get_file_as_bytes(S._path(backup_slot) + ".bak")
	var backup_data: Variant = JSON.parse_string(expected_backup.get_string_from_utf8())
	check(typeof(backup_data) == TYPE_DICTIONARY and backup_data.get("settings", {}).get("language", "") == "ru", "backup contains the immediately previous canonical queue snapshot")
	var corrupt: PackedByteArray = PackedByteArray([0xFF, 0x00, 0x7B, 0xA1, 0x7D])
	check(_replace_bytes(S._path(backup_slot), corrupt), "corrupt primary bytes are installed for recovery")
	var recovered_backup: Dictionary = S.load_queue_slot(backup_slot)
	check(bool(recovered_backup.get("ok", false)) and recovered_backup.get("source", "") == "backup", "supported corrupt primary recovers the valid backup")
	check(recovered_backup.get("data", {}).get("settings", {}).get("language", "") == "ru", "backup recovery restores the prior queue state")
	var evidence: bool = false
	var directory: String = ProjectSettings.globalize_path(S.SAVE_DIR)
	for filename in DirAccess.get_files_at(directory):
		var name: String = str(filename)
		if name.begins_with(backup_slot + ".json.corrupt."):
			evidence = true
			check(FileAccess.get_file_as_bytes(directory.path_join(name)) == corrupt, "corruption evidence retains every original byte")
	check(evidence, "corrupt primary has a durable evidence sidecar")
	_collect_created_slot_artifacts(backup_slot)

	var rollback_slot: String = _slot("rollback")
	var rollback_state: Dictionary = snapshot.duplicate(true)
	rollback_state["settings"]["language"] = "en"
	var backup_state: Dictionary = snapshot.duplicate(true)
	backup_state["settings"]["language"] = "ru"
	check(_write_text(S._path(rollback_slot), "broken rollback fixture"), "rollback test installs corrupt primary")
	check(_write_text(S._path(rollback_slot) + ".rollback", JSON.stringify(rollback_state)), "rollback fixture is created")
	check(_write_text(S._path(rollback_slot) + ".bak", JSON.stringify(backup_state)), "backup fallback fixture is created")
	var recovered_rollback: Dictionary = S.load_queue_slot(rollback_slot)
	check(bool(recovered_rollback.get("ok", false)) and recovered_rollback.get("source", "") == "rollback", "valid rollback outranks a different valid backup")
	check(recovered_rollback.get("data", {}).get("settings", {}).get("language", "") == "en", "rollback precedence selects its exact saved state")
	_collect_created_slot_artifacts(rollback_slot)

func _test_crash_windows(snapshot: Dictionary) -> void:
	var temporary_slot: String = _slot("temporary")
	var first_write: String = JSON.stringify(snapshot)
	check(_write_text(S._path(temporary_slot) + ".tmp", first_write), "first-save crash temp is created")
	var temp_bytes: PackedByteArray = FileAccess.get_file_as_bytes(S._path(temporary_slot) + ".tmp")
	var recovered_temp: Dictionary = S.load_queue_slot(temporary_slot)
	check(bool(recovered_temp.get("ok", false)) and recovered_temp.get("source", "") == "temporary", "valid isolated first-save temp completes recovery")
	check(FileAccess.get_file_as_bytes(S._path(temporary_slot)) == temp_bytes, "temporary recovery installs the exact verified snapshot bytes")
	_collect_created_slot_artifacts(temporary_slot)

	var authority_slot: String = _slot("authority")
	var stable: Dictionary = snapshot.duplicate(true)
	stable["settings"]["language"] = "ru"
	var stale: Dictionary = snapshot.duplicate(true)
	stale["settings"]["language"] = "en"
	check(_write_text(S._path(authority_slot), JSON.stringify(stable)), "stable primary is installed beside a stale temp")
	check(_write_text(S._path(authority_slot) + ".tmp", JSON.stringify(stale)), "stale temp is installed without modifying stable primary")
	var primary_bytes: PackedByteArray = FileAccess.get_file_as_bytes(S._path(authority_slot))
	var stale_temp_bytes: PackedByteArray = FileAccess.get_file_as_bytes(S._path(authority_slot) + ".tmp")
	var authoritative: Dictionary = S.load_queue_slot(authority_slot)
	check(bool(authoritative.get("ok", false)) and authoritative.get("source", "") == "primary", "stable primary outranks stale temp data")
	check(authoritative.get("data", {}).get("settings", {}).get("language", "") == "ru", "load never selects stale temp over the primary")
	check(FileAccess.get_file_as_bytes(S._path(authority_slot)) == primary_bytes and FileAccess.get_file_as_bytes(S._path(authority_slot) + ".tmp") == stale_temp_bytes, "ordinary load leaves primary and orphan temp byte-identical")
	_collect_created_slot_artifacts(authority_slot)

func _test_future_evidence_and_reset(snapshot: Dictionary) -> void:
	var future_backup_slot: String = _slot("futurebak")
	var baseline: Dictionary = snapshot.duplicate(true)
	baseline["settings"]["language"] = "ru"
	check(S.save_queue_slot(future_backup_slot, baseline).get("ok", false), "future-backup fixture baseline writes")
	var future_backup: PackedByteArray = "{\"version\":5}".to_utf8_buffer()
	check(_write_bytes(S._path(future_backup_slot) + ".bak", future_backup), "minimal future backup is installed")
	var next_state: Dictionary = baseline.duplicate(true)
	next_state["settings"]["language"] = "en"
	var prior_primary: PackedByteArray = FileAccess.get_file_as_bytes(S._path(future_backup_slot))
	var blocked_backup: Dictionary = S.save_queue_slot(future_backup_slot, next_state)
	check(not blocked_backup.get("ok", false) and blocked_backup.get("error", "") == "unsupported_version", "future backup blocks an ordinary overwrite before downgrade")
	check(FileAccess.get_file_as_bytes(S._path(future_backup_slot)) == prior_primary and FileAccess.get_file_as_bytes(S._path(future_backup_slot) + ".bak") == future_backup, "future backup and current primary remain exact after refusal")
	check(not FileAccess.file_exists(S._path(future_backup_slot) + ".tmp"), "blocked future-backup write removes its incomplete temp")
	_collect_created_slot_artifacts(future_backup_slot)

	var future_temp_slot: String = _slot("futuretmp")
	var future_temp: PackedByteArray = "{\"version\":5}".to_utf8_buffer()
	check(_write_bytes(S._path(future_temp_slot) + ".tmp", future_temp), "minimal future first-save temp is installed")
	var blocked_temp: Dictionary = S.load_queue_slot(future_temp_slot)
	check(not blocked_temp.get("ok", false) and blocked_temp.get("error", "") == "unsupported_version", "future temp is rejected before current-schema shape validation")
	check(FileAccess.get_file_as_bytes(S._path(future_temp_slot) + ".tmp") == future_temp and not FileAccess.file_exists(S._path(future_temp_slot)), "future temp remains preserved without creating a downgraded primary")
	_collect_created_slot_artifacts(future_temp_slot)

	var reset_slot: String = _slot("reset")
	var future_primary: PackedByteArray = "{\"version\":5}".to_utf8_buffer()
	check(_write_bytes(S._path(reset_slot), future_primary), "minimal future primary is installed")
	var ordinary: Dictionary = S.save_queue_slot(reset_slot, snapshot)
	check(not ordinary.get("ok", false) and ordinary.get("error", "") == "unsupported_version", "future primary blocks normal queue writes")
	check(FileAccess.get_file_as_bytes(S._path(reset_slot)) == future_primary, "failed ordinary write leaves future primary byte-identical")
	var reset: Dictionary = S.save_queue_slot(reset_slot, snapshot, true)
	check(bool(reset.get("ok", false)), "explicit reset deliberately replaces future authoritative data")
	check(S.load_queue_slot(reset_slot).get("data", {}).get("version", 0) == SNAPSHOT.VERSION, "explicit reset writes a canonical v4 replacement")
	var preserved: bool = false
	var directory: String = ProjectSettings.globalize_path(S.SAVE_DIR)
	for filename in DirAccess.get_files_at(directory):
		var name: String = str(filename)
		if name.begins_with(reset_slot + ".json.corrupt."):
			preserved = true
			check(FileAccess.get_file_as_bytes(directory.path_join(name)) == future_primary, "explicit reset evidence preserves exact future bytes")
	check(preserved, "explicit reset preserves replaced future primary as evidence")
	_collect_created_slot_artifacts(reset_slot)

func _test_write_obstruction_retry(snapshot: Dictionary) -> void:
	var slot: String = _slot("obstruct")
	var tmp_path: String = S._path(slot) + ".tmp"
	var absolute_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var make_error: Error = DirAccess.make_dir_absolute(absolute_tmp)
	check(make_error == OK, "temporary path obstruction directory is created")
	if make_error == OK:
			created_paths.append(absolute_tmp)
	var failed: Dictionary = S.save_queue_slot(slot, snapshot)
	check(not failed.get("ok", false), "temporary-path obstruction makes queue save fail closed")
	check(not FileAccess.file_exists(S._path(slot)), "failed save does not claim a primary was committed")
	if DirAccess.dir_exists_absolute(absolute_tmp):
		check(DirAccess.remove_absolute(absolute_tmp) == OK, "test-owned obstruction directory is removed before retry")
		created_paths.erase(absolute_tmp)
	var retried: Dictionary = S.save_queue_slot(slot, snapshot)
	check(bool(retried.get("ok", false)), "save retry succeeds after the temporary-path obstruction is removed")
	check(S.load_queue_slot(slot).get("data", {}) == snapshot, "successful retry leaves a loadable canonical queue snapshot")
	_collect_created_slot_artifacts(slot)

func _cleanup() -> void:
	for slot in slots:
		_collect_created_slot_artifacts(slot)
	for path in created_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		elif DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
	created_paths.clear()

func run() -> void:
	suite_nonce = "%x%x" % [OS.get_process_id(), Time.get_ticks_usec() & 0xFFFFF]
	var migration_fixture: Dictionary = _legacy_v3_snapshot()
	var snapshot: Dictionary = _complex_queue_snapshot()
	_assert_v4_write_load_roundtrip(snapshot)
	_test_migrations(migration_fixture)
	_test_corruption_and_recovery(snapshot)
	_test_crash_windows(snapshot)
	_test_future_evidence_and_reset(snapshot)
	_test_write_obstruction_retry(snapshot)
	_cleanup()
	print("QUEUE SAVE CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
	quit(1 if failures else 0)
